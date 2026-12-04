import 'dart:io';

/// Parsed HTTP proxy configuration for network clients and cached image loading.
class HttpProxyConfig {
  const HttpProxyConfig({
    this.rawUrl = '',
    this.host = '',
    this.port = 0,
    this.username,
    this.password,
  });

  static const HttpProxyConfig empty = HttpProxyConfig();

  final String rawUrl;
  final String host;
  final int port;
  final String? username;
  final String? password;

  bool get isEnabled => host.isNotEmpty && port > 0;
  bool get hasCredentials => username != null && username!.isNotEmpty;

  /// Directive returned from [HttpClient.findProxy].
  String get findProxyDirective => isEnabled ? 'PROXY $host:$port' : 'DIRECT';

  /// Parses an HTTP proxy string such as `127.0.0.1:7890` or
  /// `http://user:pass@127.0.0.1:7890`. Blank strings disable the proxy.
  static HttpProxyConfig parse(String rawInput) {
    final trimmed = rawInput.trim();
    if (trimmed.isEmpty) {
      return empty;
    }
    final normalized = (trimmed.startsWith('http://') || trimmed.startsWith('https://'))
        ? trimmed
        : (trimmed.contains('://') ? trimmed : 'http://$trimmed');
    final uri = Uri.tryParse(normalized);
    if (uri == null ||
        (uri.scheme != 'http' && uri.scheme != 'https') ||
        uri.host.isEmpty ||
        !uri.hasPort ||
        uri.port <= 0 ||
        uri.port > 65535) {
      throw const FormatException(
        'Invalid HTTP proxy address (expected host:port or http://host:port).',
      );
    }

    String? username;
    String? password;
    if (uri.userInfo.isNotEmpty) {
      final sep = uri.userInfo.indexOf(':');
      if (sep >= 0) {
        username = Uri.decodeComponent(uri.userInfo.substring(0, sep));
        password = Uri.decodeComponent(uri.userInfo.substring(sep + 1));
      } else {
        username = Uri.decodeComponent(uri.userInfo);
      }
    }

    final cleanUri = Uri(
      scheme: uri.scheme,
      userInfo: uri.userInfo.isNotEmpty ? uri.userInfo : null,
      host: uri.host,
      port: uri.port,
    );

    return HttpProxyConfig(
      rawUrl: cleanUri.toString(),
      host: uri.host,
      port: uri.port,
      username: username,
      password: password,
    );
  }
}

/// Coordinates global `dart:io` [HttpOverrides] for auxiliary HTTP clients
/// (e.g., `CachedNetworkImage`, `AppUpdateService`, `AiTranslateService`)
/// without disturbing test bindings when proxy is disabled.
class HttpProxyManager {
  HttpProxyManager._();

  static HttpOverrides? _baseOverrides;
  static bool _installed = false;

  static void applyGlobalProxy(HttpProxyConfig config) {
    if (!config.isEnabled) {
      if (_installed) {
        HttpOverrides.global = _baseOverrides;
        _installed = false;
        _baseOverrides = null;
      }
      return;
    }

    if (!_installed) {
      _baseOverrides = HttpOverrides.current;
      _installed = true;
    }
    HttpOverrides.global = _MoeflowProxyHttpOverrides(config, _baseOverrides);
  }
}

class _MoeflowProxyHttpOverrides extends HttpOverrides {
  _MoeflowProxyHttpOverrides(this.proxyConfig, this.previous);

  final HttpProxyConfig proxyConfig;
  final HttpOverrides? previous;

  @override
  HttpClient createHttpClient(SecurityContext? context) {
    final client = previous != null
        ? previous!.createHttpClient(context)
        : super.createHttpClient(context);
    if (proxyConfig.isEnabled) {
      client.findProxy = (_) => proxyConfig.findProxyDirective;
      if (proxyConfig.hasCredentials) {
        client.addProxyCredentials(
          proxyConfig.host,
          proxyConfig.port,
          '',
          HttpClientBasicCredentials(
            proxyConfig.username!,
            proxyConfig.password ?? '',
          ),
        );
      }
    }
    return client;
  }
}
