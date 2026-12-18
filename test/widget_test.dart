import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:desktop_drop/desktop_drop.dart';
import 'package:dio/dio.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:moeflow_mobile/app.dart';
import 'package:moeflow_mobile/core/desktop/desktop_tray_service.dart';
import 'package:moeflow_mobile/core/models/editor_shortcuts.dart';
import 'package:moeflow_mobile/core/models/moeflow_models.dart';
import 'package:moeflow_mobile/core/network/ai_translate_service.dart';
import 'package:moeflow_mobile/core/network/http_proxy_config.dart';
import 'package:moeflow_mobile/core/network/moeflow_api_client.dart';
import 'package:moeflow_mobile/core/network/moeflow_api_exception.dart';
import 'package:moeflow_mobile/core/network/moeflow_image_cache.dart';
import 'package:moeflow_mobile/core/network/pc_agent_translator.dart';
import 'package:moeflow_mobile/core/network/server_url_normalizer.dart';
import 'package:moeflow_mobile/core/state/app_controller.dart';
import 'package:moeflow_mobile/core/theme/moeflow_palette.dart';
import 'package:moeflow_mobile/core/theme/moeflow_theme.dart';
import 'package:moeflow_mobile/core/update/app_update_service.dart';
import 'package:moeflow_mobile/features/editor/manga_editor_screen.dart';
import 'package:moeflow_mobile/features/project/ai_translate_sheet.dart';
import 'package:moeflow_mobile/features/project/project_detail_screen.dart';
import 'package:moeflow_mobile/features/workspace/my_projects_tab.dart';
import 'package:moeflow_mobile/features/workspace/teams_tab.dart';
import 'package:moeflow_mobile/features/workspace/workspace_shell.dart';
import 'package:moeflow_mobile/shared/widgets/moeflow_avatar.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _pumpAsyncCycles(WidgetTester tester, {int cycles = 4}) async {
  for (var i = 0; i < cycles; i++) {
    await tester.pump(const Duration(milliseconds: 50));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
    await tester.pump(const Duration(milliseconds: 50));
  }
}

/// In-memory Dio adapter for deterministic offline widget & client testing.
class _FakeMoeflowAdapter implements HttpClientAdapter {
  _FakeMoeflowAdapter({
    this.isAdminUser = false,
    this.originalMoeflow = false,
    this.sourceCount = 1,
    this.secondSourceEmpty = false,
    this.userAvatar,
    this.uploadGate,
  });

  final bool isAdminUser;
  final bool originalMoeflow;
  final int sourceCount;
  final bool secondSourceEmpty;
  final String? userAvatar;
  final Completer<void>? uploadGate;
  int requestCount = 0;
  final List<Map<String, dynamic>> markerMoveEdits = [];
  final List<Map<String, dynamic>> createdSources = [];
  final List<String> deletedSourceIds = [];
  final List<String> uploadedFileNames = [];

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requestCount++;
    final path = options.path;
    Map<String, List<String>> headers = {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    };

    final sampleProject = {
      'id': 'p_1',
      'name': 'Blue Archive 4-Koma #42',
      'intro': 'Weekly translation',
      'status': 0,
      'archived': false,
      'with_proofread': true,
      'with_author': true,
      'source_count': 12,
      'translated_source_count': 10,
      'checked_source_count': 8,
      'typeset_file_count': 1,
      'image_file_count': 2,
      'role': {
        'id': 'role_admin',
        'name': '管理员',
        'level': 400,
        'system': true,
        'system_code': 'admin',
        'permissions': [
          {'id': 1, 'name': '访问'},
          {'id': 1020, 'name': '上传文件'},
          {'id': 1080, 'name': '添加标号'},
          {'id': 1090, 'name': '移动标号'},
          {'id': 1110, 'name': '添加翻译'},
        ],
      },
      'team': {'id': 't_1', 'name': 'Schale Scanlations'},
      'project_set': {'id': 'ps_1', 'name': 'Vol. 1', 'default': false},
    };

    final sampleFile = {
      'id': 'f_1',
      'name': '001.png',
      'save_name': '001.png',
      'type': 2,
      'url': '',
      'cover_url': '',
      'file_not_exist_reason': 0,
      'source_count': 1,
      'translated_source_count': 0,
      'checked_source_count': 0,
    };

    dynamic payload;
    if (path.endsWith('/v1/site/flavor')) {
      if (originalMoeflow) {
        return ResponseBody.fromString('{"message": "Not Found"}', 404, headers: headers);
      }
      payload = {'flavor': 'irohamod', 'name': 'MoeFlow Test', 'version': '1.1.8'};
    } else if (path.endsWith('/v1/site/custom-messages')) {
      payload = {
        'zh-CN': {'site.name': '彩翻测试站'},
        'en': {'site.name': 'MoeFlow Iroha'},
      };
    } else if (path.endsWith('/v1/captchas')) {
      // 1x1 transparent PNG data URL
      payload = {
        'info': '0123456789abcdef0123456789abcdef',
        'image':
            'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
      };
    } else if (path.endsWith('/v1/languages')) {
      payload = [
        {
          'id': 'lang_ja',
          'code': 'ja',
          'en_name': 'Japanese',
          'lo_name': '日语',
          'i18n_name': '日语',
        },
        {
          'id': 'lang_zh',
          'code': 'zh-CN',
          'en_name': 'Simplified Chinese',
          'lo_name': '简体中文',
          'i18n_name': '简体中文',
        },
      ];
    } else if (path.endsWith('/v1/types/system-role')) {
      payload = [
        {
          'id': 'role_admin',
          'name': '管理员',
          'level': 400,
          'system': true,
          'system_code': 'admin',
          'permissions': [
            {'id': 1, 'name': '访问'},
            {'id': 1090, 'name': '创建项目'},
          ],
        },
      ];
    } else if (path.endsWith('/v1/user/info')) {
      payload = {
        'id': 'u_1',
        'name': 'AtelierTester',
        'signature': 'Kivotos Translator',
        'avatar': userAvatar,
        'has_avatar': userAvatar != null && userAvatar!.isNotEmpty,
        'admin': isAdminUser,
        'locale': {'id': 'auto'},
      };
    } else if (path.endsWith('/v1/avatar') && options.method == 'PUT') {
      payload = {
        'message': '修改成功',
        'avatar': 'http://172.29.133.24/storage/user-avatars/uploaded.jpg',
      };
    } else if (path.endsWith('/v1/user/notices')) {
      payload = <dynamic>[];
    } else if (path.endsWith('/v1/user/projects')) {
      headers['x-pagination-count'] = ['1'];
      headers['x-pagination-page'] = ['1'];
      headers['x-pagination-limit'] = ['50'];
      headers['x-pagination-page-count'] = ['1'];
      payload = [sampleProject];
    } else if (path.endsWith('/v1/user/teams')) {
      headers['x-pagination-count'] = ['1'];
      headers['x-pagination-page'] = ['1'];
      headers['x-pagination-limit'] = ['50'];
      headers['x-pagination-page-count'] = ['1'];
      payload = [
        {
          'id': 't_1',
          'name': 'Schale Scanlations',
          'intro': 'Test team',
          'user_count': 5,
        },
      ];
    } else if (path.endsWith('/v1/teams/t_1/project-sets')) {
      headers['x-pagination-count'] = ['1'];
      headers['x-pagination-page'] = ['1'];
      headers['x-pagination-limit'] = ['80'];
      headers['x-pagination-page-count'] = ['1'];
      payload = [
        {'id': 'ps_1', 'name': 'Vol. 1', 'default': false},
      ];
    } else if (path.endsWith('/v1/teams/t_1/projects')) {
      headers['x-pagination-count'] = ['1'];
      headers['x-pagination-page'] = ['1'];
      headers['x-pagination-limit'] = ['50'];
      headers['x-pagination-page-count'] = ['1'];
      payload = [sampleProject];
    } else if (path.endsWith('/v1/projects/p_1')) {
      payload = sampleProject;
    } else if (path.endsWith('/v1/projects/p_1/targets')) {
      payload = [
        {
          'id': 'tgt_1',
          'language': {
            'id': 'lang_zh',
            'code': 'zh-CN',
            'en_name': 'Simplified Chinese',
            'lo_name': '简体中文',
            'i18n_name': '简体中文',
          },
          'translated_source_count': 10,
          'checked_source_count': 8,
        },
      ];
    } else if (path.endsWith('/v1/projects/p_1/files') && options.method == 'POST') {
      if (uploadGate != null && !uploadGate!.isCompleted) {
        await uploadGate!.future;
      }
      var uploadedName = 'pasted.png';
      final data = options.data;
      if (data is FormData && data.files.isNotEmpty) {
        uploadedName = data.files.first.value.filename ?? uploadedName;
      }
      uploadedFileNames.add(uploadedName);
      payload = {
        'id': 'f_up_${uploadedFileNames.length}',
        'name': uploadedName,
        'save_name': uploadedName,
        'type': 2,
        'url': '',
        'cover_url': '',
        'file_not_exist_reason': 0,
        'source_count': 0,
        'translated_source_count': 0,
        'checked_source_count': 0,
      };
    } else if (path.endsWith('/v1/projects/p_1/files')) {
      headers['x-pagination-count'] = ['1'];
      headers['x-pagination-page'] = ['1'];
      headers['x-pagination-limit'] = ['100'];
      headers['x-pagination-page-count'] = ['1'];
      payload = [sampleFile];
    } else if (path.endsWith('/v1/files/f_1')) {
      payload = sampleFile;
    } else if (path.endsWith('/v1/files/f_1/sources') && options.method == 'POST') {
      final data = options.data is Map
          ? Map<String, dynamic>.from(options.data as Map)
          : <String, dynamic>{};
      createdSources.add(data);
      payload = {
        'id': 's_new_${createdSources.length}',
        'x': data['x'] ?? 0.5,
        'y': data['y'] ?? 0.5,
        'rank': 10 + createdSources.length,
        'position_type': data['position_type'] ?? 1,
        'kind': 'text',
        'content': '',
        'translations': <dynamic>[],
      };
    } else if (path.endsWith('/v1/files/f_1/sources')) {
      payload = [
        {
          'id': 's_1',
          'x': 0.5,
          'y': 0.5,
          'rank': 1,
          'position_type': 1,
          'kind': 'text',
          'content': '先生、おはよう！',
          'my_translation': sourceCount >= 2
              ? {
                  'id': 'tr_1',
                  'target_id': 'tgt_1',
                  'user_id': 'u_1',
                  'content': '第一条译文',
                  'proofread_content': '',
                  'selected': true,
                  'checked': false,
                }
              : null,
          'translations': <dynamic>[],
        },
        if (sourceCount >= 2)
          {
            'id': 's_2',
            'x': 0.72,
            'y': 0.65,
            'rank': 2,
            'position_type': 2,
            'kind': 'text',
            'content': secondSourceEmpty ? '' : 'おはようございます！',
            'my_translation': secondSourceEmpty
                ? null
                : {
                    'id': 'tr_2',
                    'target_id': 'tgt_1',
                    'user_id': 'u_1',
                    'content': '第二条译文',
                    'proofread_content': '',
                    'selected': true,
                    'checked': false,
                  },
            'translations': <dynamic>[],
          },
      ];
    } else if (path.contains('/v1/sources/') && options.method == 'DELETE') {
      deletedSourceIds.add(path.split('/').last);
      payload = {'message': 'deleted'};
    } else if (path.endsWith('/v1/sources/s_1') && options.method == 'PUT') {
      if (options.data is Map) {
        markerMoveEdits.add(Map<String, dynamic>.from(options.data as Map));
      }
      payload = {'id': 's_1'};
    } else if (path.endsWith('/v1/admin/users')) {
      // Backend `AdminUsersAPI.get` requires `word` key even when empty.
      if (!options.queryParameters.containsKey('word')) {
        return ResponseBody.fromString('{"message": "Internal Server Error"}', 500, headers: headers);
      }
      headers['x-pagination-count'] = ['1'];
      headers['x-pagination-page'] = ['1'];
      headers['x-pagination-limit'] = ['50'];
      headers['x-pagination-page-count'] = ['1'];
      payload = [
        {
          'id': 'u_1',
          'name': 'AtelierTester',
          'email': 'tester@moeflow.local',
          'admin': isAdminUser,
          'locale': {'id': 'auto'},
        },
      ];
    } else if (path.endsWith('/v1/admin/teams')) {
      payload = [
        {'id': 't_1', 'name': 'Schale Scanlations', 'project_set_count': 1, 'project_count': 1, 'image_count': 2},
      ];
    } else if (path.endsWith('/v1/admin/storage-usage')) {
      payload = {'storage_type': 'LOCAL', 'total': 1000000, 'used': 250000, 'free': 750000};
    } else if (path.endsWith('/v1/admin/system-status')) {
      payload = {'cpu_percent': 12.5, 'memory_percent': 40.0, 'disk_percent': 25.0, 'system_version': '1.2.0', 'storage_type': 'LOCAL'};
    } else {
      payload = <dynamic>[];
    }

    return ResponseBody.fromString(jsonEncode(payload), 200, headers: headers);
  }
}

void main() {
  setUpAll(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async => Directory.systemTemp.path,
    );
  });

  group('Palette & Theme Token Verification (iroha16-fix17)', () {
    test('normalizes 4 supported palettes and falls back removed miku/resort-anthem to default', () {
      expect(MoeflowPaletteId.fromStorageKey('default'), MoeflowPaletteId.classicPink);
      expect(MoeflowPaletteId.fromStorageKey('azure'), MoeflowPaletteId.azure);
      expect(MoeflowPaletteId.fromStorageKey('sparkle-shower'), MoeflowPaletteId.sparkleShower);
      expect(MoeflowPaletteId.fromStorageKey('zinrai'), MoeflowPaletteId.zinrai);

      // Removed palettes must fall back cleanly to classicPink ('default')
      expect(MoeflowPaletteId.fromStorageKey('miku'), MoeflowPaletteId.classicPink);
      expect(MoeflowPaletteId.fromStorageKey('resort-anthem'), MoeflowPaletteId.classicPink);
      expect(MoeflowPaletteId.fromStorageKey(null), MoeflowPaletteId.classicPink);
    });

    test('resolves all 8 palette × brightness token combinations with ZINRAI 9-stop ribbon', () {
      for (final p in MoeflowPaletteId.values) {
        for (final b in Brightness.values) {
          final tokens = MoeflowThemeTokens.resolve(p, b);
          expect(tokens.palette, p);
          expect(tokens.brightness, b);
          expect(tokens.ctaGradient.colors.length, greaterThanOrEqualTo(2));
        }
      }
      final zinraiDark = MoeflowThemeTokens.resolve(MoeflowPaletteId.zinrai, Brightness.dark);
      expect(zinraiDark.ribbonGradient.colors.length, 9);
    });
  });

  group('Server URL Normalizer & Domain Models', () {
    test('normalizes server URLs and resolves /api/v1 asset paths without /api/api duplication', () {
      final cfg = ServerUrlConfig.parse('http://172.29.133.24/');
      expect(cfg.origin, 'http://172.29.133.24');
      expect(cfg.apiBaseUrl, 'http://172.29.133.24/api');
      expect(
        cfg.resolveUrl('/api/v1/site/brand-asset/mascot'),
        'http://172.29.133.24/api/v1/site/brand-asset/mascot',
      );
      expect(cfg.resolveUrl('generating'), 'generating');
    });

    test('renders author_label_template omitting empty-placeholder lines while keeping static text', () {
      const tpl = '原作者：{原作者}\n翻译：{翻译}\n嵌字：{嵌字}\nB站@BA校委会';
      expect(AuthorTemplateHelper.findInvalidTokens(tpl), isEmpty);
      expect(AuthorTemplateHelper.findInvalidTokens('{未知字段}'), ['{未知字段}']);

      final rendered = AuthorTemplateHelper.renderPreview(
        template: tpl,
        translator: '星野、白子',
        typesetter: '',
        originalAuthor: '@artist_jp',
      );
      expect(rendered, '原作者：@artist_jp\n翻译：星野、白子\nB站@BA校委会');
    });

    test('orders text markers before author markers and picks selected/proofread best translation', () {
      final raw = [
        SourceMarker.fromJson({
          'id': 's_author',
          'x': 0.01,
          'y': 0.01,
          'rank': 0,
          'kind': 'author',
          'content': 'Author block',
        }),
        SourceMarker.fromJson({
          'id': 's_2',
          'x': 0.5,
          'y': 0.6,
          'rank': 2,
          'kind': 'text',
          'translations': [
            {
              'id': 'tr_1',
              'source_id': 's_2',
              'content': 'Draft TL',
              'proofread_content': 'Polished PR',
              'selected': true,
              'edit_time': '2026-12-01T00:00:00Z',
            },
          ],
        }),
        SourceMarker.fromJson({
          'id': 's_1',
          'x': 0.2,
          'y': 0.3,
          'rank': 1,
          'kind': 'text',
        }),
      ];

      final ordered = SourceMarker.orderForDisplay(raw);
      expect(ordered.map((s) => s.id).toList(), ['s_1', 's_2', 's_author']);
      expect(ordered[1].bestTranslation?.displayText, 'Polished PR');
    });

    test('parses ValidateError field maps and FileDuplicateError (8008)', () {
      final dupErr = MoeflowApiException.fromDioException(
        DioException(
          requestOptions: RequestOptions(path: '/v1/projects/1/files'),
          response: Response(
            requestOptions: RequestOptions(path: '/v1/projects/1/files'),
            statusCode: 400,
            data: {
              'code': 8008,
              'error': 'FileDuplicateError',
              'message': '相同内容的图片已存在：001.png',
            },
          ),
        ),
      );
      expect(dupErr.isDuplicateFile, isTrue);
    });
  });

  group('Widget Flow Tests', () {
    testWidgets('shows ServerAndLoginScreen immediately with zero startup network requests',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final adapter = _FakeMoeflowAdapter();
      final dio = Dio()
        ..transformer = SyncTransformer()
        ..httpClientAdapter = adapter;
      final api = MoeflowApiClient(
        serverConfig: ServerUrlConfig.parse('http://172.29.133.24'),
        dio: dio,
      );
      final controller = MoeflowAppController(prefs: prefs, apiClientOverride: api);
      await tester.runAsync(() => controller.bootstrap());

      await tester.pumpWidget(MoeflowMobileApp(controller: controller));
      await tester.pump();

      // Zero network requests & empty server URL on fresh startup (no hardcoded defaults)
      expect(adapter.requestCount, 0);
      expect(controller.isInitializing, isFalse);
      expect(controller.serverConfig.isConfigured, isFalse);
      expect(controller.recentServers, isEmpty);
      expect(find.text('萌翻'), findsOneWidget);
      expect(find.byKey(const Key('server_url_input')), findsOneWidget);
      expect(find.byKey(const Key('auth_captcha_input')), findsOneWidget);

      // User enters a server address, then tapping captcha box fetches captcha on demand
      await tester.enterText(
        find.byKey(const Key('server_url_input')),
        'http://172.29.133.24',
      );
      final captchaBtn = find.byKey(const Key('captcha_refresh_btn'));
      await tester.ensureVisible(captchaBtn);
      await tester.pump();
      await tester.tap(captchaBtn);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump(const Duration(milliseconds: 50));
      expect(adapter.requestCount, 1);

      // Switch to Invite Sign Up tab
      await tester.tap(find.text('邀请码注册'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byKey(const Key('auth_invite_input')), findsOneWidget);

      // Switch palette live
      controller.setPalette(MoeflowPaletteId.zinrai);
      await tester.pump();
      expect(controller.palette, MoeflowPaletteId.zinrai);
    });

    testWidgets('renders unified PC workspace showing projects and images inline, and portrait NavigationBar',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      SharedPreferences.setMockInitialValues({
        'moeflow.server_origin': 'http://172.29.133.24',
        'moeflow.server_api_base': 'http://172.29.133.24/api',
        'moeflow.auth_token': 'fake_valid_jwt',
      });
      final prefs = await SharedPreferences.getInstance();
      final dio = Dio()
        ..transformer = SyncTransformer()
        ..httpClientAdapter = _FakeMoeflowAdapter();
      final api = MoeflowApiClient(
        serverConfig: ServerUrlConfig.parse('http://172.29.133.24'),
        token: 'fake_valid_jwt',
        dio: dio,
      );
      final controller = MoeflowAppController(prefs: prefs, apiClientOverride: api);
      await tester.runAsync(() => controller.bootstrap());

      await tester.pumpWidget(MoeflowMobileApp(controller: controller));
      await _pumpAsyncCycles(tester);
      await tester.pump(const Duration(milliseconds: 100));

      // Project card AND its inline image grid (`001.png`) are visible directly on PC!
      expect(find.text('Blue Archive 4-Koma #42'), findsWidgets);
      expect(find.text('001.png'), findsOneWidget);
      expect(find.text('翻校嵌作'), findsWidgets);
      expect(find.byType(DropTarget), findsWidgets);

      // Leftmost PC NavigationRail is compact by default and hideable / showable!
      final rail = tester.widget<NavigationRail>(find.byType(NavigationRail));
      expect(rail.extended, isFalse);
      await tester.tap(find.byKey(const Key('pc_rail_hide_btn')));
      await tester.pump();
      expect(find.byType(NavigationRail), findsNothing);
      expect(find.byKey(const Key('pc_rail_show_btn')), findsOneWidget);
      await tester.tap(find.byKey(const Key('pc_rail_show_btn')));
      await tester.pump();
      expect(find.byType(NavigationRail), findsOneWidget);

      // Switching to Teams tab shows 3-column workspace (Sets | Projects | Images) inline
      await tester.tap(find.text('团队'));
      await _pumpAsyncCycles(tester);
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Vol. 1'), findsWidgets);
      expect(find.text('001.png'), findsWidgets);

      // Non-admin user does NOT see admin backend entry under Account & Notices,
      // but DOES see online update check entry!
      await tester.tap(find.text('我的'));
      await _pumpAsyncCycles(tester, cycles: 2);
      expect(find.byKey(const Key('online_update_check_tile')), findsOneWidget);
      expect(find.byKey(const Key('admin_backend_entry_card')), findsNothing);

      // Resize to phone viewport (390x844) and confirm mobile NavigationBar is shown
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      await tester.pump();
      expect(find.byType(NavigationBar), findsOneWidget);
    });

    testWidgets('shows admin backend portal in Account tab ONLY for site administrators and checks semver updates',
        (tester) async {
      expect(AppUpdateCheckResult.isNewerVersion('v1.0.4', '1.0.3'), isTrue);
      expect(AppUpdateCheckResult.isNewerVersion('v1.0.3', '1.0.3'), isFalse);
      expect(AppUpdateCheckResult.isNewerVersion('v1.0.2', '1.0.3'), isFalse);

      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      SharedPreferences.setMockInitialValues({
        'moeflow.server_origin': 'http://172.29.133.24',
        'moeflow.server_api_base': 'http://172.29.133.24/api',
        'moeflow.auth_token': 'fake_admin_jwt',
      });
      final prefs = await SharedPreferences.getInstance();
      final dio = Dio()
        ..transformer = SyncTransformer()
        ..httpClientAdapter = _FakeMoeflowAdapter(isAdminUser: true);
      final api = MoeflowApiClient(
        serverConfig: ServerUrlConfig.parse('http://172.29.133.24'),
        token: 'fake_admin_jwt',
        dio: dio,
      );
      final controller = MoeflowAppController(prefs: prefs, apiClientOverride: api);
      await tester.runAsync(() => controller.bootstrap());

      await tester.pumpWidget(MoeflowMobileApp(controller: controller));
      await _pumpAsyncCycles(tester);

      await tester.tap(find.text('我的'));
      await _pumpAsyncCycles(tester, cycles: 2);
      expect(find.byKey(const Key('online_update_check_tile')), findsOneWidget);
      expect(find.byKey(const Key('admin_backend_entry_card')), findsOneWidget);

      await tester.tap(find.byKey(const Key('admin_backend_entry_card')));
      await _pumpAsyncCycles(tester);
      expect(find.text('服务器系统状态'), findsOneWidget);
      expect(find.text('1.2.0'), findsOneWidget);

      // Navigating to Users management must send `word` query param and load cleanly (no 500)
      await tester.tap(find.text('用户管理'));
      await _pumpAsyncCycles(tester);
      expect(find.text('AtelierTester'), findsWidgets);
      expect(find.text('tester@moeflow.local'), findsOneWidget);
    });

    testWidgets('MangaEditorScreen hides OCR original text field and tracks marker drag 1:1',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      SharedPreferences.setMockInitialValues({
        'moeflow.server_origin': 'http://172.29.133.24',
        'moeflow.server_api_base': 'http://172.29.133.24/api',
        'moeflow.auth_token': 'fake_valid_jwt',
      });
      final prefs = await SharedPreferences.getInstance();
      final adapter = _FakeMoeflowAdapter();
      final dio = Dio()
        ..transformer = SyncTransformer()
        ..httpClientAdapter = adapter;
      final api = MoeflowApiClient(
        serverConfig: ServerUrlConfig.parse('http://172.29.133.24'),
        token: 'fake_valid_jwt',
        dio: dio,
      );
      final controller = MoeflowAppController(prefs: prefs, apiClientOverride: api);
      await tester.runAsync(() => controller.bootstrap());

      final project = MoeflowProject.fromJson({
        'id': 'p_1',
        'name': 'Test Project',
        'status': 0,
        'with_proofread': true,
        'role': {
          'id': 'r_1',
          'name': '管理员',
          'level': 400,
          'system': true,
          'system_code': 'admin',
          'permissions': [
            {'id': 1080, 'name': '添加标号'},
            {'id': 1090, 'name': '移动标号'},
            {'id': 1110, 'name': '添加翻译'},
          ],
        },
      });
      final target = MoeflowTarget.fromJson({
        'id': 'tgt_1',
        'language': {
          'id': 'lang_zh',
          'code': 'zh-CN',
          'en_name': 'Simplified Chinese',
          'lo_name': '简体中文',
          'i18n_name': '简体中文',
        },
      });
      final file = MoeflowFile.fromJson({'id': 'f_1', 'name': '001.png', 'type': 2, 'url': ''});

      await tester.pumpWidget(
        MoeflowScope(
          controller: controller,
          child: MaterialApp(
            locale: controller.flutterLocale,
            supportedLocales: const [
              Locale('zh', 'CN'),
              Locale('en', 'US'),
            ],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            theme: buildMoeflowTheme(
              palette: controller.palette,
              brightness: Brightness.light,
            ),
            home: MangaEditorScreen(
              project: project,
              target: target,
              initialFile: file,
              projectImages: [file],
            ),
          ),
        ),
      );
      await _pumpAsyncCycles(tester);

      // Original/OCR text input and preview must NOT be displayed in translate mode
      expect(find.text('原文 / OCR 识别文本'), findsNothing);
      expect(find.text('先生、おはよう！'), findsNothing);
      expect(find.text('我的翻译（自动保存）'), findsOneWidget);

      // Drag the marker badge by (+50, +40) pixels on screen and verify 1:1 persisted edit
      final markerFinder = find.text('1').first;
      expect(markerFinder, findsOneWidget);
      await tester.drag(markerFinder, const Offset(50, 40));
      await _pumpAsyncCycles(tester, cycles: 2);

      expect(adapter.markerMoveEdits, isNotEmpty);
      final lastEdit = adapter.markerMoveEdits.last;
      expect((lastEdit['x'] as num).toDouble(), greaterThan(0.5));
      expect((lastEdit['y'] as num).toDouble(), greaterThan(0.5));
    });

    testWidgets('Original MoeFlow server falls back cleanly and uses email v_code registration',
        (tester) async {
      SharedPreferences.setMockInitialValues({
        'moeflow.server_origin': 'http://orig.moeflow.local',
        'moeflow.server_api_base': 'http://orig.moeflow.local/api',
      });
      final prefs = await SharedPreferences.getInstance();
      final adapter = _FakeMoeflowAdapter(originalMoeflow: true);
      final dio = Dio()
        ..transformer = SyncTransformer()
        ..httpClientAdapter = adapter;
      final api = MoeflowApiClient(
        serverConfig: ServerUrlConfig.parse('http://orig.moeflow.local'),
        dio: dio,
      );
      final controller = MoeflowAppController(prefs: prefs, apiClientOverride: api);
      await tester.runAsync(() => controller.bootstrap());
      await tester.runAsync(() => controller.connectToServer('http://orig.moeflow.local'));

      expect(controller.isOriginalMoeflow, isTrue);
      expect(controller.isIrohaMod, isFalse);

      await tester.pumpWidget(MoeflowMobileApp(controller: controller));
      await _pumpAsyncCycles(tester);

      // Switch Auth screen to Register tab
      await tester.tap(find.byKey(const Key('auth_mode_register')));
      await _pumpAsyncCycles(tester, cycles: 2);

      // Original MoeFlow exposes email verification code controls instead of invite code
      expect(find.byKey(const Key('auth_vcode_input')), findsOneWidget);
      expect(find.byKey(const Key('auth_send_vcode_btn')), findsOneWidget);
    });

    testWidgets(
        'PC MangaEditorScreen cycles markers on Tab and creates +in/+out on left/right click; mobile preserves tap guard',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      SharedPreferences.setMockInitialValues({
        'moeflow.server_origin': 'http://172.29.133.24',
        'moeflow.server_api_base': 'http://172.29.133.24/api',
        'moeflow.auth_token': 'fake_valid_jwt',
      });
      final prefs = await SharedPreferences.getInstance();
      final adapter = _FakeMoeflowAdapter(sourceCount: 2);
      final dio = Dio()
        ..transformer = SyncTransformer()
        ..httpClientAdapter = adapter;
      final api = MoeflowApiClient(
        serverConfig: ServerUrlConfig.parse('http://172.29.133.24'),
        token: 'fake_valid_jwt',
        dio: dio,
      );
      final controller = MoeflowAppController(prefs: prefs, apiClientOverride: api);
      await tester.runAsync(() => controller.bootstrap());

      final project = MoeflowProject.fromJson({
        'id': 'p_1',
        'name': 'PC Hotkey Test',
        'status': 0,
        'with_proofread': true,
        'role': {
          'id': 'r_1',
          'name': '管理员',
          'level': 400,
          'system': true,
          'system_code': 'admin',
          'permissions': [
            {'id': 1080, 'name': '添加标号'},
            {'id': 1090, 'name': '移动标号'},
            {'id': 1110, 'name': '添加翻译'},
          ],
        },
      });
      final target = MoeflowTarget.fromJson({
        'id': 'tgt_1',
        'language': {
          'id': 'lang_zh',
          'code': 'zh-CN',
          'en_name': 'Simplified Chinese',
          'lo_name': '简体中文',
          'i18n_name': '简体中文',
        },
      });
      final file = MoeflowFile.fromJson({'id': 'f_1', 'name': '001.png', 'type': 2, 'url': ''});

      await tester.pumpWidget(
        MoeflowScope(
          controller: controller,
          child: MaterialApp(
            locale: controller.flutterLocale,
            supportedLocales: const [
              Locale('zh', 'CN'),
              Locale('en', 'US'),
            ],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            theme: buildMoeflowTheme(
              palette: controller.palette,
              brightness: Brightness.light,
            ),
            home: MangaEditorScreen(
              project: project,
              target: target,
              initialFile: file,
              projectImages: [file],
            ),
          ),
        ),
      );
      await _pumpAsyncCycles(tester);

      // Initially marker #1 is selected; pressing Tab in PC mode cycles #1 -> #2 -> #1
      final transFieldFinder = find.byType(TextField).first;
      await tester.tap(transFieldFinder);
      await _pumpAsyncCycles(tester, cycles: 1);
      expect(tester.widget<TextField>(transFieldFinder).controller?.text, '第一条译文');

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await _pumpAsyncCycles(tester, cycles: 2);
      expect(tester.widget<TextField>(transFieldFinder).controller?.text, '第二条译文');
      expect(tester.widget<TextField>(transFieldFinder).focusNode?.hasFocus, isTrue);

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await _pumpAsyncCycles(tester, cycles: 2);
      expect(tester.widget<TextField>(transFieldFinder).controller?.text, '第一条译文');

      // Left-click empty canvas area inside the image rect in default Pan mode adds +in (position_type = 1)
      final canvasFinder = find.byType(InteractiveViewer);
      final canvasCenter = tester.getCenter(canvasFinder);
      final emptySpot1 = canvasCenter + const Offset(-90, -150);
      await tester.tapAt(emptySpot1);
      await _pumpAsyncCycles(tester, cycles: 2);
      expect(adapter.createdSources, hasLength(1));
      expect(adapter.createdSources.last['position_type'], 1);

      // Right-click empty canvas area inside the image rect adds +out (position_type = 2)
      final emptySpot2 = canvasCenter + const Offset(90, -150);
      await tester.tapAt(emptySpot2, buttons: kSecondaryMouseButton);
      await _pumpAsyncCycles(tester, cycles: 2);
      expect(adapter.createdSources, hasLength(2));
      expect(adapter.createdSources.last['position_type'], 2);

      // Mobile portrait layout must NOT create markers when tapping in Pan mode
      tester.view.physicalSize = const Size(390, 844);
      await _pumpAsyncCycles(tester, cycles: 2);
      final mobileCanvasCenter = tester.getCenter(find.byType(InteractiveViewer));
      await tester.tapAt(mobileCanvasCenter + const Offset(-40, -60));
      await _pumpAsyncCycles(tester, cycles: 2);
      expect(adapter.createdSources, hasLength(2));
    });

    test('parses HTTP proxy config and serializes custom editor shortcuts cleanly', () {
      expect(HttpProxyConfig.parse('').isEnabled, isFalse);

      final bare = HttpProxyConfig.parse('127.0.0.1:7890');
      expect(bare.isEnabled, isTrue);
      expect(bare.rawUrl, 'http://127.0.0.1:7890');
      expect(bare.findProxyDirective, 'PROXY 127.0.0.1:7890');

      final authed = HttpProxyConfig.parse('http://user:pass@10.0.0.2:8080');
      expect(authed.hasCredentials, isTrue);
      expect(authed.username, 'user');
      expect(authed.password, 'pass');
      expect(authed.port, 8080);

      expect(() => HttpProxyConfig.parse('not-a-proxy'), throwsFormatException);

      final updated = EditorShortcutsConfig.defaults.copyWithBinding(
        EditorShortcutAction.nextMarker,
        EditorShortcutBinding(keyId: LogicalKeyboardKey.f2.keyId),
      );
      final roundTrip = EditorShortcutsConfig.decodeJson(updated.encodeJson());
      expect(
        roundTrip.bindingFor(EditorShortcutAction.nextMarker).displayLabel,
        'F2',
      );
      expect(
        roundTrip.bindingFor(EditorShortcutAction.prevMarker).displayLabel,
        'Shift+Tab',
      );
      expect(
        roundTrip.bindingFor(EditorShortcutAction.minimizeToTray).displayLabel,
        'Ctrl+Shift+M',
      );
    });

    testWidgets(
        'PC Server page configures HTTP proxy while mobile portrait keeps server UI unchanged',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final dio = Dio()
        ..transformer = SyncTransformer()
        ..httpClientAdapter = _FakeMoeflowAdapter();
      final api = MoeflowApiClient(
        serverConfig: ServerUrlConfig.empty,
        dio: dio,
      );
      final controller = MoeflowAppController(prefs: prefs, apiClientOverride: api);
      await tester.runAsync(() => controller.bootstrap());
      addTearDown(() async => controller.setHttpProxy(''));

      await tester.pumpWidget(MoeflowMobileApp(controller: controller));
      await tester.pump();

      expect(find.byKey(const Key('server_proxy_section')), findsOneWidget);
      await tester.tap(find.byKey(const Key('server_proxy_toggle_btn')));
      await tester.pump();

      await tester.enterText(
        find.byKey(const Key('server_proxy_input')),
        '127.0.0.1:7890',
      );
      await tester.tap(find.byKey(const Key('server_proxy_apply_btn')));
      await _pumpAsyncCycles(tester, cycles: 2);

      expect(controller.httpProxy.isEnabled, isTrue);
      expect(controller.httpProxyRaw, 'http://127.0.0.1:7890');
      expect(prefs.getString('moeflow.http_proxy'), 'http://127.0.0.1:7890');

      // Mobile viewport preserves clean server card without desktop proxy panel
      tester.view.physicalSize = const Size(390, 844);
      await tester.pump();
      expect(find.byKey(const Key('server_proxy_section')), findsNothing);
    });

    testWidgets(
        'Account page displays user avatar, PC shortcut settings, tray/close options, and desktop close dialog',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      SharedPreferences.setMockInitialValues({
        'moeflow.server_origin': 'http://172.29.133.24',
        'moeflow.server_api_base': 'http://172.29.133.24/api',
        'moeflow.auth_token': 'fake_valid_jwt',
      });
      final prefs = await SharedPreferences.getInstance();
      final dio = Dio()
        ..transformer = SyncTransformer()
        ..httpClientAdapter = _FakeMoeflowAdapter(
          userAvatar: '/storage/user-avatars/u_1.jpg',
        );
      final api = MoeflowApiClient(
        serverConfig: ServerUrlConfig.parse('http://172.29.133.24'),
        token: 'fake_valid_jwt',
        dio: dio,
      );
      final controller = MoeflowAppController(prefs: prefs, apiClientOverride: api);
      await tester.runAsync(() => controller.bootstrap());

      final uploadedUrl = await tester.runAsync(
        () => api.uploadAvatar(
          type: 'user',
          id: 'u_1',
          bytes: Uint8List.fromList([1, 2, 3, 4]),
          filename: 'avatar.jpg',
        ),
      );
      expect(uploadedUrl, 'http://172.29.133.24/storage/user-avatars/uploaded.jpg');

      await tester.pumpWidget(MoeflowMobileApp(controller: controller));
      await _pumpAsyncCycles(tester);

      await tester.tap(find.text('我的'));
      await _pumpAsyncCycles(tester, cycles: 2);

      final avatarWidget = tester.widget<MoeflowAvatar>(
        find.byKey(const Key('account_profile_avatar')),
      );
      expect(
        avatarWidget.resolvedAvatarUrl,
        'http://172.29.133.24/storage/user-avatars/u_1.jpg',
      );
      expect(find.byType(CachedNetworkImage), findsWidgets);
      expect(find.byKey(const Key('account_change_avatar_btn')), findsOneWidget);
      expect(find.byKey(const Key('open_shortcut_settings_tile')), findsOneWidget);
      expect(find.byKey(const Key('desktop_close_behavior_tile')), findsOneWidget);
      expect(find.byKey(const Key('create_desktop_shortcut_tile')), findsOneWidget);

      // Open PC Shortcut Settings Dialog and customize Next Marker shortcut to F2
      await tester.tap(find.byKey(const Key('open_shortcut_settings_tile')));
      await _pumpAsyncCycles(tester, cycles: 2);
      expect(find.text('Tab'), findsOneWidget);
      expect(find.text('Shift+Tab'), findsOneWidget);
      expect(find.text('Ctrl+←'), findsOneWidget);
      expect(find.text('Ctrl+→'), findsOneWidget);

      await tester.tap(find.byKey(const Key('edit_shortcut_next_marker')));
      await _pumpAsyncCycles(tester, cycles: 1);
      await tester.sendKeyEvent(LogicalKeyboardKey.f2);
      await _pumpAsyncCycles(tester, cycles: 1);
      await tester.tap(find.byKey(const Key('shortcut_capture_confirm_btn')));
      await _pumpAsyncCycles(tester, cycles: 2);
      expect(
        controller.editorShortcuts.bindingFor(EditorShortcutAction.nextMarker).displayLabel,
        'F2',
      );
      await tester.tap(find.text('完成'));
      await _pumpAsyncCycles(tester, cycles: 1);

      // Verify desktop close confirmation dialog asks for minimize to tray vs close + remember
      late Future<({DesktopCloseAction action, bool remember})> promptFuture;
      final accountContext = tester.element(find.byKey(const Key('desktop_close_behavior_tile')));
      promptFuture = showDesktopClosePromptDialog(accountContext, isZh: true);
      await _pumpAsyncCycles(tester, cycles: 1);
      expect(find.byKey(const Key('desktop_close_prompt_dialog')), findsOneWidget);
      await tester.tap(find.byKey(const Key('close_prompt_remember_checkbox')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('close_prompt_tray_btn')));
      await _pumpAsyncCycles(tester, cycles: 1);
      final choice = await promptFuture;
      expect(choice.action, DesktopCloseAction.minimizeToTray);
      expect(choice.remember, isTrue);

      // Mobile layout hides PC-only shortcut & tray tiles while still showing user avatar
      tester.view.physicalSize = const Size(390, 844);
      await _pumpAsyncCycles(tester, cycles: 1);
      expect(find.byKey(const Key('open_shortcut_settings_tile')), findsNothing);
      expect(find.byKey(const Key('desktop_close_behavior_tile')), findsNothing);
      expect(find.byKey(const Key('account_profile_avatar')), findsOneWidget);

      // Flush flutter_cache_manager's 10s cleanup timer cleanly before test teardown
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 11));
    });

    testWidgets(
        'PC MangaEditorScreen deletes marker on right-click (confirm when non-empty, instant when empty) and slides/hides punctuation bar',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      SharedPreferences.setMockInitialValues({
        'moeflow.server_origin': 'http://172.29.133.24',
        'moeflow.server_api_base': 'http://172.29.133.24/api',
        'moeflow.auth_token': 'fake_valid_jwt',
      });
      final prefs = await SharedPreferences.getInstance();
      final adapter = _FakeMoeflowAdapter(sourceCount: 2, secondSourceEmpty: true);
      final dio = Dio()
        ..transformer = SyncTransformer()
        ..httpClientAdapter = adapter;
      final api = MoeflowApiClient(
        serverConfig: ServerUrlConfig.parse('http://172.29.133.24'),
        token: 'fake_valid_jwt',
        dio: dio,
      );
      final controller = MoeflowAppController(prefs: prefs, apiClientOverride: api);
      await tester.runAsync(() => controller.bootstrap());

      final project = MoeflowProject.fromJson({
        'id': 'p_1',
        'name': 'PC Editor v1.0.5 Test',
        'status': 0,
        'with_proofread': true,
        'role': {
          'id': 'r_1',
          'name': '管理员',
          'level': 400,
          'system': true,
          'system_code': 'admin',
          'permissions': [
            {'id': 1080, 'name': '添加标号'},
            {'id': 1090, 'name': '移动标号'},
            {'id': 1100, 'name': '删除标号'},
            {'id': 1110, 'name': '添加翻译'},
          ],
        },
      });
      final target = MoeflowTarget.fromJson({
        'id': 'tgt_1',
        'language': {
          'id': 'lang_zh',
          'code': 'zh-CN',
          'en_name': 'Simplified Chinese',
          'lo_name': '简体中文',
          'i18n_name': '简体中文',
        },
      });
      final file = MoeflowFile.fromJson({'id': 'f_1', 'name': '001.png', 'type': 2, 'url': ''});

      await tester.pumpWidget(
        MoeflowScope(
          controller: controller,
          child: MaterialApp(
            locale: controller.flutterLocale,
            supportedLocales: const [
              Locale('zh', 'CN'),
              Locale('en', 'US'),
            ],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            theme: buildMoeflowTheme(
              palette: controller.palette,
              brightness: Brightness.light,
            ),
            home: MangaEditorScreen(
              project: project,
              target: target,
              initialFile: file,
              projectImages: [file],
            ),
          ),
        ),
      );
      await _pumpAsyncCycles(tester);

      // Quick punctuation bar slides smoothly on PC (buttons & mouse drag) and can be hidden/shown
      final punctList = find.byKey(const Key('pc_quick_punct_listview'));
      expect(punctList, findsOneWidget);
      final punctCtrl = tester.widget<ListView>(punctList).controller!;
      expect(punctCtrl.position.maxScrollExtent, greaterThan(0));
      final scrollPosBefore = punctCtrl.offset;
      await tester.tap(find.byKey(const Key('pc_quick_punct_next_btn')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(punctCtrl.offset, greaterThan(scrollPosBefore));

      // Mouse drag should also slide the PC quick punctuation bar
      final beforeDrag = punctCtrl.offset;
      await tester.drag(punctList, const Offset(-80, 0));
      await tester.pump();
      expect(punctCtrl.offset, greaterThan(beforeDrag));

      await tester.tap(find.byKey(const Key('pc_toggle_quick_punct_btn')));
      await _pumpAsyncCycles(tester, cycles: 1);
      expect(controller.showQuickPunctuation, isFalse);
      expect(find.byKey(const Key('pc_quick_punct_listview')), findsNothing);

      await tester.tap(find.byKey(const Key('pc_toggle_quick_punct_btn')));
      await _pumpAsyncCycles(tester, cycles: 1);
      expect(controller.showQuickPunctuation, isTrue);
      expect(find.byKey(const Key('pc_quick_punct_listview')), findsOneWidget);

      // Right-click empty marker #2 deletes immediately with NO dialog
      final marker2Pos = tester.getCenter(find.text('2').first);
      await tester.tapAt(marker2Pos, buttons: kSecondaryMouseButton);
      await _pumpAsyncCycles(tester, cycles: 2);
      expect(find.text('删除标号？'), findsNothing);
      expect(adapter.deletedSourceIds, ['s_2']);

      // Right-click marker #1 (has translation context) asks confirm dialog before deleting
      final marker1Pos = tester.getCenter(find.text('1').first);
      await tester.tapAt(marker1Pos, buttons: kSecondaryMouseButton);
      await _pumpAsyncCycles(tester, cycles: 1);
      expect(find.text('删除标号？'), findsOneWidget);
      await tester.tap(find.text('删除'));
      await _pumpAsyncCycles(tester, cycles: 2);
      expect(adapter.deletedSourceIds, ['s_2', 's_1']);
    });

    test('MoeflowImageCacheManager and DioFileService honor HTTP proxy for external imgstore/OSS/R2 URLs',
        () async {
      SharedPreferences.setMockInitialValues({
        'moeflow.http_proxy': 'http://proxy.local:7890',
      });
      final prefs = await SharedPreferences.getInstance();
      final controller = MoeflowAppController(prefs: prefs);
      expect(MoeflowImageCacheManager.instance.httpProxy.isEnabled, isTrue);
      expect(
        MoeflowImageCacheManager.instance.httpProxy.findProxyDirective,
        'PROXY proxy.local:7890',
      );

      // Runtime proxy change must propagate immediately to image cache manager
      await controller.setHttpProxy('127.0.0.1:8888');
      expect(
        MoeflowImageCacheManager.instance.httpProxy.findProxyDirective,
        'PROXY 127.0.0.1:8888',
      );
      await controller.setHttpProxy('');
      expect(MoeflowImageCacheManager.instance.httpProxy.isEnabled, isFalse);

      // Verify MoeflowDioFileService fetches external storage URLs (imgstore/R2/OSS) with headers
      final requestedUrls = <String>[];
      final fakeDio = Dio()
        ..httpClientAdapter = _ExternalImageTestAdapter(requestedUrls);
      final fileService = MoeflowDioFileService(dio: fakeDio);
      final resp = await fileService.get('https://imgstore.example.com/bucket/page01');
      expect(requestedUrls, ['https://imgstore.example.com/bucket/page01']);
      expect(resp.statusCode, 200);
      expect(resp.fileExtension, '.webp');
      expect(resp.contentLength, 4);
    });

    testWidgets(
        'PC ProjectFilesPane shows inline upload progress bar and uploads clipboard image on Ctrl+V',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      // 1x1 PNG bytes
      final pngBytes = base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
      );

      const pasteChannel = MethodChannel('pasteboard');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(pasteChannel, (call) async {
        if (call.method == 'files') return <String>[];
        if (call.method == 'image') {
          if (Platform.isWindows) {
            final tmp = File(
              '${Directory.systemTemp.path}\\moeflow_test_clip_${DateTime.now().microsecondsSinceEpoch}.png',
            );
            tmp.writeAsBytesSync(pngBytes);
            return tmp.path;
          }
          return pngBytes;
        }
        return null;
      });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(pasteChannel, null);
      });

      final uploadGate = Completer<void>();
      SharedPreferences.setMockInitialValues({
        'moeflow.server_origin': 'http://172.29.133.24',
        'moeflow.server_api_base': 'http://172.29.133.24/api',
        'moeflow.auth_token': 'fake_valid_jwt',
      });
      final prefs = await SharedPreferences.getInstance();
      final adapter = _FakeMoeflowAdapter(uploadGate: uploadGate);
      final dio = Dio()
        ..transformer = SyncTransformer()
        ..httpClientAdapter = adapter;
      final api = MoeflowApiClient(
        serverConfig: ServerUrlConfig.parse('http://172.29.133.24'),
        token: 'fake_valid_jwt',
        dio: dio,
      );
      final controller = MoeflowAppController(prefs: prefs, apiClientOverride: api);
      await tester.runAsync(() => controller.bootstrap());

      await tester.pumpWidget(
        MoeflowScope(
          controller: controller,
          child: MaterialApp(
            locale: controller.flutterLocale,
            supportedLocales: const [
              Locale('zh', 'CN'),
              Locale('en', 'US'),
            ],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            theme: buildMoeflowTheme(
              palette: controller.palette,
              brightness: Brightness.light,
            ),
            home: const ProjectDetailScreen(projectId: 'p_1'),
          ),
        ),
      );
      await _pumpAsyncCycles(tester);

      // Ctrl+V when search TextField is focused must NOT trigger image upload
      await tester.tap(find.byType(TextField).first);
      await tester.pump();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyV);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await _pumpAsyncCycles(tester, cycles: 1);
      expect(find.byKey(const Key('upload_progress_banner')), findsNothing);

      // Move focus out of TextField; pressing Ctrl+V directly starts clipboard image upload with progress bar
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pump();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyV);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await _pumpAsyncCycles(tester, cycles: 6);

      expect(find.byKey(const Key('upload_progress_banner')), findsOneWidget);
      expect(find.byKey(const Key('upload_progress_bar')), findsOneWidget);
      expect(find.byKey(const Key('upload_progress_percent')), findsOneWidget);

      uploadGate.complete();
      await _pumpAsyncCycles(tester, cycles: 3);

      expect(adapter.uploadedFileNames, hasLength(1));
      expect(adapter.uploadedFileNames.single, startsWith('paste_'));
      expect(adapter.uploadedFileNames.single, endsWith('.png'));
      expect(find.byKey(const Key('upload_progress_banner')), findsNothing);
    });

    test('PcAgentTranslator runs codex exec, dsh ACP, and agy-acp stdio workflows cleanly',
        () async {
      // 1. LlmPresetConfig persistence for PC agent backends
      const cfgCodex = LlmPresetConfig(
        provider: 'Codex',
        model: '',
        baseUrl: '',
        backend: AiTranslateBackend.codexCli,
        cliCommand: 'codex',
      );
      expect(cfgCodex.isLocalAgent, isTrue);
      expect(cfgCodex.isConfigured, isTrue);
      final roundTrip = LlmPresetConfig.fromJson(cfgCodex.toJson());
      expect(roundTrip.backend, AiTranslateBackend.codexCli);
      expect(roundTrip.cliCommand, 'codex');

      // 2. Resilient JSON extraction (with think tags + markdown fence)
      final parsed = PcAgentTranslator.extractStructuredJson(
        '<think>analyzing bubble</think>\n```json\n{"texts":[{"rank":1,"translated":"早上好"}]}\n```',
      );
      expect((parsed['texts'] as List).first['translated'], '早上好');

      final samplePng = base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
      );

      // 3. Codex CLI runner test using fake Process
      List<String>? codexArgs;
      final codexRunner = PcAgentTranslator(
        processStarter: (exe, args, {workingDirectory, runInShell = false}) async {
          codexArgs = args;
          final outIdx = args.indexOf('--output-last-message');
          expect(outIdx, greaterThan(0));
          final outPath = args[outIdx + 1];
          return _FakeCliProcess(
            onStdinClosed: (stdinText) async {
              expect(stdinText, contains('JSON Schema'));
              await File(outPath).writeAsString(
                jsonEncode({
                  'imageW': 800,
                  'imageH': 1200,
                  'texts': [
                    {
                      'rank': 1,
                      'left': 100,
                      'top': 200,
                      'width': 80,
                      'height': 40,
                      'text': '先生',
                      'translated': '老师',
                    },
                  ],
                }),
              );
            },
          );
        },
      );

      final tempCliDir = Directory.systemTemp.createTempSync('moeflow_fake_cli_');
      final fakeCliExe = File('${tempCliDir.path}${Platform.pathSeparator}moeflow_fake_cli.exe')
        ..writeAsBytesSync(const [0]);
      addTearDown(() {
        if (tempCliDir.existsSync()) tempCliDir.deleteSync(recursive: true);
      });

      final codexRes = await codexRunner.invokeVisionAgent(
        llmConfig: LlmPresetConfig(
          provider: 'Codex',
          model: 'gpt-5',
          baseUrl: '',
          backend: AiTranslateBackend.codexCli,
          cliCommand: fakeCliExe.path,
        ),
        systemPrompt: 'sys',
        userText: 'translate',
        imageBytes: samplePng,
        mimeType: 'image/png',
        imageWidth: 800,
        imageHeight: 1200,
        parametersSchema: {'type': 'object'},
      );
      expect(codexArgs, containsAll(['exec', '--skip-git-repo-check', '-m', 'gpt-5', '-']));
      expect((codexRes['texts'] as List).single['translated'], '老师');

      // Verify full AiTranslateService.translateSingleFile pipeline over local CLI backend
      final fakeApiDio = Dio()
        ..transformer = SyncTransformer()
        ..httpClientAdapter = _FakeMoeflowAdapter(userAvatar: null);
      // Use GET /v1/files/f_1/content -> mock bytes via tiny wrapper
      final aiAdapter = _FakeAiImageBytesAdapter();
      final aiApiDio = Dio()
        ..transformer = SyncTransformer()
        ..httpClientAdapter = aiAdapter;
      final aiApi = MoeflowApiClient(
        serverConfig: ServerUrlConfig.parse('http://172.29.133.24'),
        token: 'fake_valid_jwt',
        dio: aiApiDio,
      );
      final aiSvc = AiTranslateService(
        dio: fakeApiDio,
        pcAgentTranslator: codexRunner,
      );
      final outcome = await aiSvc.translateSingleFile(
        apiClient: aiApi,
        file: MoeflowFile.fromJson({'id': 'f_ai', 'name': 'p1.png', 'type': 2, 'source_count': 0}),
        target: MoeflowTarget.fromJson({
          'id': 'tgt_1',
          'language': {
            'id': 'lang_zh',
            'code': 'zh-CN',
            'en_name': 'Simplified Chinese',
            'lo_name': '简体中文',
            'i18n_name': '简体中文',
          },
        }),
        llmConfig: LlmPresetConfig(
          provider: 'Codex',
          model: 'gpt-5',
          baseUrl: '',
          backend: AiTranslateBackend.codexCli,
          cliCommand: fakeCliExe.path,
        ),
        mode: AiTranslateMode.all,
        currentUserName: 'Tester',
        isZh: true,
      );
      expect(outcome.succeeded, isTrue);
      expect(outcome.count, 1);
      expect(aiAdapter.createdSources, hasLength(1));
      expect(aiAdapter.savedTranslations, ['老师']);

      // 4. AGY-ACP & DSH JSON-RPC 2.0 ACP runner test (initialize -> session/new -> request_permission -> session/prompt)
      List<String>? acpArgs;
      bool sawImageBlock = false;
      bool sawPermissionReply = false;
      final acpRunner = PcAgentTranslator(
        processStarter: (exe, args, {workingDirectory, runInShell = false}) async {
          acpArgs = args;
          return _FakeAcpProcess(
            onClientLine: (msg, emitServerJson) async {
              final method = msg['method'];
              final id = msg['id'];
              if (method == 'initialize') {
                emitServerJson({
                  'jsonrpc': '2.0',
                  'id': id,
                  'result': {
                    'protocolVersion': 1,
                    'agentCapabilities': {
                      'promptCapabilities': {'image': true},
                    },
                  },
                });
              } else if (method == 'session/new') {
                emitServerJson({
                  'jsonrpc': '2.0',
                  'id': id,
                  'result': {'sessionId': 'sess_test_1'},
                });
              } else if (method == 'session/prompt') {
                final promptList = (msg['params'] as Map)['prompt'] as List;
                sawImageBlock = promptList.any((b) => b is Map && b['type'] == 'image');
                // Server sends permission request mid-turn; client must auto-approve
                emitServerJson({
                  'jsonrpc': '2.0',
                  'id': 99,
                  'method': 'session/request_permission',
                  'params': {
                    'options': [
                      {'optionId': 'allow_once', 'kind': 'allow_once'},
                    ],
                  },
                });
                await Future<void>.delayed(const Duration(milliseconds: 20));
                emitServerJson({
                  'jsonrpc': '2.0',
                  'method': 'session/update',
                  'params': {
                    'update': {
                      'sessionUpdate': 'agent_message_chunk',
                      'content': {
                        'type': 'text',
                        'text': '{"texts":[{"rank":1,"translated":"早安，老师"}]}',
                      },
                    },
                  },
                });
                emitServerJson({
                  'jsonrpc': '2.0',
                  'id': id,
                  'result': {'stopReason': 'end_turn'},
                });
              } else if (id == 99 && msg['result'] is Map) {
                final outcome = ((msg['result'] as Map)['outcome'] as Map)['optionId'];
                sawPermissionReply = outcome == 'allow_once';
              }
            },
          );
        },
      );

      final agyRes = await acpRunner.invokeVisionAgent(
        llmConfig: LlmPresetConfig(
          provider: 'AGY-ACP',
          model: '',
          baseUrl: '',
          backend: AiTranslateBackend.agyAcp,
          cliCommand: fakeCliExe.path,
        ),
        systemPrompt: 'sys',
        userText: 'translate',
        imageBytes: samplePng,
        mimeType: 'image/png',
        parametersSchema: {'type': 'object'},
      );
      expect(acpArgs, containsAll(['acp', '--stdio', '--dangerously-skip-permissions']));
      expect(sawImageBlock, isTrue);
      expect(sawPermissionReply, isTrue);
      expect((agyRes['texts'] as List).single['translated'], '早安，老师');

      // DSH auto-uses `--profile acp` when executable is named `dsh`
      final fakeDshExe = File('${tempCliDir.path}${Platform.pathSeparator}dsh.exe')
        ..writeAsBytesSync(const [0]);
      await acpRunner.invokeVisionAgent(
        llmConfig: LlmPresetConfig(
          provider: 'DSH',
          model: '',
          baseUrl: '',
          backend: AiTranslateBackend.dshCli,
          cliCommand: fakeDshExe.path,
        ),
        systemPrompt: 'sys',
        userText: 'translate',
        imageBytes: samplePng,
        mimeType: 'image/png',
        parametersSchema: {'type': 'object'},
      );
      expect(acpArgs, ['--profile', 'acp']);
    });

    testWidgets('AiTranslateSheet exposes Codex/DSH/AGY-ACP only on PC and hides them on mobile',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      SharedPreferences.setMockInitialValues({
        'moeflow.server_origin': 'http://172.29.133.24',
        'moeflow.server_api_base': 'http://172.29.133.24/api',
        'moeflow.auth_token': 'fake_valid_jwt',
      });
      final prefs = await SharedPreferences.getInstance();
      final dio = Dio()
        ..transformer = SyncTransformer()
        ..httpClientAdapter = _FakeMoeflowAdapter();
      final api = MoeflowApiClient(
        serverConfig: ServerUrlConfig.parse('http://172.29.133.24'),
        token: 'fake_valid_jwt',
        dio: dio,
      );
      final controller = MoeflowAppController(prefs: prefs, apiClientOverride: api);
      await tester.runAsync(() => controller.bootstrap());

      final target = MoeflowTarget.fromJson({
        'id': 'tgt_1',
        'language': {
          'id': 'lang_zh',
          'code': 'zh-CN',
          'en_name': 'Simplified Chinese',
          'lo_name': '简体中文',
          'i18n_name': '简体中文',
        },
      });
      final file = MoeflowFile.fromJson({'id': 'f_1', 'name': '001.png', 'type': 2, 'url': ''});

      await tester.pumpWidget(
        MoeflowScope(
          controller: controller,
          child: MaterialApp(
            locale: controller.flutterLocale,
            supportedLocales: const [Locale('zh', 'CN'), Locale('en', 'US')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            theme: buildMoeflowTheme(
              palette: controller.palette,
              brightness: Brightness.light,
            ),
            home: Scaffold(
              body: AiTranslateSheet(files: [file], target: target),
            ),
          ),
        ),
      );
      await _pumpAsyncCycles(tester, cycles: 2);

      // PC shows OpenAI API, Codex, DSH, and AGY-ACP engines
      expect(find.byKey(const Key('ai_backend_openaiApi')), findsOneWidget);
      expect(find.byKey(const Key('ai_backend_codexCli')), findsOneWidget);
      expect(find.byKey(const Key('ai_backend_dshCli')), findsOneWidget);
      expect(find.byKey(const Key('ai_backend_agyAcp')), findsOneWidget);

      await tester.tap(find.byKey(const Key('ai_backend_agyAcp')));
      await _pumpAsyncCycles(tester, cycles: 2);
      expect(find.byKey(const Key('pc_agent_status_banner')), findsOneWidget);
      expect(find.byKey(const Key('ai_cli_command_input')), findsOneWidget);
      expect(find.text('OpenAI-Compatible Base URL'), findsNothing);

      // Mobile viewport keeps Android/portrait UI completely free of PC CLI/ACP controls
      tester.view.physicalSize = const Size(390, 844);
      await _pumpAsyncCycles(tester, cycles: 1);
      expect(find.byKey(const Key('ai_backend_codexCli')), findsNothing);
      expect(find.byKey(const Key('ai_backend_dshCli')), findsNothing);
      expect(find.byKey(const Key('ai_backend_agyAcp')), findsNothing);
      expect(find.byKey(const Key('ai_cli_command_input')), findsNothing);
      expect(find.text('OpenAI-Compatible Base URL'), findsOneWidget);
    });

    testWidgets(
        'Multi-project workspace routes DropTarget and Ctrl+V strictly to active tab, project, and route',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final pngBytes = base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
      );
      final tempClipDir = Directory.systemTemp.createTempSync('moeflow_clip_');
      addTearDown(() {
        if (tempClipDir.existsSync()) tempClipDir.deleteSync(recursive: true);
      });
      var clipSeq = 0;

      const pasteChannel = MethodChannel('pasteboard');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(pasteChannel, (call) async {
        if (call.method == 'files') return <String>[];
        if (call.method == 'image') {
          if (Platform.isWindows) {
            final tmp = File(
              '${tempClipDir.path}${Platform.pathSeparator}clip_${++clipSeq}.png',
            )..writeAsBytesSync(pngBytes);
            return tmp.path;
          }
          return pngBytes;
        }
        return null;
      });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(pasteChannel, null);
      });

      SharedPreferences.setMockInitialValues({
        'moeflow.server_origin': 'http://172.29.133.24',
        'moeflow.server_api_base': 'http://172.29.133.24/api',
        'moeflow.auth_token': 'fake_valid_jwt',
      });
      final prefs = await SharedPreferences.getInstance();
      final adapter = _FakeMultiProjectUploadAdapter();
      final dio = Dio()
        ..transformer = SyncTransformer()
        ..httpClientAdapter = adapter;
      final api = MoeflowApiClient(
        serverConfig: ServerUrlConfig.parse('http://172.29.133.24'),
        token: 'fake_valid_jwt',
        dio: dio,
      );
      final controller = MoeflowAppController(prefs: prefs, apiClientOverride: api);
      await tester.runAsync(() => controller.bootstrap());

      final navKey = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MoeflowScope(
          controller: controller,
          child: MaterialApp(
            navigatorKey: navKey,
            locale: controller.flutterLocale,
            supportedLocales: const [Locale('zh', 'CN'), Locale('en', 'US')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            theme: buildMoeflowTheme(
              palette: controller.palette,
              brightness: Brightness.light,
            ),
            home: const WorkspaceShell(),
          ),
        ),
      );
      await _pumpAsyncCycles(tester, cycles: 5);

      List<DropTarget> allDrops() =>
          tester.widgetList<DropTarget>(find.byType(DropTarget, skipOffstage: false)).toList();

      DropTarget dropForPane(String keyValue) => tester.widget<DropTarget>(
            find.descendant(
              of: find.byKey(ValueKey(keyValue), skipOffstage: false),
              matching: find.byType(DropTarget, skipOffstage: false),
              skipOffstage: false,
            ),
          );

      // Initially on MyProjectsTab (p_1 auto-selected); TeamsTab DropTarget must be disabled
      expect(dropForPane('my_project_files_p_1').enable, isTrue);
      expect(dropForPane('team_project_files_p_1').enable, isFalse);
      expect(allDrops().where((d) => d.enable).length, 1);

      // Switch to TeamsTab and select p_2
      await tester.tap(
        find.descendant(
          of: find.byType(NavigationRail),
          matching: find.text('团队'),
        ),
      );
      await _pumpAsyncCycles(tester, cycles: 4);
      await tester.tap(
        find.descendant(
          of: find.byType(TeamsTab),
          matching: find.text('Second Project'),
        ),
      );
      await _pumpAsyncCycles(tester, cycles: 4);

      expect(dropForPane('my_project_files_p_1').enable, isFalse);
      expect(dropForPane('team_project_files_p_2').enable, isTrue);
      expect(allDrops().where((d) => d.enable).length, 1);

      // Ctrl+V in TeamsTab must upload to p_2 ONLY (never hidden MyProjectsTab p_1)
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pump();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyV);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await _pumpAsyncCycles(tester, cycles: 5);
      expect(adapter.uploadedProjectIds, ['p_2']);

      // Switch back to MyProjectsTab and select p_2
      await tester.tap(
        find.descendant(
          of: find.byType(NavigationRail),
          matching: find.text('项目'),
        ),
      );
      await _pumpAsyncCycles(tester, cycles: 3);
      expect(dropForPane('team_project_files_p_2').enable, isFalse);
      expect(dropForPane('my_project_files_p_1').enable, isTrue);
      expect(allDrops().where((d) => d.enable).length, 1);

      await tester.tap(
        find.descendant(
          of: find.byType(MyProjectsTab),
          matching: find.text('Second Project'),
        ),
      );
      await _pumpAsyncCycles(tester, cycles: 4);
      expect(dropForPane('my_project_files_p_2').enable, isTrue);
      expect(dropForPane('team_project_files_p_2').enable, isFalse);
      expect(allDrops().where((d) => d.enable).length, 1);

      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pump();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyV);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await _pumpAsyncCycles(tester, cycles: 5);
      expect(adapter.uploadedProjectIds, ['p_2', 'p_2']);

      // Push a standalone ProjectDetailScreen(p_2) over WorkspaceShell
      navKey.currentState!.push(
        MaterialPageRoute<void>(
          builder: (_) => const ProjectDetailScreen(projectId: 'p_2'),
        ),
      );
      await _pumpAsyncCycles(tester, cycles: 4);

      expect(dropForPane('my_project_files_p_2').enable, isFalse);
      expect(dropForPane('team_project_files_p_2').enable, isFalse);
      expect(allDrops().where((d) => d.enable).length, 1);
      final pushedDrop = tester.widget<DropTarget>(
        find.descendant(
          of: find.byType(ProjectDetailScreen),
          matching: find.byType(DropTarget),
        ),
      );
      expect(pushedDrop.enable, isTrue);

      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pump();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyV);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await _pumpAsyncCycles(tester, cycles: 5);
      expect(adapter.uploadedProjectIds, ['p_2', 'p_2', 'p_2']);
    });
  });
}

class _FakeCliProcess implements Process {
  _FakeCliProcess({required this.onStdinClosed});

  final Future<void> Function(String stdinText) onStdinClosed;
  final StreamController<List<int>> _stdoutCtrl = StreamController<List<int>>();
  final StreamController<List<int>> _stderrCtrl = StreamController<List<int>>();
  final Completer<int> _exitCompleter = Completer<int>();
  late final IOSink _stdinSink = _FakeProcessSink(
    onClose: (text) async {
      await onStdinClosed(text);
      await _stdoutCtrl.close();
      await _stderrCtrl.close();
      if (!_exitCompleter.isCompleted) _exitCompleter.complete(0);
    },
  );

  @override
  Future<int> get exitCode => _exitCompleter.future;

  @override
  bool kill([ProcessSignal signal = ProcessSignal.sigterm]) {
    if (!_exitCompleter.isCompleted) _exitCompleter.complete(0);
    return true;
  }

  @override
  int get pid => 9999;

  @override
  Stream<List<int>> get stderr => _stderrCtrl.stream;

  @override
  IOSink get stdin => _stdinSink;

  @override
  Stream<List<int>> get stdout => _stdoutCtrl.stream;
}

class _FakeAcpProcess implements Process {
  _FakeAcpProcess({required this.onClientLine});

  final Future<void> Function(
    Map<String, dynamic> msg,
    void Function(Map<String, dynamic>) emitServerJson,
  ) onClientLine;

  final StreamController<List<int>> _stdoutCtrl = StreamController<List<int>>();
  final StreamController<List<int>> _stderrCtrl = StreamController<List<int>>();
  final Completer<int> _exitCompleter = Completer<int>();

  void _emitServer(Map<String, dynamic> payload) {
    if (!_stdoutCtrl.isClosed) {
      _stdoutCtrl.add(utf8.encode('${jsonEncode(payload)}\n'));
    }
  }

  late final IOSink _stdinSink = _FakeProcessSink(
    onLine: (line) {
      if (line.trim().isEmpty) return;
      final decoded = Map<String, dynamic>.from(jsonDecode(line) as Map);
      onClientLine(decoded, _emitServer);
    },
    onClose: (_) async {
      if (!_stdoutCtrl.isClosed) await _stdoutCtrl.close();
      if (!_stderrCtrl.isClosed) await _stderrCtrl.close();
      if (!_exitCompleter.isCompleted) _exitCompleter.complete(0);
    },
  );

  @override
  Future<int> get exitCode => _exitCompleter.future;

  @override
  bool kill([ProcessSignal signal = ProcessSignal.sigterm]) {
    if (!_exitCompleter.isCompleted) _exitCompleter.complete(0);
    return true;
  }

  @override
  int get pid => 9998;

  @override
  Stream<List<int>> get stderr => _stderrCtrl.stream;

  @override
  IOSink get stdin => _stdinSink;

  @override
  Stream<List<int>> get stdout => _stdoutCtrl.stream;
}

class _FakeProcessSink implements IOSink {
  _FakeProcessSink({this.onLine, this.onClose});

  final void Function(String line)? onLine;
  final Future<void> Function(String fullText)? onClose;
  final StringBuffer _buf = StringBuffer();
  final StringBuffer _lineBuf = StringBuffer();
  final Completer<void> _done = Completer<void>();

  @override
  Encoding encoding = utf8;

  @override
  void add(List<int> data) => write(encoding.decode(data));

  @override
  void addError(Object error, [StackTrace? stackTrace]) {}

  @override
  Future<void> addStream(Stream<List<int>> stream) async {
    await for (final chunk in stream) {
      add(chunk);
    }
  }

  @override
  Future<void> close() async {
    if (!_done.isCompleted) {
      await onClose?.call(_buf.toString());
      _done.complete();
    }
    return _done.future;
  }

  @override
  Future<void> get done => _done.future;

  @override
  Future<void> flush() async {}

  @override
  void write(Object? object) {
    final s = object?.toString() ?? '';
    _buf.write(s);
    if (onLine != null) {
      _lineBuf.write(s);
      var current = _lineBuf.toString();
      while (current.contains('\n')) {
        final idx = current.indexOf('\n');
        final line = current.substring(0, idx);
        current = current.substring(idx + 1);
        onLine!(line);
      }
      _lineBuf
        ..clear()
        ..write(current);
    }
  }

  @override
  void writeAll(Iterable<Object?> objects, [String separator = '']) =>
      write(objects.join(separator));

  @override
  void writeCharCode(int charCode) => write(String.fromCharCode(charCode));

  @override
  void writeln([Object? object = '']) => write('$object\n');
}

class _ExternalImageTestAdapter implements HttpClientAdapter {
  _ExternalImageTestAdapter(this.requestedUrls);

  final List<String> requestedUrls;

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requestedUrls.add(options.uri.toString());
    return ResponseBody.fromBytes(
      Uint8List.fromList([1, 2, 3, 4]),
      200,
      headers: {
        Headers.contentTypeHeader: ['image/webp'],
        Headers.contentLengthHeader: ['4'],
      },
    );
  }
}

class _FakeAiImageBytesAdapter implements HttpClientAdapter {
  final List<Map<String, dynamic>> createdSources = [];
  final List<String> savedTranslations = [];
  final Uint8List _png = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
  );

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final path = options.path;
    final jsonHeaders = {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    };
    if (path.endsWith('/v1/files/f_ai/content')) {
      return ResponseBody.fromBytes(
        _png,
        200,
        headers: {
          Headers.contentTypeHeader: ['image/png'],
        },
      );
    }
    if (path.endsWith('/v1/files/f_ai')) {
      return ResponseBody.fromString(
        jsonEncode({'id': 'f_ai', 'name': 'p1.png', 'type': 2, 'source_count': 0}),
        200,
        headers: jsonHeaders,
      );
    }
    if (path.endsWith('/v1/files/f_ai/sources') && options.method == 'POST') {
      final data = Map<String, dynamic>.from(options.data as Map);
      createdSources.add(data);
      return ResponseBody.fromString(
        jsonEncode({
          'id': 's_ai_1',
          'x': data['x'],
          'y': data['y'],
          'rank': data['rank'] ?? 1,
          'position_type': 1,
          'kind': 'text',
          'content': data['content'] ?? '',
          'translations': <dynamic>[],
        }),
        200,
        headers: jsonHeaders,
      );
    }
    if (path.endsWith('/v1/sources/s_ai_1/translations') && options.method == 'POST') {
      final data = Map<String, dynamic>.from(options.data as Map);
      savedTranslations.add(data['content']?.toString() ?? '');
      return ResponseBody.fromString(
        jsonEncode({
          'id': 'tr_ai_1',
          'source_id': 's_ai_1',
          'target_id': 'tgt_1',
          'content': data['content'] ?? '',
          'proofread_content': '',
          'selected': false,
        }),
        200,
        headers: jsonHeaders,
      );
    }
    return ResponseBody.fromString(
      jsonEncode({'file': {'id': 'f_ai', 'name': 'p1.png', 'type': 2}}),
      200,
      headers: jsonHeaders,
    );
  }
}

class _FakeMultiProjectUploadAdapter implements HttpClientAdapter {
  final List<String> uploadedProjectIds = [];

  Map<String, dynamic> _project(String id, String name) => {
        'id': id,
        'name': name,
        'intro': 'Test project $id',
        'status': 0,
        'archived': false,
        'with_proofread': true,
        'with_author': false,
        'source_count': 1,
        'translated_source_count': 0,
        'checked_source_count': 0,
        'typeset_file_count': 0,
        'image_file_count': 1,
        'role': {
          'id': 'role_admin',
          'name': '管理员',
          'level': 400,
          'system': true,
          'system_code': 'admin',
          'permissions': [
            {'id': 1, 'name': '访问'},
            {'id': 1020, 'name': '上传文件'},
          ],
        },
        'team': {'id': 't_1', 'name': 'Team Alpha'},
        'project_set': {'id': 'ps_1', 'name': 'Vol. 1', 'default': false},
      };

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final path = options.path;
    final headers = <String, List<String>>{
      Headers.contentTypeHeader: [Headers.jsonContentType],
    };
    final p1 = _project('p_1', 'First Project');
    final p2 = _project('p_2', 'Second Project');
    final projects = {'p_1': p1, 'p_2': p2};

    dynamic payload;
    if (path.endsWith('/v1/site/flavor')) {
      payload = {'flavor': 'irohamod', 'name': 'MoeFlow Test', 'version': '1.1.8'};
    } else if (path.endsWith('/v1/site/custom-messages')) {
      payload = {'zh-CN': {'site.name': '彩翻测试站'}};
    } else if (path.endsWith('/v1/languages')) {
      payload = [
        {'id': 'lang_ja', 'code': 'ja', 'en_name': 'Japanese', 'lo_name': '日语', 'i18n_name': '日语'},
        {'id': 'lang_zh', 'code': 'zh-CN', 'en_name': 'Simplified Chinese', 'lo_name': '简体中文', 'i18n_name': '简体中文'},
      ];
    } else if (path.endsWith('/v1/types/system-role')) {
      payload = [p1['role']];
    } else if (path.endsWith('/v1/user/info')) {
      payload = {
        'id': 'u_1',
        'name': 'Tester',
        'signature': '',
        'admin': false,
        'locale': {'id': 'auto'},
      };
    } else if (path.endsWith('/v1/user/notices')) {
      payload = <dynamic>[];
    } else if (path.endsWith('/v1/user/projects')) {
      headers['x-pagination-count'] = ['2'];
      headers['x-pagination-page'] = ['1'];
      headers['x-pagination-limit'] = ['50'];
      headers['x-pagination-page-count'] = ['1'];
      payload = [p1, p2];
    } else if (path.endsWith('/v1/user/teams')) {
      headers['x-pagination-count'] = ['1'];
      headers['x-pagination-page'] = ['1'];
      headers['x-pagination-limit'] = ['50'];
      headers['x-pagination-page-count'] = ['1'];
      payload = [
        {'id': 't_1', 'name': 'Team Alpha', 'intro': '', 'user_count': 2},
      ];
    } else if (path.endsWith('/v1/teams/t_1/project-sets')) {
      headers['x-pagination-count'] = ['1'];
      headers['x-pagination-page'] = ['1'];
      headers['x-pagination-limit'] = ['80'];
      headers['x-pagination-page-count'] = ['1'];
      payload = [
        {'id': 'ps_1', 'name': 'Vol. 1', 'default': false},
      ];
    } else if (path.endsWith('/v1/teams/t_1/projects')) {
      headers['x-pagination-count'] = ['2'];
      headers['x-pagination-page'] = ['1'];
      headers['x-pagination-limit'] = ['50'];
      headers['x-pagination-page-count'] = ['1'];
      payload = [p1, p2];
    } else {
      final projMatch = RegExp(r'/v1/projects/([^/]+)$').firstMatch(path);
      final targetsMatch = RegExp(r'/v1/projects/([^/]+)/targets$').firstMatch(path);
      final filesMatch = RegExp(r'/v1/projects/([^/]+)/files$').firstMatch(path);
      if (projMatch != null && projects.containsKey(projMatch.group(1))) {
        payload = projects[projMatch.group(1)];
      } else if (targetsMatch != null) {
        final pid = targetsMatch.group(1)!;
        payload = [
          {
            'id': 'tgt_$pid',
            'language': {
              'id': 'lang_zh',
              'code': 'zh-CN',
              'en_name': 'Simplified Chinese',
              'lo_name': '简体中文',
              'i18n_name': '简体中文',
            },
            'translated_source_count': 0,
            'checked_source_count': 0,
          },
        ];
      } else if (filesMatch != null && options.method == 'POST') {
        final pid = filesMatch.group(1)!;
        uploadedProjectIds.add(pid);
        var uploadedName = 'paste.png';
        final data = options.data;
        if (data is FormData && data.files.isNotEmpty) {
          uploadedName = data.files.first.value.filename ?? uploadedName;
        }
        payload = {
          'id': 'f_${pid}_${uploadedProjectIds.length}',
          'name': uploadedName,
          'save_name': uploadedName,
          'type': 2,
          'url': '',
          'cover_url': '',
          'file_not_exist_reason': 0,
          'source_count': 0,
          'translated_source_count': 0,
          'checked_source_count': 0,
        };
      } else if (filesMatch != null) {
        final pid = filesMatch.group(1)!;
        headers['x-pagination-count'] = ['1'];
        headers['x-pagination-page'] = ['1'];
        headers['x-pagination-limit'] = ['100'];
        headers['x-pagination-page-count'] = ['1'];
        payload = [
          {
            'id': 'f_$pid',
            'name': '${pid}_001.png',
            'save_name': '${pid}_001.png',
            'type': 2,
            'url': '',
            'cover_url': '',
            'file_not_exist_reason': 0,
            'source_count': 1,
            'translated_source_count': 0,
            'checked_source_count': 0,
          },
        ];
      } else {
        payload = <String, dynamic>{};
      }
    }

    return ResponseBody.fromString(jsonEncode(payload), 200, headers: headers);
  }
}
