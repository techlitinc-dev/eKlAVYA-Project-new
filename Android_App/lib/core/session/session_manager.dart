import 'dart:async';
import 'secure_session_storage.dart';
import 'session.dart';
import 'session_scope.dart';

/// Thrown when no valid session token exists for the requested [role].
class NoSessionException implements Exception {
  const NoSessionException(this.role, [this.message = 'No active session token found.']);

  final Role role;
  final String message;

  @override
  String toString() => 'NoSessionException(role: $role, message: $message)';
}

/// Contract for dual-session management across parent and child roles per text.md §7.
abstract interface class SessionManager {
  /// Saves a parent session and marks parent as the active role.
  Future<void> saveParentSession(Session session);

  /// Saves a child session and marks child as the active role.
  Future<void> saveChildSession(Session session);

  /// Saves a session for the specified [role] and marks it active.
  Future<void> saveSession(Role role, Session session);

  /// Atomically rotates token pair for [role].
  Future<void> updateTokens(Role role, String token, String refreshToken, {int? expiresInSeconds});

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

/// Concrete implementation of [SessionManager] backed by [SecureSessionStorage].
class SessionManagerImpl implements SessionManager {
  SessionManagerImpl(this._storage) {
    _cachedScope = _storage.readActiveScope();
  }

  final SecureSessionStorage _storage;
  final _activeSessionController = StreamController<Session?>.broadcast();

  Session? _cachedParent;
  Session? _cachedChild;
  Role? _cachedScope;

  void _notify() {
    final active = currentSession;
    _activeSessionController.add(active);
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

  @override
  Future<Session?> getSession(Role role) async {
    return switch (role) {
      Role.parent => _cachedParent ??= await _storage.readSession(Role.parent),
      Role.child => _cachedChild ??= await _storage.readSession(Role.child),
    };
  }

  @override
  Future<void> saveParentSession(Session session) => saveSession(Role.parent, session);

  @override
  Future<void> saveChildSession(Session session) => saveSession(Role.child, session);

  @override
  Future<void> saveSession(Role role, Session session) async {
    await _storage.writeSession(role, session);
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
  Future<void> updateTokens(Role role, String token, String refreshToken, {int? expiresInSeconds}) async {
    await _storage.updateTokens(role, token, refreshToken, expiresInSeconds: expiresInSeconds);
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
    await _storage.clearSession(role);
    if (role == Role.parent) {
      _cachedParent = null;
    } else {
      _cachedChild = null;
    }

    if (_cachedScope == role) {
      // If we cleared the active scope, switch to the other if available, else null
      if (role == Role.child) {
        final parent = _cachedParent ?? await _storage.readSession(Role.parent);
        if (parent != null) {
          _cachedParent = parent;
          _cachedScope = Role.parent;
          await _storage.writeActiveScope(Role.parent);
        } else {
          _cachedScope = null;
          await _storage.writeActiveScope(null);
        }
      } else {
        final child = _cachedChild ?? await _storage.readSession(Role.child);
        if (child != null) {
          _cachedChild = child;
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

  @override
  Future<void> switchTo(Role role) async {
    final targetSession = switch (role) {
      Role.parent => _cachedParent ??= await _storage.readSession(Role.parent),
      Role.child => _cachedChild ??= await _storage.readSession(Role.child),
    };

    if (targetSession == null) {
      throw NoSessionException(role, 'Cannot switch to ${role.name}: no active session found.');
    }

    _cachedScope = role;
    await _storage.writeActiveScope(role);
    _notify();
  }

  @override
  Future<String> requireToken(Role role) async {
    final session = switch (role) {
      Role.parent => _cachedParent ??= await _storage.readSession(Role.parent),
      Role.child => _cachedChild ??= await _storage.readSession(Role.child),
    };

    if (session == null || session.token.isEmpty) {
      throw NoSessionException(role);
    }
    return session.token;
  }
}
