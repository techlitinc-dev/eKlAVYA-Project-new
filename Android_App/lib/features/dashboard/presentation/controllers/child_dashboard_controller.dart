import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/legacy.dart';
import '../../../../core/network/api_error.dart';
import '../../../../core/network/api_result.dart';
import '../../../../core/session/session.dart';
import '../../../../core/session/session_scope.dart';
import '../../../child/data/dto/child_home_dtos.dart';
import '../../../child/data/dto/dashboard_habit_dtos.dart';
import '../../domain/models/heatmap_grid.dart';
import '../../domain/repositories/child_dashboard_repository.dart';

/// Immutable UI state for the Phase 06 Student Dashboard (`features/dashboard`).
/// Each section keeps independent loading and error state (`GAP-043`) so one
/// failing endpoint never blanks the remaining dashboard sections.
@immutable
class ChildDashboardState {
  const ChildDashboardState({
    this.studentId,
    this.greetingName = 'Student',
    this.isLoadingToday = true,
    this.today,
    this.todayError,
    this.isLoadingTests = true,
    this.tests = const <TestMetadata>[],
    this.testsError,
    this.isLoadingDose = true,
    this.dose,
    this.doseError,
    this.doseAnswers = const <String, String>{},
    this.doseQuestionIndex = 0,
    this.isSubmittingDose = false,
    this.doseResult,
    this.doseSubmitError,
    this.isLoadingHeatmap = true,
    this.heatmapMonthKeys = const <String>[],
    this.heatmapMonths = const <MonthlyHeatmapDto>[],
    this.selectedHeatmapMonthIndex = 2,
    this.heatmapError,
    this.isLoadingLeague = true,
    this.league,
    this.leagueError,
  });

  final String? studentId;
  final String greetingName;

  // Header countdown + Concept Wall (/api/hermes/today)
  final bool isLoadingToday;
  final HermesTodayDto? today;
  final ApiError? todayError;

  bool get conceptWallActive => today?.hasConceptWall ?? false;
  String get conceptWallTopic =>
      today?.lockedTopics.isNotEmpty == true ? today!.lockedTopics.first : '';

  // Assigned Diagnostic Tests
  final bool isLoadingTests;
  final List<TestMetadata> tests;
  final ApiError? testsError;

  // Daily Dose 5-question sprint
  final bool isLoadingDose;
  final DailyDoseDto? dose;
  final ApiError? doseError;
  final Map<String, String> doseAnswers;
  final int doseQuestionIndex;
  final bool isSubmittingDose;
  final DailyDoseResultDto? doseResult;
  final String? doseSubmitError;

  bool get doseCompleted => doseResult != null;

  // 3-Month GitHub-style Heatmap
  final bool isLoadingHeatmap;
  final List<String> heatmapMonthKeys;
  final List<MonthlyHeatmapDto> heatmapMonths;
  final int selectedHeatmapMonthIndex;
  final ApiError? heatmapError;

  MonthlyHeatmapDto? get activeHeatmap {
    if (heatmapMonths.isEmpty) return null;
    final idx = selectedHeatmapMonthIndex.clamp(0, heatmapMonths.length - 1);
    return heatmapMonths[idx];
  }

  // Weekly League & Top-3 Podium
  final bool isLoadingLeague;
  final LeagueStandingsDto? league;
  final ApiError? leagueError;

  bool get isAnyLoading =>
      isLoadingToday ||
      isLoadingTests ||
      isLoadingDose ||
      isLoadingHeatmap ||
      isLoadingLeague;

  ChildDashboardState copyWith({
    String? Function()? studentId,
    String? greetingName,
    bool? isLoadingToday,
    HermesTodayDto? Function()? today,
    ApiError? Function()? todayError,
    bool? isLoadingTests,
    List<TestMetadata>? tests,
    ApiError? Function()? testsError,
    bool? isLoadingDose,
    DailyDoseDto? Function()? dose,
    ApiError? Function()? doseError,
    Map<String, String>? doseAnswers,
    int? doseQuestionIndex,
    bool? isSubmittingDose,
    DailyDoseResultDto? Function()? doseResult,
    String? Function()? doseSubmitError,
    bool? isLoadingHeatmap,
    List<String>? heatmapMonthKeys,
    List<MonthlyHeatmapDto>? heatmapMonths,
    int? selectedHeatmapMonthIndex,
    ApiError? Function()? heatmapError,
    bool? isLoadingLeague,
    LeagueStandingsDto? Function()? league,
    ApiError? Function()? leagueError,
  }) {
    return ChildDashboardState(
      studentId: studentId != null ? studentId() : this.studentId,
      greetingName: greetingName ?? this.greetingName,
      isLoadingToday: isLoadingToday ?? this.isLoadingToday,
      today: today != null ? today() : this.today,
      todayError: todayError != null ? todayError() : this.todayError,
      isLoadingTests: isLoadingTests ?? this.isLoadingTests,
      tests: tests ?? this.tests,
      testsError: testsError != null ? testsError() : this.testsError,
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
      heatmapMonthKeys: heatmapMonthKeys ?? this.heatmapMonthKeys,
      heatmapMonths: heatmapMonths ?? this.heatmapMonths,
      selectedHeatmapMonthIndex:
          selectedHeatmapMonthIndex ?? this.selectedHeatmapMonthIndex,
      heatmapError: heatmapError != null ? heatmapError() : this.heatmapError,
      isLoadingLeague: isLoadingLeague ?? this.isLoadingLeague,
      league: league != null ? league() : this.league,
      leagueError: leagueError != null ? leagueError() : this.leagueError,
    );
  }
}

/// Controller for the Phase 06 Student Home Dashboard (`features/dashboard`).
class ChildDashboardController extends StateNotifier<ChildDashboardState> {
  ChildDashboardController({
    required ChildDashboardRepository repository,
    required Future<Session?> Function(Role role) sessionReader,
    Session? Function()? activeSessionReader,
    DateTime? clockNow,
    bool autoLoad = true,
  })  : _repository = repository,
        _sessionReader = sessionReader,
        _activeSessionReader = activeSessionReader,
        _clockNow = clockNow,
        super(const ChildDashboardState()) {
    if (autoLoad) {
      unawaited(loadDashboard());
    }
  }

  final ChildDashboardRepository _repository;
  final Future<Session?> Function(Role role) _sessionReader;
  final Session? Function()? _activeSessionReader;
  final DateTime? _clockNow;

  Future<Session?> _resolveStudentSession() async {
    final stored = await _sessionReader(Role.child);
    if (stored != null && stored.isStudent && stored.actorId.isNotEmpty) {
      return stored;
    }
    final active = _activeSessionReader?.call();
    if (active != null && active.isStudent && active.actorId.isNotEmpty) {
      return active;
    }
    return null;
  }

  /// Loads all dashboard sections in parallel with section-isolated errors.
  Future<void> loadDashboard() async {
    final session = await _resolveStudentSession();
    if (!mounted) return;

    final monthKeys = recentThreeMonthKeys(_clockNow);
    if (session == null) {
      const authError = ApiError(
        code: 'UNAUTHENTICATED',
        message: 'No active student session found. Please sign in.',
        type: ApiErrorType.authentication,
      );
      state = state.copyWith(
        studentId: () => null,
        isLoadingToday: false,
        todayError: () => authError,
        isLoadingTests: false,
        testsError: () => authError,
        isLoadingDose: false,
        doseError: () => authError,
        isLoadingHeatmap: false,
        heatmapMonthKeys: monthKeys,
        heatmapError: () => authError,
        isLoadingLeague: false,
        leagueError: () => authError,
      );
      return;
    }

    final displayName = (session.displayName ?? '').trim();
    state = state.copyWith(
      studentId: () => session.actorId,
      greetingName: displayName.isNotEmpty ? displayName : 'Student',
      isLoadingToday: true,
      todayError: () => null,
      isLoadingTests: true,
      testsError: () => null,
      isLoadingDose: true,
      doseError: () => null,
      isLoadingHeatmap: true,
      heatmapMonthKeys: monthKeys,
      heatmapError: () => null,
      isLoadingLeague: true,
      leagueError: () => null,
    );

    final bundle = await _repository.loadDashboard(
      studentId: session.actorId,
      months: monthKeys,
    );
    if (!mounted) return;

    _applyTodayResult(bundle.today);
    _applyTestsResult(bundle.assignedTests);
    _applyHeatmapResult(bundle.heatmapMonths);
    _applyLeagueResult(bundle.league);
    _applyDoseResult(bundle.dailyDose);
  }

  Future<void> retryToday() async {
    state = state.copyWith(isLoadingToday: true, todayError: () => null);
    final res = await _repository.getHermesToday();
    if (!mounted) return;
    _applyTodayResult(res);
  }

  Future<void> retryTests() async {
    final sid = state.studentId;
    if (sid == null || sid.isEmpty) {
      await loadDashboard();
      return;
    }
    state = state.copyWith(isLoadingTests: true, testsError: () => null);
    final res = await _repository.getAssignedTests(sid);
    if (!mounted) return;
    _applyTestsResult(res);
  }

  Future<void> retryDose() async {
    state = state.copyWith(isLoadingDose: true, doseError: () => null);
    final res = await _repository.getDailyDose();
    if (!mounted) return;
    _applyDoseResult(res);
  }

  Future<void> retryHeatmap() async {
    final keys = state.heatmapMonthKeys.isNotEmpty
        ? state.heatmapMonthKeys
        : recentThreeMonthKeys(_clockNow);
    state = state.copyWith(
      isLoadingHeatmap: true,
      heatmapMonthKeys: keys,
      heatmapError: () => null,
    );
    final res = await _repository.getHeatmapMonths(keys);
    if (!mounted) return;
    _applyHeatmapResult(res);
  }

  Future<void> retryLeague() async {
    state = state.copyWith(isLoadingLeague: true, leagueError: () => null);
    final res = await _repository.getLeagueStandings();
    if (!mounted) return;
    _applyLeagueResult(res);
  }

  void selectHeatmapMonth(int index) {
    if (state.heatmapMonths.isEmpty) return;
    final clamped = index.clamp(0, state.heatmapMonths.length - 1);
    state = state.copyWith(selectedHeatmapMonthIndex: clamped);
  }

  void answerDoseQuestion(String questionId, String answer) {
    final next = Map<String, String>.from(state.doseAnswers)
      ..[questionId] = answer;
    state = state.copyWith(doseAnswers: next);
  }

  void goToDoseQuestion(int index) {
    final total = state.dose?.questions.length ?? 0;
    if (index < 0 || index >= total) return;
    state = state.copyWith(doseQuestionIndex: index);
  }

  void resetDoseSprint() {
    state = state.copyWith(
      doseAnswers: const <String, String>{},
      doseQuestionIndex: 0,
      doseResult: () => null,
      doseSubmitError: () => null,
    );
  }

  /// Submits Daily Dose answers and refreshes heatmap, today & league sections.
  Future<bool> submitDoseSprint() async {
    final dose = state.dose;
    if (dose == null || state.isSubmittingDose) return false;

    final responses = dose.questions.map((q) {
      final raw = (state.doseAnswers[q.id] ?? '').trim();
      if (q.type.toUpperCase() == 'MCQ') {
        return DailyDoseResponseItem(
          questionId: q.id,
          selectedOption: raw.isEmpty ? null : raw,
          status: raw.isEmpty ? 'unattempted' : 'answered',
        );
      }
      return DailyDoseResponseItem(
        questionId: q.id,
        numericalValue: raw.isEmpty ? null : double.tryParse(raw),
        status: raw.isEmpty ? 'unattempted' : 'answered',
      );
    }).toList();

    state = state.copyWith(
      isSubmittingDose: true,
      doseSubmitError: () => null,
    );

    final result = await _repository.submitDailyDose(responses);
    if (!mounted) return false;

    switch (result) {
      case ApiSuccess(:final data):
        state = state.copyWith(
          isSubmittingDose: false,
          doseResult: () => data,
        );
        final keys = state.heatmapMonthKeys.isNotEmpty
            ? state.heatmapMonthKeys
            : recentThreeMonthKeys(_clockNow);
        final refreshed = await Future.wait<dynamic>([
          _repository.getHermesToday(),
          _repository.getHeatmapMonths(keys),
          _repository.getLeagueStandings(),
        ]);
        if (!mounted) return true;
        _applyTodayResult(refreshed[0] as ApiResult<HermesTodayDto>);
        _applyHeatmapResult(refreshed[1] as ApiResult<List<MonthlyHeatmapDto>>);
        _applyLeagueResult(refreshed[2] as ApiResult<LeagueStandingsDto>);
        return true;
      case ApiFailure(:final error):
        state = state.copyWith(
          isSubmittingDose: false,
          doseSubmitError: () => error.message,
        );
        return false;
    }
  }

  void _applyTodayResult(ApiResult<HermesTodayDto> res) {
    res.when(
      success: (data) => state = state.copyWith(
        isLoadingToday: false,
        today: () => data,
        todayError: () => null,
      ),
      failure: (err) => state = state.copyWith(
        isLoadingToday: false,
        todayError: () => err,
      ),
    );
  }

  void _applyTestsResult(ApiResult<List<TestMetadata>> res) {
    res.when(
      success: (data) => state = state.copyWith(
        isLoadingTests: false,
        tests: data,
        testsError: () => null,
      ),
      failure: (err) => state = state.copyWith(
        isLoadingTests: false,
        testsError: () => err,
      ),
    );
  }

  void _applyHeatmapResult(ApiResult<List<MonthlyHeatmapDto>> res) {
    res.when(
      success: (months) => state = state.copyWith(
        isLoadingHeatmap: false,
        heatmapMonths: List<MonthlyHeatmapDto>.unmodifiable(months),
        selectedHeatmapMonthIndex: months.isEmpty
            ? 0
            : state.selectedHeatmapMonthIndex.clamp(0, months.length - 1),
        heatmapError: () => null,
      ),
      failure: (err) => state = state.copyWith(
        isLoadingHeatmap: false,
        heatmapError: () => err,
      ),
    );
  }

  void _applyLeagueResult(ApiResult<LeagueStandingsDto> res) {
    res.when(
      success: (data) => state = state.copyWith(
        isLoadingLeague: false,
        league: () => data,
        leagueError: () => null,
      ),
      failure: (err) => state = state.copyWith(
        isLoadingLeague: false,
        leagueError: () => err,
      ),
    );
  }

  void _applyDoseResult(ApiResult<DailyDoseDto> res) {
    res.when(
      success: (data) => state = state.copyWith(
        isLoadingDose: false,
        dose: () => data,
        doseError: () => null,
      ),
      failure: (err) => state = state.copyWith(
        isLoadingDose: false,
        doseError: () => err,
      ),
    );
  }
}
