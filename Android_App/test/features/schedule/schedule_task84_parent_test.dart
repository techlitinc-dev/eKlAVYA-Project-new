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
import 'package:eklavya_app/features/schedule/presentation/pages/parent_schedule_viewer_page.dart';
import 'package:eklavya_app/features/schedule/presentation/pages/schedule_generate_page.dart';
import 'package:eklavya_app/features/schedule/presentation/pages/schedule_history_page.dart';
import 'package:eklavya_app/features/schedule/presentation/providers/schedule_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _ParentSessionMgr implements SessionManager {
  @override
  Session? get currentSession => const Session(
        token: 'parent_tok',
        refreshToken: 'ref',
        actorId: 'parent_84',
        displayName: 'Priya Parent',
        isStudent: false,
        obtainedAtEpochMs: 0,
        expiresInSeconds: 3600,
      );

  @override
  Role? get currentScope => Role.parent;

  @override
  Stream<Session?> get activeSession => Stream.value(currentSession);

  @override
  Future<void> clear(Role role) async {}

  @override
  Future<Session?> getSession(Role role) async => currentSession;

  @override
  Future<String> requireToken(Role role) async => 'parent_tok';

  @override
  Future<void> saveChildSession(Session session) async {}

  @override
  Future<void> saveParentSession(Session session) async {}

  @override
  Future<void> saveSession(Role role, Session session) async {}

  @override
  Future<void> switchTo(Role role) async {}

  @override
  Future<void> updateTokens(
    Role role,
    String token,
    String refreshToken, {
    int? expiresInSeconds,
  }) async {}
}

class _Task84ScheduleRepo implements ParentScheduleRepository, ChildScheduleRepository {
  Map<String, Schedule?> activeByStudent = {};
  Map<String, List<Schedule>> historyByStudent = {};
  ApiError? generateError;
  bool returnPendingFirst = false;
  int pollCalls = 0;

  String? lastRegenerateReason;
  final List<String> fetchedActiveFor = <String>[];
  final List<String> fetchedHistoryFor = <String>[];

  @override
  Future<ApiResult<Schedule?>> getActiveSchedule(String studentId) async {
    fetchedActiveFor.add(studentId);
    return ApiSuccess(activeByStudent[studentId]);
  }

  @override
  Future<ApiResult<List<Schedule>>> getStudentHistory(
    String studentId, {
    int limit = 10,
  }) async {
    fetchedHistoryFor.add(studentId);
    return ApiSuccess(historyByStudent[studentId] ?? const <Schedule>[]);
  }

  @override
  Future<ApiResult<ProgressSummary>> getProgressSummary(String scheduleId) async =>
      const ApiSuccess(ProgressSummary(totalDays: 2, daysCompleted: 1));

  @override
  Future<ApiResult<List<TodayTopicItem>>> getTodayEnrichment(String scheduleId) async =>
      const ApiSuccess<List<TodayTopicItem>>(<TodayTopicItem>[]);

  @override
  Future<ApiResult<Schedule>> generateSchedule(ScheduleRequest request) async {
    if (generateError != null) return ApiFailure(generateError!);
    return ApiSuccess(
      Schedule(
        scheduleId: 'sch_poll_1',
        studentId: request.studentId,
        analyticsId: request.analyticsId,
        examType: request.examType,
        examDate: request.examDate,
        generatedDate: '2026-12-18',
        totalDays: 10,
        dailyStudyHours: request.dailyStudyHours,
        status: returnPendingFirst ? 'pending' : 'active',
        source: 'gemini',
      ),
    );
  }

  @override
  Future<ApiResult<ScheduleGenerationStatus>> getGenerationStatus(
    String scheduleOrJobId,
  ) async {
    pollCalls++;
    if (pollCalls == 1) {
      return const ApiSuccess(
        ScheduleGenerationStatus(status: 'pending', stepLabel: 'Planning days'),
      );
    }
    return const ApiSuccess(
      ScheduleGenerationStatus(
        status: 'completed',
        schedule: Schedule(
          scheduleId: 'sch_poll_1',
          studentId: 'child_a',
          analyticsId: 'an_1',
          examType: 'JEE_MAIN',
          examDate: '2027-04-15',
          generatedDate: '2026-12-18',
          totalDays: 10,
          dailyStudyHours: 4.0,
          status: 'active',
          source: 'gemini',
        ),
      ),
    );
  }

  @override
  Future<ApiResult<Schedule>> regenerateSchedule(
    String scheduleId,
    int currentDay, {
    String? reason,
  }) async {
    lastRegenerateReason = reason;
    return const ApiSuccess(
      Schedule(
        scheduleId: 'sch_regen_1',
        studentId: 'child_a',
        analyticsId: 'an_1',
        examType: 'JEE_MAIN',
        examDate: '2027-04-15',
        generatedDate: '2026-12-18',
        totalDays: 10,
        dailyStudyHours: 4.0,
        status: 'active',
        source: 'gemini',
      ),
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Task84AnalyticsRepo implements AnalyticsRepository {
  final List<String> fetchedHistoryFor = <String>[];

  @override
  Future<ApiResult<List<AnalyticsReport>>> getStudentHistory(
    String studentId, {
    int limit = 10,
    int offset = 0,
  }) async {
    fetchedHistoryFor.add(studentId);
    return ApiSuccess([
      AnalyticsReport(
        analyticsId: 'an_$studentId',
        overview: AnalyticsOverview(
          testId: 't_$studentId',
          studentId: studentId,
          examType: 'JEE_MAIN',
          totalScore: 190,
          maxScore: 300,
          percentage: 63.3,
          accuracy: 78.0,
          totalQuestions: 75,
          attempted: 60,
          correct: 47,
          incorrect: 13,
          unattempted: 15,
        ),
      ),
    ]);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late SharedPreferences prefs;
  late _Task84ScheduleRepo scheduleRepo;
  late _Task84AnalyticsRepo analyticsRepo;

  const twoChildren = <Map<String, dynamic>>[
    <String, dynamic>{'child_id': 'child_a', 'name': 'Aarav'},
    <String, dynamic>{'child_id': 'child_b', 'name': 'Diya'},
  ];

  const activeChildA = Schedule(
    scheduleId: 'sch_a',
    studentId: 'child_a',
    analyticsId: 'an_a',
    examType: 'JEE_MAIN',
    examDate: '2027-04-01',
    generatedDate: '2026-12-18T10:00:00Z',
    totalDays: 2,
    dailyStudyHours: 4.0,
    status: 'active',
    source: 'gemini',
    days: [
      ScheduleDay(
        dayNumber: 1,
        scheduleDate: '2026-12-18',
        totalHours: 2.0,
        completed: true,
        completionPercentage: 100.0,
        topics: [
          DailyTopic(
            topic: 'Electrostatics (Aarav)',
            subject: 'Physics',
            priority: 'HIGH',
            estimatedHours: 2.0,
          ),
        ],
      ),
      ScheduleDay(
        dayNumber: 2,
        scheduleDate: '2026-12-19',
        totalHours: 2.0,
        completed: false,
        completionPercentage: 0.0,
        topics: [
          DailyTopic(
            topic: 'Magnetism',
            subject: 'Physics',
            priority: 'MEDIUM',
            estimatedHours: 2.0,
          ),
        ],
      ),
    ],
  );

  const activeChildB = Schedule(
    scheduleId: 'sch_b',
    studentId: 'child_b',
    analyticsId: 'an_b',
    examType: 'NEET',
    examDate: '2027-05-05',
    generatedDate: '2026-12-17T10:00:00Z',
    totalDays: 1,
    dailyStudyHours: 5.0,
    status: 'completed',
    source: 'fallback',
    days: [
      ScheduleDay(
        dayNumber: 1,
        scheduleDate: '2026-12-17',
        totalHours: 3.0,
        completed: true,
        completionPercentage: 100.0,
        topics: [
          DailyTopic(
            topic: 'Cell Biology (Diya)',
            subject: 'Biology',
            priority: 'HIGH',
            estimatedHours: 3.0,
          ),
        ],
      ),
    ],
  );

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    prefs = await SharedPreferences.getInstance();
    scheduleRepo = _Task84ScheduleRepo();
    analyticsRepo = _Task84AnalyticsRepo();
  });

  Widget wrap(Widget child, {List<Map<String, dynamic>> children = twoChildren}) {
    return ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        sessionManagerProvider.overrideWithValue(_ParentSessionMgr()),
        scheduleRepositoryProvider.overrideWithValue(scheduleRepo),
        parentScheduleRepositoryProvider.overrideWithValue(scheduleRepo),
        childScheduleRepositoryProvider.overrideWithValue(scheduleRepo),
        analyticsRepositoryProvider.overrideWithValue(analyticsRepo),
        parentLinkedChildrenProvider.overrideWith((_) => children),
      ],
      child: MaterialApp(home: child),
    );
  }

  Future<void> pumpFrame(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
  }

  group('Task 8.4 Parent Generation, Viewer & History Tests', () {
    test('ScheduleGenerateController polls pending job with backoff intervals and handles 503 honestly', () async {
      final sleeps = <int>[];
      scheduleRepo.returnPendingFirst = true;

      final controller = ScheduleGenerateController(
        parentScheduleRepository: scheduleRepo,
        analyticsRepository: analyticsRepo,
        childId: 'child_a',
        delayFn: (d) async => sleeps.add(d.inSeconds),
      );
      await Future<void>.delayed(Duration.zero);

      controller.setExamDate(DateTime.now().add(const Duration(days: 60)));
      await controller.submitForm();

      expect(sleeps, [2, 4]);
      expect(controller.state.isGenerating, isFalse);
      expect(controller.state.generationStep, ScheduleGenerationStep.finalizing);
      expect(controller.state.generatedSchedule?.scheduleId, 'sch_poll_1');

      // Now simulate 503 AI unconfigured
      scheduleRepo.generateError = const ApiError(
        code: 'SERVICE_UNAVAILABLE',
        message: 'Gemini not configured',
        httpStatus: 503,
        type: ApiErrorType.server,
      );

      final failController = ScheduleGenerateController(
        parentScheduleRepository: scheduleRepo,
        analyticsRepository: analyticsRepo,
        childId: 'child_a',
      );
      await Future<void>.delayed(Duration.zero);
      failController.setExamDate(DateTime.now().add(const Duration(days: 60)));
      await failController.submitForm(bypassExistingCheck: true);

      expect(failController.state.isAiUnavailable, isTrue);
      expect(failController.state.generationError, 'AI planner unavailable, try later');
      expect(failController.state.generatedSchedule, isNull);
    });

    testWidgets('ScheduleGeneratePage displays child context, live step labels, honest 503 UI, and multi-child switch', (tester) async {
      scheduleRepo.generateError = const ApiError(
        code: 'SERVICE_UNAVAILABLE',
        message: 'Gemini unconfigured',
        httpStatus: 503,
        type: ApiErrorType.server,
      );

      await tester.pumpWidget(
        wrap(const ScheduleGeneratePage(childId: 'child_a')),
      );
      await pumpFrame(tester);

      expect(find.byKey(const Key('schedule_parent_child_selector')), findsOneWidget);
      expect(find.byKey(const Key('schedule_generate_child_card')), findsOneWidget);
      expect(find.text('Aarav'), findsWidgets);

      // Switch child to Diya -> refetches child_b analytics
      await tester.tap(find.byKey(const ValueKey<String>('schedule_child_chip_child_b')));
      await pumpFrame(tester);
      expect(analyticsRepo.fetchedHistoryFor, containsAll(['child_a', 'child_b']));

      // Trigger 503 error UI cleanly
      final container = ProviderScope.containerOf(
        tester.element(find.byType(ScheduleGeneratePage)),
      );
      final ctrl = container.read(scheduleGenerateControllerProvider('child_b').notifier);
      ctrl.setExamDate(DateTime.now().add(const Duration(days: 60)));
      await ctrl.submitForm(bypassExistingCheck: true);
      await pumpFrame(tester);

      expect(find.byKey(const Key('schedule_ai_unavailable_card')), findsOneWidget);
      expect(find.text('AI planner unavailable, try later'), findsOneWidget);
    });

    testWidgets('ParentScheduleViewerPage renders adherence minutes, multi-child refetch, and RegenerateDialog reasons', (tester) async {
      tester.view.physicalSize = const Size(412, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      scheduleRepo.activeByStudent = {
        'child_a': activeChildA,
        'child_b': activeChildB,
      };

      await tester.pumpWidget(
        wrap(const ParentScheduleViewerPage(childId: 'child_a')),
      );
      await pumpFrame(tester);

      expect(find.byKey(const Key('parent_adherence_summary_card')), findsOneWidget);
      expect(find.text('120 / 240 min completed'), findsOneWidget);
      expect(find.text('Electrostatics (Aarav)'), findsOneWidget);

      // Switch child to Diya -> refetches active schedule for child_b
      await tester.tap(find.byKey(const ValueKey<String>('schedule_child_chip_child_b')));
      await pumpFrame(tester);

      expect(scheduleRepo.fetchedActiveFor, containsAll(['child_a', 'child_b']));
      expect(find.text('Cell Biology (Diya)'), findsOneWidget);

      // Open RegenerateDialog via inline Regenerate button, pick PRACTICE_TEST reason & submit
      await tester.tap(find.byKey(const Key('parent_regenerate_inline_button')));
      await pumpFrame(tester);

      expect(find.byKey(const ValueKey<String>('regenerate_reason_MISSED_SESSION')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey<String>('regenerate_reason_PRACTICE_TEST')));
      await pumpFrame(tester);

      await tester.tap(
        find.descendant(
          of: find.byType(Dialog),
          matching: find.text('Regenerate'),
        ),
      );
      await pumpFrame(tester);

      expect(scheduleRepo.lastRegenerateReason, 'PRACTICE_TEST');
    });

    testWidgets('ScheduleHistoryPage shows date range, Current, gemini/fallback badges, and multi-child switch', (tester) async {
      scheduleRepo.historyByStudent = {
        'child_a': [activeChildA, activeChildB.copyWith(studentId: 'child_a')],
        'child_b': [activeChildB],
      };

      await tester.pumpWidget(
        wrap(const ScheduleHistoryPage(childId: 'child_a')),
      );
      await pumpFrame(tester);

      expect(find.text('Current'), findsOneWidget);
      expect(find.text('Gemini AI'), findsOneWidget);
      expect(find.text('Fallback'), findsOneWidget);
      expect(find.text('ACTIVE'), findsOneWidget);
      expect(find.text('COMPLETED'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey<String>('schedule_child_chip_child_b')));
      await pumpFrame(tester);

      expect(scheduleRepo.fetchedHistoryFor, containsAll(['child_a', 'child_b']));
      expect(find.text('Current'), findsNothing);
      expect(find.text('Fallback'), findsOneWidget);
    });
  });
}
