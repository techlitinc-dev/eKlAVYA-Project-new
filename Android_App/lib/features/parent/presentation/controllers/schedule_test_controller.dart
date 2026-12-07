import 'package:flutter_riverpod/legacy.dart';

import '../../../../core/network/api_result.dart';
import '../../../../core/session/session_manager.dart';
import '../../../../core/session/session_providers.dart';
import '../../data/dto/exam_dtos.dart';
import '../../domain/exam_validators.dart';
import '../../domain/repositories/exam_repository.dart';
import '../providers/exam_providers.dart';

/// State of the Schedule Test workflow per Phase 08 text.md §9.1 & §10.
class ScheduleTestState {
  const ScheduleTestState({
    this.isLoading = true,
    this.isSubmitting = false,
    this.errorMessage,
    this.availableExams = const [],
    this.isEditMode = false,
    this.selectedExamType,
    this.selectedDate,
    this.subjectWeights = const {},
    this.existingSelection,
    this.scheduledResponse,
  });

  final bool isLoading;
  final bool isSubmitting;
  final String? errorMessage;
  final List<AvailableExam> availableExams;
  final bool isEditMode;
  final String? selectedExamType;
  final DateTime? selectedDate;
  final Map<String, int> subjectWeights;
  final ExamSelectionResponse? existingSelection;
  final ExamSelectionResponse? scheduledResponse;

  int get totalWeight =>
      subjectWeights.values.fold<int>(0, (sum, val) => sum + val);

  int get remainingWeight => 100 - totalWeight;

  bool get isWeightValid => totalWeight == 100 && remainingWeight == 0;

  bool get canSubmit {
    if (isSubmitting || isLoading) return false;
    if (selectedExamType == null) return false;
    if (!isWeightValid) return false;
    if (!isEditMode) {
      if (selectedDate == null) return false;
      if (ExamValidators.validateExamDate(selectedDate) != null) return false;
    }
    return true;
  }

  AvailableExam? get selectedExam {
    if (selectedExamType == null) return null;
    try {
      return availableExams.firstWhere((e) => e.examType == selectedExamType);
    } catch (_) {
      return null;
    }
  }

  ScheduleTestState copyWith({
    bool? isLoading,
    bool? isSubmitting,
    String? Function()? errorMessage,
    List<AvailableExam>? availableExams,
    bool? isEditMode,
    String? Function()? selectedExamType,
    DateTime? Function()? selectedDate,
    Map<String, int>? subjectWeights,
    ExamSelectionResponse? Function()? existingSelection,
    ExamSelectionResponse? Function()? scheduledResponse,
  }) {
    return ScheduleTestState(
      isLoading: isLoading ?? this.isLoading,
      isSubmitting: isSubmitting ?? this.isSubmitting,
      errorMessage: errorMessage != null ? errorMessage() : this.errorMessage,
      availableExams: availableExams ?? this.availableExams,
      isEditMode: isEditMode ?? this.isEditMode,
      selectedExamType: selectedExamType != null ? selectedExamType() : this.selectedExamType,
      selectedDate: selectedDate != null ? selectedDate() : this.selectedDate,
      subjectWeights: subjectWeights ?? this.subjectWeights,
      existingSelection: existingSelection != null ? existingSelection() : this.existingSelection,
      scheduledResponse: scheduledResponse != null ? scheduledResponse() : this.scheduledResponse,
    );
  }
}

/// Controller managing exam catalog fetch, existing selection check, live validation, and submission.
class ScheduleTestController extends StateNotifier<ScheduleTestState> {
  ScheduleTestController({
    required ExamRepository examRepository,
    required SessionManager sessionManager,
    required String? childId,
  })  : _examRepo = examRepository,
        _sessionManager = sessionManager,
        _childId = childId,
        super(const ScheduleTestState()) {
    init();
  }

  final ExamRepository _examRepo;
  final SessionManager _sessionManager;
  final String? _childId;

  Future<void> init() async {
    state = state.copyWith(isLoading: true, errorMessage: () => null);

    // 1. Fetch available exams catalog (S1)
    final examsResult = await _examRepo.getAvailableExams();
    if (examsResult is ApiFailure<AvailableExamsResponse>) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: () => examsResult.error.message,
      );
      return;
    }

    final catalog = (examsResult as ApiSuccess<AvailableExamsResponse>).data.exams;

    // 2. Fetch existing selection (S3) if childId is available
    ExamSelectionResponse? existing;
    if (_childId != null && _childId.isNotEmpty) {
      final prefResult = await _examRepo.getExamPreferences(childId: _childId);
      if (prefResult is ApiSuccess<ExamSelectionResponse?>) {
        existing = prefResult.data;
      }
    }

    if (existing != null) {
      // Edit mode for existing selection per text.md §3.3
      DateTime? parsedDate;
      try {
        parsedDate = DateTime.parse(existing.examDate);
      } catch (_) {}

      state = state.copyWith(
        isLoading: false,
        availableExams: catalog,
        isEditMode: true,
        existingSelection: () => existing,
        selectedExamType: () => existing!.examType,
        selectedDate: () => parsedDate,
        subjectWeights: Map<String, int>.from(existing.subjectPreferences),
      );
    } else {
      // Create mode
      final defaultExam = catalog.isNotEmpty ? catalog.first.examType : 'JEE_MAIN';
      final subjects = ExamValidators.getSubjectsForExam(defaultExam);
      final initialWeights = <String, int>{};
      for (final s in subjects) {
        initialWeights[s] = 0;
      }

      state = state.copyWith(
        isLoading: false,
        availableExams: catalog,
        isEditMode: false,
        selectedExamType: () => defaultExam,
        subjectWeights: initialWeights,
      );
    }
  }

  /// Changes selected exam type.
  /// Carries over common subjects (Physics, Chemistry) and resets incompatible ones.
  void selectExamType(String examType) {
    if (state.isEditMode) return; // Cannot change exam type once scheduled
    if (state.selectedExamType == examType) return;

    final newSubjects = ExamValidators.getSubjectsForExam(examType);
    final newWeights = <String, int>{};

    for (final subject in newSubjects) {
      // Carry over Physics and Chemistry if previously entered
      if (state.subjectWeights.containsKey(subject)) {
        newWeights[subject] = state.subjectWeights[subject]!;
      } else {
        newWeights[subject] = 0;
      }
    }

    state = state.copyWith(
      selectedExamType: () => examType,
      subjectWeights: newWeights,
      errorMessage: () => null,
    );
  }

  /// Sets selected target exam date.
  void selectDate(DateTime date) {
    if (state.isEditMode) return;
    state = state.copyWith(
      selectedDate: () => date,
      errorMessage: () => null,
    );
  }

  /// Updates weight for a specific subject.
  void updateWeight(String subject, int weight) {
    final sanitized = weight < 0 ? 0 : (weight > 100 ? 100 : weight);
    final updated = Map<String, int>.from(state.subjectWeights);
    updated[subject] = sanitized;

    state = state.copyWith(
      subjectWeights: updated,
      errorMessage: () => null,
    );
  }

  /// Submits selection (POST S2 in create mode, or PUT S4 in edit mode).
  Future<ExamSelectionResponse?> submit() async {
    if (!state.canSubmit) return null;

    final parentSession = _sessionManager.currentSession;
    final parentId = parentSession?.actorId;

    if (parentId == null || parentId.isEmpty) {
      state = state.copyWith(
        errorMessage: () => 'Parent session not found. Please log in again.',
      );
      return null;
    }

    final childId = _childId;
    if (childId == null || childId.isEmpty) {
      state = state.copyWith(
        errorMessage: () => 'Child profile not found. Please create a child profile first.',
      );
      return null;
    }

    state = state.copyWith(isSubmitting: true, errorMessage: () => null);

    if (state.isEditMode) {
      // Update weights via PUT S4
      final result = await _examRepo.updateExamPreferences(
        parentId: parentId,
        childId: childId,
        examType: state.selectedExamType!,
        preferences: state.subjectWeights,
      );

      if (result is ApiSuccess<ExamSelectionResponse>) {
        final response = result.data;
        state = state.copyWith(
          isSubmitting: false,
          scheduledResponse: () => response,
          existingSelection: () => response,
        );
        return response;
      } else {
        final error = (result as ApiFailure<ExamSelectionResponse>).error;
        state = state.copyWith(
          isSubmitting: false,
          errorMessage: () => error.message,
        );
        return null;
      }
    } else {
      // Create selection via POST S2
      final isoDate = state.selectedDate!.toIso8601String();
      final request = ExamSelectionRequest(
        examType: state.selectedExamType!,
        examDate: isoDate,
        subjectPreferences: state.subjectWeights,
      );

      final result = await _examRepo.selectExam(
        parentId: parentId,
        childId: childId,
        request: request,
      );

      if (result is ApiSuccess<ExamSelectionResponse>) {
        final response = result.data;
        state = state.copyWith(
          isSubmitting: false,
          scheduledResponse: () => response,
        );
        return response;
      } else {
        final error = (result as ApiFailure<ExamSelectionResponse>).error;
        state = state.copyWith(
          isSubmitting: false,
          errorMessage: () => error.message,
        );
        return null;
      }
    }
  }
}

/// Provider family for [ScheduleTestController] parameterized by childId.
final scheduleTestControllerProvider = StateNotifierProvider.autoDispose
    .family<ScheduleTestController, ScheduleTestState, String?>((ref, childId) {
  final repo = ref.watch(examRepositoryProvider);
  final session = ref.watch(sessionManagerProvider);
  return ScheduleTestController(
    examRepository: repo,
    sessionManager: session,
    childId: childId,
  );
});
