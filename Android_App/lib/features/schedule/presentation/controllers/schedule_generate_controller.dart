import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/legacy.dart';

import '../../../../core/network/api_result.dart';
import '../../../analytics/data/dto/analytics_dtos.dart';
import '../../../analytics/domain/repositories/analytics_repository.dart';
import '../../../analytics/presentation/providers/analytics_providers.dart';
import '../../data/dto/schedule_dtos.dart';
import '../../domain/repositories/schedule_repository.dart';
import '../providers/schedule_providers.dart';

/// Live step progression displayed while AI generates/polls the study plan (Task 8.4).
enum ScheduleGenerationStep {
  analyzingDiagnostics('Analyzing diagnostics'),
  planningDays('Planning days'),
  finalizing('Finalizing schedule');

  const ScheduleGenerationStep(this.label);
  final String label;
}

class ScheduleGenerateState {
  const ScheduleGenerateState({
    required this.childId,
    this.isLoadingPrefetch = false,
    this.prefetchError,
    this.analyticsList = const [],
    this.selectedAnalytics,
    this.examDate,
    this.dailyStudyHours = 4.0,
    this.isCheckingExisting = false,
    this.existingSchedule,
    this.showExistingScheduleDialog = false,
    this.isGenerating = false,
    this.generationStep = ScheduleGenerationStep.analyzingDiagnostics,
    this.pollAttempt = 0,
    this.generatedSchedule,
    this.generationError,
    this.isBackendUnavailable = false,
    this.isAiUnavailable = false,
    this.fieldErrors = const {},
    this.isDerivationNoted = false,
  });

  final String childId;
  final bool isLoadingPrefetch;
  final String? prefetchError;
  final List<AnalyticsReport> analyticsList;
  final AnalyticsReport? selectedAnalytics;
  final DateTime? examDate;
  final double dailyStudyHours;
  final bool isCheckingExisting;
  final Schedule? existingSchedule;
  final bool showExistingScheduleDialog;
  final bool isGenerating;
  final ScheduleGenerationStep generationStep;
  final int pollAttempt;
  final Schedule? generatedSchedule;
  final String? generationError;
  final bool isBackendUnavailable;
  final bool isAiUnavailable;
  final Map<String, String> fieldErrors;
  final bool isDerivationNoted;

  ScheduleGenerateState copyWith({
    String? childId,
    bool? isLoadingPrefetch,
    String? prefetchError,
    List<AnalyticsReport>? analyticsList,
    AnalyticsReport? selectedAnalytics,
    DateTime? examDate,
    double? dailyStudyHours,
    bool? isCheckingExisting,
    Schedule? existingSchedule,
    bool? showExistingScheduleDialog,
    bool? isGenerating,
    ScheduleGenerationStep? generationStep,
    int? pollAttempt,
    Schedule? generatedSchedule,
    String? generationError,
    bool? isBackendUnavailable,
    bool? isAiUnavailable,
    Map<String, String>? fieldErrors,
    bool? isDerivationNoted,
  }) {
    return ScheduleGenerateState(
      childId: childId ?? this.childId,
      isLoadingPrefetch: isLoadingPrefetch ?? this.isLoadingPrefetch,
      prefetchError: prefetchError,
      analyticsList: analyticsList ?? this.analyticsList,
      selectedAnalytics: selectedAnalytics ?? this.selectedAnalytics,
      examDate: examDate ?? this.examDate,
      dailyStudyHours: dailyStudyHours ?? this.dailyStudyHours,
      isCheckingExisting: isCheckingExisting ?? this.isCheckingExisting,
      existingSchedule: existingSchedule ?? this.existingSchedule,
      showExistingScheduleDialog:
          showExistingScheduleDialog ?? this.showExistingScheduleDialog,
      isGenerating: isGenerating ?? this.isGenerating,
      generationStep: generationStep ?? this.generationStep,
      pollAttempt: pollAttempt ?? this.pollAttempt,
      generatedSchedule: generatedSchedule ?? this.generatedSchedule,
      generationError: generationError,
      isBackendUnavailable: isBackendUnavailable ?? this.isBackendUnavailable,
      isAiUnavailable: isAiUnavailable ?? this.isAiUnavailable,
      fieldErrors: fieldErrors ?? this.fieldErrors,
      isDerivationNoted: isDerivationNoted ?? this.isDerivationNoted,
    );
  }
}

class ScheduleGenerateController extends StateNotifier<ScheduleGenerateState> {
  ScheduleGenerateController({
    required this.parentScheduleRepository,
    required this.analyticsRepository,
    required String childId,
    List<int>? pollIntervals,
    Duration? overallTimeout,
    Future<void> Function(Duration duration)? delayFn,
    DateTime Function()? clock,
  })  : _pollIntervals = pollIntervals ?? const <int>[2, 4, 8, 16, 30],
        _overallTimeout = overallTimeout ?? const Duration(minutes: 5),
        _delayFn = delayFn,
        _clock = clock ?? DateTime.now,
        super(ScheduleGenerateState(childId: childId)) {
    loadPrefetchData();
  }

  final ParentScheduleRepository parentScheduleRepository;
  final AnalyticsRepository analyticsRepository;
  final List<int> _pollIntervals;
  final Duration _overallTimeout;
  final Future<void> Function(Duration duration)? _delayFn;
  final DateTime Function() _clock;

  Timer? _pollTimer;
  Completer<void>? _pollCompleter;
  bool _isDisposedOrCancelled = false;

  Future<void> _sleep(Duration duration) async {
    final delay = _delayFn;
    if (delay != null) {
      await delay(duration);
      return;
    }
    if (_isDisposedOrCancelled || !mounted) return;
    final completer = Completer<void>();
    _pollCompleter = completer;
    _pollTimer?.cancel();
    _pollTimer = Timer(duration, () {
      if (!completer.isCompleted) completer.complete();
    });
    await completer.future;
  }

  void _stopPolling() {
    _pollTimer?.cancel();
    _pollTimer = null;
    final completer = _pollCompleter;
    if (completer != null && !completer.isCompleted) {
      completer.complete();
    }
    _pollCompleter = null;
  }

  @override
  void dispose() {
    _isDisposedOrCancelled = true;
    _stopPolling();
    super.dispose();
  }

  Future<void> loadPrefetchData() async {
    if (state.childId.isEmpty) {
      state = state.copyWith(
        isLoadingPrefetch: false,
        prefetchError: 'Select a child to generate a study plan.',
      );
      return;
    }
    state = state.copyWith(isLoadingPrefetch: true, prefetchError: null);

    final analyticsResult = await analyticsRepository.getStudentHistory(
      state.childId,
      limit: 10,
    );
    if (!mounted) return;

    switch (analyticsResult) {
      case ApiSuccess(data: final list):
        AnalyticsReport? initialSelection;
        bool derived = false;
        if (list.isNotEmpty) {
          final first = list.first;
          initialSelection = first;
          derived = first.overview.examType == 'JEE_COMBO';
        }
        state = state.copyWith(
          isLoadingPrefetch: false,
          analyticsList: list,
          selectedAnalytics: initialSelection,
          isDerivationNoted: derived,
        );
      case ApiFailure(error: final err):
        state = state.copyWith(
          isLoadingPrefetch: false,
          prefetchError: err.message,
        );
    }
  }

  void selectAnalytics(AnalyticsReport report) {
    final isDerived = report.overview.examType == 'JEE_COMBO';
    state = state.copyWith(
      selectedAnalytics: report,
      isDerivationNoted: isDerived,
      fieldErrors: Map.from(state.fieldErrors)..remove('analytics_id'),
    );
  }

  void setExamDate(DateTime date) {
    state = state.copyWith(
      examDate: date,
      fieldErrors: Map.from(state.fieldErrors)..remove('exam_date'),
    );
  }

  void incrementHours() {
    final sum = state.dailyStudyHours + 0.5;
    final next = min(8.0, (sum * 10).round() / 10.0);
    state = state.copyWith(dailyStudyHours: next);
  }

  void decrementHours() {
    final diff = state.dailyStudyHours - 0.5;
    final next = max(2.0, (diff * 10).round() / 10.0);
    state = state.copyWith(dailyStudyHours: next);
  }

  void dismissExistingDialog() {
    state = state.copyWith(showExistingScheduleDialog: false);
  }

  String _formatDate(DateTime d) {
    return '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }

  ScheduleGenerationStep _stepForAttempt(int attempt) {
    if (attempt <= 0) return ScheduleGenerationStep.analyzingDiagnostics;
    if (attempt == 1) return ScheduleGenerationStep.planningDays;
    return ScheduleGenerationStep.finalizing;
  }

  Future<void> submitForm({bool bypassExistingCheck = false}) async {
    // Single in-flight request guard per text.md §2.1
    if (state.isGenerating || state.isCheckingExisting) return;

    final errors = <String, String>{};
    final selectedReport = state.selectedAnalytics;
    final analyticsId = selectedReport?.analyticsId ?? '';
    if (selectedReport == null || analyticsId.isEmpty) {
      errors['analytics_id'] = 'Please select an assessment report';
    }

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    if (state.examDate == null) {
      errors['exam_date'] = 'Please select a future exam date';
    } else if (!state.examDate!.isAfter(today)) {
      errors['exam_date'] = 'Exam date must be in the future';
    }

    if (state.dailyStudyHours < 2.0 || state.dailyStudyHours > 8.0) {
      errors['daily_study_hours'] = 'Study hours must be between 2.0 and 8.0';
    }

    if (errors.isNotEmpty) {
      state = state.copyWith(fieldErrors: errors);
      return;
    }

    // Pre-check for existing active schedule unless explicitly bypassed (§2.3)
    if (!bypassExistingCheck) {
      state = state.copyWith(isCheckingExisting: true);
      final existingResult =
          await parentScheduleRepository.getActiveSchedule(state.childId);
      if (!mounted) return;
      state = state.copyWith(isCheckingExisting: false);

      if (existingResult is ApiSuccess<Schedule?> && existingResult.data != null) {
        state = state.copyWith(
          existingSchedule: existingResult.data,
          showExistingScheduleDialog: true,
        );
        return;
      }
    }

    // Transition to GENERATING state
    state = state.copyWith(
      isGenerating: true,
      generationStep: ScheduleGenerationStep.analyzingDiagnostics,
      pollAttempt: 0,
      generationError: null,
      isBackendUnavailable: false,
      isAiUnavailable: false,
      showExistingScheduleDialog: false,
      fieldErrors: {},
    );

    // Map exam type preserving NEET and MHT_CET; JEE_COMBO -> JEE_MAIN per text.md §2.1
    final rawExamType = selectedReport!.overview.examType.toUpperCase().replaceAll('-', '_');
    final mappedExamType = switch (rawExamType) {
      'JEE_ADVANCED' => 'JEE_ADVANCED',
      'NEET' || 'NEET_UG' => 'NEET',
      'MHT_CET' => 'MHT_CET',
      _ => 'JEE_MAIN',
    };

    final request = ScheduleRequest(
      studentId: state.childId,
      analyticsId: analyticsId,
      examType: mappedExamType,
      examDate: _formatDate(state.examDate!),
      dailyStudyHours: state.dailyStudyHours,
    );

    final result = await parentScheduleRepository.generateSchedule(request);
    if (!mounted) return;

    switch (result) {
      case ApiSuccess(data: final schedule):
        final statusLower = schedule.status.toLowerCase().trim();
        if (statusLower == 'pending' || statusLower == 'processing') {
          state = state.copyWith(
            generationStep: ScheduleGenerationStep.planningDays,
          );
          await _pollForCompletion(schedule.scheduleId);
          return;
        }
        state = state.copyWith(
          isGenerating: false,
          generationStep: ScheduleGenerationStep.finalizing,
          generatedSchedule: schedule,
        );
      case ApiFailure(error: final err):
        if (err.httpStatus == 503) {
          // GAP-038 honesty: AI planner unconfigured/unavailable — never fake a schedule.
          state = state.copyWith(
            isGenerating: false,
            isAiUnavailable: true,
            isBackendUnavailable: true,
            generationError: 'AI planner unavailable, try later',
          );
        } else if (err.httpStatus == 404) {
          state = state.copyWith(
            isGenerating: false,
            isBackendUnavailable: true,
            generationError: err.message,
          );
        } else if (err.httpStatus == 422) {
          state = state.copyWith(
            isGenerating: false,
            fieldErrors: err.details != null
                ? Map<String, String>.from(err.details!)
                : {'general': err.message},
          );
        } else {
          state = state.copyWith(
            isGenerating: false,
            generationError: err.message,
          );
        }
    }
  }

  Future<void> _pollForCompletion(String scheduleOrJobId) async {
    final startTime = _clock();
    var intervalIndex = 0;
    var attempt = 0;

    while (!_isDisposedOrCancelled && mounted) {
      if (_clock().difference(startTime) >= _overallTimeout) {
        _stopPolling();
        state = state.copyWith(
          isGenerating: false,
          generationError: 'Schedule generation timed out. Please try again.',
        );
        return;
      }

      final seconds = intervalIndex < _pollIntervals.length
          ? _pollIntervals[intervalIndex]
          : _pollIntervals.last;
      intervalIndex++;

      await _sleep(Duration(seconds: seconds));
      if (_isDisposedOrCancelled || !mounted) return;

      attempt++;
      state = state.copyWith(
        pollAttempt: attempt,
        generationStep: _stepForAttempt(attempt),
      );

      final statusRes =
          await parentScheduleRepository.getGenerationStatus(scheduleOrJobId);
      if (_isDisposedOrCancelled || !mounted) return;

      switch (statusRes) {
        case ApiSuccess(data: final pollStatus):
          if (pollStatus.isComplete && pollStatus.schedule != null) {
            _stopPolling();
            state = state.copyWith(
              isGenerating: false,
              generationStep: ScheduleGenerationStep.finalizing,
              generatedSchedule: pollStatus.schedule,
            );
            return;
          }
          if (pollStatus.isFailed) {
            _stopPolling();
            state = state.copyWith(
              isGenerating: false,
              generationError:
                  pollStatus.errorMessage ?? 'AI planner unavailable, try later',
            );
            return;
          }
        case ApiFailure(error: final err):
          if (err.httpStatus == 503) {
            _stopPolling();
            state = state.copyWith(
              isGenerating: false,
              isAiUnavailable: true,
              isBackendUnavailable: true,
              generationError: 'AI planner unavailable, try later',
            );
            return;
          }
      }
    }
  }
}

/// Provider family for [ScheduleGenerateController] keyed by childId.
final scheduleGenerateControllerProvider = StateNotifierProvider.autoDispose
    .family<ScheduleGenerateController, ScheduleGenerateState, String>(
  (ref, childId) {
    final parentRepo = ref.watch(parentScheduleRepositoryProvider);
    final analyticsRepo = ref.watch(analyticsRepositoryProvider);
    return ScheduleGenerateController(
      parentScheduleRepository: parentRepo,
      analyticsRepository: analyticsRepo,
      childId: childId,
    );
  },
);
