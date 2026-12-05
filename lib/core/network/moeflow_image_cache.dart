import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';

import 'http_proxy_config.dart';

/// [FileService] backed by [Dio] so external image fetches (`imgstore`,
/// Aliyun OSS, Cloudflare R2, AWS S3, thumbnails, and avatars) share the exact
/// same live [HttpProxyConfig] routing as REST API requests and recreate their
/// HTTP adapter immediately whenever proxy settings change.
class MoeflowDioFileService extends FileService {
  MoeflowDioFileService({
    Dio? dio,
    this._httpProxy = HttpProxyConfig.empty,
  })  : _usesCustomDio = dio != null,
        _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 20),
                receiveTimeout: const Duration(seconds: 60),
                followRedirects: true,
                maxRedirects: 8,
                validateStatus: (_) => true,
              ),
            ) {
    if (!_usesCustomDio && _httpProxy.isEnabled) {
      HttpProxyConfig.configureDio(_dio, _httpProxy);
    }
  }

  final Dio _dio;
  final bool _usesCustomDio;
  HttpProxyConfig _httpProxy;

  HttpProxyConfig get httpProxy => _httpProxy;

  void updateHttpProxy(HttpProxyConfig config) {
    _httpProxy = config;
    if (_usesCustomDio) return;
    HttpProxyConfig.configureDio(_dio, config);
  }

  @override
  Future<FileServiceResponse> get(
    String url, {
    Map<String, String>? headers,
  }) async {
    final resp = await _dio.get<ResponseBody>(
      url,
      options: Options(
        headers: headers,
        responseType: ResponseType.stream,
        followRedirects: true,
        maxRedirects: 8,
        validateStatus: (_) => true,
      ),
    );
    return MoeflowDioFileResponse(resp, Uri.tryParse(url));
  }
}

class MoeflowDioFileResponse implements FileServiceResponse {
  MoeflowDioFileResponse(this._response, this._requestUri);

  final Response<ResponseBody> _response;
  final Uri? _requestUri;
  final DateTime _receivedAt = DateTime.now();

  @override
  Stream<List<int>> get content =>
      _response.data?.stream.map((chunk) => chunk as List<int>) ??
      const Stream<List<int>>.empty();

  @override
  int? get contentLength {
    final bodyLen = _response.data?.contentLength;
    if (bodyLen != null && bodyLen >= 0) return bodyLen;
    final header = _response.headers.value(HttpHeaders.contentLengthHeader);
    if (header == null) return null;
    final parsed = int.tryParse(header.trim());
    return (parsed != null && parsed >= 0) ? parsed : null;
  }

  @override
  int get statusCode => _response.statusCode ?? 500;

  @override
  String? get eTag => _response.headers.value(HttpHeaders.etagHeader);

  @override
  DateTime get validTill {
    var age = const Duration(days: 7);
    final cc = _response.headers.value(HttpHeaders.cacheControlHeader);
    if (cc != null) {
      for (final raw in cc.split(',')) {
        final token = raw.trim().toLowerCase();
        if (token == 'no-cache' || token == 'no-store') {
          age = Duration.zero;
        } else if (token.startsWith('max-age=')) {
          final secs = int.tryParse(token.substring('max-age='.length)) ?? 0;
          if (secs > 0) {
            age = Duration(seconds: secs);
          }
        }
      }
    }
    return _receivedAt.add(age);
  }

  @override
  String get fileExtension {
    final ct = (_response.headers.value(HttpHeaders.contentTypeHeader) ?? '')
        .split(';')
        .first
        .trim()
        .toLowerCase();
    final fromMime = switch (ct) {
      'image/png' => '.png',
      'image/jpeg' || 'image/jpg' => '.jpg',
      'image/webp' => '.webp',
      'image/gif' => '.gif',
      'image/bmp' => '.bmp',
      'image/avif' => '.avif',
      'image/svg+xml' => '.svg',
      'image/x-icon' || 'image/vnd.microsoft.icon' => '.ico',
      _ => '',
    };
    if (fromMime.isNotEmpty) return fromMime;

    final path = (_response.realUri.path.isNotEmpty
            ? _response.realUri.path
            : (_requestUri?.path ?? ''))
        .toLowerCase();
    final dot = path.lastIndexOf('.');
    if (dot >= 0 && dot < path.length - 1) {
      final ext = path.substring(dot);
      if (ext.length <= 6 && !ext.contains('/')) {
        return ext;
      }
    }
    return '.img';
  }
}

/// Application-wide [CacheManager] that always routes external storage fetches
/// (`imgstore`, OSS, R2, local storage) through the configured HTTP proxy.
class MoeflowImageCacheManager extends CacheManager with ImageCacheManager {
  MoeflowImageCacheManager._(this._fileService)
      : super(
          Config(
            cacheKey,
            fileService: _fileService,
          ),
        );

  static const String cacheKey = 'moeflowProxyCachedImageData';

  static final MoeflowDioFileService _sharedFileService = MoeflowDioFileService();
  static final MoeflowImageCacheManager instance =
      MoeflowImageCacheManager._(_sharedFileService);

  final MoeflowDioFileService _fileService;

  HttpProxyConfig get httpProxy => _fileService.httpProxy;

  void updateHttpProxy(HttpProxyConfig config) {
    _fileService.updateHttpProxy(config);
  }
}
