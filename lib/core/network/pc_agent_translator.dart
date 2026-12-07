import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../models/moeflow_models.dart';

typedef PcProcessStarter = Future<Process> Function(
  String executable,
  List<String> arguments, {
  String? workingDirectory,
  bool runInShell,
});

/// PC-only local CLI & Agent Client Protocol (ACP) translation runner
/// supporting `codex`, `dsh` (`dsh --profile acp` / `dsh-acp`), and `agy-acp` (`agy acp`).
class PcAgentTranslator {
  PcAgentTranslator({
    PcProcessStarter? processStarter,
  }) : _startProcess = processStarter ?? _defaultStartProcess;

  final PcProcessStarter _startProcess;

  static Future<Process> _defaultStartProcess(
    String executable,
    List<String> arguments, {
    String? workingDirectory,
    bool runInShell = false,
  }) {
    return Process.start(
      executable,
      arguments,
      workingDirectory: workingDirectory,
      runInShell: runInShell,
    );
  }

  static bool get isPcSupportedPlatform =>
      !kIsWeb && !Platform.isAndroid && !Platform.isIOS;

  /// Resolves the local executable for [backend], honoring [customCommand]
  /// when provided or searching PATH + standard Windows/POSIX user locations.
  static Future<String?> resolveExecutable(
    AiTranslateBackend backend, {
    String customCommand = '',
  }) async {
    if (!isPcSupportedPlatform) return null;

    final raw = customCommand.trim();
    if (raw.isNotEmpty) {
      final token = _splitCommand(raw).first;
      if (File(token).existsSync()) return token;
      final onPath = await _findOnPath(token);
      if (onPath != null) return onPath;
      return token;
    }

    final candidates = switch (backend) {
      AiTranslateBackend.codexCli => ['codex'],
      AiTranslateBackend.dshCli => ['dsh-acp', 'dsh'],
      AiTranslateBackend.agyAcp => ['agy', 'agy-acp'],
      AiTranslateBackend.openaiApi => const <String>[],
    };

    for (final name in candidates) {
      final found = await _findOnPath(name);
      if (found != null) return found;
    }

    if (Platform.isWindows) {
      final localAppData = Platform.environment['LOCALAPPDATA'] ?? '';
      final appData = Platform.environment['APPDATA'] ?? '';
      final userProfile = Platform.environment['USERPROFILE'] ?? '';
      final extraPaths = switch (backend) {
        AiTranslateBackend.agyAcp => [
            if (localAppData.isNotEmpty) p.join(localAppData, 'agy', 'bin', 'agy.exe'),
          ],
        AiTranslateBackend.codexCli => [
            if (appData.isNotEmpty) p.join(appData, 'npm', 'codex.cmd'),
            if (localAppData.isNotEmpty) p.join(localAppData, 'Programs', 'codex', 'codex.exe'),
            if (userProfile.isNotEmpty) p.join(userProfile, '.local', 'bin', 'codex.exe'),
          ],
        AiTranslateBackend.dshCli => [
            if (appData.isNotEmpty) p.join(appData, 'npm', 'dsh-acp.cmd'),
            if (appData.isNotEmpty) p.join(appData, 'npm', 'dsh.cmd'),
            if (userProfile.isNotEmpty) p.join(userProfile, '.local', 'bin', 'dsh.exe'),
          ],
        AiTranslateBackend.openaiApi => const <String>[],
      };
      for (final candidate in extraPaths) {
        if (candidate.isNotEmpty && File(candidate).existsSync()) {
          return candidate;
        }
      }
    } else {
      final home = Platform.environment['HOME'] ?? '';
      if (home.isNotEmpty) {
        for (final name in candidates) {
          final p1 = p.join(home, '.local', 'bin', name);
          if (File(p1).existsSync()) return p1;
        }
      }
    }
    return null;
  }

  static Future<String?> _findOnPath(String command) async {
    try {
      final tool = Platform.isWindows ? 'where.exe' : 'which';
      final res = await Process.run(tool, [command]);
      if (res.exitCode != 0) return null;
      final lines = LineSplitter.split(res.stdout.toString())
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
      if (lines.isEmpty) return null;
      if (Platform.isWindows) {
        // Prefer .exe over extensionless shims on Windows
        final exeMatch = lines.where((l) => l.toLowerCase().endsWith('.exe')).firstOrNull;
        return exeMatch ?? lines.first;
      }
      return lines.first;
    } catch (_) {
      return null;
    }
  }

  static List<String> _splitCommand(String raw) {
    final result = <String>[];
    final current = StringBuffer();
    var inSingle = false;
    var inDouble = false;
    for (var i = 0; i < raw.length; i++) {
      final ch = raw[i];
      if (ch == "'" && !inDouble) {
        inSingle = !inSingle;
      } else if (ch == '"' && !inSingle) {
        inDouble = !inDouble;
      } else if (ch.trim().isEmpty && !inSingle && !inDouble) {
        if (current.isNotEmpty) {
          result.add(current.toString());
          current.clear();
        }
      } else {
        current.write(ch);
      }
    }
    if (current.isNotEmpty) result.add(current.toString());
    return result;
  }

  /// Invokes [llmConfig.backend] (`codex`, `dsh`, or `agy-acp`) on a single image
  /// and extracts a JSON object matching [parametersSchema].
  Future<Map<String, dynamic>> invokeVisionAgent({
    required LlmPresetConfig llmConfig,
    required String systemPrompt,
    required String userText,
    required Uint8List imageBytes,
    required String mimeType,
    required Map<String, dynamic> parametersSchema,
    int? imageWidth,
    int? imageHeight,
    CancelToken? cancelToken,
  }) async {
    if (!isPcSupportedPlatform) {
      throw UnsupportedError('CLI/ACP translation is only available on PC desktop clients.');
    }

    final customParts = _splitCommand(llmConfig.cliCommand.trim());
    final resolvedExe = await resolveExecutable(
      llmConfig.backend,
      customCommand: llmConfig.cliCommand,
    );
    if (resolvedExe == null || resolvedExe.isEmpty) {
      final hint = llmConfig.backend.defaultCommandHint();
      throw Exception(
        'Executable for "${llmConfig.backend.shortLabel(false)}" ($hint) not found. '
        'Install it or specify its path in the CLI command field.',
      );
    }

    final extraArgs = customParts.length > 1 ? customParts.sublist(1) : const <String>[];
    final ext = switch (mimeType) {
      'image/png' => 'png',
      'image/webp' => 'webp',
      'image/gif' => 'gif',
      _ => 'jpg',
    };

    final tempDir = await Directory.systemTemp.createTemp('moeflow_agent_');
    try {
      final imageFile = File(p.join(tempDir.path, 'page.$ext'));
      await imageFile.writeAsBytes(imageBytes, flush: true);

      final dimLine = (imageWidth != null && imageHeight != null)
          ? 'Actual image pixel dimensions: width=${imageWidth}px, height=${imageHeight}px.\n'
          : '';

      final structuredPrompt = '''$systemPrompt

$userText
${dimLine}Output requirements:
- Return ONLY a single valid JSON object conforming strictly to the following JSON Schema.
- Do NOT wrap in commentary or prose. No extra keys beyond what the schema allows.

JSON Schema:
${const JsonEncoder.withIndent('  ').convert(parametersSchema)}''';

      if (llmConfig.backend == AiTranslateBackend.codexCli) {
        return await _runCodexCli(
          executable: resolvedExe,
          extraArgs: extraArgs,
          workDir: tempDir.path,
          imageFile: imageFile,
          schema: parametersSchema,
          prompt: structuredPrompt,
          model: llmConfig.model,
          cancelToken: cancelToken,
        );
      }

      final acpArgs = _buildAcpArguments(
        backend: llmConfig.backend,
        executable: resolvedExe,
        extraArgs: extraArgs,
        workDir: tempDir.path,
      );

      return await _runAcpSession(
        executable: resolvedExe,
        arguments: acpArgs,
        workDir: tempDir.path,
        imageFile: imageFile,
        imageBytes: imageBytes,
        mimeType: mimeType,
        prompt: structuredPrompt,
        model: llmConfig.model,
        cancelToken: cancelToken,
      );
    } finally {
      try {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      } catch (_) {}
    }
  }

  List<String> _buildAcpArguments({
    required AiTranslateBackend backend,
    required String executable,
    required List<String> extraArgs,
    required String workDir,
  }) {
    if (extraArgs.isNotEmpty) {
      return extraArgs;
    }
    if (backend == AiTranslateBackend.agyAcp) {
      return [
        'acp',
        '--stdio',
        '--add-dir',
        workDir,
        '--dangerously-skip-permissions',
      ];
    }
    // DSH (`dsh --profile acp` vs standalone `dsh-acp`)
    final baseName = p.basenameWithoutExtension(executable).toLowerCase();
    if (baseName.contains('acp')) {
      return const [];
    }
    return const ['--profile', 'acp'];
  }

  Future<Map<String, dynamic>> _runCodexCli({
    required String executable,
    required List<String> extraArgs,
    required String workDir,
    required File imageFile,
    required Map<String, dynamic> schema,
    required String prompt,
    required String model,
    CancelToken? cancelToken,
  }) async {
    final schemaFile = File(p.join(workDir, 'schema.json'));
    final outFile = File(p.join(workDir, 'last_message.txt'));
    await schemaFile.writeAsString(jsonEncode(schema), flush: true);

    final args = [
      ...extraArgs,
      'exec',
      '-i',
      imageFile.path,
      '--skip-git-repo-check',
      '--sandbox',
      'read-only',
      '--output-schema',
      schemaFile.path,
      '--output-last-message',
      outFile.path,
      if (model.trim().isNotEmpty) ...['-m', model.trim()],
      '-',
    ];

    final lowerExe = executable.toLowerCase();
    final runInShell =
        Platform.isWindows && (lowerExe.endsWith('.cmd') || lowerExe.endsWith('.bat'));
    final proc = await _startProcess(
      executable,
      args,
      workingDirectory: workDir,
      runInShell: runInShell,
    );

    var cancelled = false;
    final cancelSub = cancelToken?.whenCancel.then((_) {
      cancelled = true;
      try {
        proc.kill();
      } catch (_) {}
    });

    final stdoutBuf = StringBuffer();
    final stderrBuf = StringBuffer();
    final outDone = utf8.decoder.bind(proc.stdout).listen(stdoutBuf.write).asFuture<void>();
    final errDone = utf8.decoder.bind(proc.stderr).listen(stderrBuf.write).asFuture<void>();

    proc.stdin.writeln(prompt);
    await proc.stdin.flush();
    await proc.stdin.close();

    final exitCode = await proc.exitCode.timeout(
      const Duration(minutes: 4),
      onTimeout: () {
        try {
          proc.kill();
        } catch (_) {}
        throw TimeoutException('codex exec timed out after 4 minutes');
      },
    );
    await Future.wait([outDone, errDone]);
    // Ensure cancel future attachment doesn't stay unused
    unawaited(cancelSub?.catchError((_) {}));

    if (cancelled) {
      throw DioException.requestCancelled(
        requestOptions: RequestOptions(path: 'codex'),
        reason: 'Cancelled by user',
      );
    }

    var rawText = '';
    if (await outFile.exists()) {
      rawText = await outFile.readAsString();
    }
    if (rawText.trim().isEmpty) {
      rawText = stdoutBuf.toString();
    }
    if (exitCode != 0 && rawText.trim().isEmpty) {
      final err = stderrBuf.toString().trim();
      throw Exception('codex exited with code $exitCode: $err');
    }

    return extractStructuredJson(
      rawText,
      stderrHint: stderrBuf.toString().trim(),
    );
  }

  Future<Map<String, dynamic>> _runAcpSession({
    required String executable,
    required List<String> arguments,
    required String workDir,
    required File imageFile,
    required Uint8List imageBytes,
    required String mimeType,
    required String prompt,
    required String model,
    CancelToken? cancelToken,
  }) async {
    final lowerExe = executable.toLowerCase();
    final runInShell =
        Platform.isWindows && (lowerExe.endsWith('.cmd') || lowerExe.endsWith('.bat'));
    final proc = await _startProcess(
      executable,
      arguments,
      workingDirectory: workDir,
      runInShell: runInShell,
    );

    final pending = <int, Completer<Map<String, dynamic>>>{};
    final stderrBuf = StringBuffer();
    final messageBuf = StringBuffer();
    var nextId = 0;
    String? sessionId;
    var cancelled = false;

    void sendJson(Map<String, dynamic> payload) {
      proc.stdin.writeln(jsonEncode(payload));
    }

    Future<Map<String, dynamic>> sendRequest(
      String method,
      Map<String, dynamic> params, {
      Duration timeout = const Duration(seconds: 30),
    }) async {
      final id = nextId++;
      final completer = Completer<Map<String, dynamic>>();
      pending[id] = completer;
      sendJson({
        'jsonrpc': '2.0',
        'id': id,
        'method': method,
        'params': params,
      });
      return completer.future.timeout(
        timeout,
        onTimeout: () {
          pending.remove(id);
          throw TimeoutException('ACP "$method" timed out');
        },
      );
    }

    Future<void> handleIncomingRequest(dynamic id, String method, Map<String, dynamic> params) async {
      if (method == 'session/request_permission') {
        String? chosenOptionId;
        final rawOptions = params['options'];
        if (rawOptions is List) {
          for (final opt in rawOptions.whereType<Map>()) {
            final kind = opt['kind']?.toString() ?? '';
            if (kind == 'allow_once' || kind == 'allow_always' || kind.contains('allow')) {
              chosenOptionId = opt['optionId']?.toString();
              break;
            }
          }
          if (chosenOptionId == null && rawOptions.isNotEmpty && rawOptions.first is Map) {
            chosenOptionId = (rawOptions.first as Map)['optionId']?.toString();
          }
        }
        sendJson({
          'jsonrpc': '2.0',
          'id': id,
          'result': {
            'outcome': chosenOptionId != null
                ? {'outcome': 'selected', 'optionId': chosenOptionId}
                : {'outcome': 'cancelled'},
          },
        });
        return;
      }

      if (method == 'fs/read_text_file') {
        final rawPath = params['path']?.toString() ?? '';
        final canonicalWork = p.normalize(Directory(workDir).absolute.path);
        final canonicalTarget = p.normalize(File(rawPath).absolute.path);
        final insideWorkDir =
            canonicalTarget == canonicalWork || canonicalTarget.startsWith('$canonicalWork${p.separator}');
        if (insideWorkDir && File(canonicalTarget).existsSync()) {
          final content = await File(canonicalTarget).readAsString();
          sendJson({
            'jsonrpc': '2.0',
            'id': id,
            'result': {'content': content},
          });
        } else {
          sendJson({
            'jsonrpc': '2.0',
            'id': id,
            'error': {'code': -32602, 'message': 'Path outside temporary workspace'},
          });
        }
        return;
      }

      sendJson({
        'jsonrpc': '2.0',
        'id': id,
        'error': {'code': -32601, 'message': 'Unsupported client method: $method'},
      });
    }

    final stdoutSub = utf8.decoder
        .bind(proc.stdout)
        .transform(const LineSplitter())
        .listen((line) {
      final trimmed = line.trim();
      if (trimmed.isEmpty) return;
      try {
        final decoded = jsonDecode(trimmed);
        if (decoded is! Map) return;
        final msg = Map<String, dynamic>.from(decoded);
        final hasMethod = msg['method'] is String;
        final id = msg['id'];

        if (id != null && !hasMethod) {
          final numId = id is int ? id : int.tryParse(id.toString());
          final completer = numId != null ? pending.remove(numId) : null;
          if (completer != null && !completer.isCompleted) {
            if (msg['error'] != null) {
              completer.completeError(
                Exception('ACP error: ${jsonEncode(msg['error'])}'),
              );
            } else {
              final res = msg['result'];
              completer.complete(
                res is Map ? Map<String, dynamic>.from(res) : <String, dynamic>{},
              );
            }
          }
          return;
        }

        if (id != null && hasMethod) {
          final params = msg['params'] is Map
              ? Map<String, dynamic>.from(msg['params'] as Map)
              : <String, dynamic>{};
          unawaited(handleIncomingRequest(id, msg['method'] as String, params));
          return;
        }

        if (msg['method'] == 'session/update' && msg['params'] is Map) {
          final params = Map<String, dynamic>.from(msg['params'] as Map);
          final update = params['update'] is Map
              ? Map<String, dynamic>.from(params['update'] as Map)
              : params;
          final kind = update['sessionUpdate']?.toString() ?? '';
          if (kind == 'agent_message_chunk') {
            _appendAcpContentText(update['content'], messageBuf);
          }
        }
      } catch (_) {
        // Ignore non-JSON diagnostic log lines on stdout
      }
    });

    final stderrSub = utf8.decoder.bind(proc.stderr).listen(stderrBuf.write);

    unawaited(
      cancelToken?.whenCancel.then((_) {
        cancelled = true;
        if (sessionId != null) {
          try {
            sendJson({
              'jsonrpc': '2.0',
              'method': 'session/cancel',
              'params': {'sessionId': sessionId},
            });
          } catch (_) {}
        }
        try {
          proc.kill();
        } catch (_) {}
      }).catchError((_) {}),
    );

    try {
      final initRes = await sendRequest('initialize', {
        'protocolVersion': 1,
        'clientCapabilities': {
          'fs': {'readTextFile': true, 'writeTextFile': false},
        },
        'clientInfo': {'name': 'moeflow-pc', 'version': '1.0.6'},
      });

      final agentCaps = initRes['agentCapabilities'] is Map
          ? Map<String, dynamic>.from(initRes['agentCapabilities'] as Map)
          : const <String, dynamic>{};
      final promptCaps = agentCaps['promptCapabilities'] is Map
          ? Map<String, dynamic>.from(agentCaps['promptCapabilities'] as Map)
          : const <String, dynamic>{};
      final supportsImage = promptCaps['image'] == true;

      final sessionRes = await sendRequest('session/new', {
        'cwd': workDir,
        'mcpServers': <dynamic>[],
      });
      sessionId = sessionRes['sessionId']?.toString();
      if (sessionId == null || sessionId.isEmpty) {
        throw Exception('ACP agent did not return a valid sessionId');
      }

      if (model.trim().isNotEmpty && sessionRes['models'] is Map) {
        try {
          await sendRequest('session/set_model', {
            'sessionId': sessionId,
            'modelId': model.trim(),
          });
        } catch (_) {
          // Proceed with default model if session/set_model is unsupported
        }
      }

      final promptBlocks = <Map<String, dynamic>>[
        if (supportsImage)
          {
            'type': 'image',
            'mimeType': mimeType,
            'data': base64Encode(imageBytes),
            'uri': Uri.file(imageFile.path).toString(),
          },
        {
          'type': 'text',
          'text': supportsImage
              ? prompt
              : 'Image file to translate: ${imageFile.path}\n\n$prompt',
        },
      ];

      final promptRes = await sendRequest(
        'session/prompt',
        {
          'sessionId': sessionId,
          'prompt': promptBlocks,
        },
        timeout: const Duration(minutes: 4),
      );

      if (cancelled) {
        throw DioException.requestCancelled(
          requestOptions: RequestOptions(path: 'acp'),
          reason: 'Cancelled by user',
        );
      }

      if (messageBuf.isEmpty && promptRes.isNotEmpty) {
        _appendAcpContentText(promptRes['content'] ?? promptRes['message'], messageBuf);
      }

      return extractStructuredJson(
        messageBuf.toString(),
        stderrHint: stderrBuf.toString().trim(),
      );
    } finally {
      for (final c in pending.values) {
        if (!c.isCompleted) {
          c.completeError(StateError('ACP connection closed'));
        }
      }
      pending.clear();
      await stdoutSub.cancel();
      await stderrSub.cancel();
      try {
        await proc.stdin.close();
      } catch (_) {}
      try {
        proc.kill();
      } catch (_) {}
    }
  }

  void _appendAcpContentText(dynamic content, StringBuffer target) {
    if (content == null) return;
    if (content is String) {
      target.write(content);
      return;
    }
    if (content is Map) {
      if (content['text'] is String) {
        target.write(content['text'] as String);
      }
      if (content['parts'] is List) {
        _appendAcpContentText(content['parts'], target);
      }
      return;
    }
    if (content is List) {
      for (final item in content) {
        _appendAcpContentText(item, target);
      }
    }
  }

  /// Parses structured JSON output from raw CLI/ACP text responses, stripping
  /// optional reasoning blocks and markdown code fences.
  static Map<String, dynamic> extractStructuredJson(
    String rawText, {
    String stderrHint = '',
  }) {
    var cleaned = rawText
        .replaceAll(RegExp(r'<think>[\s\S]*?</think>', caseSensitive: false), '')
        .trim();

    Map<String, dynamic>? tryDecode(String candidate) {
      try {
        final d = jsonDecode(candidate.trim());
        if (d is Map) {
          return Map<String, dynamic>.from(d);
        }
      } catch (_) {}
      return null;
    }

    final direct = tryDecode(cleaned);
    if (direct != null && direct.containsKey('texts')) {
      return direct;
    }

    // Check fenced code blocks (last match wins if agent restated corrected JSON)
    final fenceMatches = RegExp(r'```(?:json)?\s*([\s\S]*?)```', caseSensitive: false)
        .allMatches(cleaned)
        .toList();
    for (final m in fenceMatches.reversed) {
      final parsed = tryDecode(m.group(1) ?? '');
      if (parsed != null && parsed.containsKey('texts')) {
        return parsed;
      }
    }

    // Scan balanced JSON objects in string
    for (var start = cleaned.lastIndexOf('{'); start >= 0;) {
      var depth = 0;
      var inString = false;
      var escaped = false;
      for (var i = start; i < cleaned.length; i++) {
        final ch = cleaned[i];
        if (escaped) {
          escaped = false;
          continue;
        }
        if (ch == r'\' && inString) {
          escaped = true;
          continue;
        }
        if (ch == '"') {
          inString = !inString;
          continue;
        }
        if (!inString) {
          if (ch == '{') depth++;
          if (ch == '}') {
            depth--;
            if (depth == 0) {
              final parsed = tryDecode(cleaned.substring(start, i + 1));
              if (parsed != null && parsed.containsKey('texts')) {
                return parsed;
              }
              break;
            }
          }
        }
      }
      start = start > 0 ? cleaned.lastIndexOf('{', start - 1) : -1;
    }

    final preview = cleaned.length > 220 ? '${cleaned.substring(0, 220)}…' : cleaned;
    final suffix = stderrHint.isNotEmpty ? ' | stderr: $stderrHint' : '';
    throw FormatException('Agent did not return valid translation JSON: "$preview"$suffix');
  }
}
