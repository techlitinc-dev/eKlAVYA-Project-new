import 'dart:async';
import 'package:dio/dio.dart';
import '../session/session_events.dart';
import '../session/session_manager.dart';
import '../session/session_scope.dart';

/// Dio interceptor implementing Phase 04 text.md §5 & §9:
/// - Active-role Bearer token attachment on non-public endpoints
/// - Single-flight concurrent refresh per role
/// - Strict retry-once protection (no recursive refresh loops)
/// - Atomic token rotation persistence
/// - Role-scoped session expiration event on refresh failure
class AuthInterceptor extends Interceptor {
  AuthInterceptor({
    required this.sessionManager,
    required this.refreshDio,
  });

  final SessionManager sessionManager;
  final Dio refreshDio;

  static const String _retryKey = 'is_auth_retry';
  static const String idempotencyExtraKey = 'idempotencyKey';
  static const String idempotencyHeader = 'Idempotency-Key';

  /// In-flight refresh completers per role to guarantee single-flight refresh.
  final Map<Role, Completer<bool>> _inFlightRefreshes = {};

  static bool _hasHeader(Map<String, dynamic> headers, String headerName) {
    final target = headerName.toLowerCase();
    for (final entry in headers.entries) {
      if (entry.key.toLowerCase() == target) {
        final value = entry.value;
        return value != null && (value is! String || value.isNotEmpty);
      }
    }
    return false;
  }

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    // Copy caller-provided idempotency key into HTTP headers when absent.
    final rawIdempotencyKey = options.extra[idempotencyExtraKey];
    if (rawIdempotencyKey is String) {
      final trimmed = rawIdempotencyKey.trim();
      if (trimmed.isNotEmpty && !_hasHeader(options.headers, idempotencyHeader)) {
        options.headers[idempotencyHeader] = trimmed;
      }
    }

    // Skip Bearer token attachment on public authentication & verification routes
    final path = options.path.toLowerCase();
    final isPublicRoute = path.contains('/api/auth/login') ||
        path.contains('/api/auth/register') ||
        path.contains('/api/auth/token/refresh') ||
        path.contains('/verify/') ||
        path.contains('/health');

    if (!isPublicRoute && !_hasHeader(options.headers, 'Authorization')) {
      final session = sessionManager.currentSession;
      if (session != null && session.token.isNotEmpty) {
        options.headers['Authorization'] = 'Bearer ${session.token}';
      }
    }

    handler.next(options);
  }

  @override
  Future<void> onError(DioException err, ErrorInterceptorHandler handler) async {
    final status = err.response?.statusCode;
    final path = err.requestOptions.path.toLowerCase();
    final isRefreshRoute = path.contains('/token/refresh');
    final isAlreadyRetry = err.requestOptions.extra[_retryKey] == true;

    // Refresh is only triggered on 401 for authenticated non-refresh requests that have not retried
    if (status == 401 && !isRefreshRoute && !isAlreadyRetry) {
      final currentScope = sessionManager.currentScope;
      final currentSession = sessionManager.currentSession;

      if (currentScope != null && currentSession != null && currentSession.refreshToken.isNotEmpty) {
        // If token was already refreshed by another concurrent request while this request was in flight,
        // retry immediately with the new token without refreshing again.
        final sentHeader = err.requestOptions.headers['Authorization'] as String?;
        final currentHeader = 'Bearer ${currentSession.token}';
        final tokenAlreadyRotated = sentHeader != null && sentHeader != currentHeader;

        final bool refreshSucceeded;
        if (tokenAlreadyRotated) {
          refreshSucceeded = true;
        } else {
          refreshSucceeded = await _executeSingleFlightRefresh(currentScope, currentSession.refreshToken);
        }

        if (refreshSucceeded) {
          try {
            // Retrieve updated token
            final newToken = await sessionManager.requireToken(currentScope);

            // Clone request options, mark as retry, update Authorization header
            final requestOptions = err.requestOptions;
            requestOptions.extra[_retryKey] = true;
            requestOptions.headers['Authorization'] = 'Bearer $newToken';

            final retryResponse = await refreshDio.fetch(requestOptions);
            return handler.resolve(retryResponse);
          } catch (retryError) {
            if (retryError is DioException) {
              return handler.next(retryError);
            }
            return handler.next(
              DioException(
                requestOptions: err.requestOptions,
                error: retryError,
                type: DioExceptionType.unknown,
              ),
            );
          }
        } else {
          // Refresh failed -> session already cleared and SessionExpired emitted
          return handler.next(err);
        }
      }
    }

    handler.next(err);
  }

  /// Coordinates single-flight token refresh per role.
  /// If a refresh is already in-flight for [role], returns that future.
  Future<bool> _executeSingleFlightRefresh(Role role, String refreshToken) async {
    if (_inFlightRefreshes.containsKey(role)) {
      return _inFlightRefreshes[role]!.future;
    }

    final completer = Completer<bool>();
    _inFlightRefreshes[role] = completer;

    try {
      final refreshEndpoint = role.isChild
          ? '/api/auth/token/refresh/child'
          : '/api/auth/token/refresh';

      final response = await refreshDio.post<Map<String, dynamic>>(
        refreshEndpoint,
        data: {'refresh_token': refreshToken},
      );

      if (response.statusCode == 200 && response.data != null) {
        final data = response.data!;
        final newToken = data['token'] as String?;
        final newRefreshToken = data['refresh_token'] as String?;
        final expiresIn = (data['expires_in'] as num?)?.toInt();

        if (newToken != null && newToken.isNotEmpty && newRefreshToken != null && newRefreshToken.isNotEmpty) {
          // Persist both returned tokens atomically before any retry
          await sessionManager.updateTokens(
            role,
            newToken,
            newRefreshToken,
            expiresInSeconds: expiresIn,
          );

          completer.complete(true);
          return true;
        }
      }

      // If invalid response payload, treat as refresh failure
      await _handleRefreshFailure(role);
      completer.complete(false);
      return false;
    } catch (_) {
      await _handleRefreshFailure(role);
      completer.complete(false);
      return false;
    } finally {
      _inFlightRefreshes.remove(role);
    }
  }

  Future<void> _handleRefreshFailure(Role role) async {
    await sessionManager.clear(role);
    SessionEventBus.emit(SessionExpired(role));
  }
}
