import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'session.dart';
import 'session_scope.dart';

/// Role-isolated persistent storage for sensitive credentials and non-sensitive preferences
/// per Phase 04 text.md §7.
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

  String _key(Role role, String field) => '${role.storagePrefix}.$field';

  /// Saves a session under the specified role scope atomically.
  Future<void> writeSession(Role role, Session session) async {
    await Future.wait([
      _secure.write(key: _key(role, 'token'), value: session.token),
      _secure.write(key: _key(role, 'refresh_token'), value: session.refreshToken),
      _secure.write(key: _key(role, 'actor_id'), value: session.actorId),
      _secure.write(key: _key(role, 'display_name'), value: session.displayName ?? ''),
      _secure.write(key: _key(role, 'is_student'), value: session.isStudent.toString()),
      _secure.write(key: _key(role, 'obtained_at'), value: session.obtainedAtEpochMs.toString()),
      _secure.write(key: _key(role, 'expires_in'), value: session.expiresInSeconds.toString()),
    ]);
  }

  /// Atomically updates only the token and refresh_token pair for [role].
  Future<void> updateTokens(Role role, String token, String refreshToken, {int? expiresInSeconds}) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final writes = [
      _secure.write(key: _key(role, 'token'), value: token),
      _secure.write(key: _key(role, 'refresh_token'), value: refreshToken),
      _secure.write(key: _key(role, 'obtained_at'), value: now.toString()),
    ];
    if (expiresInSeconds != null && expiresInSeconds > 0) {
      writes.add(_secure.write(key: _key(role, 'expires_in'), value: expiresInSeconds.toString()));
    }
    await Future.wait(writes);
  }

  /// Reads a session for the specified role scope.
  /// If values are corrupt, clears only the affected role and returns null.
  Future<Session?> readSession(Role role) async {
    try {
      final token = await _secure.read(key: _key(role, 'token'));
      final refreshToken = await _secure.read(key: _key(role, 'refresh_token'));
      final actorId = await _secure.read(key: _key(role, 'actor_id'));

      if (token == null || token.isEmpty || refreshToken == null || refreshToken.isEmpty || actorId == null || actorId.isEmpty) {
        return null;
      }

      final displayName = await _secure.read(key: _key(role, 'display_name'));
      final isStudentStr = await _secure.read(key: _key(role, 'is_student'));
      final obtainedAtStr = await _secure.read(key: _key(role, 'obtained_at'));
      final expiresInStr = await _secure.read(key: _key(role, 'expires_in'));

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
        displayName: (displayName != null && displayName.isNotEmpty) ? displayName : null,
        isStudent: isStudentStr == 'true',
        obtainedAtEpochMs: obtainedAt,
        expiresInSeconds: expiresIn,
      );
    } catch (_) {
      // Corrupt storage -> clear only affected role
      await clearSession(role);
      return null;
    }
  }

  /// Clears only the credentials belonging to [role].
  Future<void> clearSession(Role role) async {
    final fields = [
      'token',
      'refresh_token',
      'actor_id',
      'display_name',
      'is_student',
      'obtained_at',
      'expires_in',
    ];
    await Future.wait(fields.map((f) => _secure.delete(key: _key(role, f))));

    // If the active role was the cleared one, reset it in preferences
    if (readActiveScope() == role) {
      await _prefs.remove(_activeRoleKey);
    }
  }

  /// Reads non-secret active role from preferences.
  Role? readActiveScope() {
    final raw = _prefs.getString(_activeRoleKey);
    if (raw == null) return null;
    final normalized = raw.toLowerCase();
    if (normalized == 'parent') return Role.parent;
    if (normalized == 'child') return Role.child;
    return null;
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
