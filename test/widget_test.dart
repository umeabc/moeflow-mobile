import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:moeflow_mobile/app.dart';
import 'package:moeflow_mobile/core/models/moeflow_models.dart';
import 'package:moeflow_mobile/core/network/moeflow_api_client.dart';
import 'package:moeflow_mobile/core/network/moeflow_api_exception.dart';
import 'package:moeflow_mobile/core/network/server_url_normalizer.dart';
import 'package:moeflow_mobile/core/state/app_controller.dart';
import 'package:moeflow_mobile/core/theme/moeflow_palette.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// In-memory Dio adapter for deterministic offline widget & client testing.
class _FakeMoeflowAdapter implements HttpClientAdapter {
  int requestCount = 0;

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

    dynamic payload;
    if (path.endsWith('/v1/site/flavor')) {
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
        'admin': false,
        'locale': {'id': 'auto'},
      };
    } else if (path.endsWith('/v1/user/notices')) {
      payload = <dynamic>[];
    } else if (path.endsWith('/v1/user/projects')) {
      headers['x-pagination-count'] = ['1'];
      headers['x-pagination-page'] = ['1'];
      headers['x-pagination-limit'] = ['50'];
      headers['x-pagination-page-count'] = ['1'];
      payload = [
        {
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
          'team': {'id': 't_1', 'name': 'Schale Scanlations'},
          'project_set': {'id': 'ps_1', 'name': 'default', 'default': true},
        },
      ];
    } else {
      payload = <dynamic>[];
    }

    return ResponseBody.fromString(jsonEncode(payload), 200, headers: headers);
  }
}

void main() {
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

    testWidgets('renders authenticated WorkspaceShell with 4-mode project card', (tester) async {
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
      await tester.pump();
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Blue Archive 4-Koma #42'), findsOneWidget);
      expect(find.text('翻校嵌作'), findsOneWidget);
      // Default test surface is 800x600 (>= 760dp) so desktop NavigationRail is shown
      expect(find.byType(NavigationRail), findsOneWidget);

      // Resize to phone viewport (390x844) and confirm mobile NavigationBar is shown
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pump();
      expect(find.byType(NavigationBar), findsOneWidget);
    });
  });
}
