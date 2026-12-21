import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:eklavya_app/core/config/app_config.dart';
import 'package:eklavya_app/core/session/secure_session_storage.dart';
import 'package:eklavya_app/core/session/session_events.dart';
import 'package:eklavya_app/core/session/session_manager.dart';
import 'package:eklavya_app/core/session/session_model.dart';
import 'package:eklavya_app/core/session/session_providers.dart';
import '../../helpers/fake_secure_storage.dart';

class _MockAdapter implements HttpClientAdapter {
  _MockAdapter(this.handler);

  final Future<ResponseBody> Function(RequestOptions options) handler;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) =>
      handler(options);

  @override
  void close({bool force = false}) {}
}

ResponseBody _jsonResponse(Map<String, dynamic> body, int statusCode) {
  return ResponseBody.fromString(
    jsonEncode(body),
    statusCode,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );
}

class _ThrowingSecureStorage extends FakeSecureStorage {
  bool throwOnRead = false;
  bool throwOnWrite = false;
  bool throwOnDelete = false;

  @override
  Future<String?> read({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (throwOnRead) {
      throw StateError('Simulated Android keystore decryption error');
    }
    return super.read(key: key);
  }

  @override
  Future<void> write({
    required String key,
    required String? value,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (throwOnWrite) {
      throw StateError('Simulated secure storage write error');
    }
    return super.write(key: key, value: value);
  }

  @override
  Future<void> delete({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (throwOnDelete) {
      throw StateError('Simulated secure storage delete error');
    }
    return super.delete(key: key);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _ThrowingSecureStorage fakeSecure;
  late SharedPreferences prefs;
  late SecureSessionStorage storage;
  late Dio refreshDio;
  late SessionManagerImpl sessionManager;

  const parentSession = Session(
    token: 'parent_access_1',
    refreshToken: 'parent_refresh_1',
    actorId: 'parent_101',
    displayName: 'Meera Nair',
    email: 'meera@example.com',
    isStudent: false,
    obtainedAtEpochMs: 1730000000000,
    expiresInSeconds: 3600,
  );

  const studentSession = Session(
    token: 'student_access_1',
    refreshToken: 'student_refresh_1',
    actorId: 'child_202',
    displayName: 'Kabir Nair',
    isStudent: true,
    obtainedAtEpochMs: 1730000000000,
    expiresInSeconds: 3600,
  );

  setUp(() async {
    fakeSecure = _ThrowingSecureStorage();
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    storage = SecureSessionStorage(
      secureStorage: fakeSecure,
      preferences: prefs,
    );
    refreshDio = Dio(BaseOptions(baseUrl: 'http://10.0.2.2:8000'));
    sessionManager = SessionManagerImpl(storage, refreshDio: refreshDio);
  });

  group('SessionModel serialization', () {
    test('round-trips JSON with role, email, parentId/childId, and expiresAt', () {
      final parentJson = parentSession.toJson();
      final decodedParent = Session.fromJson(parentJson);
      expect(decodedParent, equals(parentSession));
      expect(decodedParent.role, Role.parent);
      expect(decodedParent.parentId, 'parent_101');
      expect(decodedParent.childId, isNull);
      expect(decodedParent.name, 'Meera Nair');
      expect(decodedParent.email, 'meera@example.com');
      expect(
        decodedParent.expiresAt,
        DateTime.fromMillisecondsSinceEpoch(1730000000000 + 3600 * 1000),
      );

      final decodedStudent = Session.fromJson({
        'token': 'st_tok',
        'refresh_token': 'st_ref',
        'role': 'student',
        'child_id': 'child_9',
        'name': 'Riya',
        'obtained_at': 1730000000000,
        'expires_in': 1800,
      });
      expect(decodedStudent.role, Role.student);
      expect(decodedStudent.isStudent, isTrue);
      expect(decodedStudent.childId, 'child_9');
      expect(decodedStudent.parentId, isNull);
      expect(decodedStudent.name, 'Riya');
    });
  });

  group('Save / Get / Clear / Role Isolation', () {
    test('saves, reads, switches activeRole, clears per role, and clearAll wipes both', () async {
      await sessionManager.saveSession(Role.parent, parentSession);
      await sessionManager.saveSession(Role.student, studentSession);

      expect(sessionManager.activeRole, Role.student);
      expect(sessionManager.currentSession, equals(studentSession));

      final fetchedParent = await sessionManager.getSession(Role.parent);
      final fetchedStudent = await sessionManager.getSession(Role.student);
      expect(fetchedParent?.token, 'parent_access_1');
      expect(fetchedParent?.email, 'meera@example.com');
      expect(fetchedStudent?.token, 'student_access_1');

      // Role isolation invariant: student active role never exposes parent credentials
      expect(sessionManager.currentScope == Role.parent, isFalse);
      await sessionManager.setActiveRole(Role.parent);
      expect(sessionManager.activeRole, Role.parent);
      expect(sessionManager.currentSession?.parentId, 'parent_101');
      expect(sessionManager.currentScope == Role.student, isFalse);

      // Tokens remain absent from SharedPreferences
      expect(prefs.getString('parent_session.token'), isNull);
      expect(prefs.getString('child_session.token'), isNull);

      await sessionManager.clear(Role.parent);
      expect(await storage.readSession(Role.parent), isNull);
      expect(await storage.readSession(Role.student), isNotNull);
      expect(sessionManager.activeRole, Role.student);

      await sessionManager.saveSession(Role.parent, parentSession);
      await sessionManager.clearAll();
      expect(await storage.readSession(Role.parent), isNull);
      expect(await storage.readSession(Role.student), isNull);
      expect(sessionManager.activeRole, isNull);
      expect(sessionManager.currentSession, isNull);
    });
  });

  group('SessionManager.refreshToken()', () {
    test('refresh success replaces both access and refresh tokens (rotation)', () async {
      await sessionManager.saveSession(Role.parent, parentSession);

      final requests = <RequestOptions>[];
      refreshDio.httpClientAdapter = _MockAdapter((options) async {
        requests.add(options);
        await Future<void>.delayed(const Duration(milliseconds: 10));
        return _jsonResponse({
          'token': 'parent_access_2',
          'refresh_token': 'parent_refresh_2',
          'expires_in': 7200,
        }, 200);
      });

      // Trigger two concurrent refreshes; only one HTTP call should occur
      final results = await Future.wait([
        sessionManager.refreshToken(Role.parent),
        sessionManager.refreshToken(Role.parent),
      ]);

      expect(requests, hasLength(1));
      expect(requests.single.path, '/api/auth/token/refresh');
      expect(requests.single.data, {'refresh_token': 'parent_refresh_1'});

      expect(results[0]?.token, 'parent_access_2');
      expect(results[0]?.refreshToken, 'parent_refresh_2');
      expect(results[1]?.token, 'parent_access_2');

      final stored = await storage.readSession(Role.parent);
      expect(stored?.token, 'parent_access_2');
      expect(stored?.refreshToken, 'parent_refresh_2');
      expect(stored?.refreshToken, isNot('parent_refresh_1'));
      expect((await fakeSecure.readAll())['parent_session.refresh_token'], 'parent_refresh_2');
    });

    test('refresh failure clears that role and emits SessionExpired without touching other role', () async {
      await sessionManager.saveSession(Role.parent, parentSession);
      await sessionManager.saveSession(Role.student, studentSession);

      final events = <SessionEvent>[];
      final sub = SessionEventBus.events.listen(events.add);

      refreshDio.httpClientAdapter = _MockAdapter((options) async {
        expect(options.path, '/api/auth/token/refresh/child');
        return _jsonResponse({'detail': 'Refresh expired'}, 401);
      });

      final refreshed = await sessionManager.refreshToken(Role.student);
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(refreshed, isNull);
      expect(await storage.readSession(Role.student), isNull);
      expect(await storage.readSession(Role.parent), isNotNull);
      expect(events.whereType<SessionExpired>().single.role, Role.student);

      await sub.cancel();
    });
  });

  group('Secure storage failures fail closed', () {
    test('mocked throw on read calls clearAll, emits SessionStorageError, and throws instead of returning null', () async {
      await sessionManager.saveSession(Role.parent, parentSession);
      await sessionManager.saveSession(Role.student, studentSession);

      // Force a cold read from storage by building a fresh SessionManagerImpl
      final coldManager = SessionManagerImpl(storage, refreshDio: refreshDio);
      fakeSecure.throwOnRead = true;

      final events = <SessionEvent>[];
      final sub = SessionEventBus.events.listen(events.add);

      await expectLater(
        coldManager.getSession(Role.parent),
        throwsA(isA<SecureStorageFailure>()),
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));

      // All cached and stored sessions + activeRole must be cleared
      fakeSecure.throwOnRead = false;
      expect(coldManager.currentSession, isNull);
      expect(coldManager.activeRole, isNull);
      expect(await storage.readSession(Role.parent), isNull);
      expect(await storage.readSession(Role.student), isNull);
      expect(prefs.getString('active_role'), isNull);

      final storageErrors = events.whereType<SessionStorageError>().toList();
      expect(storageErrors, hasLength(1));
      expect(storageErrors.single.role, Role.parent);

      await sub.cancel();
    });

    test('mocked throw on write clears all sessions even if delete also throws', () async {
      await sessionManager.saveSession(Role.parent, parentSession);

      fakeSecure.throwOnWrite = true;
      fakeSecure.throwOnDelete = true;

      final events = <SessionEvent>[];
      final sub = SessionEventBus.events.listen(events.add);

      await expectLater(
        sessionManager.saveSession(Role.student, studentSession),
        throwsA(isA<SecureStorageFailure>()),
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(sessionManager.currentSession, isNull);
      expect(sessionManager.activeRole, isNull);
      expect(events.whereType<SessionStorageError>(), isNotEmpty);

      await sub.cancel();
    });
  });

  group('sessionChangesProvider & sessionManagerProvider', () {
    test('sessionChangesProvider emits active session changes on login/switch/clearAll', () async {
      final container = ProviderContainer(
        overrides: [
          appConfigProvider.overrideWithValue(
            const AppConfig(baseUrl: 'http://10.0.2.2:8000', isRelease: false),
          ),
          secureStorageProvider.overrideWithValue(fakeSecure),
          sharedPreferencesProvider.overrideWithValue(prefs),
        ],
      );
      addTearDown(container.dispose);

      final emitted = <Session?>[];
      final sub = container.listen<AsyncValue<Session?>>(
        sessionChangesProvider,
        (_, next) {
          if (next.hasValue) {
            emitted.add(next.value);
          }
        },
      );

      final manager = container.read(sessionManagerProvider);
      await manager.saveSession(Role.parent, parentSession);
      await manager.saveSession(Role.student, studentSession);
      await manager.setActiveRole(Role.parent);
      await manager.clearAll();
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(emitted.map((s) => s?.actorId), [
        'parent_101',
        'child_202',
        'parent_101',
        null,
      ]);
      sub.close();
    });
  });
}
