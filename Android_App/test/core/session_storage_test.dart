import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:eklavya_app/core/session/secure_session_storage.dart';
import 'package:eklavya_app/core/session/session.dart';
import 'package:eklavya_app/core/session/session_manager.dart';
import 'package:eklavya_app/core/session/session_scope.dart';
import '../helpers/fake_secure_storage.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeSecureStorage fakeSecure;
  late SharedPreferences prefs;
  late SecureSessionStorage sessionStorage;
  late SessionManager sessionManager;

  setUp(() async {
    fakeSecure = FakeSecureStorage();
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    sessionStorage = SecureSessionStorage(
      secureStorage: fakeSecure,
      preferences: prefs,
    );
    sessionManager = SessionManagerImpl(sessionStorage);
  });

  group('Dual Session Isolation & Storage', () {
    const parentSession = Session(
      token: 'parent_jwt_token_123',
      refreshToken: 'parent_refresh_token_456',
      actorId: 'parent_demo_eklavya',
      displayName: 'Rajesh Sharma',
      isStudent: false,
      obtainedAtEpochMs: 1730000000000,
      expiresInSeconds: 86400,
    );

    const childSession = Session(
      token: 'child_jwt_token_789',
      refreshToken: 'child_refresh_token_012',
      actorId: 'child_demo_aarav',
      displayName: 'Aarav Sharma',
      isStudent: true,
      obtainedAtEpochMs: 1730000000000,
      expiresInSeconds: 86400,
    );

    test('saving parent session does not overwrite child session', () async {
      await sessionManager.saveParentSession(parentSession);
      await sessionManager.saveChildSession(childSession);

      final readParent = await sessionStorage.readSession(SessionScope.parent);
      final readChild = await sessionStorage.readSession(SessionScope.child);

      expect(readParent?.token, 'parent_jwt_token_123');
      expect(readParent?.actorId, 'parent_demo_eklavya');
      expect(readParent?.isStudent, isFalse);

      expect(readChild?.token, 'child_jwt_token_789');
      expect(readChild?.actorId, 'child_demo_aarav');
      expect(readChild?.isStudent, isTrue);

      // Verify secure-storage key isolation
      final allStorage = await fakeSecure.readAll();
      expect(allStorage['parent_session.token'], 'parent_jwt_token_123');
      expect(allStorage['child_session.token'], 'child_jwt_token_789');

      // Tokens MUST NOT be in SharedPreferences
      expect(prefs.getString('parent_session.token'), isNull);
      expect(prefs.getString('child_session.token'), isNull);
      expect(prefs.getString('active_role'), 'CHILD');
    });

    test('clearing child session preserves parent session', () async {
      await sessionManager.saveParentSession(parentSession);
      await sessionManager.saveChildSession(childSession);

      await sessionManager.clear(SessionScope.child);

      final readChild = await sessionStorage.readSession(SessionScope.child);
      final readParent = await sessionStorage.readSession(SessionScope.parent);

      expect(readChild, isNull);
      expect(readParent, isNotNull);
      expect(readParent?.token, 'parent_jwt_token_123');

      // Active role should gracefully switch back to parent
      expect(sessionManager.currentScope, SessionScope.parent);
      expect(sessionManager.currentSession?.actorId, 'parent_demo_eklavya');
    });

    test('token expiry helper correctly computes expiration window', () {
      const now = 1730000000000;
      const validSession = Session(
        token: 'token',
        refreshToken: 'refresh',
        actorId: 'id',
        isStudent: false,
        obtainedAtEpochMs: now,
        expiresInSeconds: 3600, // 1 hour
      );

      // Half an hour later: still valid
      expect(validSession.isExpired(now + (1800 * 1000)), isFalse);

      // Two hours later: expired
      expect(validSession.isExpired(now + (7200 * 1000)), isTrue);
    });

    test('switching scope changes active session without token mutation', () async {
      await sessionManager.saveParentSession(parentSession);
      await sessionManager.saveChildSession(childSession);

      expect(sessionManager.currentScope, SessionScope.child);

      await sessionManager.switchTo(SessionScope.parent);
      expect(sessionManager.currentScope, SessionScope.parent);
      expect(sessionManager.currentSession?.actorId, 'parent_demo_eklavya');
    });
  });
}

