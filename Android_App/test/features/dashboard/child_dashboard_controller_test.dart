import 'package:eklavya_app/core/network/api_error.dart';
import 'package:eklavya_app/core/network/api_result.dart';
import 'package:eklavya_app/core/session/session.dart';
import 'package:eklavya_app/features/child/data/dto/child_home_dtos.dart';
import 'package:eklavya_app/features/child/data/dto/dashboard_habit_dtos.dart';
import 'package:eklavya_app/features/dashboard/domain/repositories/child_dashboard_repository.dart';
import 'package:eklavya_app/features/dashboard/presentation/controllers/child_dashboard_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockDashboardRepository extends Mock
    implements ChildDashboardRepository {}

void main() {
  late _MockDashboardRepository repository;
  late ChildDashboardController controller;

  const studentSession = Session(
    token: 'stu_jwt',
    refreshToken: 'stu_ref',
    actorId: 'child_99',
    displayName: 'Aarav Sharma',
    linkedParentId: 'parent_1',
    isStudent: true,
    obtainedAtEpochMs: 100000,
    expiresInSeconds: 86400,
  );

  const sampleToday = HermesTodayDto(
    daysUntilExam: 42,
    chatTurnsToday: 2,
    chatDailyCap: 30,
    plan: 'premium',
    streakDays: 9,
    xp: 820,
    lockedTopics: ['Rotational Motion'],
    examScope: ['JEE_MAIN'],
    completionPct: 24.0,
  );

  const sampleTest = TestMetadata(
    testId: 'diag_1',
    examType: 'JEE_MAIN',
    studentId: 'child_99',
    status: 'scheduled',
  );

  const sampleMonths = <MonthlyHeatmapDto>[
    MonthlyHeatmapDto(
      month: '2026-10',
      dailyTargetQuestions: 20,
      days: [HeatmapDayDto(date: '2026-10-10', solvedCount: 22, targetMet: true)],
      longestStreak: 4,
      currentStreak: 2,
    ),
    MonthlyHeatmapDto(
      month: '2026-11',
      dailyTargetQuestions: 20,
      days: [HeatmapDayDto(date: '2026-11-11', solvedCount: 25, targetMet: true)],
      longestStreak: 6,
      currentStreak: 3,
    ),
    MonthlyHeatmapDto(
      month: '2026-12',
      dailyTargetQuestions: 20,
      days: [HeatmapDayDto(date: '2026-12-18', solvedCount: 30, targetMet: true)],
      longestStreak: 9,
      currentStreak: 5,
    ),
  ];

  const sampleLeague = LeagueStandingsDto(
    currentLeague: 'Gold',
    userRank: 2,
    totalCompetitors: 30,
    weeklyPoints: 710,
    nextLeagueThreshold: 900,
    topRankers: [
      LeagueRankerDto(rank: 1, name: 'Diya', points: 890),
      LeagueRankerDto(rank: 2, name: 'Aarav', points: 710),
      LeagueRankerDto(rank: 3, name: 'Kabir', points: 640),
    ],
  );

  const sampleDose = DailyDoseDto(
    doseId: 'dose_123',
    date: '2026-12-18',
    examId: 'jee_main',
    totalQuestions: 2,
    streakBonusPoints: 50,
    questions: [
      DailyDoseQuestionDto(
        id: 'q1',
        questionNumber: 1,
        subject: 'Physics',
        chapter: 'Kinematics',
        type: 'MCQ',
        statementHtml: '<p>Unit of force?</p>',
        options: [DailyDoseOptionDto(key: 'A', html: '<p>Newton</p>')],
      ),
      DailyDoseQuestionDto(
        id: 'q2',
        questionNumber: 2,
        subject: 'Chemistry',
        chapter: 'Mole Concept',
        type: 'NAT',
        statementHtml: '<p>pH of 0.01M HCl?</p>',
        options: [],
      ),
    ],
  );

  setUp(() {
    repository = _MockDashboardRepository();
    controller = ChildDashboardController(
      repository: repository,
      sessionReader: (_) async => studentSession,
      clockNow: DateTime(2026, 12, 18),
      autoLoad: false,
    );
  });

  group('ChildDashboardController section isolation & sprint flow', () {
    test('one failing section never blanks the remaining loaded sections (GAP-043)',
        () async {
      when(
        () => repository.loadDashboard(
          studentId: 'child_99',
          months: ['2026-10', '2026-11', '2026-12'],
        ),
      ).thenAnswer(
        (_) async => const ChildDashboardBundle(
          today: ApiSuccess(sampleToday),
          assignedTests: ApiFailure(
            ApiError(
              code: 'TESTS_DOWN',
              message: 'Diagnostic list service unavailable',
              httpStatus: 503,
            ),
          ),
          heatmapMonths: ApiSuccess(sampleMonths),
          league: ApiSuccess(sampleLeague),
          dailyDose: ApiSuccess(sampleDose),
        ),
      );

      await controller.loadDashboard();

      expect(controller.state.greetingName, 'Aarav Sharma');
      expect(controller.state.today?.daysUntilExam, 42);
      expect(controller.state.conceptWallActive, isTrue);
      expect(controller.state.conceptWallTopic, 'Rotational Motion');
      expect(
        controller.state.testsError?.message,
        'Diagnostic list service unavailable',
      );
      expect(controller.state.tests, isEmpty);
      expect(controller.state.activeHeatmap?.month, '2026-12');
      expect(controller.state.league?.currentLeague, 'Gold');
      expect(controller.state.dose?.doseId, 'dose_123');

      // Section retry recovers failed tests without disturbing loaded sections.
      when(() => repository.getAssignedTests('child_99'))
          .thenAnswer((_) async => const ApiSuccess([sampleTest]));

      await controller.retryTests();
      expect(controller.state.testsError, isNull);
      expect(controller.state.tests, [sampleTest]);
      expect(controller.state.today?.daysUntilExam, 42);
    });

    test('selectHeatmapMonth switches across the 3 loaded months cleanly',
        () async {
      when(
        () => repository.loadDashboard(
          studentId: 'child_99',
          months: ['2026-10', '2026-11', '2026-12'],
        ),
      ).thenAnswer(
        (_) async => const ChildDashboardBundle(
          today: ApiSuccess(sampleToday),
          assignedTests: ApiSuccess([sampleTest]),
          heatmapMonths: ApiSuccess(sampleMonths),
          league: ApiSuccess(sampleLeague),
          dailyDose: ApiSuccess(sampleDose),
        ),
      );

      await controller.loadDashboard();
      expect(controller.state.activeHeatmap?.month, '2026-12');

      controller.selectHeatmapMonth(0);
      expect(controller.state.activeHeatmap?.month, '2026-10');

      controller.selectHeatmapMonth(1);
      expect(controller.state.activeHeatmap?.month, '2026-11');
    });

    test('submitDoseSprint posts answers and refreshes today, heatmap & league',
        () async {
      when(
        () => repository.loadDashboard(
          studentId: 'child_99',
          months: ['2026-10', '2026-11', '2026-12'],
        ),
      ).thenAnswer(
        (_) async => const ChildDashboardBundle(
          today: ApiSuccess(sampleToday),
          assignedTests: ApiSuccess([sampleTest]),
          heatmapMonths: ApiSuccess(sampleMonths),
          league: ApiSuccess(sampleLeague),
          dailyDose: ApiSuccess(sampleDose),
        ),
      );

      await controller.loadDashboard();

      controller
        ..answerDoseQuestion('q1', 'A')
        ..answerDoseQuestion('q2', '2');

      when(() => repository.submitDailyDose(any())).thenAnswer(
        (_) async => const ApiSuccess(
          DailyDoseResultDto(
            date: '2026-12-18',
            attempted: 2,
            correct: 2,
            incorrect: 0,
            pointsEarned: 70,
            weeklyPointsTotal: 780,
          ),
        ),
      );
      when(() => repository.getHermesToday())
          .thenAnswer((_) async => const ApiSuccess(sampleToday));
      when(() => repository.getHeatmapMonths(['2026-10', '2026-11', '2026-12']))
          .thenAnswer((_) async => const ApiSuccess(sampleMonths));
      when(() => repository.getLeagueStandings())
          .thenAnswer((_) async => const ApiSuccess(sampleLeague));

      final ok = await controller.submitDoseSprint();
      expect(ok, isTrue);
      expect(controller.state.doseCompleted, isTrue);
      expect(controller.state.doseResult?.pointsEarned, 70);
      verify(() => repository.getHermesToday()).called(1);
      verify(() => repository.getLeagueStandings()).called(1);
    });
  });
}
