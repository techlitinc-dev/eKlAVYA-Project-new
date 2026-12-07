import 'dart:math';
import 'package:flutter_riverpod/legacy.dart';

import '../../../../core/network/api_result.dart';
import '../../../analytics/data/dto/analytics_dtos.dart';
import '../../../analytics/domain/repositories/analytics_repository.dart';
import '../../../analytics/presentation/providers/analytics_providers.dart';
import '../../data/dto/schedule_dtos.dart';
import '../../domain/repositories/schedule_repository.dart';
import '../providers/schedule_providers.dart';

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
    this.generatedSchedule,
    this.generationError,
    this.isBackendUnavailable = false,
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
  final Schedule? generatedSchedule;
  final String? generationError;
  final bool isBackendUnavailable;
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
    Schedule? generatedSchedule,
    String? generationError,
    bool? isBackendUnavailable,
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
      generatedSchedule: generatedSchedule ?? this.generatedSchedule,
      generationError: generationError,
      isBackendUnavailable: isBackendUnavailable ?? this.isBackendUnavailable,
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
  }) : super(ScheduleGenerateState(childId: childId)) {
    loadPrefetchData();
  }

  final ParentScheduleRepository parentScheduleRepository;
  final AnalyticsRepository analyticsRepository;

  Future<void> loadPrefetchData() async {
    state = state.copyWith(isLoadingPrefetch: true, prefetchError: null);

    final analyticsResult = await analyticsRepository.getStudentHistory(
      state.childId,
      limit: 10,
    );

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
      generationError: null,
      isBackendUnavailable: false,
      showExistingScheduleDialog: false,
      fieldErrors: {},
    );

    // Map exam type: JEE_COMBO -> JEE_MAIN per text.md §2.1
    final rawExamType = selectedReport!.overview.examType;
    final mappedExamType = switch (rawExamType.toUpperCase()) {
      'JEE_ADVANCED' => 'JEE_ADVANCED',
      'NEET' => 'NEET',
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

    switch (result) {
      case ApiSuccess(data: final schedule):
        state = state.copyWith(
          isGenerating: false,
          generatedSchedule: schedule,
        );
      case ApiFailure(error: final err):
        // Gap #6: 404 indicates missing analytics/student collection data on backend
        if (err.httpStatus == 404) {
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
          // 500 / timeout 60s
          state = state.copyWith(
            isGenerating: false,
            generationError: err.message,
          );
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
