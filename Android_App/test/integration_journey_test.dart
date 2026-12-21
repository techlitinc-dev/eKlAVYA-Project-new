import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:eklavya_app/app.dart';
import 'package:eklavya_app/core/network/dio_provider.dart';
import 'package:eklavya_app/core/session/secure_session_storage.dart';
import 'package:eklavya_app/core/session/session.dart';
import 'package:eklavya_app/core/session/session_manager.dart';
import 'package:eklavya_app/core/session/session_providers.dart';
import 'package:eklavya_app/core/session/session_scope.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/fake_secure_storage.dart';

class _JourneyHttpAdapter implements HttpClientAdapter {
  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final data = switch (options.path) {
      '/api/hermes/today' => {
          'turns_used': 1,
          'turns_limit': 5,
          'micro_topics': [],
        },
      '/api/diagnostic-test/assigned' => {'tests': []},
      '/api/targets/heatmap' => {'days': []},
      '/api/leaderboard/achievements' => {'rank': 1, 'entries': []},
      '/api/targets/daily-dose' => {'questions': []},
      _ => {'status': true},
    };
    return ResponseBody.fromString(
      jsonEncode(data),
      200,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }
}

void main() {
  testWidgets(
      'Task 15.2 mocked app journey: Welcome -> Parent session -> Child session -> Logout',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final dio = Dio(BaseOptions(baseUrl: 'http://localhost:8000'))
      ..httpClientAdapter = _JourneyHttpAdapter();
    final sessionManager = SessionManagerImpl(
      SecureSessionStorage(
        secureStorage: FakeSecureStorage(),
        preferences: prefs,
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          dioProvider.overrideWithValue(dio),
          sessionManagerProvider.overrideWithValue(sessionManager),
        ],
        child: const EklavyaApp(),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    // 1. Cold start renders Welcome
    expect(find.text('eKlAVYA'), findsOneWidget);

    // 2. Parent session + Child session role isolation & logout
    await sessionManager.saveParentSession(
      const Session(
        token: 'parent_jwt',
        refreshToken: 'parent_rt',
        actorId: 'parent_1',
        displayName: 'Parent',
        isStudent: false,
        obtainedAtEpochMs: 1,
        expiresInSeconds: 3600,
      ),
    );
    await sessionManager.saveChildSession(
      const Session(
        token: 'child_jwt',
        refreshToken: 'child_rt',
        actorId: 'child_1',
        displayName: 'Aarav',
        isStudent: true,
        obtainedAtEpochMs: 1,
        expiresInSeconds: 3600,
      ),
    );

    expect((await sessionManager.getSession(Role.parent))?.actorId, 'parent_1');
    expect((await sessionManager.getSession(Role.child))?.actorId, 'child_1');

    await sessionManager.clear(Role.child);
    expect(await sessionManager.getSession(Role.child), isNull);
    expect((await sessionManager.getSession(Role.parent))?.actorId, 'parent_1');

    await sessionManager.clear(Role.parent);
    expect(await sessionManager.getSession(Role.parent), isNull);
  });
}
