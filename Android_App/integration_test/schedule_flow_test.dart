import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:eklavya_app/core/network/api_error.dart';
import 'package:eklavya_app/core/network/api_result.dart';
import 'package:eklavya_app/core/session/session.dart';
import 'package:eklavya_app/core/session/session_manager.dart';
import 'package:eklavya_app/core/session/session_providers.dart';
import 'package:eklavya_app/core/session/session_scope.dart';
import 'package:eklavya_app/features/analytics/data/dto/analytics_dtos.dart';
import 'package:eklavya_app/features/analytics/domain/repositories/analytics_repository.dart';
import 'package:eklavya_app/features/analytics/presentation/providers/analytics_providers.dart';
import 'package:eklavya_app/features/schedule/data/dto/schedule_dtos.dart';
import 'package:eklavya_app/features/schedule/domain/models/schedule_models.dart';
import 'package:eklavya_app/features/schedule/domain/repositories/schedule_repository.dart';
import 'package:eklavya_app/features/schedule/presentation/controllers/schedule_generate_controller.dart';
import 'package:eklavya_app/features/schedule/presentation/pages/child_schedule_page.dart';
import 'package:eklavya_app/features/schedule/presentation/pages/day_detail_page.dart';
import 'package:eklavya_app/features/schedule/presentation/pages/parent_schedule_viewer_page.dart';
import 'package:eklavya_app/features/schedule/presentation/pages/schedule_generate_page.dart';
import 'package:eklavya_app/features/schedule/presentation/pages/schedule_history_page.dart';
import 'package:eklavya_app/features/schedule/presentation/providers/schedule_providers.dart';

class FakeIntegrationSessionManager implements SessionManager {
  Role role = Role.parent;

  @override
  Role? get currentScope => role;

  @override
  Session? get currentSession => Session(
        token: role == Role.parent ? 'integ_parent_token' : 'integ_child_token',
        refreshToken: 'integ_refresh_token',
        actorId: 'student_integ_001',
        displayName: 'Test Integration User',
        isStudent: role == Role.child,
        obtainedAtEpochMs: 1730000000,
        expiresInSeconds: 3600,
      );

  @override
  Stream<Session?> get activeSession => Stream.value(currentSession);

  @override
  Future<void> clear(Role role) async {}

  @override
  Future<Session?> getSession(Role role) async => currentSession;

  @override
  Future<String> requireToken(Role role) async =>
      role == Role.parent ? 'integ_parent_token' : 'integ_child_token';

  @override
  Future<void> saveChildSession(Session session) async {}

  @override
  Future<void> saveParentSession(Session session) async {}

  @override
  Future<void> saveSession(Role role, Session session) async {}

  @override
  Future<void> switchTo(Role role) async {
    this.role = role;
  }

  @override
  Future<void> updateTokens(Role role, String token, String refreshToken, {int? expiresInSeconds}) async {}
}

class FakeIntegrationScheduleRepo implements ParentScheduleRepository, ChildScheduleRepository {
  Schedule? activeSchedule;
  List<Schedule> history = [];
  bool simulateGap6Error = false;
  ProgressUpdate? recordedProgress;

  @override
  Future<ApiResult<Schedule>> generateSchedule(ScheduleRequest request) async {
    if (simulateGap6Error) {
      return const ApiFailure(
        ApiError(
          code: 'NOT_FOUND',
          message: 'Analytics not found: analytics_integ_1',
          httpStatus: 404,
          type: ApiErrorType.server,
        ),
      );
    }

    final schedule = Schedule(
      scheduleId: 'sched_integ_real_001',
      studentId: request.studentId,
      analyticsId: request.analyticsId,
      examType: request.examType,
      examDate: request.examDate,
      generatedDate: '2026-11-17T12:00:00Z',
      totalDays: 100,
      dailyStudyHours: request.dailyStudyHours,
      status: 'active',
      days: [
        const ScheduleDay(
          dayNumber: 1,
          scheduleDate: '2026-11-18',
          subjects: ['Physics'],
          topics: [
            DailyTopic(
              topic: 'Kinematics 2D',
              subject: 'Physics',
              priority: 'critical',
              estimatedHours: 4.0,
              subtopics: ['Projectile Motion', 'Relative Velocity'],
              resources: ['HC Verma Vol 1'],
              goals: ['Solve trajectory equations'],
            ),
          ],
          totalHours: 4.0,
          completed: false,
          completionPercentage: 0.0,
        ),
      ],
      revisionDays: [90],
      practiceTestDays: [95],
      bufferDays: [25, 50],
    );
    activeSchedule = schedule;
    history.add(schedule);
    return ApiSuccess(schedule);
  }

  @override
  Future<ApiResult<Schedule?>> getActiveSchedule(String studentId) async {
    return ApiSuccess(activeSchedule);
  }

  @override
  Future<ApiResult<Schedule>> getSchedule(String scheduleId) async {
    return ApiSuccess(activeSchedule!);
  }

  @override
  Future<ApiResult<List<Schedule>>> getStudentHistory(String studentId, {int limit = 10}) async {
    return ApiSuccess(history);
  }

  @override
  Future<ApiResult<ProgressSummary>> getProgressSummary(String scheduleId) async {
    return const ApiSuccess(ProgressSummary(
      totalDays: 100,
      daysCompleted: 0,
      completionPercentage: 0.0,
      currentStudyStreak: 0,
      daysUntilExam: 150,
    ));
  }

  @override
  Future<ApiResult<List<TodayTopicItem>>> getTodayEnrichment(String scheduleId) async {
    return const ApiSuccess([]);
  }

  @override
  Future<ApiResult<Schedule>> regenerateSchedule(
    String scheduleId,
    int currentDay, {
    String? reason,
  }) async {
    return ApiSuccess(activeSchedule!);
  }

  @override
  Future<ApiResult<Schedule>> updateSchedule(String scheduleId, Map<String, dynamic> updates) async {
    return ApiSuccess(activeSchedule!);
  }

  @override
  Future<ApiResult<ProgressUpdate>> updateProgress(ProgressUpdate update) async {
    recordedProgress = update;
    return ApiSuccess(update);
  }

  @override
  Future<Schedule?> getCachedSchedule(String studentId) async => activeSchedule;

  @override
  Future<void> cacheSchedule(String studentId, Schedule schedule) async {
    activeSchedule = schedule;
  }

  @override
  Future<void> clearCachedSchedule(String studentId) async {
    activeSchedule = null;
  }

  @override
  Future<ApiResult<ScheduleGenerationStatus>> getGenerationStatus(
    String scheduleOrJobId,
  ) async =>
      ApiSuccess(
        ScheduleGenerationStatus(status: 'completed', schedule: activeSchedule),
      );

  @override
  Future<ApiResult<TopicMaterialBundle>> resolveStudyMaterials({
    required String examType,
    required String subject,
    required String topic,
    List<String> subtopics = const [],
    String? studentId,
  }) async =>
      ApiSuccess(
        TopicMaterialBundle(examType: examType, subject: subject, topic: topic),
      );

  @override
  Future<ApiResult<void>> trackStudyMaterialProgress({
    required String studentId,
    required String materialId,
    required String action,
    int timeSpentMin = 0,
  }) async =>
      const ApiSuccess<void>(null);

  @override
  Future<ApiResult<MaterialPracticeGrade>> submitStudyMaterialPractice({
    required String setId,
    required Map<String, String> answers,
  }) async =>
      ApiSuccess(
        MaterialPracticeGrade(setId: setId, total: 0, correct: 0, scorePercent: 0),
      );

  @override
  Future<ApiResult<List<DueRevisionItem>>> getDueRevisions(String studentId) async =>
      const ApiSuccess<List<DueRevisionItem>>(<DueRevisionItem>[]);

  @override
  Future<ApiResult<void>> markRevisionComplete({
    required String studentId,
    required String topicId,
  }) async =>
      const ApiSuccess<void>(null);
}

class FakeIntegrationAnalyticsRepo implements AnalyticsRepository {
  @override
  Future<ApiResult<List<AnalyticsReport>>> getStudentHistory(String studentId, {int limit = 10, int offset = 0}) async {
    return const ApiSuccess([
      AnalyticsReport(
        analyticsId: 'analytics_integ_1',
        overview: AnalyticsOverview(
          testId: 'test_integ_001',
          studentId: 'student_integ_001',
          examType: 'JEE_MAIN',
          totalScore: 210,
          maxScore: 300,
          percentage: 70.0,
          accuracy: 82.0,
          totalQuestions: 75,
          attempted: 65,
          correct: 55,
          incorrect: 10,
          unattempted: 10,
        ),
      ),
    ]);
  }

  @override
  Future<ApiResult<AnalyticsInsights>> getInsights(String analyticsId) async => throw UnimplementedError();
  @override
  Future<ApiResult<AnalyticsReport>> getReport(String analyticsId) async => throw UnimplementedError();
  @override
  Future<ApiResult<List<PriorityTopic>>> getWeakTopics(String analyticsId) async => throw UnimplementedError();
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late SharedPreferences testPrefs;
  late FakeIntegrationSessionManager sessionManager;
  late FakeIntegrationScheduleRepo scheduleRepo;
  late FakeIntegrationAnalyticsRepo analyticsRepo;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    testPrefs = await SharedPreferences.getInstance();
    sessionManager = FakeIntegrationSessionManager();
    scheduleRepo = FakeIntegrationScheduleRepo();
    analyticsRepo = FakeIntegrationAnalyticsRepo();
  });

  Widget createIntegApp(Widget home) {
    return ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(testPrefs),
        sessionManagerProvider.overrideWithValue(sessionManager),
        scheduleRepositoryProvider.overrideWithValue(scheduleRepo),
        parentScheduleRepositoryProvider.overrideWithValue(scheduleRepo),
        childScheduleRepositoryProvider.overrideWithValue(scheduleRepo),
        analyticsRepositoryProvider.overrideWithValue(analyticsRepo),
      ],
      child: MaterialApp(
        home: home,
      ),
    );
  }

  group('Personalized Schedule Integration Flow', () {
    testWidgets('Gap #6 Blocked Behavior: 404 renders backend unavailable state without local plan', (tester) async {
      scheduleRepo.simulateGap6Error = true;

      await tester.pumpWidget(
        createIntegApp(
          const ScheduleGeneratePage(childId: 'student_integ_001'),
        ),
      );
      await tester.pumpAndSettle();

      final controller = ProviderScope.containerOf(
        tester.element(find.byType(ScheduleGeneratePage)),
      ).read(scheduleGenerateControllerProvider('student_integ_001').notifier);

      controller.setExamDate(DateTime.now().add(const Duration(days: 90)));
      await controller.submitForm();
      await tester.pumpAndSettle();

      expect(find.text('BACKEND UNAVAILABLE'), findsOneWidget);
      expect(find.text('Schedule unavailable — backend change pending'), findsOneWidget);
      expect(find.textContaining('Analytics not found'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
      expect(scheduleRepo.activeSchedule, isNull);
    });

    testWidgets('Complete Parent Generate, Shared View, Child Progress, and History Flow', (tester) async {
      scheduleRepo.simulateGap6Error = false;

      // 1. Parent generates schedule
      await tester.pumpWidget(
        createIntegApp(
          const ScheduleGeneratePage(childId: 'student_integ_001'),
        ),
      );
      await tester.pumpAndSettle();

      final controller = ProviderScope.containerOf(
        tester.element(find.byType(ScheduleGeneratePage)),
      ).read(scheduleGenerateControllerProvider('student_integ_001').notifier);

      controller.setExamDate(DateTime.now().add(const Duration(days: 90)));
      await controller.submitForm();
      await tester.pumpAndSettle();

      expect(scheduleRepo.activeSchedule, isNotNull);
      expect(scheduleRepo.activeSchedule!.scheduleId, 'sched_integ_real_001');

      // 2. Parent Views Plan
      await tester.pumpWidget(
        createIntegApp(
          const ParentScheduleViewerPage(childId: 'student_integ_001'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Study Plan'), findsOneWidget);
      expect(find.text('Kinematics 2D'), findsOneWidget);

      // 3. Child Views Plan & Progress
      sessionManager.role = Role.child;
      await tester.pumpWidget(
        createIntegApp(
          const ChildSchedulePage(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('My Study Schedule'), findsOneWidget);
      expect(find.text('Kinematics 2D'), findsOneWidget);

      // 4. Child completes Day 1
      await tester.pumpWidget(
        createIntegApp(
          DayDetailPage(
            scheduleId: scheduleRepo.activeSchedule!.scheduleId,
            dayNumber: 1,
            day: scheduleRepo.activeSchedule!.days.first,
            schedule: scheduleRepo.activeSchedule!,
            isParent: false,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(find.text('Mark Day Complete'), 100);
      expect(find.text('Mark Day Complete'), findsOneWidget);
      await tester.tap(find.text('Mark Day Complete'));
      await tester.pumpAndSettle();

      expect(find.text('Save Progress'), findsOneWidget);
      await tester.tap(find.text('Save Progress'));
      await tester.pumpAndSettle();

      expect(scheduleRepo.recordedProgress, isNotNull);
      expect(scheduleRepo.recordedProgress!.status, 'completed');
      expect(scheduleRepo.recordedProgress!.dayNumber, 1);

      // 5. Parent Views History
      sessionManager.role = Role.parent;
      await tester.pumpWidget(
        createIntegApp(
          const ScheduleHistoryPage(childId: 'student_integ_001'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Schedule History'), findsOneWidget);
      expect(find.text('JEE_MAIN'), findsOneWidget);
    });
  });
}
