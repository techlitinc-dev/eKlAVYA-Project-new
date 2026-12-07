import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/legacy.dart';
import '../../../../core/network/api_result.dart';
import '../../../../core/session/session_manager.dart';
import '../../../parent/data/dto/exam_dtos.dart';
import '../../../parent/domain/repositories/exam_repository.dart';
import '../../data/dtos/onboarding_wizard_dtos.dart';
import '../../domain/repositories/onboarding_wizard_repository.dart';

/// Wizard step ordering for the Phase 09 parent onboarding sequence.
enum OnboardingStep { preferences, childProfile, examSelect }

/// Subject weight distribution that always sums to 100 in 5% steps.
///
/// Biology-heavy exams (NEET) weight Biology at 50%; the classic PCM pattern
/// uses 35/30/35; anything else falls back to an equal split.
Map<String, int> distributeWeights(List<String> subjects) {
  if (subjects.isEmpty) {
    return const {'Physics': 35, 'Chemistry': 30, 'Mathematics': 35};
  }
  if (subjects.length == 3 &&
      subjects.any((s) => s.toLowerCase() == 'biology')) {
    return const {'Physics': 25, 'Chemistry': 25, 'Biology': 50};
  }
  const prefs = {'Physics': 35, 'Chemistry': 30, 'Mathematics': 35, 'Biology': 50};
  final known = subjects.where(prefs.containsKey).toList();
  final unknown = subjects.where((s) => !prefs.containsKey(s)).toList();
  if (known.isEmpty) {
    final base = (100 ~/ subjects.length ~/ 5) * 5;
    final out = <String, int>{for (final s in subjects) s: base};
    out[subjects.first] = out[subjects.first]! + (100 - base * subjects.length);
    return out;
  }
  final weights = <String, int>{for (final s in unknown) s: 5};
  final remaining = 100 - unknown.length * 5;
  final prefSum = known.fold<int>(0, (a, s) => a + prefs[s]!);
  for (final s in known) {
    weights[s] = (((prefs[s]! / prefSum) * remaining) / 5).round() * 5;
  }
  final total = weights.values.fold<int>(0, (a, b) => a + b);
  weights[known.first] = weights[known.first]! + (100 - total);
  return weights;
}

/// Immutable state for the multi-step onboarding wizard (task.md 9.8).
@immutable
class OnboardingState {
  const OnboardingState({
    this.step = OnboardingStep.preferences,
    this.parentId = '',
    this.childId = '',
    // Step 1 — preferences
    this.language = 'en',
    this.emailNotifications = true,
    this.smsNotifications = false,
    this.pushNotifications = true,
    this.teachingInvolvement = 'medium',
    // Step 3 — exam selection
    this.availableExams = const [],
    this.examsLoading = false,
    this.examsError,
    this.selectedExamType = '',
    this.examDate = '',
    this.subjectWeights = const {},
    this.isSubmittingStep = false,
    this.stepError,
    this.examSelectionResult,
    this.seedResult,
    this.wizardComplete = false,
  });

  final OnboardingStep step;
  final String parentId;
  final String childId;

  final String language;
  final bool emailNotifications;
  final bool smsNotifications;
  final bool pushNotifications;
  final String teachingInvolvement;

  final List<AvailableExam> availableExams;
  final bool examsLoading;
  final String? examsError;
  final String selectedExamType;
  final String examDate;
  final Map<String, int> subjectWeights;

  final bool isSubmittingStep;
  final String? stepError;
  final ExamSelectionResponse? examSelectionResult;
  final SeedTopicsResponse? seedResult;
  final bool wizardComplete;

  /// Total of the current subject weights (must be 100 to submit step 3).
  int get weightTotal =>
      subjectWeights.values.fold<int>(0, (a, b) => a + b);

  AvailableExam? get selectedExam {
    for (final e in availableExams) {
      if (e.examType == selectedExamType) return e;
    }
    return null;
  }

  OnboardingState copyWith({
    OnboardingStep? step,
    String? parentId,
    String? childId,
    String? language,
    bool? emailNotifications,
    bool? smsNotifications,
    bool? pushNotifications,
    String? teachingInvolvement,
    List<AvailableExam>? availableExams,
    bool? examsLoading,
    String? Function()? examsError,
    String? selectedExamType,
    String? examDate,
    Map<String, int>? subjectWeights,
    bool? isSubmittingStep,
    String? Function()? stepError,
    ExamSelectionResponse? Function()? examSelectionResult,
    SeedTopicsResponse? Function()? seedResult,
    bool? wizardComplete,
  }) {
    return OnboardingState(
      step: step ?? this.step,
      parentId: parentId ?? this.parentId,
      childId: childId ?? this.childId,
      language: language ?? this.language,
      emailNotifications: emailNotifications ?? this.emailNotifications,
      smsNotifications: smsNotifications ?? this.smsNotifications,
      pushNotifications: pushNotifications ?? this.pushNotifications,
      teachingInvolvement: teachingInvolvement ?? this.teachingInvolvement,
      availableExams: availableExams ?? this.availableExams,
      examsLoading: examsLoading ?? this.examsLoading,
      examsError: examsError != null ? examsError() : this.examsError,
      selectedExamType: selectedExamType ?? this.selectedExamType,
      examDate: examDate ?? this.examDate,
      subjectWeights: subjectWeights ?? this.subjectWeights,
      isSubmittingStep: isSubmittingStep ?? this.isSubmittingStep,
      stepError: stepError != null ? stepError() : this.stepError,
      examSelectionResult: examSelectionResult != null
          ? examSelectionResult()
          : this.examSelectionResult,
      seedResult: seedResult != null ? seedResult() : this.seedResult,
      wizardComplete: wizardComplete ?? this.wizardComplete,
    );
  }
}

/// Controller managing the Phase 09 3-step parent onboarding wizard.
///
/// Sequence: preferences → (existing) child profile page → exam select →
/// topic seeding → parent dashboard.
class OnboardingController extends StateNotifier<OnboardingState> {
  OnboardingController({
    required OnboardingWizardRepository wizardRepository,
    required ExamRepository examRepository,
    required SessionManager sessionManager,
  })  : _wizard = wizardRepository,
        _exams = examRepository,
        _sessionManager = sessionManager,
        super(const OnboardingState()) {
    final session = _sessionManager.currentSession;
    state = state.copyWith(parentId: session?.actorId ?? '');
  }

  final OnboardingWizardRepository _wizard;
  final ExamRepository _exams;
  final SessionManager _sessionManager;

  // ── Step 1: preferences ────────────────────────────────────────────────

  void onLanguageChanged(String language) =>
      state = state.copyWith(language: language);
  void onEmailNotificationsChanged(bool value) =>
      state = state.copyWith(emailNotifications: value);
  void onSmsNotificationsChanged(bool value) =>
      state = state.copyWith(smsNotifications: value);
  void onPushNotificationsChanged(bool value) =>
      state = state.copyWith(pushNotifications: value);
  void onTeachingInvolvementChanged(String value) =>
      state = state.copyWith(teachingInvolvement: value);

  /// Posts preferences; on success advances the wizard to child-profile
  /// creation. Returns true when the caller should navigate.
  Future<bool> submitPreferences() async {
    if (state.parentId.isEmpty) {
      state = state.copyWith(
          stepError: () => 'Parent session unavailable. Please log in again.');
      return false;
    }
    state = state.copyWith(isSubmittingStep: true, stepError: () => null);
    final result = await _wizard.savePreferences(
      parentId: state.parentId,
      request: PreferencesRequest(
        language: state.language,
        emailNotifications: state.emailNotifications,
        smsNotifications: state.smsNotifications,
        pushNotifications: state.pushNotifications,
        teachingInvolvement: state.teachingInvolvement,
      ),
    );
    switch (result) {
      case ApiSuccess<PreferencesResponse>():
        state = state.copyWith(
          isSubmittingStep: false,
          step: OnboardingStep.childProfile,
        );
        return true;
      case ApiFailure<PreferencesResponse>(error: final err):
        state = state.copyWith(
          isSubmittingStep: false,
          stepError: () => err.message,
        );
        return false;
    }
  }

  // ── Step 2 → 3 transition (called after child profile creation) ────────

  /// Records the created child and moves the wizard to exam selection.
  void onChildCreated(String childId) {
    state = state.copyWith(childId: childId, step: OnboardingStep.examSelect);
  }

  // ── Step 3: exam selection ─────────────────────────────────────────────

  Future<void> loadAvailableExams() async {
    state = state.copyWith(examsLoading: true, examsError: () => null);
    final result = await _exams.getAvailableExams();
    switch (result) {
      case ApiSuccess<AvailableExamsResponse>(data: final res):
        final exams = res.exams;
        final preselected = exams.isNotEmpty ? exams.first : null;
        state = state.copyWith(
          availableExams: exams,
          examsLoading: false,
          selectedExamType:
              state.selectedExamType.isEmpty && preselected != null
                  ? preselected.examType
                  : state.selectedExamType,
          examDate: state.examDate.isEmpty && preselected != null
              ? (preselected.availableDates.isNotEmpty
                  ? preselected.availableDates.first
                  : state.examDate)
              : state.examDate,
          subjectWeights: state.subjectWeights.isEmpty && preselected != null
              ? distributeWeights(preselected.subjects)
              : state.subjectWeights,
        );
      case ApiFailure<AvailableExamsResponse>(error: final err):
        state = state.copyWith(
          examsLoading: false,
          examsError: () => err.message,
        );
    }
  }

  void onExamSelected(String examType) {
    AvailableExam? exam;
    for (final e in state.availableExams) {
      if (e.examType == examType) {
        exam = e;
        break;
      }
    }
    state = state.copyWith(
      selectedExamType: examType,
      examDate: (exam != null && exam.availableDates.isNotEmpty)
          ? exam.availableDates.first
          : state.examDate,
      subjectWeights: exam != null ? distributeWeights(exam.subjects) : const {},
    );
  }

  void onExamDateChanged(String date) =>
      state = state.copyWith(examDate: date);

  void onWeightChanged(String subject, int value) {
    final next = Map<String, int>.from(state.subjectWeights)..[subject] = value;
    state = state.copyWith(subjectWeights: next);
  }

  /// Posts exam selection and, on success, seeds Hermes micro-topics
  /// (task.md 9.5). Returns true when the wizard is complete.
  Future<bool> submitExamSelection() async {
    if (state.selectedExamType.isEmpty) {
      state = state.copyWith(
          stepError: () => 'Please select a target exam to continue.');
      return false;
    }
    if (state.examDate.isEmpty) {
      state = state.copyWith(
          stepError: () => 'Please pick a target exam date.');
      return false;
    }
    if (state.weightTotal != 100) {
      state = state.copyWith(
        stepError: () =>
            'Subject weights must total 100% (currently ${state.weightTotal}%).',
      );
      return false;
    }
    if (state.parentId.isEmpty || state.childId.isEmpty) {
      state = state.copyWith(
          stepError: () => 'Missing parent or child context. Restart onboarding.');
      return false;
    }

    state = state.copyWith(isSubmittingStep: true, stepError: () => null);
    final result = await _exams.selectExam(
      parentId: state.parentId,
      childId: state.childId,
      request: ExamSelectionRequest(
        examType: state.selectedExamType,
        examDate: state.examDate,
        subjectPreferences: state.subjectWeights,
      ),
    );

    switch (result) {
      case ApiSuccess<ExamSelectionResponse>(data: final res):
        state = state.copyWith(examSelectionResult: () => res);
        final seed = await _wizard.seedTopics();
        switch (seed) {
          case ApiSuccess<SeedTopicsResponse>(data: final s):
            state = state.copyWith(
              isSubmittingStep: false,
              seedResult: () => s,
              wizardComplete: true,
            );
          case ApiFailure<SeedTopicsResponse>(error: final err):
            // Exam selection succeeded but seeding failed — surface the
            // partial result rather than losing the selection.
            state = state.copyWith(
              isSubmittingStep: false,
              wizardComplete: true,
              stepError: () =>
                  'Exam selected, but topic seeding failed: ${err.message}',
            );
        }
        return true;
      case ApiFailure<ExamSelectionResponse>(error: final err):
        state = state.copyWith(
          isSubmittingStep: false,
          stepError: () => err.message,
        );
        return false;
    }
  }
}
