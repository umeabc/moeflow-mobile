import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../i18n/moeflow_strings.dart';
import '../models/editor_shortcuts.dart';
import '../models/moeflow_models.dart';
import '../network/ai_translate_service.dart';
import '../network/http_proxy_config.dart';
import '../network/moeflow_api_client.dart';
import '../network/moeflow_image_cache.dart';
import '../network/server_url_normalizer.dart';
import '../theme/moeflow_palette.dart';

/// What clicking the PC window close button should do.
enum DesktopCloseBehavior {
  ask,
  minimizeToTray,
  exitApp,
}

extension DesktopCloseBehaviorExt on DesktopCloseBehavior {
  String get storageKey => switch (this) {
        DesktopCloseBehavior.ask => 'ask',
        DesktopCloseBehavior.minimizeToTray => 'minimize_to_tray',
        DesktopCloseBehavior.exitApp => 'exit_app',
      };

  static DesktopCloseBehavior fromStorageKey(String? raw) => switch (raw) {
        'minimize_to_tray' => DesktopCloseBehavior.minimizeToTray,
        'exit_app' => DesktopCloseBehavior.exitApp,
        _ => DesktopCloseBehavior.ask,
      };

  String label(bool isZh) => switch (this) {
        DesktopCloseBehavior.ask =>
          isZh ? '每次询问（最小化到托盘或关闭）' : 'Ask every time (Minimize to tray or close)',
        DesktopCloseBehavior.minimizeToTray =>
          isZh ? '最小化到系统托盘' : 'Minimize to system tray',
        DesktopCloseBehavior.exitApp => isZh ? '直接退出程序' : 'Exit application',
      };
}

/// Central application state & persistence controller for MoeFlow Mobile.
class MoeflowAppController extends ChangeNotifier {
  MoeflowAppController({
    required this._prefs,
    MoeflowApiClient? apiClientOverride,
    AiTranslateService? aiServiceOverride,
  }) : _aiService = aiServiceOverride ?? AiTranslateService() {
    _loadPersistedPreferences();
    HttpProxyManager.applyGlobalProxy(_httpProxy);
    MoeflowImageCacheManager.instance.updateHttpProxy(_httpProxy);
    _aiService.updateHttpProxy(_httpProxy);
    _apiClient = apiClientOverride ??
        MoeflowApiClient(
          serverConfig: _serverConfig,
          token: _token,
          localeCode: _localeCode,
          httpProxy: _httpProxy,
          onUnauthorized: handleSessionExpired,
        );
  }

  static const String _kServerOriginKey = 'moeflow.server_origin';
  static const String _kServerApiBaseKey = 'moeflow.server_api_base';
  static const String _kRecentServersKey = 'moeflow.recent_servers';
  static const String _kAuthTokenKey = 'moeflow.auth_token';
  static const String _kSiteFlavorKey = 'moeflow.site_flavor';
  static const String _kSiteNameKey = 'moeflow.site_name';
  static const String _kPaletteKey = 'moeflow.palette';
  static const String _kThemeModeKey = 'moeflow.theme_mode';
  static const String _kLocaleKey = 'moeflow.locale';
  static const String _kLlmConfKey = 'moeflow.llm_conf';
  static const String _kHttpProxyKey = 'moeflow.http_proxy';
  static const String _kEditorShortcutsKey = 'moeflow.editor_shortcuts';
  static const String _kShowQuickPunctuationKey = 'moeflow.show_quick_punctuation';
  static const String _kDesktopCloseBehaviorKey = 'moeflow.desktop_close_behavior';

  final SharedPreferences _prefs;
  late final MoeflowApiClient _apiClient;
  final AiTranslateService _aiService;

  ServerUrlConfig _serverConfig = ServerUrlConfig.empty;
  List<String> _recentServers = const [];
  String? _token;
  MoeflowPaletteId _palette = MoeflowPaletteId.classicPink;
  ThemeMode _themeMode = ThemeMode.system;
  String _localeCode = 'zh-CN';
  LlmPresetConfig? _savedLlmConfig;
  HttpProxyConfig _httpProxy = HttpProxyConfig.empty;
  EditorShortcutsConfig _editorShortcuts = EditorShortcutsConfig.defaults;
  bool _showQuickPunctuation = true;
  DesktopCloseBehavior _desktopCloseBehavior = DesktopCloseBehavior.ask;

  bool _initializing = false;
  MoeflowUser? _currentUser;
  SiteFlavorInfo? _siteFlavor;
  Map<String, String> _customMessages = const {};
  List<MoeflowLanguage> _languages = const [];
  List<MoeflowRole> _teamRoles = const [];
  List<MoeflowRole> _projectRoles = const [];
  List<MoeflowNotice> _notices = const [];

  MoeflowApiClient get api => _apiClient;
  AiTranslateService get aiService => _aiService;
  ServerUrlConfig get serverConfig => _serverConfig;
  List<String> get recentServers => _recentServers;
  MoeflowPaletteId get palette => _palette;
  ThemeMode get themeMode => _themeMode;
  String get localeCode => _localeCode;
  bool get isZh => _localeCode.toLowerCase().startsWith('zh');
  Locale get flutterLocale => isZh ? const Locale('zh', 'CN') : const Locale('en', 'US');
  MoeflowStrings get strings => MoeflowStrings(_localeCode, _customMessages);

  bool get isInitializing => _initializing;
  bool get isAuthenticated => _token != null && _token!.isNotEmpty && _currentUser != null;
  MoeflowUser? get currentUser => _currentUser;
  SiteFlavorInfo? get siteFlavor => _siteFlavor;
  bool get isIrohaMod => _siteFlavor == null || _siteFlavor!.isIrohaMod;
  bool get isOriginalMoeflow => _siteFlavor != null && !_siteFlavor!.isIrohaMod;
  Map<String, String> get customMessages => _customMessages;
  List<MoeflowLanguage> get languages => _languages;
  List<MoeflowRole> get teamRoles => _teamRoles;
  List<MoeflowRole> get projectRoles => _projectRoles;
  List<MoeflowNotice> get notices => _notices;
  int get unreadNoticeCount => _notices.where((n) => !n.read).length;
  LlmPresetConfig? get savedLlmConfig => _savedLlmConfig;
  HttpProxyConfig get httpProxy => _httpProxy;
  String get httpProxyRaw => _httpProxy.rawUrl;
  EditorShortcutsConfig get editorShortcuts => _editorShortcuts;
  bool get showQuickPunctuation => _showQuickPunctuation;
  DesktopCloseBehavior get desktopCloseBehavior => _desktopCloseBehavior;

  void _loadPersistedPreferences() {
    final savedOrigin = _prefs.getString(_kServerOriginKey);
    final savedApiBase = _prefs.getString(_kServerApiBaseKey);
    if (savedOrigin != null && savedOrigin.isNotEmpty && savedApiBase != null && savedApiBase.isNotEmpty) {
      _serverConfig = ServerUrlConfig(origin: savedOrigin, apiBaseUrl: savedApiBase);
    }

    final savedRecents = _prefs.getStringList(_kRecentServersKey);
    if (savedRecents != null && savedRecents.isNotEmpty) {
      _recentServers = savedRecents;
    }

    _token = _prefs.getString(_kAuthTokenKey);
    final savedFlavor = _prefs.getString(_kSiteFlavorKey);
    if (savedFlavor != null && savedFlavor.isNotEmpty) {
      _siteFlavor = SiteFlavorInfo(
        flavor: savedFlavor,
        name: _prefs.getString(_kSiteNameKey) ?? 'MoeFlow',
        version: '',
      );
    }

    final rawPalette = _prefs.getString(_kPaletteKey);
    _palette = MoeflowPaletteId.fromStorageKey(rawPalette);
    if (rawPalette != _palette.storageKey) {
      _prefs.setString(_kPaletteKey, _palette.storageKey);
    }

    final rawMode = _prefs.getString(_kThemeModeKey);
    _themeMode = switch (rawMode) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };

    final rawLocale = _prefs.getString(_kLocaleKey);
    if (rawLocale != null && rawLocale.isNotEmpty) {
      _localeCode = rawLocale;
    }

    final rawLlm = _prefs.getString(_kLlmConfKey);
    if (rawLlm != null && rawLlm.isNotEmpty) {
      try {
        _savedLlmConfig =
            LlmPresetConfig.fromJson(Map<String, dynamic>.from(jsonDecode(rawLlm) as Map));
      } catch (_) {}
    }

    final rawProxy = _prefs.getString(_kHttpProxyKey);
    if (rawProxy != null && rawProxy.trim().isNotEmpty) {
      try {
        _httpProxy = HttpProxyConfig.parse(rawProxy);
      } catch (_) {
        _httpProxy = HttpProxyConfig.empty;
      }
    }

    _editorShortcuts = EditorShortcutsConfig.decodeJson(
      _prefs.getString(_kEditorShortcutsKey),
    );
    _showQuickPunctuation = _prefs.getBool(_kShowQuickPunctuationKey) ?? true;
    _desktopCloseBehavior = DesktopCloseBehaviorExt.fromStorageKey(
      _prefs.getString(_kDesktopCloseBehaviorKey),
    );
  }

  /// Saves a server origin into persisted quick-access history.
  Future<void> saveRecentServer(String origin) async {
    final clean = origin.trim().replaceAll(RegExp(r'/+$'), '');
    if (clean.isEmpty) return;
    final updated = <String>[
      clean,
      ..._recentServers.where((u) => u != clean),
    ].take(6).toList();
    _recentServers = updated;
    await _prefs.setStringList(_kRecentServersKey, updated);
    notifyListeners();
  }

  /// Removes a saved quick-access server address from history.
  Future<void> removeRecentServer(String origin) async {
    _recentServers = _recentServers.where((u) => u != origin).toList();
    await _prefs.setStringList(_kRecentServersKey, _recentServers);
    notifyListeners();
  }

  /// Restores an existing saved session only; does NOT touch the network on fresh startup.
  Future<void> bootstrap() async {
    if (_token == null || _token!.isEmpty || !_serverConfig.isConfigured) {
      _initializing = false;
      notifyListeners();
      return;
    }

    _initializing = true;
    notifyListeners();
    try {
      _currentUser = await _apiClient.getCurrentUser();
      await _refreshSitePublicMetadata();
      await Future.wait([
        _loadMetadataCatalogs(),
        refreshNotices(),
      ]);
    } catch (_) {
      // Token invalid or server temporarily unreachable; fall back cleanly to login screen
      if (_currentUser == null) {
        _token = null;
        _apiClient.updateConnection(clearToken: true);
      }
    } finally {
      _initializing = false;
      notifyListeners();
    }
  }

  /// Applies a user-typed server URL immediately without running a probe request.
  void setServerUrlDraft(String rawUrl) {
    final trimmed = rawUrl.trim();
    if (trimmed.isEmpty) return;
    final parsed = ServerUrlConfig.parse(trimmed);
    if (parsed.origin == _serverConfig.origin && parsed.apiBaseUrl == _serverConfig.apiBaseUrl) {
      return;
    }
    _serverConfig = parsed;
    _apiClient.updateConnection(serverConfig: parsed);
    _prefs.setString(_kServerOriginKey, parsed.origin);
    _prefs.setString(_kServerApiBaseKey, parsed.apiBaseUrl);
  }

  Future<SiteFlavorInfo> connectToServer(String rawUrl) async {
    final (resolvedCfg, info) = await _apiClient.probeServer(rawUrl);
    _serverConfig = resolvedCfg;
    _siteFlavor = info;
    _apiClient.updateConnection(serverConfig: resolvedCfg);

    await _prefs.setString(_kServerOriginKey, resolvedCfg.origin);
    await _prefs.setString(_kServerApiBaseKey, resolvedCfg.apiBaseUrl);
    await _prefs.setString(_kSiteFlavorKey, info.flavor);
    await _prefs.setString(_kSiteNameKey, info.name);

    final updatedRecents = <String>[
      resolvedCfg.origin,
      ..._recentServers.where((u) => u != resolvedCfg.origin),
    ].take(6).toList();
    _recentServers = updatedRecents;
    await _prefs.setStringList(_kRecentServersKey, updatedRecents);

    await _refreshSitePublicMetadata();
    notifyListeners();
    return info;
  }

  Future<void> _refreshSitePublicMetadata() async {
    try {
      final detected = await _apiClient.detectSiteFlavor();
      _siteFlavor = detected;
      await _prefs.setString(_kSiteFlavorKey, detected.flavor);
      await _prefs.setString(_kSiteNameKey, detected.name);
    } catch (_) {}
    if (isIrohaMod) {
      try {
        _customMessages = await _apiClient.getCustomMessages(_localeCode);
      } catch (_) {}
    } else {
      _customMessages = const {};
    }
    try {
      _languages = await _apiClient.getLanguages();
    } catch (_) {}
  }

  Future<void> _loadMetadataCatalogs() async {
    try {
      final results = await Future.wait([
        _apiClient.getLanguages(),
        _apiClient.getSystemRoles('team'),
        _apiClient.getSystemRoles('project'),
      ]);
      if ((results[0] as List<MoeflowLanguage>).isNotEmpty) {
        _languages = results[0] as List<MoeflowLanguage>;
      }
      _teamRoles = results[1] as List<MoeflowRole>;
      _projectRoles = results[2] as List<MoeflowRole>;
    } catch (_) {}
  }

  Future<void> completeAuthentication(String token) async {
    _token = token;
    await _prefs.setString(_kAuthTokenKey, token);
    if (_serverConfig.isConfigured) {
      await saveRecentServer(_serverConfig.origin);
    }
    _apiClient.updateConnection(token: token);
    _currentUser = await _apiClient.getCurrentUser();
    await Future.wait([
      _loadMetadataCatalogs(),
      refreshNotices(),
    ]);
    notifyListeners();
  }

  Future<void> refreshCurrentUser() async {
    if (_token == null || _token!.isEmpty) return;
    _currentUser = await _apiClient.getCurrentUser();
    notifyListeners();
  }

  Future<void> refreshNotices() async {
    if (_token == null || _token!.isEmpty || !isIrohaMod) return;
    try {
      _notices = await _apiClient.getNotices();
      notifyListeners();
    } catch (_) {}
  }

  Future<void> markNoticesRead(List<String> ids) async {
    if (ids.isEmpty) return;
    await _apiClient.markNoticesRead(ids);
    final idSet = ids.toSet();
    _notices = _notices.map((n) => idSet.contains(n.id) ? n.copyWith(read: true) : n).toList();
    notifyListeners();
  }

  Future<void> logout() async {
    _token = null;
    _currentUser = null;
    _notices = const [];
    await _prefs.remove(_kAuthTokenKey);
    _apiClient.updateConnection(clearToken: true);
    notifyListeners();
  }

  void handleSessionExpired() {
    _token = null;
    _currentUser = null;
    _prefs.remove(_kAuthTokenKey);
    _apiClient.updateConnection(clearToken: true);
    notifyListeners();
  }

  void setPalette(MoeflowPaletteId next) {
    if (_palette == next) return;
    _palette = next;
    _prefs.setString(_kPaletteKey, next.storageKey);
    notifyListeners();
  }

  void setThemeMode(ThemeMode next) {
    if (_themeMode == next) return;
    _themeMode = next;
    final raw = switch (next) {
      ThemeMode.light => 'light',
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
    };
    _prefs.setString(_kThemeModeKey, raw);
    notifyListeners();
  }

  Future<void> setLocaleCode(String next) async {
    final normalized = next.toLowerCase().startsWith('zh') ? 'zh-CN' : 'en';
    if (_localeCode == normalized) return;
    _localeCode = normalized;
    await _prefs.setString(_kLocaleKey, normalized);
    _apiClient.updateConnection(localeCode: normalized);
    notifyListeners();
    try {
      _customMessages = await _apiClient.getCustomMessages(normalized);
      _languages = await _apiClient.getLanguages();
      notifyListeners();
    } catch (_) {}
  }

  Future<void> saveLlmConfig(LlmPresetConfig conf) async {
    _savedLlmConfig = conf;
    await _prefs.setString(_kLlmConfKey, jsonEncode(conf.toJson()));
    notifyListeners();
  }

  Future<void> setHttpProxy(String rawProxy) async {
    final parsed = HttpProxyConfig.parse(rawProxy);
    _httpProxy = parsed;
    if (parsed.isEnabled) {
      await _prefs.setString(_kHttpProxyKey, parsed.rawUrl);
    } else {
      await _prefs.remove(_kHttpProxyKey);
    }
    HttpProxyManager.applyGlobalProxy(parsed);
    MoeflowImageCacheManager.instance.updateHttpProxy(parsed);
    _aiService.updateHttpProxy(parsed);
    _apiClient.updateHttpProxy(parsed);
    notifyListeners();
  }

  Future<void> updateEditorShortcut(
    EditorShortcutAction action,
    EditorShortcutBinding binding,
  ) async {
    _editorShortcuts = _editorShortcuts.copyWithBinding(action, binding);
    await _prefs.setString(_kEditorShortcutsKey, _editorShortcuts.encodeJson());
    notifyListeners();
  }

  Future<void> resetEditorShortcuts() async {
    _editorShortcuts = EditorShortcutsConfig.defaults;
    await _prefs.remove(_kEditorShortcutsKey);
    notifyListeners();
  }

  Future<void> setShowQuickPunctuation(bool visible) async {
    if (_showQuickPunctuation == visible) return;
    _showQuickPunctuation = visible;
    await _prefs.setBool(_kShowQuickPunctuationKey, visible);
    notifyListeners();
  }

  Future<void> setDesktopCloseBehavior(DesktopCloseBehavior next) async {
    if (_desktopCloseBehavior == next) return;
    _desktopCloseBehavior = next;
    await _prefs.setString(_kDesktopCloseBehaviorKey, next.storageKey);
    notifyListeners();
  }
}

/// InheritedNotifier exposing [MoeflowAppController] across the widget tree.
class MoeflowScope extends InheritedNotifier<MoeflowAppController> {
  const MoeflowScope({
    super.key,
    required MoeflowAppController controller,
    required super.child,
  }) : super(notifier: controller);

  static MoeflowAppController of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<MoeflowScope>();
    assert(scope != null, 'MoeflowScope not found in widget tree');
    return scope!.notifier!;
  }

  static MoeflowAppController read(BuildContext context) {
    final element = context.getElementForInheritedWidgetOfExactType<MoeflowScope>();
    final scope = element?.widget as MoeflowScope?;
    assert(scope != null, 'MoeflowScope not found in widget tree');
    return scope!.notifier!;
  }
}
