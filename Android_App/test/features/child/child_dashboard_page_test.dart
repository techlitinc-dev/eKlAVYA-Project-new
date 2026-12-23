import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:eklavya_app/core/network/api_error.dart';
import 'package:eklavya_app/core/network/api_result.dart';
import 'package:eklavya_app/core/session/session.dart';
import 'package:eklavya_app/core/session/session_manager.dart';
import 'package:eklavya_app/core/session/session_providers.dart';
import 'package:eklavya_app/core/session/session_scope.dart';
import 'package:eklavya_app/features/auth/data/dto/auth_dtos.dart';
import 'package:eklavya_app/features/auth/domain/repositories/session_repository.dart';
import 'package:eklavya_app/features/auth/presentation/providers/auth_providers.dart';
import 'package:eklavya_app/features/child/data/dto/child_home_dtos.dart';
import 'package:eklavya_app/features/child/data/dto/dashboard_habit_dtos.dart';
import 'package:eklavya_app/features/child/domain/repositories/child_home_repository.dart';
import 'package:eklavya_app/features/child/presentation/controllers/child_dashboard_controller.dart';
import 'package:eklavya_app/features/child/presentation/pages/child_dashboard_page.dart';
import 'package:eklavya_app/features/child/presentation/providers/child_home_providers.dart';

class MockChildHomeSessionManager implements SessionManager {
  Session? _childSession = const Session(
    token: 'child_jwt_token',
    refreshToken: 'child_refresh_token',
    actorId: 'child_test_123',
    displayName: 'Aarav Sharma',
    isStudent: true,
    obtainedAtEpochMs: 100000,
    expiresInSeconds: 86400,
  );

  Session? _parentSession = const Session(
    token: 'parent_jwt_token',
    refreshToken: 'parent_refresh_token',
    actorId: 'parent_test_123',
    displayName: 'Rajesh Sharma',
    isStudent: false,
    obtainedAtEpochMs: 100000,
    expiresInSeconds: 86400,
  );

  @override
  Stream<Session?> get activeSession => Stream.value(_childSession);

  @override
  Session? get currentSession => _childSession;

  @override
  Role? get currentScope => Role.child;

  @override
  Future<void> clear(Role role) async {
    if (role == Role.child) _childSession = null;
    if (role == Role.parent) _parentSession = null;
  }

  @override
  Future<Session?> getSession(Role role) async {
    if (role == Role.child) return _childSession;
    if (role == Role.parent) return _parentSession;
    return null;
  }

  @override
  Future<String> requireToken(Role role) async =>
      role == Role.child ? 'child_jwt_token' : 'parent_jwt_token';

  @override
  Future<void> saveChildSession(Session session) async {
    _childSession = session;
  }

  @override
  Future<void> saveParentSession(Session session) async {
    _parentSession = session;
  }

  @override
  Future<void> saveSession(Role role, Session session) async {
    if (role == Role.child) _childSession = session;
    if (role == Role.parent) _parentSession = session;
  }

  @override
  Future<void> switchTo(Role role) async {}

  @override
  Future<void> updateTokens(Role role, String token, String refreshToken, {int? expiresInSeconds}) async {}
}

class MockChildHomeRepository implements ChildHomeRepository {
  bool failTests = false;
  List<TestMetadata> mockTests = [];
  List<AnalyticsReportSummary> mockAnalytics = [];
  ScheduleSummary? mockSchedule;

  @override
  Future<ApiResult<List<TestMetadata>>> getStudentTests(
    String studentId, {
    String? status,
    int limit = 10,
    int offset = 0,
  }) async {
    if (failTests) {
      return const ApiFailure(
        ApiError(
          code: 'BACKEND_UNAVAILABLE',
          message: 'Diagnostic test service unavailable (TypeError 500 signature)',
          httpStatus: 500,
          type: ApiErrorType.server,
        ),
      );
    }
    return ApiSuccess(mockTests);
  }

  @override
  Future<ApiResult<List<AnalyticsReportSummary>>> getStudentAnalytics(
    String studentId, {
    int limit = 10,
    int offset = 0,
  }) async {
    return ApiSuccess(mockAnalytics);
  }

  @override
  Future<ApiResult<ScheduleSummary?>> getActiveSchedule(
    String studentId, {
    String statusFilter = 'active',
  }) async {
    return ApiSuccess(mockSchedule);
  }

  // Phase 10 habit-loop defaults: minimal DTOs keep legacy sections unchanged;
  // tests opt in by assigning the DTOs below.
  HermesTodayDto? mockToday;
  DailyDoseDto? mockDose;
  MonthlyHeatmapDto? mockHeatmap;
  LeagueStandingsDto? mockLeague;
  DailyDoseResultDto? mockDoseResult;
  List<DailyDoseResponseItem> submittedResponses = [];

  @override
  Future<ApiResult<HermesTodayDto>> getHermesToday() async => ApiSuccess(
        mockToday ??
            const HermesTodayDto(
              daysUntilExam: 0,
              chatTurnsToday: 0,
              chatDailyCap: 50,
              plan: 'free',
              streakDays: 0,
              xp: 0,
              lockedTopics: [],
              examScope: [],
              completionPct: 0,
            ),
      );

  @override
  Future<ApiResult<DailyDoseDto>> getDailyDose({String examId = 'jee_main'}) async =>
      ApiSuccess(
        mockDose ??
            const DailyDoseDto(
              doseId: '',
              date: '',
              examId: 'jee_main',
              totalQuestions: 0,
              streakBonusPoints: 0,
              questions: [],
            ),
      );

  @override
  Future<ApiResult<DailyDoseResultDto>> submitDailyDose(
    List<DailyDoseResponseItem> responses,
  ) async {
    submittedResponses = responses;
    return ApiSuccess(
      mockDoseResult ??
          const DailyDoseResultDto(
            date: '2026-11-23',
            attempted: 5,
            correct: 4,
            incorrect: 1,
            pointsEarned: 60,
            weeklyPointsTotal: 700,
          ),
    );
  }

  @override
  Future<ApiResult<MonthlyHeatmapDto>> getHeatmap(String month) async => ApiSuccess(
        mockHeatmap ??
            const MonthlyHeatmapDto(
              month: '2026-11',
              dailyTargetQuestions: 25,
              days: [],
              longestStreak: 0,
              currentStreak: 0,
            ),
      );

  @override
  Future<ApiResult<LeagueStandingsDto>> getLeagueStandings() async => ApiSuccess(
        mockLeague ??
            const LeagueStandingsDto(
              currentLeague: 'Bronze',
              userRank: 1,
              totalCompetitors: 1,
              weeklyPoints: 0,
              nextLeagueThreshold: null,
              topRankers: [],
            ),
      );
}

class MockAuthSessionRepository implements SessionRepository {
  bool isChildLoggedOut = false;

  @override
  Future<ApiResult<LogoutResponse>> logout(Role role) async {
    if (role == Role.child) {
      isChildLoggedOut = true;
    }
    return const ApiSuccess(LogoutResponse(message: 'Logged out successfully'));
  }

  @override
  Future<void> clearLocalSession(Role role) async {}

  @override
  Future<ApiResult<Session>> loginChild(String username, String password, {String? name}) async =>
      throw UnimplementedError();

  @override
  Future<ApiResult<Session>> loginWithEmail(String email, String password) async =>
      throw UnimplementedError();

  @override
  Future<ApiResult<Session>> loginWithGoogle(String idToken) async =>
      throw UnimplementedError();

  @override
  Future<ApiResult<Session>> loginWithPhone(String phone, String otp) async =>
      throw UnimplementedError();

  @override
  Future<ApiResult<TokenResponse>> refresh(Role role) async =>
      throw UnimplementedError();

  @override
  Future<ApiResult> restoreProfile(Role role) async => throw UnimplementedError();
}

void main() {
  late MockChildHomeSessionManager sessionManager;
  late MockChildHomeRepository homeRepository;
  late MockAuthSessionRepository authRepository;

  setUp(() {
    sessionManager = MockChildHomeSessionManager();
    homeRepository = MockChildHomeRepository();
    authRepository = MockAuthSessionRepository();
  });

  Widget buildTestableWidget(Widget child) {
    return ProviderScope(
      overrides: [
        sessionManagerProvider.overrideWithValue(sessionManager),
        childHomeRepositoryProvider.overrideWithValue(homeRepository),
        sessionRepositoryProvider.overrideWithValue(authRepository),
      ],
      child: MaterialApp(
        home: child,
      ),
    );
  }

  group('ChildDashboardPage Tests', () {
    testWidgets('renders greeting and handles honest blocked state on C5 500 without crashing',
        (tester) async {
      homeRepository.failTests = true; // Simulates backend gap #4 / 500 error
      homeRepository.mockSchedule = const ScheduleSummary(
        scheduleId: 'sched_1',
        studentId: 'child_test_123',
        examType: 'JEE MAIN',
        totalDays: 60,
        status: 'active',
      );

      await tester.pumpWidget(buildTestableWidget(const ChildDashboardPage()));
      await tester.pumpAndSettle();

      // Greeting must render student name
      expect(find.text('Hello, Aarav Sharma!'), findsOneWidget);

      // Tests error state must appear honestly without fabricating tests
      expect(find.text('Unable to Load Diagnostic Tests'), findsOneWidget);
      expect(
        find.text('Diagnostic test service unavailable (TypeError 500 signature)'),
        findsOneWidget,
      );

      // Section independence: Schedule still loads and displays!
      expect(find.text('My Study Schedule'), findsOneWidget);
      expect(find.text('JEE Main'), findsOneWidget);
      expect(find.text('60 study days planned'), findsOneWidget);
    });

    testWidgets('renders upcoming and completed tests with StatusPill when C5 succeeds',
        (tester) async {
      homeRepository.failTests = false;
      homeRepository.mockTests = [
        const TestMetadata(
          testId: 'test_upcoming_1',
          examType: 'JEE_MAIN',
          studentId: 'child_test_123',
          status: 'scheduled', // Gap #4 scheduled literal
        ),
        const TestMetadata(
          testId: 'test_completed_1',
          examType: 'NEET',
          studentId: 'child_test_123',
          status: 'completed',
        ),
      ];

      await tester.pumpWidget(buildTestableWidget(const ChildDashboardPage()));
      await tester.pumpAndSettle();

      expect(find.text('Hello, Aarav Sharma!'), findsOneWidget);
      expect(find.text('Upcoming / In Progress (1)'), findsOneWidget);
      expect(find.text('Scheduled'), findsOneWidget);
      expect(find.text('Completed (1)'), findsOneWidget);
      expect(find.text('Completed'), findsOneWidget);
    });

    testWidgets('renders AI diagnostic card when analytics reports are present',
        (tester) async {
      homeRepository.mockAnalytics = [
        const AnalyticsReportSummary(
          analyticsId: 'analytics_123',
          testId: 'test_completed_1',
          studentId: 'child_test_123',
        ),
      ];

      await tester.pumpWidget(buildTestableWidget(const ChildDashboardPage()));
      await tester.pumpAndSettle();

      expect(find.text('Diagnostic Analysis Ready'), findsOneWidget);
      expect(find.byKey(const Key('view_results_card_button')), findsOneWidget);
    });

    testWidgets('renders empty schedule card when no active schedule exists',
        (tester) async {
      homeRepository.mockSchedule = null;

      await tester.pumpWidget(buildTestableWidget(const ChildDashboardPage()));
      await tester.pumpAndSettle();

      expect(find.text('No Active Study Plan Yet'), findsOneWidget);
      expect(
        find.text(
          'Complete your initial diagnostic test to generate your personalized AI study schedule.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('child logout invokes auth repository logout and preserves parent session',
        (tester) async {
      await tester.pumpWidget(buildTestableWidget(const ChildDashboardPage()));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('child_dashboard_logout_button')));
      await tester.pumpAndSettle();

      expect(authRepository.isChildLoggedOut, isTrue);
      // Verify parent session remains intact in SessionManager
      final parentSession = await sessionManager.getSession(Role.parent);
      expect(parentSession, isNotNull);
      expect(parentSession?.actorId, 'parent_test_123');
    });

    testWidgets('renders Phase 10 habit loop widgets when endpoints succeed',
        (tester) async {
      homeRepository.mockToday = const HermesTodayDto(
        daysUntilExam: 62,
        chatTurnsToday: 3,
        chatDailyCap: 50,
        plan: 'premium',
        streakDays: 12,
        xp: 1450,
        lockedTopics: ['Periodic Properties'],
        examScope: ['JEE_MAIN'],
        completionPct: 8.2,
      );
      homeRepository.mockDose = const DailyDoseDto(
        doseId: 'dose_1',
        date: '2026-11-23',
        examId: 'jee_main',
        totalQuestions: 1,
        streakBonusPoints: 50,
        questions: [
          DailyDoseQuestionDto(
            id: 'q1',
            questionNumber: 1,
            subject: 'Physics',
            chapter: 'Kinematics',
            type: 'MCQ',
            statementHtml: '<p>Speed of light?</p>',
            options: [
              DailyDoseOptionDto(key: 'A', html: '<p>3e8</p>'),
              DailyDoseOptionDto(key: 'B', html: '<p>3e6</p>'),
            ],
          ),
        ],
      );
      homeRepository.mockHeatmap = const MonthlyHeatmapDto(
        month: '2026-11',
        dailyTargetQuestions: 25,
        days: [
          HeatmapDayDto(date: '2026-11-01', solvedCount: 30, targetMet: true),
        ],
        longestStreak: 14,
        currentStreak: 5,
      );
      homeRepository.mockLeague = const LeagueStandingsDto(
        currentLeague: 'Gold',
        userRank: 3,
        totalCompetitors: 50,
        weeklyPoints: 640,
        nextLeagueThreshold: 900,
        topRankers: [
          LeagueRankerDto(rank: 1, name: 'Diya Nair', points: 910),
        ],
      );

      await tester.pumpWidget(buildTestableWidget(const ChildDashboardPage()));
      await tester.pumpAndSettle();

      // Countdown card
      expect(find.text('Exam in 62 days'), findsOneWidget);
      // Concept Wall banner
      expect(find.text('Concept Wall Active: Periodic Properties'), findsOneWidget);
      // Daily Dose CTA
      expect(find.text('1 High-Yield Questions Today'), findsOneWidget);
      // Heatmap
      expect(find.text('Consistency Heatmap'), findsOneWidget);
      // League card
      expect(find.text('Weekly Gold League'), findsOneWidget);
      expect(find.text('#3'), findsOneWidget);
    });
  });

  group('ChildDashboardController dose sprint', () {
    test('submitDoseSprint posts typed responses and stores the result', () async {
      homeRepository.mockDose = const DailyDoseDto(
        doseId: 'dose_1',
        date: '2026-11-23',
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
            statementHtml: '<p>Speed of light?</p>',
            options: [DailyDoseOptionDto(key: 'A', html: '<p>3e8</p>')],
          ),
          DailyDoseQuestionDto(
            id: 'q2',
            questionNumber: 2,
            subject: 'Chemistry',
            chapter: 'Equilibrium',
            type: 'NAT',
            statementHtml: '<p>pH of 0.001M HCl?</p>',
            options: [],
          ),
        ],
      );

      final controller = ChildDashboardController(
        childHomeRepository: homeRepository,
        sessionRepository: authRepository,
        sessionManager: sessionManager,
      );
      // Constructor kicks off loadDashboard; poll until the dose slice lands.
      for (var i = 0; i < 100 && controller.state.dose == null; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      expect(controller.state.dose, isNotNull);
      controller
        ..answerDoseQuestion('q1', 'A')
        ..answerDoseQuestion('q2', '3');

      final ok = await controller.submitDoseSprint();
      expect(ok, isTrue);
      expect(controller.state.doseResult?.pointsEarned, 60);
      expect(homeRepository.submittedResponses, hasLength(2));
      expect(homeRepository.submittedResponses.first.selectedOption, 'A');
      expect(homeRepository.submittedResponses.first.questionId, 'q1');
      expect(homeRepository.submittedResponses[1].numericalValue, 3.0);
    });
  });
}
