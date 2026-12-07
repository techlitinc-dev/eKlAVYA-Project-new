import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../config/app_config.dart';
import '../session/session_providers.dart';
import 'auth_interceptor.dart';

/// Bare Dio client without authentication interceptors.
/// Used exclusively for token refresh and unauthenticated pre-auth requests.
final refreshDioProvider = Provider<Dio>((ref) {
  final config = ref.watch(appConfigProvider);

  final dio = Dio(
    BaseOptions(
      baseUrl: config.baseUrl,
      connectTimeout: const Duration(seconds: 30),
      receiveTimeout: const Duration(seconds: 30),
      sendTimeout: const Duration(seconds: 30),
      headers: {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      },
    ),
  );

  // Release builds register NO HTTP logger per text.md §10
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

  final dio = Dio(
    BaseOptions(
      baseUrl: config.baseUrl,
      connectTimeout: const Duration(seconds: 30),
      receiveTimeout: const Duration(seconds: 30),
      sendTimeout: const Duration(seconds: 30),
      headers: {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      },
    ),
  );

  dio.interceptors.add(
    AuthInterceptor(
      sessionManager: sessionManager,
      refreshDio: refreshDio,
    ),
  );

  // Release builds register NO HTTP logger per text.md §10
  if (kDebugMode) {
    dio.interceptors.add(_createSanitizingLogInterceptor());
  }

  return dio;
});

/// Interceptor strictly restricted to method, path, status, and timing per text.md §10.
/// NEVER prints Authorization headers, cookies, credentials, request bodies, or response bodies.
InterceptorsWrapper _createSanitizingLogInterceptor() {
  const startKey = '_req_start_ms';

  return InterceptorsWrapper(
    onRequest: (options, handler) {
      if (kDebugMode) {
        options.extra[startKey] = DateTime.now().millisecondsSinceEpoch;
        debugPrint('[HTTP] --> ${options.method} ${options.uri.path}');
      }
      handler.next(options);
    },
    onResponse: (response, handler) {
      if (kDebugMode) {
        final startMs = response.requestOptions.extra[startKey] as int?;
        final elapsed = startMs != null ? '${DateTime.now().millisecondsSinceEpoch - startMs}ms' : '';
        debugPrint('[HTTP] <-- ${response.statusCode} ${response.requestOptions.method} ${response.requestOptions.uri.path} ($elapsed)');
      }
      handler.next(response);
    },
    onError: (err, handler) {
      if (kDebugMode) {
        final startMs = err.requestOptions.extra[startKey] as int?;
        final elapsed = startMs != null ? '${DateTime.now().millisecondsSinceEpoch - startMs}ms' : '';
        debugPrint('[HTTP] <-- ERROR ${err.response?.statusCode ?? 0} ${err.requestOptions.method} ${err.requestOptions.uri.path} ($elapsed)');
      }
      handler.next(err);
    },
  );
}
