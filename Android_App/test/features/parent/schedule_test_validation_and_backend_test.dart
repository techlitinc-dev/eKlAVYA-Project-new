import 'dart:io';

import 'package:dio/dio.dart';
import 'package:eklavya_app/core/network/api_result.dart';
import 'package:eklavya_app/core/session/session.dart';
import 'package:eklavya_app/core/session/session_manager.dart';
import 'package:eklavya_app/core/session/session_providers.dart';
import 'package:eklavya_app/core/session/session_scope.dart';
import 'package:eklavya_app/features/parent/data/datasources/exam_remote_data_source.dart';
import 'package:eklavya_app/features/parent/data/repositories/exam_repository_impl.dart';
import 'package:eklavya_app/features/parent/presentation/controllers/schedule_test_controller.dart';
import 'package:eklavya_app/features/parent/presentation/providers/exam_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _TestSessionManager implements SessionManager {
  _TestSessionManager(this._session);
  Session? _session;
  @override Stream<Session?> get activeSession => Stream.value(_session);
  @override Session? get currentSession => _session;
  @override Role? get currentScope => Role.parent;
  @override Future<void> clear(Role role) async => _session = null;
  @override Future<Session?> getSession(Role role) async => _session;
  @override Future<String> requireToken(Role role) async => _session?.token ?? '';
  @override Future<void> saveChildSession(Session s) async {}
  @override Future<void> saveParentSession(Session s) async => _session = s;
  @override Future<void> saveSession(Role role, Session s) async => _session = s;
  @override Future<void> switchTo(Role role) async {}
  @override Future<void> updateTokens(Role role, String t, String r, {int? expiresInSeconds}) async {}
}

void main() {
  group('ScheduleTestController validation & real backend integration', () {
    testWidgets('blocks invalid submissions with visible inline messages', (tester) async {
      final repo = ExamRepositoryImpl(
        remoteDataSource: ExamRemoteDataSourceImpl(
          dio: Dio(BaseOptions(baseUrl: 'http://192.168.1.10:8000')),
        ),
      );
      final sessionMgr = _TestSessionManager(
        const Session(
          token: 'test_token',
          refreshToken: 'rt',
          actorId: 'parent_1',
          displayName: 'Parent',
          isStudent: false,
          obtainedAtEpochMs: 1,
          expiresInSeconds: 3600,
        ),
      );

      final container = ProviderContainer(
        overrides: [
          examRepositoryProvider.overrideWithValue(repo),
          sessionManagerProvider.overrideWithValue(sessionMgr),
        ],
      );
      addTearDown(container.dispose);

      // 1. All subjects at 0%
      const sZero = ScheduleTestState(
        isLoading: false,
        selectedExamType: 'JEE_MAIN',
        subjectWeights: {'Physics': 0, 'Chemistry': 0, 'Mathematics': 0},
      );
      expect(sZero.canSubmit, isFalse);
      expect(sZero.validationError, contains('Please select a target exam date'));

      // 2. Valid date, total below 100%
      final validFutureDate = DateTime.now().add(const Duration(days: 60));
      final sBelow = ScheduleTestState(
        isLoading: false,
        selectedExamType: 'JEE_MAIN',
        selectedDate: validFutureDate,
        subjectWeights: {'Physics': 20, 'Chemistry': 20, 'Mathematics': 20},
      );
      expect(sBelow.canSubmit, isFalse);
      expect(sBelow.validationError, contains('total 60%'));

      // 3. Valid date, total above 100%
      final sAbove = ScheduleTestState(
        isLoading: false,
        selectedExamType: 'JEE_MAIN',
        selectedDate: validFutureDate,
        subjectWeights: {'Physics': 50, 'Chemistry': 30, 'Mathematics': 30},
      );
      expect(sAbove.canSubmit, isFalse);
      expect(sAbove.validationError, contains('total 110%'));

      // 4. Total 100%, missing exam date
      const sNoDate = ScheduleTestState(
        isLoading: false,
        selectedExamType: 'JEE_MAIN',
        subjectWeights: {'Physics': 40, 'Chemistry': 30, 'Mathematics': 30},
      );
      expect(sNoDate.canSubmit, isFalse);
      expect(sNoDate.validationError, contains('Please select a target exam date'));

      // 5. Total 100%, invalid exam date (< 30 days)
      final sBadDate = ScheduleTestState(
        isLoading: false,
        selectedExamType: 'JEE_MAIN',
        selectedDate: DateTime.now().add(const Duration(days: 5)),
        subjectWeights: {'Physics': 40, 'Chemistry': 30, 'Mathematics': 30},
      );
      expect(sBadDate.canSubmit, isFalse);
      expect(sBadDate.validationError, contains('at least 30 days'));
    });

    testWidgets('valid submission (40/30/30 + valid date) schedules against real backend',
        (tester) async {
      await tester.runAsync(() async {
        final prevOverrides = HttpOverrides.current;
        HttpOverrides.global = null;
        addTearDown(() => HttpOverrides.global = prevOverrides);

        final ts = DateTime.now().millisecondsSinceEpoch;
        final email = 'flutter_sched_$ts@example.com';
        final phone = '+9197${(ts % 100000000).toString().padLeft(8, '0')}';

        final rawDio = Dio(BaseOptions(baseUrl: 'http://192.168.1.10:8000'));
        final regRes = await rawDio.post<Map<String, dynamic>>(
          '/api/auth/register/simple',
          data: {
            'email_address': email,
            'password': 'TestPassword@123',
            'repeat_password': 'TestPassword@123',
            'name': 'Flutter Scheduler',
            'mobile_number': phone,
            'role': 'parent',
          },
        );
        final parentId = regRes.data!['parent_id'] as String;

        final loginRes = await rawDio.post<Map<String, dynamic>>(
          '/api/auth/login/email',
          data: {'email': email, 'password': 'TestPassword@123'},
        );
        final token = loginRes.data!['token'] as String;

        final authDio = Dio(
          BaseOptions(
            baseUrl: 'http://192.168.1.10:8000',
            headers: {'Authorization': 'Bearer $token'},
          ),
        );
        final childRes = await authDio.post<Map<String, dynamic>>(
          '/api/onboarding/child',
          queryParameters: {'parent_id': parentId},
          data: {
            'name': 'Flutter Child',
            'age': 17,
            'grade': 12,
            'current_level': 'intermediate',
            'username': 'fchild_$ts',
            'password': 'ChildPassword@123',
          },
        );
        final childId = childRes.data!['child_id'] as String;

        final repo = ExamRepositoryImpl(
          remoteDataSource: ExamRemoteDataSourceImpl(dio: authDio),
        );
        final sessionMgr = _TestSessionManager(
          Session(
            token: token,
            refreshToken: 'rt',
            actorId: parentId,
            displayName: 'Flutter Scheduler',
            email: email,
            isStudent: false,
            obtainedAtEpochMs: DateTime.now().millisecondsSinceEpoch,
            expiresInSeconds: 3600,
          ),
        );

        final controller = ScheduleTestController(
          examRepository: repo,
          sessionManager: sessionMgr,
          childId: childId,
        );

        // Wait for init() to fetch real /api/onboarding/exams/available
        await Future<void>.delayed(const Duration(milliseconds: 600));
        expect(controller.state.isLoading, isFalse);
        expect(controller.state.availableExams.length, 4);

        // Set 40 / 30 / 30 and valid future date
        controller.updateWeight('Physics', 40);
        controller.updateWeight('Chemistry', 30);
        controller.updateWeight('Mathematics', 30);
        controller.selectDate(DateTime(2027, 4, 15));

        expect(controller.state.totalWeight, 100);
        expect(controller.state.canSubmit, isTrue);

        final response = await controller.submit();
        expect(response, isNotNull);
        expect(response!.examType, 'JEE_MAIN');
        expect(response.diagnosticTestId, isNotEmpty);
        expect(response.subjectPreferences['Physics'], 40);
        expect(response.subjectPreferences['Chemistry'], 30);
        expect(response.subjectPreferences['Mathematics'], 30);

        // Verify persisted in Firestore via real GET /api/diagnostic-test/student/{childId}
        final testsRes = await repo.getStudentDiagnosticTests(studentId: childId);
        expect(testsRes, isA<ApiSuccess>());
        final tests = (testsRes as ApiSuccess).data as List;
        expect(tests, isNotEmpty);
      });
    });
  });
}
