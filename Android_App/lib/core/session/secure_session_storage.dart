import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'session.dart';
import 'session_scope.dart';

/// Raised when encrypted [FlutterSecureStorage] operations throw rather than
/// succeeding cleanly, so callers never mistake a storage fault for an
/// unauthenticated null session.
class SecureStorageFailure implements Exception {
  const SecureStorageFailure(this.cause, {this.role});

  final Object cause;
  final Role? role;

  @override
  String toString() =>
      'SecureStorageFailure(role: $role, cause: $cause)';
}

/// Role-isolated persistent storage for sensitive credentials and non-sensitive preferences.
///
/// Rules:
/// - Tokens and credentials are stored ONLY in encrypted [FlutterSecureStorage] under role prefixes.
/// - Only the active role pointer (`active_role`) is stored in [SharedPreferences].
/// - Tokens are never stored in SharedPreferences or logged.
class SecureSessionStorage {
  SecureSessionStorage({
    required FlutterSecureStorage secureStorage,
    required SharedPreferences preferences,
  })  : _secure = secureStorage,
        _prefs = preferences;

  final FlutterSecureStorage _secure;
  final SharedPreferences _prefs;

  static const String _activeRoleKey = 'active_role';

  static const List<String> _sessionFields = [
    'token',
    'refresh_token',
    'actor_id',
    'display_name',
    'email',
    'is_student',
    'obtained_at',
    'expires_in',
  ];

  String _key(Role role, String field) => '${role.storagePrefix}.$field';

  /// Saves a session under the specified role scope atomically.
  Future<void> writeSession(Role role, Session session) async {
    try {
      await Future.wait([
        _secure.write(key: _key(role, 'token'), value: session.token),
        _secure.write(
          key: _key(role, 'refresh_token'),
          value: session.refreshToken,
        ),
        _secure.write(key: _key(role, 'actor_id'), value: session.actorId),
        _secure.write(
          key: _key(role, 'display_name'),
          value: session.displayName ?? '',
        ),
        _secure.write(key: _key(role, 'email'), value: session.email ?? ''),
        _secure.write(
          key: _key(role, 'is_student'),
          value: session.isStudent.toString(),
        ),
        _secure.write(
          key: _key(role, 'obtained_at'),
          value: session.obtainedAtEpochMs.toString(),
        ),
        _secure.write(
          key: _key(role, 'expires_in'),
          value: session.expiresInSeconds.toString(),
        ),
      ]);
    } catch (e) {
      throw SecureStorageFailure(e, role: role);
    }
  }

  /// Atomically updates only the token and refresh_token pair for [role].
  Future<void> updateTokens(
    Role role,
    String token,
    String refreshToken, {
    int? expiresInSeconds,
  }) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    try {
      final writes = [
        _secure.write(key: _key(role, 'token'), value: token),
        _secure.write(key: _key(role, 'refresh_token'), value: refreshToken),
        _secure.write(key: _key(role, 'obtained_at'), value: now.toString()),
      ];
      if (expiresInSeconds != null && expiresInSeconds > 0) {
        writes.add(
          _secure.write(
            key: _key(role, 'expires_in'),
            value: expiresInSeconds.toString(),
          ),
        );
      }
      await Future.wait(writes);
    } catch (e) {
      throw SecureStorageFailure(e, role: role);
    }
  }

  /// Reads a session for the specified role scope.
  ///
  /// Throws [SecureStorageFailure] if the underlying secure storage raises an
  /// exception. If stored values exist but fail integer parsing, clears only the
  /// corrupt role and returns `null`.
  Future<Session?> readSession(Role role) async {
    final String? token;
    final String? refreshToken;
    final String? actorId;
    final String? displayName;
    final String? email;
    final String? isStudentStr;
    final String? obtainedAtStr;
    final String? expiresInStr;

    try {
      token = await _secure.read(key: _key(role, 'token'));
      refreshToken = await _secure.read(key: _key(role, 'refresh_token'));
      actorId = await _secure.read(key: _key(role, 'actor_id'));

      if (token == null ||
          token.isEmpty ||
          refreshToken == null ||
          refreshToken.isEmpty ||
          actorId == null ||
          actorId.isEmpty) {
        return null;
      }

      displayName = await _secure.read(key: _key(role, 'display_name'));
      email = await _secure.read(key: _key(role, 'email'));
      isStudentStr = await _secure.read(key: _key(role, 'is_student'));
      obtainedAtStr = await _secure.read(key: _key(role, 'obtained_at'));
      expiresInStr = await _secure.read(key: _key(role, 'expires_in'));
    } catch (e) {
      throw SecureStorageFailure(e, role: role);
    }

    final obtainedAt = int.tryParse(obtainedAtStr ?? '');
    final expiresIn = int.tryParse(expiresInStr ?? '');

    if (obtainedAt == null || expiresIn == null) {
      // Corrupt numbers -> clear only this role
      await clearSession(role);
      return null;
    }

    return Session(
      token: token,
      refreshToken: refreshToken,
      actorId: actorId,
      displayName:
          (displayName != null && displayName.isNotEmpty) ? displayName : null,
      email: (email != null && email.isNotEmpty) ? email : null,
      isStudent: isStudentStr == 'true',
      obtainedAtEpochMs: obtainedAt,
      expiresInSeconds: expiresIn,
    );
  }

  /// Clears only the credentials belonging to [role].
  Future<void> clearSession(Role role) async {
    try {
      await Future.wait(
        _sessionFields.map((f) => _secure.delete(key: _key(role, f))),
      );
    } catch (e) {
      throw SecureStorageFailure(e, role: role);
    }

    // If the active role was the cleared one, reset it in preferences
    if (readActiveScope() == role) {
      await _prefs.remove(_activeRoleKey);
    }
  }

  /// Best-effort cleanup of all role sessions and preferences, used during
  /// logout-all or fail-closed recovery from a storage error.
  Future<void> clearAllSafely() async {
    for (final role in Role.values) {
      for (final field in _sessionFields) {
        try {
          await _secure.delete(key: _key(role, field));
        } catch (_) {
          // Best-effort fail-closed recovery; continue clearing remaining keys.
        }
      }
    }
    try {
      await _prefs.remove(_activeRoleKey);
    } catch (_) {
      // Ignore preference cleanup error during fail-closed reset.
    }
  }

  /// Reads non-secret active role from preferences.
  Role? readActiveScope() {
    return Role.tryParse(_prefs.getString(_activeRoleKey));
  }

  /// Sets non-secret active role in preferences.
  Future<void> writeActiveScope(Role? role) async {
    if (role == null) {
      await _prefs.remove(_activeRoleKey);
    } else {
      await _prefs.setString(_activeRoleKey, role.name.toUpperCase());
    }
  }
}
