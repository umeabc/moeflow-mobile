/// Normalizes self-hosted `moeflow-irohamod` server URLs.
///
/// In standard Nginx/Docker deployments:
/// - Web origin is `https://moeflow.example.com`
/// - Flask API root is proxied under `https://moeflow.example.com/api`
///   so `/v1/...` resolves to `https://moeflow.example.com/api/v1/...`.
/// - Direct local Flask dev server (`http://127.0.0.1:5000` or `:5000/`)
///   mounts `/v1/...` directly at root without `/api` unless behind a proxy.
///   Users can either enter `http://10.0.2.2:5000/direct` or we auto-detect
///   during server probe whether `/api/v1/site/flavor` or `/v1/site/flavor` responds!
class ServerUrlConfig {
  const ServerUrlConfig({
    required this.origin,
    required this.apiBaseUrl,
  });

  static const ServerUrlConfig empty = ServerUrlConfig(
    origin: '',
    apiBaseUrl: '',
  );

  bool get isConfigured => origin.isNotEmpty && apiBaseUrl.isNotEmpty;

  /// Clean server origin without trailing slash, e.g. `https://moeflow.example.com`.
  final String origin;

  /// Base URL used for `/v1/...` endpoints, e.g. `https://moeflow.example.com/api`
  /// or `http://10.0.2.2:5000` (direct Flask dev server).
  final String apiBaseUrl;

  /// Parses user input into a canonical [ServerUrlConfig].
  /// Defaults to `<origin>/api` unless `directApiRoot` is true.
  static ServerUrlConfig parse(String rawInput, {bool directApiRoot = false}) {
    var trimmed = rawInput.trim();
    if (trimmed.isEmpty) {
      throw const FormatException('Server URL cannot be empty.');
    }
    if (!trimmed.startsWith('http://') && !trimmed.startsWith('https://')) {
      trimmed = 'https://$trimmed';
    }
    final uri = Uri.parse(trimmed);
    if (uri.host.isEmpty) {
      throw const FormatException('Invalid server host.');
    }

    var path = uri.path.replaceAll(RegExp(r'/+$'), '');
    if (path.endsWith('/api/v1')) {
      path = path.substring(0, path.length - '/api/v1'.length);
    } else if (path.endsWith('/v1')) {
      path = path.substring(0, path.length - '/v1'.length);
      directApiRoot = true;
    } else if (path.endsWith('/api')) {
      path = path.substring(0, path.length - '/api'.length);
    }

    final originUri = Uri(
      scheme: uri.scheme,
      userInfo: uri.userInfo,
      host: uri.host,
      port: uri.hasPort ? uri.port : null,
      path: path,
    );
    final cleanOrigin = originUri.toString().replaceAll(RegExp(r'/+$'), '');
    final apiBase = directApiRoot ? cleanOrigin : '$cleanOrigin/api';
    return ServerUrlConfig(origin: cleanOrigin, apiBaseUrl: apiBase);
  }

  /// Resolves relative URLs returned by backend (e.g. `/api/v1/site/brand-asset/mascot`
  /// or `/storage/...`) against [origin] without duplicating `/api`.
  String resolveUrl(String? maybeRelative) {
    if (maybeRelative == null || maybeRelative.isEmpty) return '';
    if (maybeRelative == 'generating') return 'generating';
    if (maybeRelative.startsWith('http://') ||
        maybeRelative.startsWith('https://') ||
        maybeRelative.startsWith('data:')) {
      return maybeRelative;
    }
    if (maybeRelative.startsWith('/api/v1/') && apiBaseUrl == origin) {
      // Direct Flask mode without /api reverse proxy: strip leading /api
      return '$origin${maybeRelative.substring(4)}';
    }
    if (maybeRelative.startsWith('/')) {
      return '$origin$maybeRelative';
    }
    return '$origin/$maybeRelative';
  }

  String psScriptDownloadUrl(String kind) {
    return '$apiBaseUrl/v1/site/ps-scripts/$kind';
  }
}
