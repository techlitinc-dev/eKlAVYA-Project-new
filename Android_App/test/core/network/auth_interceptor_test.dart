import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:eklavya_app/core/config/app_config.dart';
import 'package:eklavya_app/core/network/api_client.dart';
import 'package:eklavya_app/core/network/auth_interceptor.dart';
import 'package:eklavya_app/core/session/secure_session_storage.dart';
import 'package:eklavya_app/core/session/session.dart';
import 'package:eklavya_app/core/session/session_events.dart';
import 'package:eklavya_app/core/session/session_manager.dart';
import 'package:eklavya_app/core/session/session_providers.dart';
import 'package:eklavya_app/core/session/session_scope.dart';
import '../../helpers/fake_secure_storage.dart';

class MockHttpClientAdapter implements HttpClientAdapter {
  MockHttpClientAdapter(this.handler);

  final Future<ResponseBody> Function(RequestOptions options) handler;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody jsonResponse(dynamic data, int statusCode) {
  final text = data is String ? data : jsonEncode(data);
  return ResponseBody.fromString(
    text,
    statusCode,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeSecureStorage fakeSecure;
  late SharedPreferences prefs;
  late SecureSessionStorage sessionStorage;
  late SessionManager sessionManager;
  late Dio dio;
  late Dio refreshDio;

  const parentSession = Session(
    token: 'initial_parent_access_token',
    refreshToken: 'initial_parent_refresh_token',
    actorId: 'parent_uuid_101',
    displayName: 'Parent User',
    isStudent: false,
    obtainedAtEpochMs: 1730000000000,
    expiresInSeconds: 3600,
  );

  const childSession = Session(
    token: 'initial_child_access_token',
    refreshToken: 'initial_child_refresh_token',
    actorId: 'child_uuid_202',
    displayName: 'Child User',
    isStudent: true,
    obtainedAtEpochMs: 1730000000000,
    expiresInSeconds: 3600,
  );

  setUp(() async {
    fakeSecure = FakeSecureStorage();
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    sessionStorage = SecureSessionStorage(
      secureStorage: fakeSecure,
      preferences: prefs,
    );
    sessionManager = SessionManagerImpl(sessionStorage);

    dio = Dio(BaseOptions(baseUrl: 'http://10.0.2.2:8000'));
    refreshDio = Dio(BaseOptions(baseUrl: 'http://10.0.2.2:8000'));

    dio.interceptors.add(
      AuthInterceptor(
        sessionManager: sessionManager,
        refreshDio: refreshDio,
      ),
    );
  });

  group('AuthInterceptor Header Attachment', () {
    test('attaches active parent Bearer token to protected endpoint', () async {
      await sessionManager.saveParentSession(parentSession);

      RequestOptions? interceptedOptions;
      dio.httpClientAdapter = MockHttpClientAdapter((options) async {
        interceptedOptions = options;
        return jsonResponse({'status': 'ok'}, 200);
      });

      await dio.get('/api/protected/resource');

      expect(interceptedOptions?.headers['Authorization'], 'Bearer initial_parent_access_token');
    });

    test('attaches active child Bearer token when role is child', () async {
      await sessionManager.saveParentSession(parentSession);
      await sessionManager.saveChildSession(childSession);
      await sessionManager.switchTo(Role.child);

      RequestOptions? interceptedOptions;
      dio.httpClientAdapter = MockHttpClientAdapter((options) async {
        interceptedOptions = options;
        return jsonResponse({'status': 'ok'}, 200);
      });

      await dio.get('/api/child/dashboard');

      expect(interceptedOptions?.headers['Authorization'], 'Bearer initial_child_access_token');
    });

    test('does not attach Authorization header to public routes', () async {
      await sessionManager.saveParentSession(parentSession);

      final publicPaths = [
        '/api/auth/login/email',
        '/api/auth/login/phone',
        '/api/auth/login/google',
        '/api/auth/login/child',
        '/api/auth/register',
        '/api/auth/token/refresh',
        '/verify/phone/otp',
        '/health',
      ];

      for (final path in publicPaths) {
        RequestOptions? captured;
        dio.httpClientAdapter = MockHttpClientAdapter((options) async {
          captured = options;
          return jsonResponse({'status': 'ok'}, 200);
        });

        await dio.get(path);
        expect(
          captured?.headers.containsKey('Authorization'),
          isFalse,
          reason: 'Path $path should not contain Authorization header',
        );
      }
    });
  });

  group('Single-Flight Refresh & Retry-Once', () {
    test('concurrent 401s trigger exactly one refresh call and retry requests once', () async {
      await sessionManager.saveParentSession(parentSession);

      int refreshCallCount = 0;
      refreshDio.httpClientAdapter = MockHttpClientAdapter((options) async {
        if (options.path.contains('/token/refresh')) {
          refreshCallCount++;
          return jsonResponse({
            'token': 'rotated_parent_access_token',
            'refresh_token': 'rotated_parent_refresh_token',
            'expires_in': 7200,
          }, 200);
        } else {
          // Retry requests processed via refreshDio.fetch
          return jsonResponse({
            'success': true,
            'retried_token': options.headers['Authorization'],
          }, 200);
        }
      });

      dio.httpClientAdapter = MockHttpClientAdapter((options) async {
        return jsonResponse({'detail': 'Token expired'}, 401);
      });

      // Fire 2 concurrent requests
      final future1 = dio.get('/api/parent/resource1');
      final future2 = dio.get('/api/parent/resource2');

      final results = await Future.wait([future1, future2]);

      // Exactly one refresh call must have occurred
      expect(refreshCallCount, 1);

      // Both requests should have resolved successfully with the retried token
      expect(results[0].statusCode, 200);
      expect(results[0].data['retried_token'], 'Bearer rotated_parent_access_token');
      expect(results[1].statusCode, 200);
      expect(results[1].data['retried_token'], 'Bearer rotated_parent_access_token');

      // Tokens should be persisted atomically
      final updatedParent = await sessionStorage.readSession(Role.parent);
      expect(updatedParent?.token, 'rotated_parent_access_token');
      expect(updatedParent?.refreshToken, 'rotated_parent_refresh_token');
    });

    test('second 401 on retry does not trigger another refresh loop', () async {
      await sessionManager.saveParentSession(parentSession);

      int refreshCallCount = 0;
      refreshDio.httpClientAdapter = MockHttpClientAdapter((options) async {
        if (options.path.contains('/token/refresh')) {
          refreshCallCount++;
          return jsonResponse({
            'token': 'rotated_parent_access_token',
            'refresh_token': 'rotated_parent_refresh_token',
            'expires_in': 7200,
          }, 200);
        } else {
          // Retry returns 401 again
          return jsonResponse({'detail': 'Permission denied or revoked'}, 401);
        }
      });

      dio.httpClientAdapter = MockHttpClientAdapter((options) async {
        return jsonResponse({'detail': 'Token expired'}, 401);
      });

      try {
        await dio.get('/api/parent/protected');
        fail('Should throw DioException');
      } on DioException catch (e) {
        expect(e.response?.statusCode, 401);
      }

      // Refresh was called exactly once, no recursive loop
      expect(refreshCallCount, 1);
    });

    test('refresh failure clears role session and emits SessionExpired event', () async {
      await sessionManager.saveParentSession(parentSession);

      final events = <SessionEvent>[];
      final sub = SessionEventBus.events.listen(events.add);

      refreshDio.httpClientAdapter = MockHttpClientAdapter((options) async {
        return jsonResponse({'detail': 'Refresh token invalid or expired'}, 401);
      });

      dio.httpClientAdapter = MockHttpClientAdapter((options) async {
        return jsonResponse({'detail': 'Token expired'}, 401);
      });

      try {
        await dio.get('/api/parent/protected');
        fail('Should throw DioException');
      } on DioException catch (e) {
        expect(e.response?.statusCode, 401);
      }

      // Allow microtask queue to process event emission
      await Future<void>.delayed(const Duration(milliseconds: 50));

      // Assert session for parent cleared
      final currentSession = await sessionStorage.readSession(Role.parent);
      expect(currentSession, isNull);

      // Assert SessionExpired(Role.parent) event emitted
      expect(events.length, 1);
      expect(events.first, isA<SessionExpired>());
      expect((events.first as SessionExpired).role, Role.parent);

      await sub.cancel();
    });

    test('concurrent 401 refresh failures share single refresh and neither resolves', () async {
      await sessionManager.saveParentSession(parentSession);

      int refreshCallCount = 0;
      refreshDio.httpClientAdapter = MockHttpClientAdapter((options) async {
        if (options.path.contains('/token/refresh')) {
          refreshCallCount++;
          await Future<void>.delayed(const Duration(milliseconds: 20));
          return jsonResponse({'detail': 'Refresh revoked'}, 401);
        }
        return jsonResponse({'detail': 'Should not retry'}, 500);
      });

      dio.httpClientAdapter = MockHttpClientAdapter((options) async {
        return jsonResponse({'detail': 'Token expired'}, 401);
      });

      final results = await Future.wait([
        dio.get('/api/parent/r1').then<Object>((v) => v, onError: (Object e) => e),
        dio.get('/api/parent/r2').then<Object>((v) => v, onError: (Object e) => e),
      ]);

      expect(refreshCallCount, 1);
      expect(results[0], isA<DioException>());
      expect(results[1], isA<DioException>());
      expect(await sessionStorage.readSession(Role.parent), isNull);
    });
  });

  group('Idempotency-Key Header Support', () {
    test('copies extra.idempotencyKey into Idempotency-Key header', () async {
      await sessionManager.saveParentSession(parentSession);

      RequestOptions? captured;
      dio.httpClientAdapter = MockHttpClientAdapter((options) async {
        captured = options;
        return jsonResponse({'ok': true}, 200);
      });

      await dio.post(
        '/api/payments/orders',
        data: {'plan_id': 'pro'},
        options: ApiClient.idempotentOptions('  idem-order-123  '),
      );

      expect(captured?.headers['Idempotency-Key'], 'idem-order-123');
      expect(
        captured?.headers['Authorization'],
        'Bearer initial_parent_access_token',
      );
    });

    test('preserves Idempotency-Key across 401 refresh and retry', () async {
      await sessionManager.saveParentSession(parentSession);

      RequestOptions? retriedOptions;
      refreshDio.httpClientAdapter = MockHttpClientAdapter((options) async {
        if (options.path.contains('/token/refresh')) {
          return jsonResponse({
            'token': 'rotated_token',
            'refresh_token': 'rotated_refresh',
          }, 200);
        }
        retriedOptions = options;
        return jsonResponse({'submitted': true}, 200);
      });

      dio.httpClientAdapter = MockHttpClientAdapter((options) async {
        return jsonResponse({'detail': 'Expired'}, 401);
      });

      final res = await dio.post(
        '/api/ctg/tests/t1/submit',
        options: Options(extra: {'idempotencyKey': 'idem-submit-42'}),
      );

      expect(res.statusCode, 200);
      expect(retriedOptions?.headers['Idempotency-Key'], 'idem-submit-42');
      expect(retriedOptions?.headers['Authorization'], 'Bearer rotated_token');
    });

    test('ignores blank extra.idempotencyKey and keeps explicit header', () async {
      RequestOptions? capturedBlank;
      RequestOptions? capturedExplicit;
      dio.httpClientAdapter = MockHttpClientAdapter((options) async {
        if (options.path == '/api/blank') {
          capturedBlank = options;
        } else {
          capturedExplicit = options;
        }
        return jsonResponse({'ok': true}, 200);
      });

      await dio.post('/api/blank', options: Options(extra: {'idempotencyKey': '   '}));
      await dio.post(
        '/api/explicit',
        options: Options(
          headers: {'Idempotency-Key': 'caller-key'},
          extra: {'idempotencyKey': 'extra-key'},
        ),
      );

      expect(capturedBlank?.headers.containsKey('Idempotency-Key'), isFalse);
      expect(capturedExplicit?.headers['Idempotency-Key'], 'caller-key');
    });
  });

  group('dioProvider Configuration', () {
    test('configures baseUrl, 30s connect / 60s receive timeouts, Accept header, and AuthInterceptor', () {
      const testConfig = AppConfig(
        baseUrl: 'https://api.example.com',
        isRelease: false,
      );
      final container = ProviderContainer(
        overrides: [
          appConfigProvider.overrideWithValue(testConfig),
          sessionStorageProvider.overrideWithValue(sessionStorage),
          sessionManagerProvider.overrideWithValue(sessionManager),
        ],
      );
      addTearDown(container.dispose);

      final client = container.read(dioProvider);

      expect(client.options.baseUrl, 'https://api.example.com');
      expect(client.options.connectTimeout, const Duration(seconds: 30));
      expect(client.options.receiveTimeout, const Duration(seconds: 60));
      expect(client.options.headers['Accept'], 'application/json');
      expect(client.interceptors.whereType<AuthInterceptor>(), hasLength(1));
    });
  });
}
