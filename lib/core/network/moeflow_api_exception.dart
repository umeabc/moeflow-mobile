import 'package:dio/dio.dart';

/// Structured exception representing `moeflow-irohamod` REST API errors.
class MoeflowApiException implements Exception {
  const MoeflowApiException({
    required this.message,
    this.statusCode,
    this.code,
    this.errorType,
    this.fieldErrors = const {},
  });

  final String message;
  final int? statusCode;
  final int? code;
  final String? errorType;
  final Map<String, List<String>> fieldErrors;

  bool get isUnauthorized => statusCode == 401;
  bool get isDuplicateFile => code == 8008 || errorType == 'FileDuplicateError';
  bool get isSourceNotExist => code == 8005 || errorType == 'SourceNotExistError';
  bool get isNoPermission => code == 103 || errorType == 'NoPermissionError';

  factory MoeflowApiException.fromDioException(DioException err) {
    final status = err.response?.statusCode;
    final data = err.response?.data;

    if (data is Map) {
      final code = data['code'] is int ? data['code'] as int : int.tryParse('${data['code']}');
      final errorName = data['error']?.toString();
      final rawMsg = data['message'];

      if (rawMsg is Map) {
        final parsedFields = <String, List<String>>{};
        final parts = <String>[];
        rawMsg.forEach((key, value) {
          final k = key.toString();
          if (value is List) {
            final items = value.map((e) => e.toString()).toList();
            parsedFields[k] = items;
            if (items.isNotEmpty) {
              parts.add('$k: ${items.join(', ')}');
            }
          } else if (value != null) {
            parsedFields[k] = [value.toString()];
            parts.add('$k: $value');
          }
        });
        return MoeflowApiException(
          message: parts.isNotEmpty ? parts.join('\n') : (errorName ?? 'Validation error'),
          statusCode: status,
          code: code,
          errorType: errorName,
          fieldErrors: parsedFields,
        );
      }

      if (rawMsg != null && rawMsg.toString().trim().isNotEmpty) {
        return MoeflowApiException(
          message: rawMsg.toString(),
          statusCode: status,
          code: code,
          errorType: errorName,
        );
      }
    }

    if (err.type == DioExceptionType.connectionTimeout ||
        err.type == DioExceptionType.receiveTimeout ||
        err.type == DioExceptionType.sendTimeout) {
      return MoeflowApiException(
        message: 'Connection timed out. Please check your server URL or network.',
        statusCode: status,
      );
    }

    if (err.type == DioExceptionType.connectionError) {
      return MoeflowApiException(
        message: 'Cannot reach server. Verify URL and network access.',
        statusCode: status,
      );
    }

    return MoeflowApiException(
      message: err.message ?? 'Unexpected network error (HTTP ${status ?? 'unknown'})',
      statusCode: status,
    );
  }

  @override
  String toString() => message;
}
