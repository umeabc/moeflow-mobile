import 'dart:io';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import '../models/moeflow_models.dart';
import 'http_proxy_config.dart';
import 'moeflow_api_exception.dart';
import 'server_url_normalizer.dart';

/// Emoji-stripping helper matching `moeflow-irohamod` upload sanitization.
String sanitizeUploadFilename(String rawName) {
  final stripped = rawName
      .replaceAll(
        RegExp(
          r'[\u{1F300}-\u{1FAFF}\u{2600}-\u{27BF}\u{FE00}-\u{FE0F}\u{200D}]',
          unicode: true,
        ),
        '',
      )
      .trim();
  if (stripped.isEmpty || stripped.startsWith('.')) {
    return 'page$stripped';
  }
  return stripped;
}

/// Complete REST API client for `moeflow-irohamod` (`/v1` endpoints).
class MoeflowApiClient {
  MoeflowApiClient({
    required ServerUrlConfig serverConfig,
    this._token,
    this._localeCode = 'zh-CN',
    this._httpProxy = HttpProxyConfig.empty,
    this.onUnauthorized,
    Dio? dio,
  })  : _serverConfig = serverConfig,
        _usesCustomDio = dio != null,
        _dio = dio ??
            Dio(
              BaseOptions(
                baseUrl: serverConfig.apiBaseUrl,
                connectTimeout: const Duration(seconds: 20),
                receiveTimeout: const Duration(seconds: 60),
                sendTimeout: const Duration(seconds: 90),
                listFormat: ListFormat.multi,
              ),
            ) {
    if (!_usesCustomDio && _httpProxy.isEnabled) {
      _applyHttpProxyToDio(_httpProxy);
    }
    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          options.baseUrl = _serverConfig.apiBaseUrl;
          options.listFormat = ListFormat.multi;
          options.headers['Accept-Language'] =
              _localeCode.toLowerCase().startsWith('zh') ? 'zh-CN' : 'en';
          if (_token != null && _token!.isNotEmpty) {
            options.headers['Authorization'] = 'Bearer $_token';
          } else {
            options.headers.remove('Authorization');
          }
          handler.next(options);
        },
        onError: (err, handler) {
          if (err.response?.statusCode == 401 && _token != null && _token!.isNotEmpty) {
            onUnauthorized?.call();
          }
          handler.next(err);
        },
      ),
    );
  }

  final Dio _dio;
  final bool _usesCustomDio;
  ServerUrlConfig _serverConfig;
  String? _token;
  String _localeCode;
  HttpProxyConfig _httpProxy;
  final void Function()? onUnauthorized;

  ServerUrlConfig get serverConfig => _serverConfig;
  String? get token => _token;
  HttpProxyConfig get httpProxy => _httpProxy;

  void updateHttpProxy(HttpProxyConfig config) {
    _httpProxy = config;
    if (_usesCustomDio) return;
    _applyHttpProxyToDio(config);
  }

  void _applyHttpProxyToDio(HttpProxyConfig config) {
    final prev = _dio.httpClientAdapter;
    if (prev is IOHttpClientAdapter) {
      prev.close(force: true);
    }
    _dio.httpClientAdapter = IOHttpClientAdapter(
      createHttpClient: () {
        final client = HttpClient();
        if (config.isEnabled) {
          client.findProxy = (_) => config.findProxyDirective;
          if (config.hasCredentials) {
            client.addProxyCredentials(
              config.host,
              config.port,
              '',
              HttpClientBasicCredentials(
                config.username!,
                config.password ?? '',
              ),
            );
          }
        }
        return client;
      },
    );
  }

  void updateConnection({
    ServerUrlConfig? serverConfig,
    String? token,
    bool clearToken = false,
    String? localeCode,
  }) {
    if (serverConfig != null) {
      _serverConfig = serverConfig;
      _dio.options.baseUrl = serverConfig.apiBaseUrl;
    }
    if (clearToken) {
      _token = null;
    } else if (token != null) {
      _token = token;
    }
    if (localeCode != null) {
      _localeCode = localeCode;
    }
  }

  String resolveUrl(String? url) => _serverConfig.resolveUrl(url);

  Future<T> _guard<T>(Future<T> Function() fn) async {
    try {
      return await fn();
    } on DioException catch (e) {
      throw MoeflowApiException.fromDioException(e);
    }
  }

  PaginatedList<T> _parsePaginated<T>(
    Response<dynamic> resp,
    T Function(Map<String, dynamic>) mapper, {
    int fallbackPage = 1,
    int fallbackLimit = 30,
  }) {
    final raw = resp.data;
    final items = raw is List
        ? raw
            .whereType<Map>()
            .map((e) => mapper(Map<String, dynamic>.from(e)))
            .toList()
        : <T>[];

    int headerInt(String name, int fallback) {
      final v = resp.headers.value(name);
      return v != null ? (int.tryParse(v) ?? fallback) : fallback;
    }

    final count = headerInt('x-pagination-count', items.length);
    final page = headerInt('x-pagination-page', fallbackPage);
    final limit = headerInt('x-pagination-limit', fallbackLimit);
    final pageCount = headerInt(
      'x-pagination-page-count',
      limit > 0 ? ((count + limit - 1) ~/ limit).clamp(1, 999999) : 1,
    );

    return PaginatedList<T>(
      items: items,
      totalCount: count,
      page: page,
      limit: limit,
      pageCount: pageCount,
    );
  }

  // ---------------------------------------------------------------------------
  // 1. Server Probe, Site Branding, Custom Messages, Languages & System Roles
  // ---------------------------------------------------------------------------

  /// Auto-probes `<origin>/api/v1/site/flavor` first, then falls back to direct
  /// Flask root `<origin>/v1/site/flavor` (e.g. `http://10.0.2.2:5000`).
  Future<(ServerUrlConfig, SiteFlavorInfo)> probeServer(String rawUrl) async {
    final proxyCfg = ServerUrlConfig.parse(rawUrl, directApiRoot: false);
    final directCfg = ServerUrlConfig.parse(rawUrl, directApiRoot: true);

    Dio newProbeDio(String baseUrl) {
      final probe = Dio(
        BaseOptions(
          baseUrl: baseUrl,
          connectTimeout: const Duration(seconds: 8),
          receiveTimeout: const Duration(seconds: 10),
        ),
      );
      probe.transformer = _dio.transformer;
      probe.httpClientAdapter = _dio.httpClientAdapter;
      return probe;
    }

    for (final candidate in [proxyCfg, if (directCfg.apiBaseUrl != proxyCfg.apiBaseUrl) directCfg]) {
      try {
        final probeDio = newProbeDio(candidate.apiBaseUrl);
        final flavorResp = await probeDio.get<dynamic>('/v1/site/flavor');
        if (flavorResp.data is Map) {
          var mascot = '';
          var favicon = '';
          try {
            final brandResp = await probeDio.get<dynamic>('/v1/site/brand-assets');
            if (brandResp.data is Map) {
              mascot = candidate.resolveUrl(brandResp.data['mascot']?.toString());
              favicon = candidate.resolveUrl(brandResp.data['favicon']?.toString());
            }
          } catch (_) {}

          final info = SiteFlavorInfo.fromJson(
            Map<String, dynamic>.from(flavorResp.data as Map),
            mascotUrl: mascot,
            faviconUrl: favicon,
          );
          return (candidate, info);
        }
      } catch (_) {
        // Try next candidate
      }
    }

    // Fallback check against standard /v1/languages for original MoeFlow (moeflow-com/moeflow)
    DioException? lastError;
    for (final candidate in [proxyCfg, if (directCfg.apiBaseUrl != proxyCfg.apiBaseUrl) directCfg]) {
      try {
        final probeDio = newProbeDio(candidate.apiBaseUrl);
        final langResp = await probeDio.get<dynamic>('/v1/languages');
        if (langResp.data is List) {
          return (
            candidate,
            const SiteFlavorInfo(flavor: 'moeflow', name: 'MoeFlow', version: '1.x'),
          );
        }
      } on DioException catch (e) {
        lastError = e;
      }
    }
    if (lastError != null) {
      throw MoeflowApiException.fromDioException(lastError);
    }

    throw const MoeflowApiException(
      message: 'Could not verify a MoeFlow /v1 API at this URL.',
    );
  }

  /// Detects server flavor on an already configured connection (`/v1/site/flavor`),
  /// falling back to `flavor: 'moeflow'` when the server lacks the irohamod endpoint.
  Future<SiteFlavorInfo> detectSiteFlavor() async {
    try {
      final resp = await _dio.get<dynamic>('/v1/site/flavor');
      if (resp.data is Map) {
        final info = SiteFlavorInfo.fromJson(Map<String, dynamic>.from(resp.data as Map));
        if (info.isIrohaMod) return info;
      }
    } catch (_) {}
    return const SiteFlavorInfo(flavor: 'moeflow', name: 'MoeFlow', version: '1.x');
  }

  Future<Map<String, String>> getCustomMessages(String localeCode) => _guard(() async {
        final resp = await _dio.get<dynamic>('/v1/site/custom-messages');
        final data = resp.data;
        if (data is! Map) return const {};
        final key = localeCode.toLowerCase().startsWith('zh') ? 'zh-CN' : 'en';
        final nested = data[key];
        if (nested is Map) {
          return nested.map((k, v) => MapEntry(k.toString(), v?.toString() ?? ''));
        }
        final flat = <String, String>{};
        data.forEach((k, v) {
          if (v is String) {
            flat[k.toString()] = v;
          }
        });
        return flat;
      });

  Future<List<MoeflowLanguage>> getLanguages() => _guard(() async {
        final resp = await _dio.get<dynamic>('/v1/languages');
        if (resp.data is! List) return const [];
        return (resp.data as List)
            .whereType<Map>()
            .map((e) => MoeflowLanguage.fromJson(Map<String, dynamic>.from(e)))
            .toList();
      });

  Future<List<MoeflowRole>> getSystemRoles(String groupType) => _guard(() async {
        final resp = await _dio.get<dynamic>(
          '/v1/types/system-role',
          queryParameters: {'group_type': groupType, 'with_creator': false},
        );
        if (resp.data is! List) return const [];
        return (resp.data as List)
            .whereType<Map>()
            .map((e) => MoeflowRole.fromJson(Map<String, dynamic>.from(e)))
            .toList();
      });

  Future<List<LlmPresetConfig>> getSiteLlmPresets() => _guard(() async {
        final resp = await _dio.get<dynamic>('/v1/site/llm-presets');
        final presets = resp.data is Map ? resp.data['presets'] : null;
        if (presets is! List || presets.isEmpty) {
          return LlmPresetConfig.builtinFallbacks;
        }
        return presets
            .whereType<Map>()
            .map((e) => LlmPresetConfig.fromJson(Map<String, dynamic>.from(e)))
            .toList();
      });

  // ---------------------------------------------------------------------------
  // 2. Auth, Captcha, Invite Registration, Profile & Notices
  // ---------------------------------------------------------------------------

  Future<CaptchaChallenge> createCaptcha() => _guard(() async {
        final resp = await _dio.post<dynamic>('/v1/captchas', data: <String, dynamic>{});
        return CaptchaChallenge.fromJson(Map<String, dynamic>.from(resp.data as Map));
      });

  Future<String> login({
    required String email,
    required String password,
    String? captchaInfo,
    String? captchaCode,
  }) =>
      _guard(() async {
        final body = <String, dynamic>{
          'email': email.trim(),
          'password': password,
          if (captchaInfo != null && captchaInfo.isNotEmpty) 'captcha_info': captchaInfo,
          if (captchaCode != null && captchaCode.isNotEmpty) 'captcha': captchaCode.trim(),
        };
        final resp = await _dio.post<dynamic>('/v1/user/token', data: body);
        final tok = (resp.data as Map)['token']?.toString() ?? '';
        updateConnection(token: tok);
        return tok;
      });

  Future<String> registerWithInvite({
    required String email,
    required String name,
    required String password,
    required String inviteCode,
  }) =>
      _guard(() async {
        final resp = await _dio.post<dynamic>(
          '/v1/users',
          data: {
            'email': email.trim(),
            'name': name.trim(),
            'password': password,
            'invite_code': inviteCode.trim().toUpperCase(),
          },
        );
        final tok = (resp.data as Map)['token']?.toString() ?? '';
        updateConnection(token: tok);
        return tok;
      });

  /// Original MoeFlow (`moeflow-com/moeflow`): sends email verification code
  /// via `POST /v1/confirm-email-codes` guarded by image captcha.
  Future<int> sendConfirmEmailCode({
    required String email,
    required String captchaInfo,
    required String captchaCode,
  }) =>
      _guard(() async {
        final resp = await _dio.post<dynamic>(
          '/v1/confirm-email-codes',
          data: {
            'email': email.trim(),
            'captcha_info': captchaInfo,
            'captcha': captchaCode.trim(),
          },
        );
        return (resp.data is Map ? (resp.data as Map)['wait'] as num? : null)?.toInt() ?? 60;
      });

  /// Original MoeFlow (`moeflow-com/moeflow`): registers with email `v_code`.
  Future<String> registerWithEmailVCode({
    required String email,
    required String name,
    required String password,
    required String vCode,
  }) =>
      _guard(() async {
        final resp = await _dio.post<dynamic>(
          '/v1/users',
          data: {
            'email': email.trim(),
            'name': name.trim(),
            'password': password,
            'v_code': vCode.trim(),
          },
        );
        final tok = (resp.data as Map)['token']?.toString() ?? '';
        updateConnection(token: tok);
        return tok;
      });

  Future<MoeflowUser> getCurrentUser() => _guard(() async {
        final resp = await _dio.get<dynamic>('/v1/user/info');
        return MoeflowUser.fromJson(Map<String, dynamic>.from(resp.data as Map));
      });

  Future<MoeflowUser> updateProfile({
    required String name,
    required String signature,
    String locale = 'auto',
  }) =>
      _guard(() async {
        final validLocale =
            const {'auto', 'zh_CN', 'zh_TW', 'en'}.contains(locale) ? locale : 'auto';
        final resp = await _dio.put<dynamic>(
          '/v1/user/info',
          data: {
            'name': name.trim(),
            'signature': signature,
            'locale': validLocale,
          },
        );
        final userMap = (resp.data as Map)['user'] as Map;
        return MoeflowUser.fromJson(Map<String, dynamic>.from(userMap));
      });

  Future<String?> uploadAvatar({
    required String type,
    required String id,
    required Uint8List bytes,
    required String filename,
  }) =>
      _guard(() async {
        final cleanName =
            sanitizeUploadFilename(filename.trim().isEmpty ? 'avatar.jpg' : filename);
        final form = FormData.fromMap({
          'type': type,
          'id': id,
          'file': MultipartFile.fromBytes(bytes, filename: cleanName),
        });
        final resp = await _dio.put<dynamic>('/v1/avatar', data: form);
        return resp.data is Map ? (resp.data as Map)['avatar']?.toString() : null;
      });

  Future<void> changePassword({
    required String oldPassword,
    required String newPassword,
  }) =>
      _guard(() async {
        await _dio.put<dynamic>(
          '/v1/user/password',
          data: {
            'old_password': oldPassword,
            'new_password': newPassword,
          },
        );
      });

  Future<List<MoeflowNotice>> getNotices({bool unreadOnly = false}) => _guard(() async {
        final resp = await _dio.get<dynamic>(
          '/v1/user/notices',
          queryParameters: {
            if (unreadOnly) 'scope': 'unread',
          },
        );
        if (resp.data is! List) return const [];
        return (resp.data as List)
            .whereType<Map>()
            .map((e) => MoeflowNotice.fromJson(Map<String, dynamic>.from(e)))
            .toList();
      });

  Future<void> markNoticesRead(List<String> noticeIds) => _guard(() async {
        if (noticeIds.isEmpty) return;
        await _dio.put<dynamic>(
          '/v1/user/notices/read',
          data: {'notice_ids': noticeIds},
        );
      });

  // ---------------------------------------------------------------------------
  // 3. Teams, Members, Project Sets, Projects & Cross-Team Search
  // ---------------------------------------------------------------------------

  Future<PaginatedList<MoeflowTeam>> getMyTeams({
    String? word,
    int page = 1,
    int limit = 50,
  }) =>
      _guard(() async {
        final resp = await _dio.get<dynamic>(
          '/v1/user/teams',
          queryParameters: {
            if (word != null && word.trim().isNotEmpty) 'word': word.trim(),
            'page': page,
            'limit': limit,
          },
        );
        return _parsePaginated(resp, MoeflowTeam.fromJson, fallbackPage: page, fallbackLimit: limit);
      });

  Future<MoeflowTeam> createTeam({
    required String name,
    String intro = '',
    required String defaultRoleId,
    int allowApplyType = 2,
    int applicationCheckType = 2,
  }) =>
      _guard(() async {
        final resp = await _dio.post<dynamic>(
          '/v1/teams',
          data: {
            'name': name.trim(),
            'intro': intro.trim(),
            'default_role': defaultRoleId,
            'allow_apply_type': allowApplyType,
            'application_check_type': applicationCheckType,
          },
        );
        return MoeflowTeam.fromJson(Map<String, dynamic>.from((resp.data as Map)['team'] as Map));
      });

  Future<PaginatedList<MoeflowUser>> getGroupMembers({
    required String groupTypePlural, // 'teams' | 'projects'
    required String groupId,
    String? word,
    int page = 1,
    int limit = 50,
  }) =>
      _guard(() async {
        final resp = await _dio.get<dynamic>(
          '/v1/$groupTypePlural/$groupId/users',
          queryParameters: {
            if (word != null && word.trim().isNotEmpty) 'word': word.trim(),
            'page': page,
            'limit': limit,
          },
        );
        return _parsePaginated(resp, MoeflowUser.fromJson, fallbackPage: page, fallbackLimit: limit);
      });

  Future<PaginatedList<MoeflowProjectSet>> getTeamProjectSets({
    required String teamId,
    String? word,
    int page = 1,
    int limit = 50,
  }) =>
      _guard(() async {
        final resp = await _dio.get<dynamic>(
          '/v1/teams/$teamId/project-sets',
          queryParameters: {
            if (word != null && word.trim().isNotEmpty) 'word': word.trim(),
            'page': page,
            'limit': limit,
          },
        );
        return _parsePaginated(
          resp,
          MoeflowProjectSet.fromJson,
          fallbackPage: page,
          fallbackLimit: limit,
        );
      });

  Future<MoeflowProjectSet> createProjectSet({
    required String teamId,
    required String name,
  }) =>
      _guard(() async {
        final resp = await _dio.post<dynamic>(
          '/v1/teams/$teamId/project-sets',
          data: {'name': name.trim()},
        );
        return MoeflowProjectSet.fromJson(
          Map<String, dynamic>.from((resp.data as Map)['project_set'] as Map),
        );
      });

  Future<PaginatedList<MoeflowProject>> getMyProjects({
    List<int>? statuses,
    String? word,
    int page = 1,
    int limit = 30,
  }) =>
      _guard(() async {
        final resp = await _dio.get<dynamic>(
          '/v1/user/projects',
          queryParameters: {
            if (statuses != null && statuses.isNotEmpty) 'status': statuses,
            if (word != null && word.trim().isNotEmpty) 'word': word.trim(),
            'page': page,
            'limit': limit,
          },
        );
        return _parsePaginated(
          resp,
          MoeflowProject.fromJson,
          fallbackPage: page,
          fallbackLimit: limit,
        );
      });

  Future<PaginatedList<MoeflowProject>> getTeamProjects({
    required String teamId,
    String? projectSetId,
    List<int>? statuses,
    String? word,
    int page = 1,
    int limit = 30,
  }) =>
      _guard(() async {
        final resp = await _dio.get<dynamic>(
          '/v1/teams/$teamId/projects',
          queryParameters: {
            if (projectSetId != null && projectSetId.isNotEmpty) 'project_set': projectSetId,
            if (statuses != null && statuses.isNotEmpty) 'status': statuses,
            if (word != null && word.trim().isNotEmpty) 'word': word.trim(),
            'page': page,
            'limit': limit,
          },
        );
        return _parsePaginated(
          resp,
          MoeflowProject.fromJson,
          fallbackPage: page,
          fallbackLimit: limit,
        );
      });

  Future<MoeflowProject> getProject(String projectId) => _guard(() async {
        final resp = await _dio.get<dynamic>('/v1/projects/$projectId');
        return MoeflowProject.fromJson(Map<String, dynamic>.from(resp.data as Map));
      });

  Future<MoeflowProject> createProject({
    required String teamId,
    required String projectSetId,
    required String name,
    String intro = '',
    required String sourceLanguageCode,
    required List<String> targetLanguageCodes,
    required bool withProofread,
    required bool withAuthor,
    required String defaultRoleId,
    int allowApplyType = 3,
    int applicationCheckType = 1,
    String? labelplusTxt,
    bool includeIrohaFields = true,
  }) =>
      _guard(() async {
        final resp = await _dio.post<dynamic>(
          '/v1/teams/$teamId/projects',
          data: {
            'name': name.trim(),
            'intro': intro.trim(),
            'project_set': projectSetId,
            'source_language': sourceLanguageCode,
            'target_languages': targetLanguageCodes,
            if (includeIrohaFields) ...{
              'with_proofread': withProofread,
              'with_author': withAuthor,
            },
            'default_role': defaultRoleId,
            'allow_apply_type': allowApplyType,
            'application_check_type': applicationCheckType,
            if (labelplusTxt != null && labelplusTxt.trim().isNotEmpty)
              'labelplus_txt': labelplusTxt,
          },
        );
        return MoeflowProject.fromJson(
          Map<String, dynamic>.from((resp.data as Map)['project'] as Map),
        );
      });

  Future<MoeflowProject> updateProject({
    required String projectId,
    String? name,
    String? intro,
    String? authorLabelTemplate,
    String? projectSetId,
  }) =>
      _guard(() async {
        final resp = await _dio.put<dynamic>(
          '/v1/projects/$projectId',
          data: {
            if (name != null) 'name': name.trim(),
            'intro': ?intro,
            'author_label_template': ?authorLabelTemplate,
            'project_set': ?projectSetId,
          },
        );
        return MoeflowProject.fromJson(
          Map<String, dynamic>.from((resp.data as Map)['project'] as Map),
        );
      });

  Future<void> finishProject(String projectId) => _guard(() async {
        await _dio.delete<dynamic>('/v1/projects/$projectId');
      });

  Future<void> resumeProject(String projectId) => _guard(() async {
        await _dio.post<dynamic>('/v1/projects/$projectId/resume');
      });

  Future<MoeflowProject> archiveProject(String projectId) => _guard(() async {
        final resp = await _dio.post<dynamic>('/v1/projects/$projectId/archive');
        return MoeflowProject.fromJson(
          Map<String, dynamic>.from((resp.data as Map)['project'] as Map),
        );
      });

  Future<MoeflowProject> unarchiveProject(String projectId) => _guard(() async {
        final resp = await _dio.post<dynamic>('/v1/projects/$projectId/unarchive');
        return MoeflowProject.fromJson(
          Map<String, dynamic>.from((resp.data as Map)['project'] as Map),
        );
      });

  Future<List<MoeflowTarget>> getProjectTargets(String projectId) => _guard(() async {
        final resp = await _dio.get<dynamic>('/v1/projects/$projectId/targets');
        if (resp.data is! List) return const [];
        return (resp.data as List)
            .whereType<Map>()
            .map((e) => MoeflowTarget.fromJson(Map<String, dynamic>.from(e)))
            .toList();
      });

  Future<MoeflowTarget> addProjectTarget({
    required String projectId,
    required String languageCode,
  }) =>
      _guard(() async {
        final resp = await _dio.post<dynamic>(
          '/v1/projects/$projectId/targets',
          data: {'language': languageCode},
        );
        return MoeflowTarget.fromJson(
          Map<String, dynamic>.from((resp.data as Map)['target'] as Map),
        );
      });

  Future<List<FileSearchHit>> searchFilesAcrossTeams(String keyword, {int limit = 30}) =>
      _guard(() async {
        final clean = keyword.trim();
        if (clean.isEmpty) return const [];
        final resp = await _dio.get<dynamic>(
          '/v1/files/search',
          queryParameters: {'word': clean, 'limit': limit},
        );
        if (resp.data is! List) return const [];
        return (resp.data as List)
            .whereType<Map>()
            .map((e) => FileSearchHit.fromJson(Map<String, dynamic>.from(e)))
            .toList();
      });

  // ---------------------------------------------------------------------------
  // 4. Files, Upload, Roles, Undo Completion, Social Media Import & Exports
  // ---------------------------------------------------------------------------

  Future<PaginatedList<MoeflowFile>> getProjectFiles({
    required String projectId,
    required String targetId,
    String? word,
    int page = 1,
    int limit = 50,
  }) =>
      _guard(() async {
        final resp = await _dio.get<dynamic>(
          '/v1/projects/$projectId/files',
          queryParameters: {
            'target': targetId,
            if (word != null && word.trim().isNotEmpty) 'word': word.trim(),
            'page': page,
            'limit': limit,
          },
        );
        return _parsePaginated(
          resp,
          MoeflowFile.fromJson,
          fallbackPage: page,
          fallbackLimit: limit,
        );
      });

  Future<MoeflowFile> getFile(String fileId, {String? targetId}) => _guard(() async {
        final resp = await _dio.get<dynamic>(
          '/v1/files/$fileId',
          queryParameters: {
            if (targetId != null && targetId.isNotEmpty) 'target': targetId,
          },
        );
        return MoeflowFile.fromJson(Map<String, dynamic>.from(resp.data as Map));
      });

  Future<Uint8List> getFileBytes(String fileId) => _guard(() async {
        final resp = await _dio.get<List<int>>(
          '/v1/files/$fileId/content',
          options: Options(responseType: ResponseType.bytes),
        );
        return Uint8List.fromList(resp.data ?? const []);
      });

  Future<MoeflowFile> uploadProjectImage({
    required String projectId,
    required String fileName,
    required Uint8List bytes,
    void Function(int sent, int total)? onSendProgress,
  }) =>
      _guard(() async {
        final safeName = sanitizeUploadFilename(fileName);
        final form = FormData.fromMap({
          'file': MultipartFile.fromBytes(bytes, filename: safeName),
        });
        final resp = await _dio.post<dynamic>(
          '/v1/projects/$projectId/files',
          data: form,
          onSendProgress: onSendProgress,
        );
        return MoeflowFile.fromJson(Map<String, dynamic>.from(resp.data as Map));
      });

  Future<void> deleteFile(String fileId) => _guard(() async {
        await _dio.delete<dynamic>('/v1/files/$fileId');
      });

  /// Branch 1 of `PUT /v1/files/<id>`: exclusively updates `original_author`.
  Future<MoeflowFile> updateFileOriginalAuthor({
    required String fileId,
    required String originalAuthor,
  }) =>
      _guard(() async {
        final resp = await _dio.put<dynamic>(
          '/v1/files/$fileId',
          data: {'original_author': originalAuthor.trim()},
        );
        return MoeflowFile.fromJson(Map<String, dynamic>.from((resp.data as Map)['file'] as Map));
      });

  /// Branch 3 of `PUT /v1/files/<id>`: inline rename.
  Future<void> renameFile({
    required String fileId,
    required String newName,
  }) =>
      _guard(() async {
        await _dio.put<dynamic>(
          '/v1/files/$fileId',
          data: {'name': newName.trim()},
        );
      });

  /// Branch 4 of `PUT /v1/files/<id>`: updates non-empty role assignees.
  Future<MoeflowFile> updateFileRoles({
    required String fileId,
    String? translator,
    bool replaceTranslator = false,
    String? proofreader,
    String? typesetter,
  }) =>
      _guard(() async {
        final payload = <String, dynamic>{
          if (translator != null && translator.trim().isNotEmpty) ...{
            'translator': translator.trim(),
            if (replaceTranslator) 'replace_translator': true,
          },
          if (proofreader != null && proofreader.trim().isNotEmpty)
            'proofreader': proofreader.trim(),
          if (typesetter != null && typesetter.trim().isNotEmpty)
            'typesetter': typesetter.trim(),
        };
        final resp = await _dio.put<dynamic>('/v1/files/$fileId', data: payload);
        return MoeflowFile.fromJson(Map<String, dynamic>.from((resp.data as Map)['file'] as Map));
      });

  /// `POST /v1/files/<id>/undo-completion`: clears proofreader / typesetter / original_author.
  Future<MoeflowFile> undoFileCompletion({
    required String fileId,
    bool proofreader = false,
    bool typesetter = false,
    bool originalAuthor = false,
  }) =>
      _guard(() async {
        final resp = await _dio.post<dynamic>(
          '/v1/files/$fileId/undo-completion',
          data: {
            if (proofreader) 'proofreader': true,
            if (typesetter) 'typesetter': true,
            if (originalAuthor) 'original_author': true,
          },
        );
        return MoeflowFile.fromJson(Map<String, dynamic>.from((resp.data as Map)['file'] as Map));
      });

  /// Social media / URL import (`twitter`, `twitter_user`, `bluesky`, `bluesky_user`,
  /// `pixiv`, `pixiv_user`, `external`).
  /// Returns a map containing either `{'files': List<String>, 'duplicated': List<String>}`
  /// OR `{'task_id': String, 'total': int}` for `*_user` timeline tasks.
  Future<Map<String, dynamic>> importFromUrl({
    required String projectId,
    required String url,
    required String source,
  }) =>
      _guard(() async {
        final resp = await _dio.post<dynamic>(
          '/v1/projects/$projectId/files/from-url',
          data: {
            'url': url.trim(),
            'source': source,
          },
        );
        return Map<String, dynamic>.from(resp.data as Map);
      });

  Future<MediaImportTaskStatus> getMediaImportTaskStatus(String taskId) => _guard(() async {
        final resp = await _dio.get<dynamic>('/v1/files/from-url-task/$taskId');
        return MediaImportTaskStatus.fromJson(Map<String, dynamic>.from(resp.data as Map));
      });

  Future<List<OutputJob>> getTargetOutputs({
    required String projectId,
    required String targetId,
  }) =>
      _guard(() async {
        final resp = await _dio.get<dynamic>(
          '/v1/projects/$projectId/targets/$targetId/outputs',
        );
        if (resp.data is! List) return const [];
        return (resp.data as List)
            .whereType<Map>()
            .map((e) => OutputJob.fromJson(Map<String, dynamic>.from(e)))
            .toList();
      });

  Future<OutputJob> createTargetOutput({
    required String projectId,
    required String targetId,
    required int type, // 0 = ALL (ZIP), 1 = ONLY_TEXT (LabelPlus TXT)
    required String typesetter, // "" means skip marking typesetter
    bool onlyFillEmptyTypesetter = true,
    List<String>? fileIdsInclude,
    bool includeTypesetterFields = true,
  }) =>
      _guard(() async {
        final resp = await _dio.post<dynamic>(
          '/v1/projects/$projectId/targets/$targetId/outputs',
          data: {
            'type': type,
            if (includeTypesetterFields) ...{
              'typesetter': typesetter.trim(),
              'only_fill_empty_typesetter': onlyFillEmptyTypesetter,
            },
            if (fileIdsInclude != null && fileIdsInclude.isNotEmpty)
              'file_ids_include': fileIdsInclude,
          },
        );
        final raw = resp.data is Map && (resp.data as Map)['output'] is Map
            ? (resp.data as Map)['output'] as Map
            : resp.data as Map;
        return OutputJob.fromJson(Map<String, dynamic>.from(raw));
      });

  // ---------------------------------------------------------------------------
  // 5. Manga Translation Editor: Sources & Translations
  // ---------------------------------------------------------------------------

  Future<List<SourceMarker>> getFileSources({
    required String fileId,
    required String targetId,
  }) =>
      _guard(() async {
        final resp = await _dio.get<dynamic>(
          '/v1/files/$fileId/sources',
          queryParameters: {
            'target_id': targetId,
            'paging': 'false',
          },
        );
        if (resp.data is! List) return const [];
        final parsed = (resp.data as List)
            .whereType<Map>()
            .map((e) => SourceMarker.fromJson(Map<String, dynamic>.from(e)))
            .toList();
        return SourceMarker.orderForDisplay(parsed);
      });

  Future<SourceMarker> createSource({
    required String fileId,
    required double x,
    required double y,
    int positionType = 1,
    String content = '',
    int? rank,
  }) =>
      _guard(() async {
        final resp = await _dio.post<dynamic>(
          '/v1/files/$fileId/sources',
          data: {
            'x': x.clamp(0.0, 1.0),
            'y': y.clamp(0.0, 1.0),
            'position_type': positionType,
            if (content.isNotEmpty) 'content': content,
            'rank': ?rank,
          },
        );
        return SourceMarker.fromJson(Map<String, dynamic>.from(resp.data as Map));
      });

  Future<SourceMarker> editSource({
    required String sourceId,
    double? x,
    double? y,
    String? content,
    int? positionType,
  }) =>
      _guard(() async {
        final resp = await _dio.put<dynamic>(
          '/v1/sources/$sourceId',
          data: {
            if (x != null) 'x': x.clamp(0.0, 1.0),
            if (y != null) 'y': y.clamp(0.0, 1.0),
            'content': ?content,
            'position_type': ?positionType,
          },
        );
        return SourceMarker.fromJson(Map<String, dynamic>.from(resp.data as Map));
      });

  Future<void> rerankSource({
    required String sourceId,
    required String nextSourceIdOrEnd,
  }) =>
      _guard(() async {
        await _dio.put<dynamic>(
          '/v1/sources/$sourceId/rank',
          data: {'next_source_id': nextSourceIdOrEnd},
        );
      });

  Future<void> deleteSource(String sourceId) => _guard(() async {
        await _dio.delete<dynamic>('/v1/sources/$sourceId');
      });

  /// Upserts `my_translation` for `(sourceId, targetId)`.
  Future<TranslationItem> upsertMyTranslation({
    required String sourceId,
    required String targetId,
    required String content,
  }) =>
      _guard(() async {
        final resp = await _dio.post<dynamic>(
          '/v1/sources/$sourceId/translations',
          data: {
            'content': content,
            'target_id': targetId,
          },
        );
        return TranslationItem.fromJson(Map<String, dynamic>.from(resp.data as Map));
      });

  /// Updates `content`, `proofread_content`, and/or `selected` on an existing translation.
  Future<TranslationItem> editTranslation({
    required String translationId,
    String? content,
    String? proofreadContent,
    bool? selected,
  }) =>
      _guard(() async {
        final resp = await _dio.put<dynamic>(
          '/v1/translations/$translationId',
          data: {
            'content': ?content,
            'proofread_content': ?proofreadContent,
            'selected': ?selected,
          },
        );
        return TranslationItem.fromJson(Map<String, dynamic>.from(resp.data as Map));
      });

  /// Batch-approves (`selected = true`) translations across a file (`PATCH /v1/files/<id>/sources`).
  Future<List<SourceMarker>> batchSelectTranslations({
    required String fileId,
    required List<({String sourceId, String translationId})> selections,
  }) =>
      _guard(() async {
        final resp = await _dio.patch<dynamic>(
          '/v1/files/$fileId/sources',
          data: selections
              .map((s) => {'source_id': s.sourceId, 'translation_id': s.translationId})
              .toList(),
        );
        if (resp.data is! List) return const [];
        final parsed = (resp.data as List)
            .whereType<Map>()
            .map((e) => SourceMarker.fromJson(Map<String, dynamic>.from(e)))
            .toList();
        return SourceMarker.orderForDisplay(parsed);
      });

  // ---------------------------------------------------------------------------
  // 6. Site Administrator Console Endpoints (`/v1/admin/*`)
  // ---------------------------------------------------------------------------

  Future<List<AdminTeamSummary>> adminListTeams() => _guard(() async {
        final resp = await _dio.get<dynamic>('/v1/admin/teams');
        if (resp.data is! List) return const [];
        return (resp.data as List)
            .whereType<Map>()
            .map((e) => AdminTeamSummary.fromJson(Map<String, dynamic>.from(e)))
            .toList();
      });

  Future<void> adminDeleteTeam(String teamId) => _guard(() async {
        await _dio.delete<dynamic>('/v1/admin/teams/$teamId');
      });

  Future<AdminStorageUsage> adminGetStorageUsage() => _guard(() async {
        final resp = await _dio.get<dynamic>('/v1/admin/storage-usage');
        return AdminStorageUsage.fromJson(Map<String, dynamic>.from(resp.data as Map));
      });

  Future<AdminSystemStatus> adminGetSystemStatus() => _guard(() async {
        final resp = await _dio.get<dynamic>('/v1/admin/system-status');
        return AdminSystemStatus.fromJson(Map<String, dynamic>.from(resp.data as Map));
      });

  Future<List<AdminContributionStat>> adminGetContributionStats() => _guard(() async {
        final resp = await _dio.get<dynamic>('/v1/admin/contribution-stats');
        if (resp.data is! List) return const [];
        return (resp.data as List)
            .whereType<Map>()
            .map((e) => AdminContributionStat.fromJson(Map<String, dynamic>.from(e)))
            .toList();
      });

  Future<PaginatedList<MoeflowUser>> adminListUsers({
    String word = '',
    int page = 1,
    int limit = 30,
  }) =>
      _guard(() async {
        final resp = await _dio.get<dynamic>(
          '/v1/admin/users',
          queryParameters: {
            // Backend `AdminUsersAPI.get` accesses `query["word"]` directly (throws 500 if omitted).
            'word': word.trim(),
            'page': page,
            'limit': limit,
          },
        );
        return _parsePaginated(resp, MoeflowUser.fromJson, fallbackPage: page, fallbackLimit: limit);
      });

  Future<void> adminCreateUser({
    required String email,
    required String name,
    required String password,
  }) =>
      _guard(() async {
        await _dio.post<dynamic>(
          '/v1/admin/users',
          data: {
            'email': email.trim(),
            'name': name.trim(),
            'password': password,
          },
        );
      });

  Future<void> adminChangeAdminStatus({
    required String userId,
    required bool isAdmin,
  }) =>
      _guard(() async {
        await _dio.put<dynamic>(
          '/v1/admin/admin-status',
          data: {'user_id': userId, 'status': isAdmin},
        );
      });

  Future<void> adminEditUserPassword({
    required String userId,
    required String password,
  }) =>
      _guard(() async {
        await _dio.put<dynamic>(
          '/v1/admin/users/$userId',
          data: {'password': password},
        );
      });

  Future<void> adminDeactivateUser(String userId) => _guard(() async {
        await _dio.put<dynamic>('/v1/admin/users/$userId/deactivate');
      });

  Future<PaginatedList<MoeflowFile>> adminListFiles({
    required List<int> safeStatuses,
    int page = 1,
    int limit = 30,
  }) =>
      _guard(() async {
        final resp = await _dio.get<dynamic>(
          '/v1/admin/files',
          queryParameters: {
            'safe_status': safeStatuses,
            'page': page,
            'limit': limit,
          },
        );
        return _parsePaginated(resp, MoeflowFile.fromJson, fallbackPage: page, fallbackLimit: limit);
      });

  Future<void> adminSafeCheckFiles({
    required List<String> safeFileIds,
    required List<String> unsafeFileIds,
  }) =>
      _guard(() async {
        await _dio.put<dynamic>(
          '/v1/admin/files/safe-status',
          data: {
            'safe_files': safeFileIds,
            'unsafe_files': unsafeFileIds,
          },
        );
      });

  Future<List<AdminInviteCode>> adminListInvitationCodes() => _guard(() async {
        final resp = await _dio.get<dynamic>('/v1/admin/invitation-codes');
        if (resp.data is! List) return const [];
        return (resp.data as List)
            .whereType<Map>()
            .map((e) => AdminInviteCode.fromJson(Map<String, dynamic>.from(e)))
            .toList();
      });

  Future<AdminInviteCode> adminCreateInvitationCode({
    required String teamId,
    String? role,
  }) =>
      _guard(() async {
        final resp = await _dio.post<dynamic>(
          '/v1/admin/invitation-codes',
          data: {
            'team_id': teamId,
            if (role != null && role.isNotEmpty) 'role': role,
          },
        );
        return AdminInviteCode.fromJson(Map<String, dynamic>.from(resp.data as Map));
      });

  Future<AdminInviteCode> adminEditInvitationCode({
    required String inviteId,
    bool? enabled,
  }) =>
      _guard(() async {
        final resp = await _dio.put<dynamic>(
          '/v1/admin/invitation-codes/$inviteId',
          data: {
            'enabled': ?enabled,
          },
        );
        return AdminInviteCode.fromJson(Map<String, dynamic>.from(resp.data as Map));
      });

  Future<void> adminDeleteInvitationCode(String inviteId) => _guard(() async {
        await _dio.delete<dynamic>('/v1/admin/invitation-codes/$inviteId');
      });

  Future<List<MoeflowNotice>> adminListNotices() => _guard(() async {
        final resp = await _dio.get<dynamic>('/v1/admin/notices');
        if (resp.data is! List) return const [];
        return (resp.data as List)
            .whereType<Map>()
            .map((e) => MoeflowNotice.fromJson(Map<String, dynamic>.from(e)))
            .toList();
      });

  Future<MoeflowNotice> adminCreateNotice({
    required String title,
    required String content,
  }) =>
      _guard(() async {
        final resp = await _dio.post<dynamic>(
          '/v1/admin/notices',
          data: {'title': title.trim(), 'content': content.trim()},
        );
        return MoeflowNotice.fromJson(Map<String, dynamic>.from(resp.data as Map));
      });

  Future<MoeflowNotice> adminEditNotice({
    required String noticeId,
    String? title,
    String? content,
    bool? enabled,
  }) =>
      _guard(() async {
        final resp = await _dio.put<dynamic>(
          '/v1/admin/notices/$noticeId',
          data: {
            if (title != null) 'title': title.trim(),
            if (content != null) 'content': content.trim(),
            'enabled': ?enabled,
          },
        );
        return MoeflowNotice.fromJson(Map<String, dynamic>.from(resp.data as Map));
      });

  Future<void> adminDeleteNotice(String noticeId) => _guard(() async {
        await _dio.delete<dynamic>('/v1/admin/notices/$noticeId');
      });

  Future<AdminSiteSetting> adminGetSiteSetting() => _guard(() async {
        final resp = await _dio.get<dynamic>('/v1/admin/site-setting');
        return AdminSiteSetting.fromJson(Map<String, dynamic>.from(resp.data as Map));
      });

  Future<AdminSiteSetting> adminUpdateSiteSetting(AdminSiteSetting setting) => _guard(() async {
        final resp = await _dio.put<dynamic>(
          '/v1/admin/site-setting',
          data: setting.toJson(),
        );
        return AdminSiteSetting.fromJson(Map<String, dynamic>.from(resp.data as Map));
      });

  Future<List<AdminActionLog>> adminGetActionLogs({int page = 1, int limit = 30}) =>
      _guard(() async {
        final resp = await _dio.get<dynamic>(
          '/v1/admin/logs/actions',
          queryParameters: {'page': page, 'limit': limit},
        );
        if (resp.data is! List) return const [];
        return (resp.data as List)
            .whereType<Map>()
            .map((e) => AdminActionLog.fromJson(Map<String, dynamic>.from(e)))
            .toList();
      });

  Future<List<AdminErrorLog>> adminGetErrorLogs({int page = 1, int limit = 30}) =>
      _guard(() async {
        final resp = await _dio.get<dynamic>(
          '/v1/admin/logs/errors',
          queryParameters: {'page': page, 'limit': limit},
        );
        if (resp.data is! List) return const [];
        return (resp.data as List)
            .whereType<Map>()
            .map((e) => AdminErrorLog.fromJson(Map<String, dynamic>.from(e)))
            .toList();
      });

  Future<void> adminResolveErrorLog({
    required String logId,
    required bool resolved,
    String? resolvedNote,
  }) =>
      _guard(() async {
        await _dio.put<dynamic>(
          '/v1/admin/logs/errors/$logId',
          data: {
            'resolved': resolved,
            if (resolvedNote != null && resolvedNote.trim().isNotEmpty)
              'resolved_note': resolvedNote.trim(),
          },
        );
      });
}
