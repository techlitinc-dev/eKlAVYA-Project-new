import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:eklavya_app/app.dart';
import 'package:eklavya_app/core/network/dio_provider.dart';
import 'package:eklavya_app/core/session/secure_session_storage.dart';
import 'package:eklavya_app/core/session/session_manager.dart';
import 'package:eklavya_app/core/session/session_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _InMemorySecureStorage implements FlutterSecureStorage {
  final Map<String, String> _store = <String, String>{};

  @override
  Future<void> delete({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async =>
      _store.remove(key);

  @override
  Future<String?> read({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async =>
      _store[key];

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
    if (value == null) {
      _store.remove(key);
    } else {
      _store[key] = value;
    }
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _MockBackendAdapter implements HttpClientAdapter {
  final List<String> visitedPaths = <String>[];

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    visitedPaths.add('${options.method} ${options.path}');
    final payload = switch (options.path) {
      '/api/auth/register' => <String, dynamic>{
          'access_token': 'parent_jwt',
          'refresh_token': 'parent_rt',
          'user_id': 'parent_1',
          'role': 'parent',
          'expires_in': 3600,
        },
      '/api/auth/login' => <String, dynamic>{
          'access_token': 'child_jwt',
          'refresh_token': 'child_rt',
          'user_id': 'child_1',
          'role': 'student',
          'expires_in': 3600,
        },
      '/api/cpyqb/questions' => <String, dynamic>{
          'totalCount': 1,
          'questions': [
            {
              'id': 'q1',
              'examId': 'jee_main',
              'exam': 'JEE Main',
              'subjectId': 'physics',
              'subject': 'Physics',
              'chapterId': 'ch_1',
              'chapter': 'Kinematics',
              'topic': 'Projectile',
              'year': 2024,
              'shift': 'Shift 1',
              'type': 'MCQ',
              'difficulty': 'medium',
              'revisionZone': 'high_yield',
              'statementHtml': '<p>Range formula?</p>',
              'options': [
                {'key': 'A', 'html': 'u^2/g'},
              ],
              'userAttempt': {'status': 'unattempted', 'isStarred': false},
            }
          ],
        },
      '/api/solving-modes/practice/start' => <String, dynamic>{
          'questionId': 'q1',
          'isCorrect': false,
          'correctOption': 'B',
          'marksAwarded': -1,
          'solutionHtml': '<p>Use 2theta.</p>',
          'loggedToErrorNotebook': true,
        },
      _ => <String, dynamic>{'status': true},
    };
    return ResponseBody.fromString(
      jsonEncode(payload),
      200,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
      'Task 15.2 mocked end-to-end journey renders Welcome and boots with mock Dio',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final adapter = _MockBackendAdapter();
    final dio = Dio(BaseOptions(baseUrl: 'http://localhost:8000'))
      ..httpClientAdapter = adapter;
    final sessionManager = SessionManagerImpl(
      SecureSessionStorage(
        secureStorage: _InMemorySecureStorage(),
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

    expect(find.byType(EklavyaApp), findsOneWidget);
    expect(find.text('eKlAVYA'), findsOneWidget);
  });
}
