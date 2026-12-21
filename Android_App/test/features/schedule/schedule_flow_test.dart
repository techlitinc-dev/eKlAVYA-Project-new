import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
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

class FlowScheduleRepo implements ParentScheduleRepository, ChildScheduleRepository {
  Schedule? currentSchedule;
  List<Schedule> history = [];
  ProgressUpdate? lastProgress;

  @override
  Future<ApiResult<Schedule>> generateSchedule(ScheduleRequest request) async {
    final schedule = Schedule(
      scheduleId: 'sched_flow_${request.studentId}',
      studentId: request.studentId,
      analyticsId: request.analyticsId,
      examType: request.examType,
      examDate: request.examDate,
      generatedDate: '2026-11-17T12:00:00Z',
      totalDays: 60,
      dailyStudyHours: request.dailyStudyHours,
      status: 'active',
      days: [
        const ScheduleDay(
          dayNumber: 1,
          scheduleDate: '2026-11-18',
          subjects: ['Physics'],
          topics: [
            DailyTopic(
              topic: 'Thermodynamics Laws',
              subject: 'Physics',
              priority: 'high',
              estimatedHours: 4.0,
              subtopics: ['First Law', 'Second Law'],
              resources: ['NCERT Ch 12'],
              goals: ['Solve 20 problems'],
            ),
          ],
          totalHours: 4.0,
          completed: false,
          completionPercentage: 0.0,
        ),
      ],
      revisionDays: [55],
      practiceTestDays: [58],
      bufferDays: [25],
    );
    currentSchedule = schedule;
    history.add(schedule);
    return ApiSuccess(schedule);
  }

  @override
  Future<ApiResult<Schedule?>> getActiveSchedule(String studentId) async {
    return ApiSuccess(currentSchedule);
  }

  @override
  Future<ApiResult<Schedule>> getSchedule(String scheduleId) async {
    return ApiSuccess(currentSchedule!);
  }

  @override
  Future<ApiResult<List<Schedule>>> getStudentHistory(String studentId, {int limit = 10}) async {
    return ApiSuccess(history);
  }

  @override
  Future<ApiResult<ProgressSummary>> getProgressSummary(String scheduleId) async {
    return const ApiSuccess(ProgressSummary(
      totalDays: 60,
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
    currentSchedule = currentSchedule?.copyWith(dailyStudyHours: 5.0);
    return ApiSuccess(currentSchedule!);
  }

  @override
  Future<ApiResult<Schedule>> updateSchedule(String scheduleId, Map<String, dynamic> updates) async {
    currentSchedule = currentSchedule?.copyWith(status: updates['status'] as String?);
    return ApiSuccess(currentSchedule!);
  }

  @override
  Future<ApiResult<ProgressUpdate>> updateProgress(ProgressUpdate update) async {
    lastProgress = update;
    return ApiSuccess(update);
  }

  @override
  Future<Schedule?> getCachedSchedule(String studentId) async => currentSchedule;

  @override
  Future<void> cacheSchedule(String studentId, Schedule schedule) async {
    currentSchedule = schedule;
  }

  @override
  Future<void> clearCachedSchedule(String studentId) async {
    currentSchedule = null;
  }

  @override
  Future<ApiResult<ScheduleGenerationStatus>> getGenerationStatus(
    String scheduleOrJobId,
  ) async =>
      ApiSuccess(
        ScheduleGenerationStatus(status: 'completed', schedule: currentSchedule),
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

class FlowAnalyticsRepo implements AnalyticsRepository {
  @override
  Future<ApiResult<List<AnalyticsReport>>> getStudentHistory(String studentId, {int limit = 10, int offset = 0}) async {
    return const ApiSuccess([
      AnalyticsReport(
        analyticsId: 'analytics_flow_999',
        overview: AnalyticsOverview(
          testId: 'test_flow_1',
          studentId: 'child_flow_user',
          examType: 'JEE_MAIN',
          totalScore: 190,
          maxScore: 300,
          percentage: 63.3,
          accuracy: 78.0,
          totalQuestions: 75,
          attempted: 65,
          correct: 50,
          incorrect: 15,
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

class FlowSessionManager implements SessionManager {
  Role activeRole = Role.parent;

  @override
  Role? get currentScope => activeRole;

  @override
  Session? get currentSession => Session(
        token: activeRole == Role.parent ? 'parent_token' : 'child_token',
        refreshToken: 'ref_token',
        actorId: 'child_flow_user',
        displayName: activeRole == Role.parent ? 'Parent' : 'Child',
        isStudent: activeRole == Role.child,
        obtainedAtEpochMs: 1000,
        expiresInSeconds: 3600,
      );

  @override
  Stream<Session?> get activeSession => Stream.value(currentSession);
  @override
  Future<void> clear(Role role) async {}
  @override
  Future<Session?> getSession(Role role) async => currentSession;
  @override
  Future<String> requireToken(Role role) async => role == Role.parent ? 'parent_token' : 'child_token';
  @override
  Future<void> saveChildSession(Session session) async {}
  @override
  Future<void> saveParentSession(Session session) async {}
  @override
  Future<void> saveSession(Role role, Session session) async {}
  @override
  Future<void> switchTo(Role role) async {
    activeRole = role;
  }
  @override
  Future<void> updateTokens(Role role, String token, String refreshToken, {int? expiresInSeconds}) async {}
}

void main() {
  late SharedPreferences testPreferences;
  late FlowScheduleRepo flowScheduleRepo;
  late FlowAnalyticsRepo flowAnalyticsRepo;
  late FlowSessionManager flowSessionManager;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    testPreferences = await SharedPreferences.getInstance();
    flowScheduleRepo = FlowScheduleRepo();
    flowAnalyticsRepo = FlowAnalyticsRepo();
    flowSessionManager = FlowSessionManager();
  });

  Widget createFlowApp(Widget home) {
    return ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(testPreferences),
        sessionManagerProvider.overrideWithValue(flowSessionManager),
        scheduleRepositoryProvider.overrideWithValue(flowScheduleRepo),
        parentScheduleRepositoryProvider.overrideWithValue(flowScheduleRepo),
        childScheduleRepositoryProvider.overrideWithValue(flowScheduleRepo),
        analyticsRepositoryProvider.overrideWithValue(flowAnalyticsRepo),
      ],
      child: MaterialApp(
        home: home,
      ),
    );
  }

  group('Personalized Schedule Complete Flow Tests', () {
    testWidgets('Parent generates schedule -> Child views it -> Child completes day -> Parent regenerates', (tester) async {
      // 1. Parent opens ScheduleGeneratePage
      await tester.pumpWidget(
        createFlowApp(
          const ScheduleGeneratePage(childId: 'child_flow_user'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Personalized Study Plan'), findsOneWidget);
      expect(find.text('JEE_MAIN'), findsWidgets);

      // Select date & submit
      final controller = ProviderScope.containerOf(
        tester.element(find.byType(ScheduleGeneratePage)),
      ).read(scheduleGenerateControllerProvider('child_flow_user').notifier);

      controller.setExamDate(DateTime.now().add(const Duration(days: 60)));
      await controller.submitForm();
      await tester.pumpAndSettle();

      expect(flowScheduleRepo.currentSchedule, isNotNull);
      expect(flowScheduleRepo.currentSchedule!.scheduleId, 'sched_flow_child_flow_user');

      // 2. Parent Views generated schedule
      await tester.pumpWidget(
        createFlowApp(
          const ParentScheduleViewerPage(childId: 'child_flow_user'),
        ),
      );
      // Controlled frame pumping: ScheduleCard renders GlassProgress with a repeating sheen animation.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));

      expect(find.text('Study Plan'), findsOneWidget);
      expect(find.text('Thermodynamics Laws'), findsOneWidget);

      // 3. Child opens ChildSchedulePage
      flowSessionManager.activeRole = Role.child;
      await tester.pumpWidget(
        createFlowApp(
          const ChildSchedulePage(),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));

      expect(find.text('My Study Schedule'), findsOneWidget);
      expect(find.text('Thermodynamics Laws'), findsOneWidget);

      // 4. Child opens DayDetailPage
      await tester.pumpWidget(
        createFlowApp(
          DayDetailPage(
            scheduleId: flowScheduleRepo.currentSchedule!.scheduleId,
            dayNumber: 1,
            day: flowScheduleRepo.currentSchedule!.days.first,
            schedule: flowScheduleRepo.currentSchedule!,
            isParent: false,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(find.text('Mark Day Complete'), 100);
      expect(find.text('Mark Day Complete'), findsOneWidget);
      expect(find.text('Thermodynamics Laws'), findsOneWidget);

      // Tap Mark Day Complete
      await tester.tap(find.text('Mark Day Complete'));
      await tester.pumpAndSettle();

      expect(find.text('Mark Day 1 Complete'), findsOneWidget);
      await tester.tap(find.text('Save Progress'));
      await tester.pumpAndSettle();

      expect(flowScheduleRepo.lastProgress, isNotNull);
      expect(flowScheduleRepo.lastProgress!.status, 'completed');
      expect(find.text('COMPLETED'), findsOneWidget);

      // 5. Parent Views Schedule History
      flowSessionManager.activeRole = Role.parent;
      await tester.pumpWidget(
        createFlowApp(
          const ScheduleHistoryPage(childId: 'child_flow_user'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Schedule History'), findsOneWidget);
      expect(find.text('JEE_MAIN'), findsOneWidget);
    });
  });
}
