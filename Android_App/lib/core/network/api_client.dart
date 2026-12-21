import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../config/app_config.dart';
import '../logging/log_sanitizer.dart';
import '../session/session_providers.dart';
import 'auth_interceptor.dart';

/// Convenience helpers and constants for configuring HTTP requests.
abstract final class ApiClient {
  /// Default connection timeout across all HTTP clients.
  static const Duration connectTimeout = Duration(seconds: 30);

  /// Default receive timeout across all HTTP clients.
  static const Duration receiveTimeout = Duration(seconds: 60);

  /// Default send timeout across all HTTP clients.
  static const Duration sendTimeout = Duration(seconds: 30);

  /// Key used inside [RequestOptions.extra] to supply an idempotency key.
  static const String idempotencyExtraKey = 'idempotencyKey';

  /// HTTP header populated from [idempotencyExtraKey].
  static const String idempotencyHeader = 'Idempotency-Key';

  /// Returns [Options] carrying `extra: {'idempotencyKey': key}` while
  /// preserving any fields from [base].
  static Options idempotentOptions(String key, {Options? base}) {
    final mergedExtra = <String, dynamic>{
      ...?base?.extra,
      idempotencyExtraKey: key,
    };
    return (base ?? Options()).copyWith(extra: mergedExtra);
  }
}

BaseOptions _buildBaseOptions(AppConfig config) {
  return BaseOptions(
    baseUrl: config.baseUrl,
    connectTimeout: ApiClient.connectTimeout,
    receiveTimeout: ApiClient.receiveTimeout,
    sendTimeout: ApiClient.sendTimeout,
    headers: const {
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    },
  );
}

/// Bare Dio client without authentication interceptors.
/// Used exclusively for token refresh and unauthenticated retry/pre-auth calls.
final refreshDioProvider = Provider<Dio>((ref) {
  final config = ref.watch(appConfigProvider);
  final dio = Dio(_buildBaseOptions(config));

  if (kDebugMode) {
    dio.interceptors.add(_createSanitizingLogInterceptor());
  }

  return dio;
});

/// Configured Dio client with [AuthInterceptor] and sanitized debug logging.
final dioProvider = Provider<Dio>((ref) {
  final config = ref.watch(appConfigProvider);
  final sessionManager = ref.watch(sessionManagerProvider);
  final refreshDio = ref.watch(refreshDioProvider);

  final dio = Dio(_buildBaseOptions(config));

  dio.interceptors.add(
    AuthInterceptor(
      sessionManager: sessionManager,
      refreshDio: refreshDio,
    ),
  );

  // Release builds register NO HTTP logger.
  if (kDebugMode) {
    dio.interceptors.add(_createSanitizingLogInterceptor());
  }

  return dio;
});

/// Interceptor strictly restricted to method, path, status, and timing.
/// NEVER prints Authorization headers, cookies, credentials, or bodies.
InterceptorsWrapper _createSanitizingLogInterceptor() {
  const startKey = '_req_start_ms';

  return InterceptorsWrapper(
    onRequest: (options, handler) {
      if (kDebugMode) {
        options.extra[startKey] = DateTime.now().millisecondsSinceEpoch;
        final safePath = LogSanitizer.sanitizeString(options.uri.path);
        debugPrint('[HTTP] --> ${options.method} $safePath');
      }
      handler.next(options);
    },
    onResponse: (response, handler) {
      if (kDebugMode) {
        final startMs = response.requestOptions.extra[startKey] as int?;
        final elapsed = startMs != null
            ? '${DateTime.now().millisecondsSinceEpoch - startMs}ms'
            : '';
        final safePath =
            LogSanitizer.sanitizeString(response.requestOptions.uri.path);
        debugPrint(
          '[HTTP] <-- ${response.statusCode} ${response.requestOptions.method} $safePath ($elapsed)',
        );
      }
      handler.next(response);
    },
    onError: (err, handler) {
      if (kDebugMode) {
        final startMs = err.requestOptions.extra[startKey] as int?;
        final elapsed = startMs != null
            ? '${DateTime.now().millisecondsSinceEpoch - startMs}ms'
            : '';
        final safePath =
            LogSanitizer.sanitizeString(err.requestOptions.uri.path);
        debugPrint(
          '[HTTP] <-- ERROR ${err.response?.statusCode ?? 0} ${err.requestOptions.method} $safePath ($elapsed)',
        );
      }
      handler.next(err);
    },
  );
}
