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
import 'package:eklavya_app/features/schedule/presentation/pages/child_schedule_page.dart';
import 'package:eklavya_app/features/schedule/presentation/pages/day_detail_page.dart';
import 'package:eklavya_app/features/schedule/presentation/pages/parent_schedule_viewer_page.dart';
import 'package:eklavya_app/features/schedule/presentation/pages/schedule_history_page.dart';
import 'package:eklavya_app/features/schedule/presentation/providers/schedule_providers.dart';
import 'package:eklavya_app/features/schedule/presentation/widgets/day_completion_sheet.dart';
import 'package:eklavya_app/features/schedule/presentation/widgets/day_filter_bar.dart';
import 'package:eklavya_app/features/schedule/presentation/widgets/regenerate_dialog.dart';
import 'package:eklavya_app/features/schedule/presentation/widgets/schedule_progress_header.dart';
import 'package:eklavya_app/features/schedule/presentation/widgets/week_strip_view.dart';

class MockScheduleRepo implements ParentScheduleRepository, ChildScheduleRepository {
  Schedule? activeSchedule;
  List<Schedule> historyList = [];
  ProgressSummary progressSummary = const ProgressSummary();
  List<TodayTopicItem> todayEnrichment = [];
  ProgressUpdate? lastSubmittedProgress;

  @override
  Future<ApiResult<Schedule>> generateSchedule(ScheduleRequest request) async {
    return ApiSuccess(activeSchedule!);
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
    return ApiSuccess(historyList);
  }

  @override
  Future<ApiResult<ProgressSummary>> getProgressSummary(String scheduleId) async {
    return ApiSuccess(progressSummary);
  }

  @override
  Future<ApiResult<List<TodayTopicItem>>> getTodayEnrichment(String scheduleId) async {
    return ApiSuccess(todayEnrichment);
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
    lastSubmittedProgress = update;
    return ApiSuccess(update);
  }

  @override
  Future<Schedule?> getCachedSchedule(String studentId) async => null;

  @override
  Future<void> cacheSchedule(String studentId, Schedule schedule) async {}

  @override
  Future<void> clearCachedSchedule(String studentId) async {}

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

class MockAnalyticsRepo implements AnalyticsRepository {
  List<AnalyticsReport> history = [];

  @override
  Future<ApiResult<List<AnalyticsReport>>> getStudentHistory(String studentId, {int limit = 10, int offset = 0}) async {
    return ApiSuccess(history);
  }

  @override
  Future<ApiResult<AnalyticsInsights>> getInsights(String analyticsId) async {
    throw UnimplementedError();
  }

  @override
  Future<ApiResult<AnalyticsReport>> getReport(String analyticsId) async {
    throw UnimplementedError();
  }

  @override
  Future<ApiResult<List<PriorityTopic>>> getWeakTopics(String analyticsId) async {
    throw UnimplementedError();
  }
}

class MockSessionManager implements SessionManager {
  @override
  Session? get currentSession => const Session(
        token: 'token_123',
        refreshToken: 'refresh_123',
        actorId: 'child_student_1',
        displayName: 'Test Child',
        isStudent: true,
        obtainedAtEpochMs: 1000,
        expiresInSeconds: 3600,
      );

  @override
  Role? get currentScope => Role.child;

  @override
  Stream<Session?> get activeSession => Stream.value(currentSession);

  @override
  Future<void> clear(Role role) async {}

  @override
  Future<Session?> getSession(Role role) async => currentSession;

  @override
  Future<String> requireToken(Role role) async => 'token_123';

  @override
  Future<void> saveChildSession(Session session) async {}

  @override
  Future<void> saveParentSession(Session session) async {}

  @override
  Future<void> saveSession(Role role, Session session) async {}

  @override
  Future<void> switchTo(Role role) async {}

  @override
  Future<void> updateTokens(Role role, String token, String refreshToken, {int? expiresInSeconds}) async {}
}

void main() {
  late SharedPreferences testPreferences;
  late MockScheduleRepo mockScheduleRepo;
  late MockAnalyticsRepo mockAnalyticsRepo;
  late MockSessionManager mockSessionManager;

  const testDay = ScheduleDay(
    dayNumber: 1,
    scheduleDate: '2026-11-20',
    subjects: ['Physics'],
    topics: [
      DailyTopic(
        topic: 'Optics & Wave Motion',
        subject: 'Physics',
        priority: 'high',
        estimatedHours: 3.0,
        subtopics: ['Refraction', 'Total Internal Reflection'],
        resources: ['NCERT Chapter 9'],
        goals: ['Understand critical angle'],
      ),
    ],
    totalHours: 4.0,
    milestones: ['Solve 20 numerical problems'],
    completed: false,
    completionPercentage: 0.0,
  );

  const testSchedule = Schedule(
    scheduleId: 'sched_page_test_1',
    studentId: 'child_student_1',
    analyticsId: 'analytics_test_1',
    examType: 'JEE_MAIN',
    examDate: '2027-04-15',
    generatedDate: '2026-11-17T12:00:00Z',
    totalDays: 120,
    dailyStudyHours: 4.0,
    status: 'active',
    days: [testDay],
    revisionDays: [110],
    practiceTestDays: [115],
    bufferDays: [30],
  );

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    testPreferences = await SharedPreferences.getInstance();
    mockScheduleRepo = MockScheduleRepo();
    mockScheduleRepo.activeSchedule = testSchedule;
    mockAnalyticsRepo = MockAnalyticsRepo();
    mockSessionManager = MockSessionManager();
  });

  Widget buildTestableWidget(Widget child) {
    return ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(testPreferences),
        sessionManagerProvider.overrideWithValue(mockSessionManager),
        scheduleRepositoryProvider.overrideWithValue(mockScheduleRepo),
        parentScheduleRepositoryProvider.overrideWithValue(mockScheduleRepo),
        childScheduleRepositoryProvider.overrideWithValue(mockScheduleRepo),
        analyticsRepositoryProvider.overrideWithValue(mockAnalyticsRepo),
      ],
      child: MaterialApp(
        home: child,
      ),
    );
  }

  group('Schedule UI & Pages Tests', () {
    testWidgets('ScheduleProgressHeader renders response-derived percentage and stats', (tester) async {
      await tester.pumpWidget(
        buildTestableWidget(
          const Scaffold(
            body: ScheduleProgressHeader(
              schedule: testSchedule,
              summary: ProgressSummary(
                totalDays: 120,
                daysCompleted: 30,
                completionPercentage: 25.0,
                currentStudyStreak: 7,
                daysUntilExam: 148,
              ),
            ),
          ),
        ),
      );

      expect(find.text('25%'), findsOneWidget);
      expect(find.text('30 / 120 Days'), findsOneWidget);
      expect(find.text('7 Days'), findsOneWidget);
      expect(find.text('148 Days'), findsOneWidget);
      expect(find.text('4.0 hrs'), findsOneWidget);
    });

    testWidgets('WeekStripView renders days and handles day selection', (tester) async {
      int? selectedDay;
      await tester.pumpWidget(
        buildTestableWidget(
          Scaffold(
            body: WeekStripView(
              days: const [testDay],
              selectedDayNumber: 1,
              onDaySelected: (d) => selectedDay = d,
            ),
          ),
        ),
      );

      expect(find.byType(WeekStripView), findsOneWidget);
      await tester.tap(find.byType(InkWell).first);
      expect(selectedDay, 1);
    });

    testWidgets('DayFilterBar switches chips and renders counts', (tester) async {
      DayFilterType currentFilter = DayFilterType.all;
      await tester.pumpWidget(
        buildTestableWidget(
          Scaffold(
            body: DayFilterBar(
              selectedFilter: currentFilter,
              revisionCount: 5,
              practiceCount: 3,
              bufferCount: 2,
              onFilterSelected: (f) => currentFilter = f,
            ),
          ),
        ),
      );

      expect(find.text('All'), findsOneWidget);
      expect(find.text('Revision (5)'), findsOneWidget);
      expect(find.text('Practice (3)'), findsOneWidget);
      expect(find.text('Buffer (2)'), findsOneWidget);

      await tester.tap(find.text('Revision (5)'));
      expect(currentFilter, DayFilterType.revision);
    });

    testWidgets('ChildSchedulePage shows empty state when active schedule is null', (tester) async {
      mockScheduleRepo.activeSchedule = null;

      await tester.pumpWidget(
        buildTestableWidget(
          const ChildSchedulePage(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('No Active Schedule'), findsOneWidget);
      expect(
        find.textContaining('No active schedule — your parent can generate one'),
        findsOneWidget,
      );
    });

    testWidgets('ChildSchedulePage displays loaded schedule cards and today focus', (tester) async {
      mockScheduleRepo.activeSchedule = testSchedule;
      mockScheduleRepo.todayEnrichment = [
        const TodayTopicItem(topic: 'Optics Focus', subject: 'Physics', estimatedHours: 2.0),
      ];

      await tester.pumpWidget(
        buildTestableWidget(
          const ChildSchedulePage(),
        ),
      );
      // Controlled frame pumping: ScheduleCard renders GlassProgress with a repeating sheen animation.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));

      expect(find.text('My Study Schedule'), findsOneWidget);
      expect(find.text('Today Priority Focus'), findsOneWidget);
      expect(find.text('Day 1'), findsWidgets);
      expect(find.text('Optics & Wave Motion'), findsOneWidget);
    });

    testWidgets('ParentScheduleViewerPage renders active plan and overflow options', (tester) async {
      mockScheduleRepo.activeSchedule = testSchedule;

      await tester.pumpWidget(
        buildTestableWidget(
          const ParentScheduleViewerPage(childId: 'child_student_1'),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));

      expect(find.text('Study Plan'), findsOneWidget);
      expect(find.byIcon(Icons.history), findsOneWidget);
      expect(find.byIcon(Icons.more_vert), findsOneWidget);
      expect(find.text('Optics & Wave Motion'), findsOneWidget);
    });

    testWidgets('DayDetailPage renders topics, subtopics, resources, and child completion action', (tester) async {
      await tester.pumpWidget(
        buildTestableWidget(
          const DayDetailPage(
            scheduleId: 'sched_test_01',
            dayNumber: 1,
            day: testDay,
            schedule: testSchedule,
            isParent: false,
          ),
        ),
      );

      expect(find.text('Day 1'), findsWidgets);
      expect(find.text('Optics & Wave Motion'), findsOneWidget);
      expect(find.text('Refraction'), findsOneWidget);
      expect(find.text('NCERT Chapter 9'), findsOneWidget);
      expect(find.text('Understand critical angle'), findsOneWidget);
      expect(find.text('Solve 20 numerical problems'), findsOneWidget);

      await tester.scrollUntilVisible(find.text('Mark Day Complete'), 100);
      expect(find.text('Mark Day Complete'), findsOneWidget);
    });

    testWidgets('DayDetailPage displays read-only note when accessed by parent', (tester) async {
      await tester.pumpWidget(
        buildTestableWidget(
          const DayDetailPage(
            scheduleId: 'sched_test_01',
            dayNumber: 1,
            day: testDay,
            schedule: testSchedule,
            isParent: true,
          ),
        ),
      );

      await tester.scrollUntilVisible(
        find.text('Study progress is marked by your child directly from their dashboard.'),
        100,
      );
      expect(
        find.text('Study progress is marked by your child directly from their dashboard.'),
        findsOneWidget,
      );
      expect(find.text('Mark Day Complete'), findsNothing);
    });

    testWidgets('DayCompletionSheet allows submitting day progress with topic times', (tester) async {
      ProgressUpdate? submittedUpdate;

      await tester.pumpWidget(
        buildTestableWidget(
          Scaffold(
            body: DayCompletionSheet(
              scheduleId: 'sched_page_test_1',
              day: testDay,
              onProgressUpdated: (u) => submittedUpdate = u,
            ),
          ),
        ),
      );

      expect(find.text('Mark Day 1 Complete'), findsOneWidget);
      expect(find.text('Completed'), findsOneWidget);
      expect(find.text('Save Progress'), findsOneWidget);

      await tester.tap(find.text('Save Progress'));
      await tester.pumpAndSettle();

      expect(submittedUpdate, isNotNull);
      expect(submittedUpdate!.scheduleId, 'sched_page_test_1');
      expect(submittedUpdate!.dayNumber, 1);
      expect(submittedUpdate!.status, 'completed');
    });

    testWidgets('ScheduleHistoryPage renders history list and empty state', (tester) async {
      mockScheduleRepo.historyList = [testSchedule];

      await tester.pumpWidget(
        buildTestableWidget(
          const ScheduleHistoryPage(childId: 'child_student_1'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Schedule History'), findsOneWidget);
      expect(find.text('JEE_MAIN'), findsOneWidget);
      expect(find.text('ACTIVE'), findsOneWidget);
    });

    testWidgets('RegenerateDialog collects current day number and invokes parent regenerate', (tester) async {
      Schedule? regenerated;

      await tester.pumpWidget(
        buildTestableWidget(
          Scaffold(
            body: RegenerateDialog(
              schedule: testSchedule,
              onRegenerated: (s) => regenerated = s,
            ),
          ),
        ),
      );

      expect(find.text('Regenerate Study Plan'), findsOneWidget);
      expect(find.textContaining('consequences', skipOffstage: false), findsNothing);
      expect(find.textContaining('Days from day 1 onward will be re-planned'), findsOneWidget);

      await tester.tap(find.text('Regenerate'));
      await tester.pumpAndSettle();

      expect(regenerated, isNotNull);
      expect(regenerated!.scheduleId, 'sched_page_test_1');
    });
  });
}
