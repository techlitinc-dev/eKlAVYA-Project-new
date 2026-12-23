import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/legacy.dart';

import '../../../../core/network/api_result.dart';
import '../../../../core/session/session_manager.dart';
import '../../../../core/session/session_providers.dart';
import '../../../../core/session/session_scope.dart';
import '../../../auth/domain/repositories/session_repository.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../data/dto/child_home_dtos.dart';
import '../../data/dto/dashboard_habit_dtos.dart';
import '../../domain/repositories/child_home_repository.dart';
import '../providers/child_home_providers.dart';

/// State for the child student home dashboard per Phase 07 text.md §10.2 & §11,
/// extended with the Phase 10 daily habit loop (J2).
/// Each section maintains independent status, ensuring that one endpoint
/// failure does not erase other successfully loaded sections.
@immutable
class ChildDashboardUiState {
  const ChildDashboardUiState({
    this.studentId,
    this.greetingName = 'Student',
    this.isLoading = true,
    this.isLoadingTests = true,
    this.tests = const [],
    this.testsError,
    this.isLoadingAnalytics = true,
    this.analytics = const [],
    this.hasPendingAnalysis = false,
    this.latestTestIdWithResults,
    this.analyticsError,
    this.isLoadingSchedule = true,
    this.schedule,
    this.scheduleError,
    // J2-1: Hermes today (countdown, Concept Wall, chat cap, streak, XP)
    this.isLoadingToday = true,
    this.today,
    this.todayError,
    // J2-5: Daily Dose sprint
    this.isLoadingDose = true,
    this.dose,
    this.doseError,
    // J2-6: Monthly heatmap
    this.isLoadingHeatmap = true,
    this.heatmap,
    this.heatmapError,
    // J2-7: Weekly league standings
    this.isLoadingLeague = true,
    this.league,
    this.leagueError,
    // Daily Dose sprint interaction state
    this.doseAnswers = const {},
    this.doseQuestionIndex = 0,
    this.isSubmittingDose = false,
    this.doseResult,
    this.doseSubmitError,
  });

  final String? studentId;
  final String greetingName;
  final bool isLoading;

  // C5: Tests
  final bool isLoadingTests;
  final List<TestMetadata> tests;
  final String? testsError;

  // C6: Analytics
  final bool isLoadingAnalytics;
  final List<AnalyticsReportSummary> analytics;
  final bool hasPendingAnalysis;
  final String? latestTestIdWithResults;
  final String? analyticsError;

  // C7: Schedule
  final bool isLoadingSchedule;
  final ScheduleSummary? schedule;
  final String? scheduleError;

  // J2-1: Hermes today
  final bool isLoadingToday;
  final HermesTodayDto? today;
  final String? todayError;

  bool get conceptWallActive => today?.hasConceptWall ?? false;
  String get conceptWallTopic => today?.lockedTopics.isNotEmpty == true
      ? today!.lockedTopics.first
      : '';

  // J2-5: Daily Dose
  final bool isLoadingDose;
  final DailyDoseDto? dose;
  final String? doseError;
  final Map<String, String> doseAnswers;
  final int doseQuestionIndex;
  final bool isSubmittingDose;
  final DailyDoseResultDto? doseResult;
  final String? doseSubmitError;

  bool get doseCompleted => doseResult != null;

  // J2-6: Heatmap
  final bool isLoadingHeatmap;
  final MonthlyHeatmapDto? heatmap;
  final String? heatmapError;

  // J2-7: League
  final bool isLoadingLeague;
  final LeagueStandingsDto? league;
  final String? leagueError;

  /// Upcoming tests: status ∈ {pending, scheduled, in_progress}.
  List<TestMetadata> get upcomingTests =>
      tests.where((t) => t.isUpcoming).toList();

  /// Completed tests: status == completed.
  List<TestMetadata> get completedTests =>
      tests.where((t) => t.isCompleted).toList();

  ChildDashboardUiState copyWith({
    String? studentId,
    String? greetingName,
    bool? isLoading,
    bool? isLoadingTests,
    List<TestMetadata>? tests,
    String? Function()? testsError,
    bool? isLoadingAnalytics,
    List<AnalyticsReportSummary>? analytics,
    bool? hasPendingAnalysis,
    String? Function()? latestTestIdWithResults,
    String? Function()? analyticsError,
    bool? isLoadingSchedule,
    ScheduleSummary? Function()? schedule,
    String? Function()? scheduleError,
    bool? isLoadingToday,
    HermesTodayDto? Function()? today,
    String? Function()? todayError,
    bool? isLoadingDose,
    DailyDoseDto? Function()? dose,
    String? Function()? doseError,
    Map<String, String>? doseAnswers,
    int? doseQuestionIndex,
    bool? isSubmittingDose,
    DailyDoseResultDto? Function()? doseResult,
    String? Function()? doseSubmitError,
    bool? isLoadingHeatmap,
    MonthlyHeatmapDto? Function()? heatmap,
    String? Function()? heatmapError,
    bool? isLoadingLeague,
    LeagueStandingsDto? Function()? league,
    String? Function()? leagueError,
  }) {
    return ChildDashboardUiState(
      studentId: studentId ?? this.studentId,
      greetingName: greetingName ?? this.greetingName,
      isLoading: isLoading ?? this.isLoading,
      isLoadingTests: isLoadingTests ?? this.isLoadingTests,
      tests: tests ?? this.tests,
      testsError: testsError != null ? testsError() : this.testsError,
      isLoadingAnalytics: isLoadingAnalytics ?? this.isLoadingAnalytics,
      analytics: analytics ?? this.analytics,
      hasPendingAnalysis: hasPendingAnalysis ?? this.hasPendingAnalysis,
      latestTestIdWithResults: latestTestIdWithResults != null
          ? latestTestIdWithResults()
          : this.latestTestIdWithResults,
      analyticsError:
          analyticsError != null ? analyticsError() : this.analyticsError,
      isLoadingSchedule: isLoadingSchedule ?? this.isLoadingSchedule,
      schedule: schedule != null ? schedule() : this.schedule,
      scheduleError:
          scheduleError != null ? scheduleError() : this.scheduleError,
      isLoadingToday: isLoadingToday ?? this.isLoadingToday,
      today: today != null ? today() : this.today,
      todayError: todayError != null ? todayError() : this.todayError,
      isLoadingDose: isLoadingDose ?? this.isLoadingDose,
      dose: dose != null ? dose() : this.dose,
      doseError: doseError != null ? doseError() : this.doseError,
      doseAnswers: doseAnswers ?? this.doseAnswers,
      doseQuestionIndex: doseQuestionIndex ?? this.doseQuestionIndex,
      isSubmittingDose: isSubmittingDose ?? this.isSubmittingDose,
      doseResult: doseResult != null ? doseResult() : this.doseResult,
      doseSubmitError:
          doseSubmitError != null ? doseSubmitError() : this.doseSubmitError,
      isLoadingHeatmap: isLoadingHeatmap ?? this.isLoadingHeatmap,
      heatmap: heatmap != null ? heatmap() : this.heatmap,
      heatmapError: heatmapError != null ? heatmapError() : this.heatmapError,
      isLoadingLeague: isLoadingLeague ?? this.isLoadingLeague,
      league: league != null ? league() : this.league,
      leagueError: leagueError != null ? leagueError() : this.leagueError,
    );
  }
}

/// Controller managing parallel resolution of child dashboard sections
/// (C5, C6, C7 + Phase 10 habit loop J2-1/J2-5/J2-6/J2-7).
class ChildDashboardController extends StateNotifier<ChildDashboardUiState> {
  ChildDashboardController({
    required ChildHomeRepository childHomeRepository,
    required SessionRepository sessionRepository,
    required SessionManager sessionManager,
  })  : _childHomeRepository = childHomeRepository,
        _sessionRepository = sessionRepository,
        _sessionManager = sessionManager,
        super(const ChildDashboardUiState()) {
    loadDashboard();
  }

  final ChildHomeRepository _childHomeRepository;
  final SessionRepository _sessionRepository;
  final SessionManager _sessionManager;

  /// Loads every dashboard section concurrently — all 7 endpoints are
  /// initiated simultaneously (NFR-7), never sequentially.
  Future<void> loadDashboard() async {
    final childSession = await _sessionManager.getSession(Role.child);
    if (!mounted) return;
    final activeSession = _sessionManager.currentSession;

    final studentId = childSession?.actorId ??
        (activeSession?.isStudent == true ? activeSession?.actorId : null);

    final displayName = childSession?.displayName ??
        (activeSession?.isStudent == true ? activeSession?.displayName : null);

    final effectiveGreeting = (displayName != null && displayName.isNotEmpty)
        ? displayName
        : (childSession?.actorId ?? 'Student');

    state = state.copyWith(
      studentId: studentId,
      greetingName: effectiveGreeting,
      isLoading: true,
      isLoadingTests: true,
      isLoadingAnalytics: true,
      isLoadingSchedule: true,
      isLoadingToday: true,
      isLoadingDose: true,
      isLoadingHeatmap: true,
      isLoadingLeague: true,
      testsError: () => null,
      analyticsError: () => null,
      scheduleError: () => null,
      todayError: () => null,
      doseError: () => null,
      heatmapError: () => null,
      leagueError: () => null,
    );

    if (studentId == null || studentId.isEmpty) {
      state = state.copyWith(
        isLoading: false,
        isLoadingTests: false,
        isLoadingAnalytics: false,
        isLoadingSchedule: false,
        isLoadingToday: false,
        isLoadingDose: false,
        isLoadingHeatmap: false,
        isLoadingLeague: false,
        testsError: () => 'No active student session found. Please sign in.',
      );
      return;
    }

    final now = DateTime.now();
    final month =
        '${now.year}-${now.month.toString().padLeft(2, '0')}';

    // Execute all sections in parallel
    await Future.wait([
      _loadTests(studentId),
      _loadAnalytics(studentId),
      _loadSchedule(studentId),
      _loadToday(),
      _loadDailyDose(),
      _loadHeatmap(month),
      _loadLeague(),
    ]);
    if (!mounted) return;

    state = state.copyWith(isLoading: false);
  }

  Future<void> _loadTests(String studentId) async {
    final result = await _childHomeRepository.getStudentTests(studentId);
    if (!mounted) return;

    switch (result) {
      case ApiSuccess(:final data):
        state = state.copyWith(
          isLoadingTests: false,
          tests: data,
          testsError: () => null,
        );
      case ApiFailure(:final error):
        state = state.copyWith(
          isLoadingTests: false,
          testsError: () => error.message,
        );
    }
  }

  Future<void> _loadAnalytics(String studentId) async {
    final result = await _childHomeRepository.getStudentAnalytics(studentId);
    if (!mounted) return;

    switch (result) {
      case ApiSuccess(:final data):
        final latestTestId = data.isNotEmpty ? data.first.testId : null;
        state = state.copyWith(
          isLoadingAnalytics: false,
          analytics: data,
          hasPendingAnalysis: data.isNotEmpty,
          latestTestIdWithResults: () => latestTestId,
          analyticsError: () => null,
        );
      case ApiFailure(:final error):
        state = state.copyWith(
          isLoadingAnalytics: false,
          analyticsError: () => error.message,
        );
    }
  }

  Future<void> _loadSchedule(String studentId) async {
    final result = await _childHomeRepository.getActiveSchedule(studentId);
    if (!mounted) return;

    switch (result) {
      case ApiSuccess(:final data):
        state = state.copyWith(
          isLoadingSchedule: false,
          schedule: () => data,
          scheduleError: () => null,
        );
      case ApiFailure(:final error):
        state = state.copyWith(
          isLoadingSchedule: false,
          scheduleError: () => error.message,
        );
    }
  }

  Future<void> _loadToday() async {
    final result = await _childHomeRepository.getHermesToday();
    if (!mounted) return;
    switch (result) {
      case ApiSuccess(:final data):
        state = state.copyWith(
          isLoadingToday: false,
          today: () => data,
          todayError: () => null,
        );
      case ApiFailure(:final error):
        state = state.copyWith(
          isLoadingToday: false,
          todayError: () => error.message,
        );
    }
  }

  Future<void> _loadDailyDose() async {
    final result = await _childHomeRepository.getDailyDose();
    if (!mounted) return;
    switch (result) {
      case ApiSuccess(:final data):
        state = state.copyWith(
          isLoadingDose: false,
          dose: () => data,
          doseError: () => null,
        );
      case ApiFailure(:final error):
        state = state.copyWith(
          isLoadingDose: false,
          doseError: () => error.message,
        );
    }
  }

  Future<void> _loadHeatmap(String month) async {
    final result = await _childHomeRepository.getHeatmap(month);
    if (!mounted) return;
    switch (result) {
      case ApiSuccess(:final data):
        state = state.copyWith(
          isLoadingHeatmap: false,
          heatmap: () => data,
          heatmapError: () => null,
        );
      case ApiFailure(:final error):
        state = state.copyWith(
          isLoadingHeatmap: false,
          heatmapError: () => error.message,
        );
    }
  }

  Future<void> _loadLeague() async {
    final result = await _childHomeRepository.getLeagueStandings();
    if (!mounted) return;
    switch (result) {
      case ApiSuccess(:final data):
        state = state.copyWith(
          isLoadingLeague: false,
          league: () => data,
          leagueError: () => null,
        );
      case ApiFailure(:final error):
        state = state.copyWith(
          isLoadingLeague: false,
          leagueError: () => error.message,
        );
    }
  }

  // ── Daily Dose sprint interactions ──────────────────────────────────────

  void answerDoseQuestion(String questionId, String answer) {
    final next = Map<String, String>.from(state.doseAnswers)
      ..[questionId] = answer;
    state = state.copyWith(doseAnswers: next);
  }

  void goToDoseQuestion(int index) {
    final len = state.dose?.questions.length ?? 0;
    if (index < 0 || index >= len) return;
    state = state.copyWith(doseQuestionIndex: index);
  }

  void resetDoseSprint() {
    state = state.copyWith(
      doseAnswers: const {},
      doseQuestionIndex: 0,
      doseResult: () => null,
      doseSubmitError: () => null,
    );
  }

  /// Posts the collected answers; the server grades them and returns the
  /// points earned (FR-J2-5). Refreshes heatmap + today stats afterwards.
  Future<bool> submitDoseSprint() async {
    final dose = state.dose;
    if (dose == null || state.isSubmittingDose) return false;

    final responses = dose.questions.map((q) {
      final ans = (state.doseAnswers[q.id] ?? '').trim();
      if (q.type == 'MCQ') {
        return DailyDoseResponseItem(
          questionId: q.id,
          selectedOption: ans.isEmpty ? null : ans,
          status: ans.isEmpty ? 'unattempted' : 'answered',
        );
      }
      return DailyDoseResponseItem(
        questionId: q.id,
        numericalValue: ans.isEmpty ? null : double.tryParse(ans),
        status: ans.isEmpty ? 'unattempted' : 'answered',
      );
    }).toList();

    state = state.copyWith(isSubmittingDose: true, doseSubmitError: () => null);
    final result = await _childHomeRepository.submitDailyDose(responses);
    if (!mounted) return false;
    switch (result) {
      case ApiSuccess(:final data):
        state = state.copyWith(
          isSubmittingDose: false,
          doseResult: () => data,
        );
        final now = DateTime.now();
        await Future.wait([
          _loadHeatmap(
              '${now.year}-${now.month.toString().padLeft(2, '0')}'),
          _loadToday(),
          _loadLeague(),
        ]);
        if (!mounted) return true;
        return true;
      case ApiFailure(:final error):
        state = state.copyWith(
          isSubmittingDose: false,
          doseSubmitError: () => error.message,
        );
        return false;
    }
  }

  /// Logs out of child session only, keeping parent session intact per text.md §9.3.
  Future<void> logout() async {
    await _sessionRepository.logout(Role.child);
  }
}

/// Provider for [ChildDashboardController].
final childDashboardControllerProvider = StateNotifierProvider.autoDispose<
    ChildDashboardController, ChildDashboardUiState>((ref) {
  final childHomeRepo = ref.watch(childHomeRepositoryProvider);
  final sessionRepo = ref.watch(sessionRepositoryProvider);
  final sessionManager = ref.watch(sessionManagerProvider);

  return ChildDashboardController(
    childHomeRepository: childHomeRepo,
    sessionRepository: sessionRepo,
    sessionManager: sessionManager,
  );
});
