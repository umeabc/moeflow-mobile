import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:dio/dio.dart';
import 'package:flutter/painting.dart';

import '../models/moeflow_models.dart';
import 'http_proxy_config.dart';
import 'moeflow_api_client.dart';
import 'pc_agent_translator.dart';

enum AiTranslateMode {
  /// Detect text boxes + create labels + translate (`all`)
  all,

  /// Detect text boxes + create labels only (`label-only`)
  labelOnly,

  /// Translate existing labels only (`translate-only`)
  translateOnly,
}

extension AiTranslateModeExt on AiTranslateMode {
  String get wireName {
    switch (this) {
      case AiTranslateMode.all:
        return 'all';
      case AiTranslateMode.labelOnly:
        return 'label-only';
      case AiTranslateMode.translateOnly:
        return 'translate-only';
    }
  }

  String label(bool isZh) {
    switch (this) {
      case AiTranslateMode.all:
        return isZh ? '全能模式（自动标号 + 翻译）' : 'Full Mode (Detect + Translate)';
      case AiTranslateMode.labelOnly:
        return isZh ? '仅标号模式（检测框体 + 原文）' : 'Labels Only (OCR + Coordinates)';
      case AiTranslateMode.translateOnly:
        return isZh ? '仅翻译模式（按已有标号翻译）' : 'Translate Existing Labels';
    }
  }
}

class AiFileTranslateOutcome {
  const AiFileTranslateOutcome({
    required this.file,
    required this.succeeded,
    required this.skipped,
    required this.message,
    this.count = 0,
  });

  final MoeflowFile file;
  final bool succeeded;
  final bool skipped;
  final String message;
  final int count;
}

/// Native Dart port of `moeflow-irohamod`'s `llm_preprocess.ts` + `BatchTranslateModal.tsx`.
/// Calls OpenAI-compatible `/chat/completions` endpoints with function-calling (`submit`)
/// and supports `dart:ui` Canvas marker annotation for `translate-only` mode.
class AiTranslateService {
  AiTranslateService({
    Dio? dio,
    HttpProxyConfig httpProxy = HttpProxyConfig.empty,
    PcAgentTranslator? pcAgentTranslator,
  })  : _usesCustomDio = dio != null,
        _pcAgentTranslator = pcAgentTranslator ?? PcAgentTranslator(),
        _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 30),
                receiveTimeout: const Duration(seconds: 180),
                sendTimeout: const Duration(seconds: 90),
              ),
            ) {
    if (!_usesCustomDio && httpProxy.isEnabled) {
      HttpProxyConfig.configureDio(_dio, httpProxy);
    }
  }

  final Dio _dio;
  final bool _usesCustomDio;
  final PcAgentTranslator _pcAgentTranslator;

  void updateHttpProxy(HttpProxyConfig config) {
    if (_usesCustomDio) return;
    HttpProxyConfig.configureDio(_dio, config);
  }

  Future<AiFileTranslateOutcome> translateSingleFile({
    required MoeflowApiClient apiClient,
    required MoeflowFile file,
    required MoeflowTarget target,
    required LlmPresetConfig llmConfig,
    required AiTranslateMode mode,
    required String currentUserName,
    required bool isZh,
    CancelToken? cancelToken,
  }) async {
    final fresh = await apiClient.getFile(file.id, targetId: target.id);
    final hasLabels = fresh.sourceCount > 0;

    if (mode == AiTranslateMode.translateOnly && !hasLabels) {
      return AiFileTranslateOutcome(
        file: file,
        succeeded: false,
        skipped: true,
        message: isZh ? '已跳过：该图尚无标号' : 'Skipped: image has no labels yet',
      );
    }
    if (mode != AiTranslateMode.translateOnly && hasLabels) {
      return AiFileTranslateOutcome(
        file: file,
        succeeded: false,
        skipped: true,
        message: isZh ? '已跳过：该图已有标号（请用仅翻译模式）' : 'Skipped: labels already exist',
      );
    }

    final rawBytes = await apiClient.getFileBytes(file.id);
    if (rawBytes.isEmpty) {
      return AiFileTranslateOutcome(
        file: file,
        succeeded: false,
        skipped: false,
        message: isZh ? '获取原图字节失败' : 'Failed to fetch image bytes',
      );
    }

    if (mode == AiTranslateMode.translateOnly) {
      final allSources = await apiClient.getFileSources(fileId: file.id, targetId: target.id);
      final textSources = allSources.where((s) => !s.isAuthor).toList();
      if (textSources.isEmpty) {
        return AiFileTranslateOutcome(
          file: file,
          succeeded: false,
          skipped: true,
          message: isZh ? '已跳过：无可翻译标号' : 'Skipped: no text labels',
        );
      }

      var imageToSend = rawBytes;
      try {
        imageToSend = await _annotateImageWithMarkers(rawBytes, textSources);
      } catch (_) {
        // Fallback to raw image if annotation fails
      }

      final submitted = await _callTranslateOnlyModel(
        llmConfig: llmConfig,
        targetLangEnName: target.language.enName,
        imageBytes: imageToSend,
        sources: textSources,
        cancelToken: cancelToken,
      );

      final byRank = {for (final s in textSources) s.rank: s};
      final rawTexts = submitted['texts'];
      var matched = 0;
      if (rawTexts is List) {
        for (final item in rawTexts.whereType<Map>()) {
          final rank = (item['rank'] as num?)?.toInt();
          final translated = item['translated']?.toString() ?? '';
          final src = rank != null ? byRank[rank] : null;
          if (src != null && translated.trim().isNotEmpty) {
            await apiClient.upsertMyTranslation(
              sourceId: src.id,
              targetId: target.id,
              content: translated,
            );
            matched++;
          }
        }
      }

      if (matched > 0 && currentUserName.trim().isNotEmpty) {
        try {
          await apiClient.updateFileRoles(fileId: file.id, translator: currentUserName);
        } catch (_) {}
      }

      return AiFileTranslateOutcome(
        file: file,
        succeeded: matched > 0,
        skipped: false,
        count: matched,
        message: matched > 0
            ? (isZh ? '成功翻译 $matched 条标号' : 'Translated $matched labels')
            : (isZh ? '模型未返回匹配标号的译文' : 'No matching label translations returned'),
      );
    }

    // Mode: `all` or `labelOnly`
    Size? naturalDims;
    if (llmConfig.isLocalAgent) {
      naturalDims = await _decodeImageDimensions(rawBytes);
    }

    final submitted = await _callDetectAndTranslateModel(
      llmConfig: llmConfig,
      targetLangEnName: target.language.enName,
      imageBytes: rawBytes,
      labelOnly: mode == AiTranslateMode.labelOnly,
      imageWidth: naturalDims?.width.round(),
      imageHeight: naturalDims?.height.round(),
      cancelToken: cancelToken,
    );

    final isGeminiHttp =
        !llmConfig.isLocalAgent && llmConfig.model.toLowerCase().contains('gemini-');
    final fallbackW = naturalDims?.width ?? 1000.0;
    final fallbackH = naturalDims?.height ?? 1000.0;
    final imageW = isGeminiHttp
        ? 1000.0
        : ((submitted['imageW'] as num?)?.toDouble() ?? fallbackW).clamp(1.0, 100000.0);
    final imageH = isGeminiHttp
        ? 1000.0
        : ((submitted['imageH'] as num?)?.toDouble() ?? fallbackH).clamp(1.0, 100000.0);

    final rawTexts = submitted['texts'];
    if (rawTexts is! List || rawTexts.isEmpty) {
      return AiFileTranslateOutcome(
        file: file,
        succeeded: false,
        skipped: true,
        message: isZh ? '未检测到文本气泡' : 'No text boxes detected',
      );
    }

    final usedRanks = <int>{};
    var savedCount = 0;
    for (final rawItem in rawTexts.whereType<Map>()) {
      var rank = (rawItem['rank'] as num?)?.toInt() ?? savedCount;
      while (usedRanks.contains(rank)) {
        rank++;
      }
      usedRanks.add(rank);

      final left = (rawItem['left'] as num?)?.toDouble() ?? 0.0;
      final top = (rawItem['top'] as num?)?.toDouble() ?? 0.0;
      final width = (rawItem['width'] as num?)?.toDouble() ?? 0.0;
      final height = (rawItem['height'] as num?)?.toDouble() ?? 0.0;
      final text = rawItem['text']?.toString() ?? '';
      final translated = rawItem['translated']?.toString() ?? '';

      final x = ((left + width / 2.0) / imageW).clamp(0.0, 1.0);
      final y = ((top + height / 2.0) / imageH).clamp(0.0, 1.0);

      final createdSource = await apiClient.createSource(
        fileId: file.id,
        x: x,
        y: y,
        content: text,
        rank: rank,
      );
      if (mode == AiTranslateMode.all && translated.trim().isNotEmpty) {
        await apiClient.upsertMyTranslation(
          sourceId: createdSource.id,
          targetId: target.id,
          content: translated,
        );
      }
      savedCount++;
    }

    if (mode == AiTranslateMode.all && savedCount > 0 && currentUserName.trim().isNotEmpty) {
      try {
        await apiClient.updateFileRoles(fileId: file.id, translator: currentUserName);
      } catch (_) {}
    }

    return AiFileTranslateOutcome(
      file: file,
      succeeded: true,
      skipped: false,
      count: savedCount,
      message: mode == AiTranslateMode.all
          ? (isZh ? '已生成并翻译 $savedCount 处标号' : 'Detected & translated $savedCount boxes')
          : (isZh ? '已生成 $savedCount 处标号' : 'Detected $savedCount boxes'),
    );
  }

  Future<Map<String, dynamic>> _callTranslateOnlyModel({
    required LlmPresetConfig llmConfig,
    required String targetLangEnName,
    required Uint8List imageBytes,
    required List<SourceMarker> sources,
    CancelToken? cancelToken,
  }) async {
    final labelList = sources
        .map((s) => '- label ${s.rank}: "${s.content.replaceAll('"', r'\"')}"')
        .join('\n');
    final prompt =
        'The image contains numbered labels. For each label, translate the text in that region to $targetLangEnName.\n'
        'The known labels are:\n$labelList\n'
        'Return one item per label, setting rank to one of the known label numbers above. Do not invent new labels. '
        '${llmConfig.extraPrompt}'.trim();

    final schema = {
      'type': 'object',
      'required': ['texts'],
      'properties': {
        'texts': {
          'type': 'array',
          'items': {
            'type': 'object',
            'required': ['rank', 'translated'],
            'properties': {
              'rank': {'type': 'integer', 'description': 'must equal one of the known label numbers'},
              'translated': {'type': 'string', 'description': 'translated text'},
            },
          },
        },
      },
    };

    return _invokeVisionBackend(
      llmConfig: llmConfig,
      systemPrompt:
          'You are a helpful assistant. Please do as user instructs. The translations should be submitted using the provided tool.',
      userText: prompt,
      imageBytes: imageBytes,
      parametersSchema: schema,
      cancelToken: cancelToken,
    );
  }

  Future<Map<String, dynamic>> _callDetectAndTranslateModel({
    required LlmPresetConfig llmConfig,
    required String targetLangEnName,
    required Uint8List imageBytes,
    required bool labelOnly,
    int? imageWidth,
    int? imageHeight,
    CancelToken? cancelToken,
  }) async {
    final instruction = labelOnly
        ? 'Please detect every text box in the image. Assign each text box a unique rank number following reading order. Output text, rank and coordinates. Do NOT translate — leave the translated field empty.'
        : 'Please translate the image to $targetLangEnName.';
    final schema = {
      'type': 'object',
      'required': ['imageW', 'imageH', 'texts'],
      'properties': {
        'imageW': {'type': 'number', 'description': 'the width of the image in PX'},
        'imageH': {'type': 'number', 'description': 'the height of the image in PX'},
        'texts': {
          'type': 'array',
          'items': {
            'type': 'object',
            'required': ['rank', 'left', 'top', 'width', 'height', 'text', 'translated'],
            'properties': {
              'rank': {'type': 'integer'},
              'left': {'type': 'number'},
              'top': {'type': 'number'},
              'width': {'type': 'number'},
              'height': {'type': 'number'},
              'textLines': {'type': 'array', 'items': {'type': 'string'}},
              'text': {'type': 'string'},
              'translated': {'type': 'string'},
              'comment': {'type': 'string'},
            },
          },
        },
      },
    };

    return _invokeVisionBackend(
      llmConfig: llmConfig,
      systemPrompt:
          'You are a helpful assistant. Please do as user instructs. The extracted text and translations should be submitted using the provided tool.',
      userText: '$instruction ${llmConfig.extraPrompt}'.trim(),
      imageBytes: imageBytes,
      parametersSchema: schema,
      imageWidth: imageWidth,
      imageHeight: imageHeight,
      cancelToken: cancelToken,
    );
  }

  Future<Size?> _decodeImageDimensions(Uint8List rawBytes) async {
    try {
      final codec = await ui.instantiateImageCodec(rawBytes);
      final frame = await codec.getNextFrame();
      final size = Size(frame.image.width.toDouble(), frame.image.height.toDouble());
      frame.image.dispose();
      codec.dispose();
      return size;
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, dynamic>> _invokeVisionBackend({
    required LlmPresetConfig llmConfig,
    required String systemPrompt,
    required String userText,
    required Uint8List imageBytes,
    required Map<String, dynamic> parametersSchema,
    int? imageWidth,
    int? imageHeight,
    CancelToken? cancelToken,
  }) {
    if (llmConfig.isLocalAgent) {
      return _pcAgentTranslator.invokeVisionAgent(
        llmConfig: llmConfig,
        systemPrompt: systemPrompt,
        userText: userText,
        imageBytes: imageBytes,
        mimeType: _sniffMimeType(imageBytes),
        parametersSchema: parametersSchema,
        imageWidth: imageWidth,
        imageHeight: imageHeight,
        cancelToken: cancelToken,
      );
    }
    return _invokeChatCompletionsWithSubmitTool(
      llmConfig: llmConfig,
      systemPrompt: systemPrompt,
      userText: userText,
      imageBytes: imageBytes,
      parametersSchema: parametersSchema,
      cancelToken: cancelToken,
    );
  }

  Future<Map<String, dynamic>> _invokeChatCompletionsWithSubmitTool({
    required LlmPresetConfig llmConfig,
    required String systemPrompt,
    required String userText,
    required Uint8List imageBytes,
    required Map<String, dynamic> parametersSchema,
    CancelToken? cancelToken,
  }) async {
    final cleanBase = llmConfig.baseUrl.trim().replaceAll(RegExp(r'/+$'), '');
    final endpoint = cleanBase.endsWith('/chat/completions')
        ? cleanBase
        : '$cleanBase/chat/completions';

    final mime = _sniffMimeType(imageBytes);
    final dataUrl = 'data:$mime;base64,${base64Encode(imageBytes)}';

    final resp = await _dio.post<dynamic>(
      endpoint,
      cancelToken: cancelToken,
      options: Options(
        headers: {
          'Authorization': 'Bearer ${llmConfig.apiKey.trim()}',
          'Content-Type': 'application/json',
        },
      ),
      data: {
        'model': llmConfig.model.trim(),
        'messages': [
          {'role': 'system', 'content': systemPrompt},
          {
            'role': 'user',
            'content': [
              {'type': 'text', 'text': userText},
              {
                'type': 'image_url',
                'image_url': {'url': dataUrl, 'detail': 'high'},
              },
            ],
          },
        ],
        'tools': [
          {
            'type': 'function',
            'function': {
              'name': 'submit',
              'description': 'Submit the result of preprocessing the image',
              'parameters': parametersSchema,
            },
          },
        ],
        'tool_choice': {
          'type': 'function',
          'function': {'name': 'submit'},
        },
      },
    );

    final data = resp.data;
    if (data is Map) {
      final choices = data['choices'];
      if (choices is List && choices.isNotEmpty) {
        final msg = (choices.first as Map)['message'];
        if (msg is Map) {
          final toolCalls = msg['tool_calls'];
          if (toolCalls is List && toolCalls.isNotEmpty) {
            final fn = (toolCalls.first as Map)['function'];
            if (fn is Map && fn['arguments'] != null) {
              final rawArgs = fn['arguments'];
              if (rawArgs is Map) return Map<String, dynamic>.from(rawArgs);
              if (rawArgs is String) {
                return Map<String, dynamic>.from(jsonDecode(rawArgs) as Map);
              }
            }
          }
          // Fallback if provider returned raw JSON in message content
          final contentStr = msg['content']?.toString() ?? '';
          final jsonMatch = RegExp(r'\{[\s\S]*\}').firstMatch(contentStr);
          if (jsonMatch != null) {
            return Map<String, dynamic>.from(jsonDecode(jsonMatch.group(0)!) as Map);
          }
        }
      }
    }
    throw Exception('LLM did not return structured tool output.');
  }

  String _sniffMimeType(Uint8List bytes) {
    if (bytes.length >= 4 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47) {
      return 'image/png';
    }
    if (bytes.length >= 12 &&
        bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46) {
      return 'image/webp';
    }
    return 'image/jpeg';
  }

  /// Draws translucent coral rank badges directly onto the image using `dart:ui`
  /// matching `annotateImage()` in `frontend/src/services/ai/llm_preprocess.ts`.
  Future<Uint8List> _annotateImageWithMarkers(
    Uint8List rawBytes,
    List<SourceMarker> markers,
  ) async {
    final codec = await ui.instantiateImageCodec(rawBytes);
    final frame = await codec.getNextFrame();
    final img = frame.image;
    final w = img.width.toDouble();
    final h = img.height.toDouble();

    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder, ui.Rect.fromLTWH(0, 0, w, h));
    canvas.drawImage(img, ui.Offset.zero, ui.Paint());

    final radius = math.max(12.0, (w / 70.0).roundToDouble());
    final fontSize = math.max(18.0, (w / 55.0).roundToDouble());
    final badgePaint = ui.Paint()..color = const ui.Color.fromRGBO(255, 101, 124, 0.85);

    for (final marker in markers) {
      final cx = marker.x * w;
      final cy = marker.y * h;
      canvas.drawCircle(ui.Offset(cx, cy), radius, badgePaint);

      final tp = TextPainter(
        text: TextSpan(
          text: '${marker.rank}',
          style: TextStyle(
            color: const ui.Color(0xFFFFFFFF),
            fontSize: fontSize,
            fontWeight: FontWeight.bold,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, ui.Offset(cx - tp.width / 2, cy - tp.height / 2));
    }

    final picture = recorder.endRecording();
    final rendered = await picture.toImage(img.width, img.height);
    final byteData = await rendered.toByteData(format: ui.ImageByteFormat.png);
    img.dispose();
    rendered.dispose();
    if (byteData == null) return rawBytes;
    return byteData.buffer.asUint8List();
  }
}
