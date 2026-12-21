import 'dart:async';
import 'package:dio/dio.dart';
import 'secure_session_storage.dart';
import 'session.dart';
import 'session_events.dart';
import 'session_scope.dart';

/// Thrown when no valid session token exists for the requested [role].
class NoSessionException implements Exception {
  const NoSessionException(
    this.role, [
    this.message = 'No active session token found.',
  ]);

  final Role role;
  final String message;

  @override
  String toString() => 'NoSessionException(role: $role, message: $message)';
}

/// Contract for dual-session management across parent and student/child roles.
abstract interface class SessionManager {
  /// Saves a parent session and marks parent as the active role.
  Future<void> saveParentSession(Session session);

  /// Saves a child session and marks child as the active role.
  Future<void> saveChildSession(Session session);

  /// Saves a session for the specified [role] and marks it active.
  Future<void> saveSession(Role role, Session session);

  /// Atomically rotates token pair for [role].
  Future<void> updateTokens(
    Role role,
    String token,
    String refreshToken, {
    int? expiresInSeconds,
  });

  /// Emits the currently active session, or null if unauthenticated.
  Stream<Session?> get activeSession;

  /// Returns the currently cached active session snapshot without async wait.
  Session? get currentSession;

  /// Returns the current active session role.
  Role? get currentScope;

  /// Reads a session for [role] directly from storage.
  Future<Session?> getSession(Role role);

  /// Clears only the session for the given [role].
  Future<void> clear(Role role);

  /// Switches active session role without affecting the other's stored credentials.
  Future<void> switchTo(Role role);

  /// Returns the access token for [role], throwing [NoSessionException] if absent or corrupt.
  Future<String> requireToken(Role role);
}

/// Extended Task-3.3 convenience API on [SessionManager] preserving full
/// compatibility with existing implementations and test doubles.
extension SessionManagerApi on SessionManager {
  /// Alias for [SessionManager.currentScope].
  Role? get activeRole => currentScope;

  /// Alias for [SessionManager.switchTo].
  Future<void> setActiveRole(Role role) => switchTo(role);

  /// Clears both parent and child sessions and active role state.
  Future<void> clearAll() async {
    final self = this;
    if (self is SessionManagerImpl) {
      await self.clearAll();
      return;
    }
    await clear(Role.parent);
    await clear(Role.child);
  }

  /// Refreshes the active (or specified) role's access token via
  /// `POST /api/auth/token/refresh` (or `/child` for student sessions).
  Future<Session?> refreshToken([Role? role]) {
    final self = this;
    if (self is SessionManagerImpl) {
      return self.refreshToken(role);
    }
    throw UnimplementedError('refreshToken requires SessionManagerImpl');
  }
}

/// Concrete implementation of [SessionManager] backed by [SecureSessionStorage].
class SessionManagerImpl implements SessionManager {
  SessionManagerImpl(
    this._storage, {
    Dio? refreshDio,
  }) : _refreshDio = refreshDio {
    _cachedScope = _storage.readActiveScope();
  }

  final SecureSessionStorage _storage;
  final Dio? _refreshDio;
  final _activeSessionController = StreamController<Session?>.broadcast();
  final Map<Role, Completer<Session?>> _inFlightRefreshes = {};

  Session? _cachedParent;
  Session? _cachedChild;
  Role? _cachedScope;

  void _notify() {
    if (!_activeSessionController.isClosed) {
      _activeSessionController.add(currentSession);
    }
  }

  @override
  Stream<Session?> get activeSession => _activeSessionController.stream;

  @override
  Session? get currentSession => switch (_cachedScope) {
        Role.parent => _cachedParent,
        Role.child => _cachedChild,
        null => null,
      };

  @override
  Role? get currentScope => _cachedScope;

  /// Alias for [currentScope].
  Role? get activeRole => _cachedScope;

  Future<Never> _failClosedOnStorageError(Role role, Object error) async {
    await clearAll();
    SessionEventBus.emit(
      SessionStorageError(role, message: error.toString()),
    );
    if (error is SecureStorageFailure) {
      throw error;
    }
    throw SecureStorageFailure(error, role: role);
  }

  Future<Session?> _readAndCacheSession(Role role) async {
    try {
      final loaded = await _storage.readSession(role);
      if (role == Role.parent) {
        _cachedParent = loaded;
      } else {
        _cachedChild = loaded;
      }
      return loaded;
    } catch (e) {
      await _failClosedOnStorageError(role, e);
    }
  }

  @override
  Future<Session?> getSession(Role role) async {
    final cached = switch (role) {
      Role.parent => _cachedParent,
      Role.child => _cachedChild,
    };
    if (cached != null) return cached;
    return _readAndCacheSession(role);
  }

  @override
  Future<void> saveParentSession(Session session) =>
      saveSession(Role.parent, session);

  @override
  Future<void> saveChildSession(Session session) =>
      saveSession(Role.child, session);

  @override
  Future<void> saveSession(Role role, Session session) async {
    try {
      await _storage.writeSession(role, session);
    } catch (e) {
      await _failClosedOnStorageError(role, e);
    }

    if (role == Role.parent) {
      _cachedParent = session;
    } else {
      _cachedChild = session;
    }
    _cachedScope = role;
    await _storage.writeActiveScope(role);
    _notify();
  }

  @override
  Future<void> updateTokens(
    Role role,
    String token,
    String refreshToken, {
    int? expiresInSeconds,
  }) async {
    try {
      await _storage.updateTokens(
        role,
        token,
        refreshToken,
        expiresInSeconds: expiresInSeconds,
      );
    } catch (e) {
      await _failClosedOnStorageError(role, e);
    }

    if (role == Role.parent && _cachedParent != null) {
      _cachedParent = _cachedParent!.copyWith(
        token: token,
        refreshToken: refreshToken,
        expiresInSeconds: expiresInSeconds,
        obtainedAtEpochMs: DateTime.now().millisecondsSinceEpoch,
      );
    } else if (role == Role.child && _cachedChild != null) {
      _cachedChild = _cachedChild!.copyWith(
        token: token,
        refreshToken: refreshToken,
        expiresInSeconds: expiresInSeconds,
        obtainedAtEpochMs: DateTime.now().millisecondsSinceEpoch,
      );
    }
    _notify();
  }

  @override
  Future<void> clear(Role role) async {
    try {
      await _storage.clearSession(role);
    } catch (e) {
      await _failClosedOnStorageError(role, e);
    }

    if (role == Role.parent) {
      _cachedParent = null;
    } else {
      _cachedChild = null;
    }

    if (_cachedScope == role) {
      // If we cleared the active scope, switch to the other if available, else null
      if (role == Role.child) {
        final parent = _cachedParent ?? await _readAndCacheSession(Role.parent);
        if (parent != null) {
          _cachedScope = Role.parent;
          await _storage.writeActiveScope(Role.parent);
        } else {
          _cachedScope = null;
          await _storage.writeActiveScope(null);
        }
      } else {
        final child = _cachedChild ?? await _readAndCacheSession(Role.child);
        if (child != null) {
          _cachedScope = Role.child;
          await _storage.writeActiveScope(Role.child);
        } else {
          _cachedScope = null;
          await _storage.writeActiveScope(null);
        }
      }
    }
    _notify();
  }

  /// Clears all role sessions, in-memory caches, and active scope pointer.
  Future<void> clearAll() async {
    _cachedParent = null;
    _cachedChild = null;
    _cachedScope = null;
    await _storage.clearAllSafely();
    _notify();
  }

  @override
  Future<void> switchTo(Role role) async {
    final targetSession = await getSession(role);

    if (targetSession == null) {
      throw NoSessionException(
        role,
        'Cannot switch to ${role.name}: no active session found.',
      );
    }

    _cachedScope = role;
    await _storage.writeActiveScope(role);
    _notify();
  }

  /// Alias for [switchTo].
  Future<void> setActiveRole(Role role) => switchTo(role);

  @override
  Future<String> requireToken(Role role) async {
    final session = await getSession(role);

    if (session == null || session.token.isEmpty) {
      throw NoSessionException(role);
    }
    return session.token;
  }

  /// Refreshes the token pair for [role] (defaults to [currentScope]) via
  /// `POST /api/auth/token/refresh` (or `/child` for student sessions).
  ///
  /// Concurrent calls for the same role share a single in-flight refresh request.
  /// On refresh rotation success, both `token` and `refreshToken` are replaced.
  /// On HTTP/payload failure, clears that role's session and emits [SessionExpired].
  Future<Session?> refreshToken([Role? role]) async {
    final targetRole = role ?? _cachedScope;
    if (targetRole == null) {
      return null;
    }

    final inFlight = _inFlightRefreshes[targetRole];
    if (inFlight != null) {
      return inFlight.future;
    }

    final refreshDio = _refreshDio;
    if (refreshDio == null) {
      throw StateError(
        'SessionManagerImpl.refreshToken called without a configured refreshDio.',
      );
    }

    // Register the in-flight completer before any `await` so concurrent
    // callers join the same refresh flight.
    final completer = Completer<Session?>();
    _inFlightRefreshes[targetRole] = completer;

    try {
      final session = await getSession(targetRole);
      if (session == null || session.refreshToken.isEmpty) {
        completer.complete(null);
        return null;
      }

      final endpoint = targetRole.isChild
          ? '/api/auth/token/refresh/child'
          : '/api/auth/token/refresh';

      final response = await refreshDio.post<Map<String, dynamic>>(
        endpoint,
        data: {'refresh_token': session.refreshToken},
      );

      final data = response.data;
      final newToken = data?['token'] as String?;
      final rotatedRefresh = data?['refresh_token'] as String?;
      final expiresIn = (data?['expires_in'] as num?)?.toInt();

      if (response.statusCode == 200 &&
          newToken != null &&
          newToken.isNotEmpty) {
        final effectiveRefresh =
            (rotatedRefresh != null && rotatedRefresh.isNotEmpty)
                ? rotatedRefresh
                : session.refreshToken;

        await updateTokens(
          targetRole,
          newToken,
          effectiveRefresh,
          expiresInSeconds: expiresIn,
        );

        final updated = await getSession(targetRole);
        completer.complete(updated);
        return updated;
      }

      await clear(targetRole);
      SessionEventBus.emit(SessionExpired(targetRole));
      completer.complete(null);
      return null;
    } on SecureStorageFailure catch (e) {
      completer.completeError(e);
      rethrow;
    } catch (_) {
      await clear(targetRole);
      SessionEventBus.emit(SessionExpired(targetRole));
      completer.complete(null);
      return null;
    } finally {
      _inFlightRefreshes.remove(targetRole);
    }
  }
}
