import 'package:eklavya_app/core/network/api_error.dart';
import 'package:eklavya_app/core/network/api_result.dart';
import 'package:eklavya_app/core/session/session.dart';
import 'package:eklavya_app/core/session/session_manager.dart';
import 'package:eklavya_app/core/session/session_providers.dart';
import 'package:eklavya_app/core/session/session_scope.dart';
import 'package:eklavya_app/features/schedule/data/dto/schedule_dtos.dart';
import 'package:eklavya_app/features/schedule/domain/models/schedule_models.dart';
import 'package:eklavya_app/features/schedule/domain/repositories/schedule_repository.dart';
import 'package:eklavya_app/features/schedule/presentation/pages/child_schedule_page.dart';
import 'package:eklavya_app/features/schedule/presentation/pages/day_detail_page.dart';
import 'package:eklavya_app/features/schedule/presentation/providers/schedule_providers.dart';
import 'package:eklavya_app/features/schedule/presentation/widgets/schedule_progress_header.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _ChildSessionMgr implements SessionManager {
  @override
  Session? get currentSession => const Session(
        token: 'child_tok',
        refreshToken: 'ref',
        actorId: 'child_83',
        displayName: 'Student 83',
        isStudent: true,
        obtainedAtEpochMs: 0,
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
  Future<String> requireToken(Role role) async => 'child_tok';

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

class _Task83ScheduleRepo implements ParentScheduleRepository, ChildScheduleRepository {
  Schedule? activeSchedule;
  ApiError? summaryError;
  List<DueRevisionItem> dueRevisions = const [];
  TopicMaterialBundle? materialBundle;

  final List<String> markedRevisionIds = <String>[];
  final List<String> trackedMaterialActions = <String>[];

  @override
  Future<ApiResult<Schedule?>> getActiveSchedule(String studentId) async =>
      ApiSuccess(activeSchedule);

  @override
  Future<ApiResult<ProgressSummary>> getProgressSummary(String scheduleId) async {
    if (summaryError != null) return ApiFailure(summaryError!);
    return const ApiSuccess(
      ProgressSummary(
        totalDays: 4,
        daysCompleted: 1,
        completionPercentage: 25.0,
        currentStudyStreak: 3,
        daysUntilExam: 90,
      ),
    );
  }

  @override
  Future<ApiResult<List<TodayTopicItem>>> getTodayEnrichment(String scheduleId) async =>
      const ApiSuccess<List<TodayTopicItem>>(<TodayTopicItem>[]);

  @override
  Future<ApiResult<List<DueRevisionItem>>> getDueRevisions(String studentId) async =>
      ApiSuccess(dueRevisions);

  @override
  Future<ApiResult<void>> markRevisionComplete({
    required String studentId,
    required String topicId,
  }) async {
    markedRevisionIds.add(topicId);
    return const ApiSuccess<void>(null);
  }

  @override
  Future<ApiResult<TopicMaterialBundle>> resolveStudyMaterials({
    required String examType,
    required String subject,
    required String topic,
    List<String> subtopics = const [],
    String? studentId,
  }) async {
    return ApiSuccess(
      materialBundle ??
          TopicMaterialBundle(examType: examType, subject: subject, topic: topic),
    );
  }

  @override
  Future<ApiResult<void>> trackStudyMaterialProgress({
    required String studentId,
    required String materialId,
    required String action,
    int timeSpentMin = 0,
  }) async {
    trackedMaterialActions.add('$materialId:$action');
    return const ApiSuccess<void>(null);
  }

  @override
  Future<ApiResult<ProgressUpdate>> updateProgress(ProgressUpdate update) async =>
      ApiSuccess(update);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late SharedPreferences prefs;
  late _Task83ScheduleRepo repo;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    prefs = await SharedPreferences.getInstance();
    repo = _Task83ScheduleRepo();
  });

  Widget wrap(Widget child) {
    return ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        sessionManagerProvider.overrideWithValue(_ChildSessionMgr()),
        scheduleRepositoryProvider.overrideWithValue(repo),
        parentScheduleRepositoryProvider.overrideWithValue(repo),
        childScheduleRepositoryProvider.overrideWithValue(repo),
      ],
      child: MaterialApp(home: child),
    );
  }

  const multiDaySchedule = Schedule(
    scheduleId: 'sch_83',
    studentId: 'child_83',
    analyticsId: 'an_83',
    examType: 'JEE_MAIN',
    examDate: '2027-04-01',
    generatedDate: '2026-12-18',
    totalDays: 4,
    dailyStudyHours: 4.0,
    days: [
      ScheduleDay(
        dayNumber: 1,
        scheduleDate: '2026-12-18',
        totalHours: 3.0,
        completed: true,
        completionPercentage: 100.0,
        topics: [
          DailyTopic(
            topic: 'Vectors & Units',
            subject: 'Physics',
            priority: 'MEDIUM',
            estimatedHours: 3.0,
          ),
        ],
      ),
      ScheduleDay(
        dayNumber: 2,
        scheduleDate: '2026-12-19',
        totalHours: 4.0,
        completed: false,
        completionPercentage: 0.0,
        topics: [
          DailyTopic(
            topic: 'Atomic Structure',
            subject: 'Chemistry',
            priority: 'HIGH',
            estimatedHours: 2.0,
          ),
        ],
      ),
      ScheduleDay(
        dayNumber: 3,
        scheduleDate: '2026-12-20',
        totalHours: 4.0,
        completed: false,
        completionPercentage: 0.0,
        topics: [
          DailyTopic(
            topic: 'Quadratic Equations',
            subject: 'Mathematics',
            priority: 'HIGH',
            estimatedHours: 2.0,
          ),
        ],
      ),
    ],
  );

  Future<void> pumpFrame(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
  }

  group('Task 8.3 Child Schedule & Day Detail Widget Tests', () {
    testWidgets('ScheduleProgressHeader computes local math when summary is empty and shows lavender bar', (tester) async {
      await tester.pumpWidget(
        wrap(
          const Scaffold(
            body: ScheduleProgressHeader(
              schedule: multiDaySchedule,
              summary: ProgressSummary(),
            ),
          ),
        ),
      );
      await pumpFrame(tester);

      // 1 of 4 totalDays completed = 25%
      expect(find.text('1 / 4 Days'), findsOneWidget);
      expect(find.text('25%'), findsOneWidget);
      expect(find.byKey(const Key('schedule_progress_lavender_bar')), findsOneWidget);
    });

    testWidgets('week strip selection updates day list and due-revision mark-complete calls API', (tester) async {
      tester.view.physicalSize = const Size(412, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      repo.activeSchedule = multiDaySchedule;
      repo.dueRevisions = const [
        DueRevisionItem(
          topicId: 'top_rev_9',
          topicName: 'Thermodynamics Revision',
          subject: 'Physics',
          lastStudied: '2026-12-10',
          dueDate: '2026-12-18',
          priority: 'high',
          estimatedTimeHours: 1.5,
        ),
      ];

      await tester.pumpWidget(wrap(const ChildSchedulePage()));
      await pumpFrame(tester);

      expect(find.text('Atomic Structure'), findsOneWidget);
      expect(find.text('Due revision (1)'), findsOneWidget);

      // Select Day 3 in WeekStripView -> list updates so Day 2 is no longer listed above Day 3
      await tester.tap(find.text('20'));
      await pumpFrame(tester);

      expect(find.text('Atomic Structure'), findsNothing);
      expect(find.text('Quadratic Equations'), findsOneWidget);

      // Switch to Due Revision tab and mark complete
      await tester.tap(find.byKey(const Key('tab_due_revision')));
      await pumpFrame(tester);

      expect(find.text('Thermodynamics Revision'), findsOneWidget);
      await tester.tap(find.byKey(const Key('due_revision_complete_top_rev_9')));
      await pumpFrame(tester);

      expect(repo.markedRevisionIds, ['top_rev_9']);
      expect(find.text('Thermodynamics Revision'), findsNothing);
    });

    testWidgets('summary section error leaves main schedule visible (GAP-043)', (tester) async {
      tester.view.physicalSize = const Size(412, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      repo.activeSchedule = multiDaySchedule;
      repo.summaryError = const ApiError(
        code: 'SERVER_ERROR',
        message: 'Summary endpoint temporarily offline',
        httpStatus: 500,
        type: ApiErrorType.server,
      );

      await tester.pumpWidget(wrap(const ChildSchedulePage()));
      await pumpFrame(tester);

      expect(find.text('Summary endpoint temporarily offline'), findsOneWidget);
      expect(find.text('Atomic Structure'), findsOneWidget);
    });

    testWidgets('DayDetailPage task sheet opens StudyMaterialsPanel rendering pdf, video, notes, practice & resume_material_id', (tester) async {
      tester.view.physicalSize = const Size(412, 892);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      repo.materialBundle = const TopicMaterialBundle(
        examType: 'JEE_MAIN',
        subject: 'Chemistry',
        topic: 'Atomic Structure',
        resumeMaterialId: 'm_vid',
        completedCount: 1,
        totalCount: 4,
        materials: [
          StudyMaterial(
            materialId: 'm_pdf',
            kind: StudyMaterialKind.pdf,
            title: 'NCERT Chemistry PDF',
            url: 'https://ncert.nic.in/atom.pdf',
            completed: true,
          ),
          StudyMaterial(
            materialId: 'm_vid',
            kind: StudyMaterialKind.video,
            title: 'Bohr Model Video',
            url: 'https://youtube.com/watch?v=123456',
            durationMin: 18,
            resumeFrom: 'm_vid',
          ),
          StudyMaterial(
            materialId: 'm_notes',
            kind: StudyMaterialKind.notes,
            title: 'Quantum Numbers Notes',
            resolvedContent: r'Energy: $E_n = -\frac{13.6}{n^2}$ eV',
          ),
          StudyMaterial(
            materialId: 'm_prac',
            kind: StudyMaterialKind.practice,
            title: 'Atomic Practice Sprint',
          ),
        ],
      );

      await tester.pumpWidget(
        wrap(
          DayDetailPage(
            scheduleId: 'sch_83',
            dayNumber: 2,
            day: multiDaySchedule.days[1],
            schedule: multiDaySchedule,
          ),
        ),
      );
      await pumpFrame(tester);

      // Tap Chemistry task card to open Task Sheet with StudyMaterialsPanel
      await tester.tap(find.byKey(const Key('day_task_card_Atomic Structure')));
      await pumpFrame(tester);

      expect(find.byKey(const Key('day_task_detail_sheet')), findsOneWidget);
      expect(find.byKey(const Key('study_material_resume_card')), findsOneWidget);
      expect(find.text('Bohr Model Video'), findsWidgets);

      // 1. Open PDF viewer sheet
      await tester.ensureVisible(find.byKey(const Key('study_material_item_m_pdf')));
      await tester.tap(find.byKey(const Key('study_material_item_m_pdf')));
      await pumpFrame(tester);
      expect(find.byKey(const Key('material_viewer_pdf')), findsOneWidget);
      Navigator.of(tester.element(find.byKey(const Key('material_viewer_pdf')))).pop();
      await pumpFrame(tester);

      // 2. Open Video viewer sheet
      await tester.ensureVisible(find.byKey(const Key('study_material_item_m_vid')));
      await tester.tap(find.byKey(const Key('study_material_item_m_vid')));
      await pumpFrame(tester);
      expect(find.byKey(const Key('material_viewer_video')), findsOneWidget);
      Navigator.of(tester.element(find.byKey(const Key('material_viewer_video')))).pop();
      await pumpFrame(tester);

      // 3. Open Notes viewer sheet
      await tester.ensureVisible(find.byKey(const Key('study_material_item_m_notes')));
      await tester.tap(find.byKey(const Key('study_material_item_m_notes')));
      await pumpFrame(tester);
      expect(find.byKey(const Key('material_viewer_notes')), findsOneWidget);
      Navigator.of(tester.element(find.byKey(const Key('material_viewer_notes')))).pop();
      await pumpFrame(tester);

      // 4. Open Practice viewer sheet
      await tester.ensureVisible(find.byKey(const Key('study_material_item_m_prac')));
      await tester.tap(find.byKey(const Key('study_material_item_m_prac')));
      await pumpFrame(tester);
      expect(find.byKey(const Key('material_viewer_practice')), findsOneWidget);

      expect(
        repo.trackedMaterialActions,
        containsAll(<String>['m_pdf:view', 'm_vid:view', 'm_notes:view', 'm_prac:view']),
      );
    });
  });
}
