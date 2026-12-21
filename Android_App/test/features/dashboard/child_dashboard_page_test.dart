import 'package:eklavya_app/core/design_system/eklavya_theme.dart';
import 'package:eklavya_app/core/network/api_error.dart';
import 'package:eklavya_app/core/network/api_result.dart';
import 'package:eklavya_app/core/session/session.dart';
import 'package:eklavya_app/features/child/data/dto/child_home_dtos.dart';
import 'package:eklavya_app/features/child/data/dto/dashboard_habit_dtos.dart';
import 'package:eklavya_app/features/dashboard/domain/repositories/child_dashboard_repository.dart';
import 'package:eklavya_app/features/dashboard/presentation/controllers/child_dashboard_controller.dart';
import 'package:eklavya_app/features/dashboard/presentation/pages/child_dashboard_page.dart';
import 'package:eklavya_app/features/dashboard/presentation/providers/dashboard_providers.dart';
import 'package:eklavya_app/router/routes.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

class _MockDashboardRepository extends Mock
    implements ChildDashboardRepository {}

void main() {
  late _MockDashboardRepository repository;
  late List<String> navigatedRoutes;

  const studentSession = Session(
    token: 'stu_jwt',
    refreshToken: 'stu_ref',
    actorId: 'child_1',
    displayName: 'Aarav Sharma',
    linkedParentId: 'parent_1',
    isStudent: true,
    obtainedAtEpochMs: 100000,
    expiresInSeconds: 86400,
  );

  setUp(() {
    repository = _MockDashboardRepository();
    navigatedRoutes = <String>[];
  });

  Widget buildApp({bool autoLoad = true}) {
    final router = GoRouter(
      initialLocation: AppRoutes.childDashboard,
      routes: [
        GoRoute(
          path: AppRoutes.childDashboard,
          builder: (context, state) => const ChildDashboardPage(),
        ),
        GoRoute(
          path: AppRoutes.childMentor,
          builder: (context, state) {
            navigatedRoutes.add(AppRoutes.childMentor);
            return const Scaffold(body: Text('MentorRoute'));
          },
        ),
        GoRoute(
          path: AppRoutes.childTestInstructions,
          builder: (context, state) {
            navigatedRoutes.add(state.uri.toString());
            return const Scaffold(body: Text('InstructionsRoute'));
          },
        ),
        GoRoute(
          path: AppRoutes.childPyq,
          builder: (context, state) {
            navigatedRoutes.add(AppRoutes.childPyq);
            return const Scaffold(body: Text('PyqRoute'));
          },
        ),
        GoRoute(
          path: AppRoutes.childCtgStep1,
          builder: (context, state) {
            navigatedRoutes.add(AppRoutes.childCtgStep1);
            return const Scaffold(body: Text('CustomTestRoute'));
          },
        ),
        GoRoute(
          path: AppRoutes.childRevision,
          builder: (context, state) => const Scaffold(body: Text('RevisionRoute')),
        ),
        GoRoute(
          path: AppRoutes.childTools,
          builder: (context, state) => const Scaffold(body: Text('ToolsRoute')),
        ),
        GoRoute(
          path: AppRoutes.childSettings,
          builder: (context, state) => const Scaffold(body: Text('SettingsRoute')),
        ),
      ],
    );

    return ProviderScope(
      overrides: [
        childDashboardRepositoryProvider.overrideWithValue(repository),
        dashboardControllerProvider.overrideWith(
          (ref) => ChildDashboardController(
            repository: repository,
            sessionReader: (_) async => studentSession,
            clockNow: DateTime(2026, 12, 18),
            autoLoad: autoLoad,
          ),
        ),
      ],
      child: MaterialApp.router(
        theme: EklavyaTheme.lightTheme,
        routerConfig: router,
      ),
    );
  }

  group('ChildDashboardPage Task 6.2 sections & GAP-043', () {
    testWidgets(
        'renders all populated sections, 3-month heatmap pager, top-3 podium, and route taps',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(430, 932));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      when(
        () => repository.loadDashboard(
          studentId: 'child_1',
          months: ['2026-10', '2026-11', '2026-12'],
        ),
      ).thenAnswer(
        (_) async => const ChildDashboardBundle(
          today: ApiSuccess(
            HermesTodayDto(
              daysUntilExam: 48,
              chatTurnsToday: 2,
              chatDailyCap: 40,
              plan: 'free',
              streakDays: 7,
              xp: 950,
              lockedTopics: ['Electrostatics'],
              examScope: ['JEE_MAIN'],
              completionPct: 18.0,
            ),
          ),
          assignedTests: ApiSuccess([
            TestMetadata(
              testId: 'diag_1',
              examType: 'JEE_MAIN',
              studentId: 'child_1',
              status: 'scheduled',
            ),
            TestMetadata(
              testId: 'diag_2',
              examType: 'NEET',
              studentId: 'child_1',
              status: 'in_progress',
            ),
            TestMetadata(
              testId: 'diag_3',
              examType: 'JEE_ADVANCED',
              studentId: 'child_1',
              status: 'completed',
            ),
          ]),
          heatmapMonths: ApiSuccess([
            MonthlyHeatmapDto(
              month: '2026-10',
              dailyTargetQuestions: 20,
              days: [
                HeatmapDayDto(date: '2026-10-05', solvedCount: 24, targetMet: true),
              ],
              longestStreak: 3,
              currentStreak: 1,
            ),
            MonthlyHeatmapDto(
              month: '2026-11',
              dailyTargetQuestions: 20,
              days: [
                HeatmapDayDto(date: '2026-11-12', solvedCount: 12, targetMet: false),
              ],
              longestStreak: 5,
              currentStreak: 2,
            ),
            MonthlyHeatmapDto(
              month: '2026-12',
              dailyTargetQuestions: 20,
              days: [
                HeatmapDayDto(date: '2026-12-18', solvedCount: 30, targetMet: true),
              ],
              longestStreak: 7,
              currentStreak: 7,
            ),
          ]),
          league: ApiSuccess(
            LeagueStandingsDto(
              currentLeague: 'Gold',
              userRank: 2,
              totalCompetitors: 40,
              weeklyPoints: 720,
              nextLeagueThreshold: 900,
              topRankers: [
                LeagueRankerDto(rank: 1, name: 'Diya', points: 890),
                LeagueRankerDto(rank: 2, name: 'Aarav', points: 720),
                LeagueRankerDto(rank: 3, name: 'Rohan', points: 610),
              ],
            ),
          ),
          dailyDose: ApiSuccess(
            DailyDoseDto(
              doseId: 'dose_1',
              date: '2026-12-18',
              examId: 'jee_main',
              totalQuestions: 5,
              streakBonusPoints: 50,
              questions: [
                DailyDoseQuestionDto(
                  id: 'dq_1',
                  questionNumber: 1,
                  subject: 'Physics',
                  chapter: 'Optics',
                  type: 'MCQ',
                  statementHtml: '<p>Focal length?</p>',
                  options: [DailyDoseOptionDto(key: 'A', html: '<p>10 cm</p>')],
                ),
              ],
            ),
          ),
        ),
      );

      await tester.pumpWidget(buildApp());
      await tester.pumpAndSettle();

      // Header countdown + Concept Wall
      expect(find.text('Hello, Aarav Sharma!'), findsOneWidget);
      expect(find.text('48'), findsOneWidget);
      expect(find.text('48 Days Remaining'), findsOneWidget);
      expect(find.text('Concept Wall: Electrostatics'), findsOneWidget);

      // Assigned tests with Scheduled / In Progress / Submitted pills
      expect(find.text('Scheduled'), findsOneWidget);
      expect(find.text('In Progress'), findsOneWidget);
      expect(find.text('Submitted'), findsOneWidget);

      // Scroll to Daily Dose, Heatmap, League Top-3 Podium & Quick Links
      final listFinder = find.byType(ListView).first;
      await tester.drag(listFinder, const Offset(0, -450));
      await tester.pumpAndSettle();

      expect(find.text('Start Daily Dose'), findsOneWidget);
      expect(find.text('Consistency Heatmap'), findsOneWidget);
      expect(find.text('2026-12'), findsOneWidget);
      expect(find.byKey(const Key('heatmap_cell_2026-12-18')), findsOneWidget);

      // Month pager navigates to 2026-11
      await tester.tap(find.byKey(const Key('heatmap_prev_month')));
      await tester.pumpAndSettle();
      expect(find.text('2026-11'), findsOneWidget);

      await tester.drag(listFinder, const Offset(0, -650));
      await tester.pumpAndSettle();

      // Weekly League + Top-3 podium + Quick links
      expect(find.text('Weekly League'), findsOneWidget);
      expect(find.text('GOLD'), findsOneWidget);
      expect(find.text('Top 3 Podium'), findsOneWidget);
      expect(find.byKey(const Key('podium_rank_1')), findsOneWidget);
      expect(find.byKey(const Key('podium_rank_2')), findsOneWidget);
      expect(find.byKey(const Key('podium_rank_3')), findsOneWidget);

      await tester.dragUntilVisible(
        find.text('PYQ Practice'),
        listFinder,
        const Offset(0, -200),
      );
      await tester.pumpAndSettle();

      expect(find.text('PYQ Practice'), findsOneWidget);
      expect(find.text('Custom Test'), findsOneWidget);
      expect(find.text('Revision'), findsOneWidget);
      expect(find.text('Tools'), findsOneWidget);

      // Tapping PYQ Quick Link navigates cleanly.
      await tester.tap(find.byKey(const Key('quick_link_${AppRoutes.childPyq}')));
      await tester.pumpAndSettle();
      expect(navigatedRoutes, contains(AppRoutes.childPyq));
      expect(find.text('PyqRoute'), findsOneWidget);
    });

    testWidgets(
        'handles per-section empty states and inline error retry without blanking other sections',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(430, 932));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      when(
        () => repository.loadDashboard(
          studentId: 'child_1',
          months: ['2026-10', '2026-11', '2026-12'],
        ),
      ).thenAnswer(
        (_) async => const ChildDashboardBundle(
          today: ApiSuccess(
            HermesTodayDto(
              daysUntilExam: 21,
              chatTurnsToday: 0,
              chatDailyCap: 25,
              plan: 'free',
              streakDays: 3,
              xp: 300,
              lockedTopics: [],
              examScope: ['NEET'],
              completionPct: 10.0,
            ),
          ),
          assignedTests: ApiFailure(
            ApiError(
              code: 'BACKEND_500',
              message: 'Tests temporarily unavailable',
              httpStatus: 500,
            ),
          ),
          heatmapMonths: ApiSuccess([]),
          league: ApiSuccess(
            LeagueStandingsDto(
              currentLeague: 'Bronze',
              userRank: 1,
              totalCompetitors: 1,
              weeklyPoints: 50,
              nextLeagueThreshold: 200,
              topRankers: [],
            ),
          ),
          dailyDose: ApiSuccess(
            DailyDoseDto(
              doseId: 'empty',
              date: '2026-12-18',
              examId: 'neet',
              totalQuestions: 0,
              streakBonusPoints: 0,
              questions: [],
            ),
          ),
        ),
      );

      when(() => repository.getAssignedTests('child_1')).thenAnswer(
        (_) async => const ApiSuccess([
          TestMetadata(
            testId: 'diag_recovered',
            examType: 'NEET',
            studentId: 'child_1',
            status: 'scheduled',
          ),
        ]),
      );

      await tester.pumpWidget(buildApp());
      await tester.pumpAndSettle();

      // Countdown still renders cleanly while Assigned Tests shows inline error!
      expect(find.text('21 Days Remaining'), findsOneWidget);
      expect(find.byKey(const Key('concept_wall_banner')), findsNothing);
      expect(find.text('Could Not Load Tests'), findsOneWidget);
      expect(find.text('Tests temporarily unavailable'), findsOneWidget);

      // Tapping inline Retry recovers the Assigned Tests section.
      await tester.tap(find.text('Retry').first);
      await tester.pumpAndSettle();
      expect(find.text('Could Not Load Tests'), findsNothing);
      expect(find.text('Test ID: diag_recovered'), findsOneWidget);

      // Empty states render for empty Daily Dose & Heatmap.
      await tester.drag(find.byType(ListView).first, const Offset(0, -450));
      await tester.pumpAndSettle();
      expect(find.text('No Daily Dose Today'), findsOneWidget);
      expect(find.text('No Activity Logged Yet'), findsOneWidget);
    });
  });
}
