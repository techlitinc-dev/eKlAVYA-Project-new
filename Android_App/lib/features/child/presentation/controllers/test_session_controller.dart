import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/legacy.dart';

import '../../../../core/session/session_manager.dart';
import '../../data/datasources/test_local_data_source.dart';
import '../../data/dto/child_home_dtos.dart';
import '../../data/dto/diagnostic_test_dtos.dart';
import '../../domain/repositories/diagnostic_test_repository.dart';

enum TestSessionStatus {
  initial,
  loading,
  unavailableBackendPending,
  ineligibleCompleted,
  ineligibleNotYetAvailable,
  ineligibleGeneric,
  instructions,
  inProgress,
  submitting,
  submitted,
  submissionFailed,
}

@immutable
class TestSessionState {
  const TestSessionState({
    this.status = TestSessionStatus.initial,
    this.testId = '',
    this.studentId = '',
    this.test,
    this.metadata,
    this.results,
    this.errorMessage,
    this.opensAt,
    this.hasSavedProgress = false,
    this.currentQuestionIndex = 0,
    this.answers = const {},
    this.flaggedQuestions = const {},
    this.remainingSeconds = 0,
    this.totalDurationSeconds = 0,
    this.isSubmitting = false,
    this.declarationNonCheating = false,
    this.declarationDevice = false,
    this.declarationTiming = false,
    this.declarationGuardian = false,
  });

  final TestSessionStatus status;
  final String testId;
  final String studentId;
  final DiagnosticTest? test;
  final TestMetadata? metadata;
  final TestResults? results;
  final String? errorMessage;
  final DateTime? opensAt;
  final bool hasSavedProgress;
  final int currentQuestionIndex;
  final Map<int, String> answers;
  final Set<int> flaggedQuestions;
  final int remainingSeconds;
  final int totalDurationSeconds;
  final bool isSubmitting;
  final bool declarationNonCheating;
  final bool declarationDevice;
  final bool declarationTiming;
  final bool declarationGuardian;

  bool get allDeclarationsChecked =>
      declarationNonCheating &&
      declarationDevice &&
      declarationTiming &&
      declarationGuardian;

  List<Question> get allQuestions {
    if (test == null) return const [];
    final list = <Question>[];
    for (final s in test!.sections) {
      list.addAll(s.questions);
    }
    return list;
  }

  int get totalQuestionsCount => allQuestions.length;

  int get answeredCount {
    int count = 0;
    for (final q in allQuestions) {
      final a = answers[q.questionNumber];
      if (a != null && a.trim().isNotEmpty) {
        count++;
      }
    }
    return count;
  }

  int get unansweredCount => totalQuestionsCount - answeredCount;

  int get flaggedCount => flaggedQuestions.length;

  int get timeTakenSeconds =>
      (totalDurationSeconds - remainingSeconds).clamp(0, totalDurationSeconds);

  String get markingSchemeText {
    if (test == null || allQuestions.isEmpty) return '+4 / -1';
    final schemes = <String>{};
    for (final q in allQuestions) {
      final neg =
          q.negativeMarks < 0 ? '${q.negativeMarks}' : '-${q.negativeMarks}';
      schemes.add('+${q.marks} / $neg');
    }
    return schemes.join(', ');
  }

  TestSessionState copyWith({
    TestSessionStatus? status,
    String? testId,
    String? studentId,
    DiagnosticTest? test,
    TestMetadata? metadata,
    TestResults? Function()? results,
    String? Function()? errorMessage,
    DateTime? Function()? opensAt,
    bool? hasSavedProgress,
    int? currentQuestionIndex,
    Map<int, String>? answers,
    Set<int>? flaggedQuestions,
    int? remainingSeconds,
    int? totalDurationSeconds,
    bool? isSubmitting,
    bool? declarationNonCheating,
    bool? declarationDevice,
    bool? declarationTiming,
    bool? declarationGuardian,
  }) {
    return TestSessionState(
      status: status ?? this.status,
      testId: testId ?? this.testId,
      studentId: studentId ?? this.studentId,
      test: test ?? this.test,
      metadata: metadata ?? this.metadata,
      results: results != null ? results() : this.results,
      errorMessage: errorMessage != null ? errorMessage() : this.errorMessage,
      opensAt: opensAt != null ? opensAt() : this.opensAt,
      hasSavedProgress: hasSavedProgress ?? this.hasSavedProgress,
      currentQuestionIndex: currentQuestionIndex ?? this.currentQuestionIndex,
      answers: answers ?? this.answers,
      flaggedQuestions: flaggedQuestions ?? this.flaggedQuestions,
      remainingSeconds: remainingSeconds ?? this.remainingSeconds,
      totalDurationSeconds: totalDurationSeconds ?? this.totalDurationSeconds,
      isSubmitting: isSubmitting ?? this.isSubmitting,
      declarationNonCheating:
          declarationNonCheating ?? this.declarationNonCheating,
      declarationDevice: declarationDevice ?? this.declarationDevice,
      declarationTiming: declarationTiming ?? this.declarationTiming,
      declarationGuardian: declarationGuardian ?? this.declarationGuardian,
    );
  }
}

class TestSessionController extends StateNotifier<TestSessionState> {
  TestSessionController({
    required DiagnosticTestRepository repository,
    required TestLocalDataSource localDataSource,
    required SessionManager sessionManager,
  })  : _repository = repository,
        _localDataSource = localDataSource,
        _sessionManager = sessionManager,
        super(const TestSessionState());

  final DiagnosticTestRepository _repository;
  final TestLocalDataSource _localDataSource;
  final SessionManager _sessionManager;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  /// Initializes the test session for [testId].
  /// Implements §4, §5.2, and §6 capability checks.
  Future<void> init(String testId, {String? studentId}) async {
    final effectiveStudentId = studentId ??
        _sessionManager.currentSession?.actorId ??
        '';

    state = state.copyWith(
      status: TestSessionStatus.loading,
      testId: testId,
      studentId: effectiveStudentId,
    );

    // 1. Check local submission state (§4 step 3)
    final alreadySubmitted = await _localDataSource.isSubmitted(testId);
    if (alreadySubmitted) {
      final resultsRes = await _repository.fetchResults(testId);
      state = state.copyWith(
        status: TestSessionStatus.submitted,
        results: () => resultsRes.dataOrNull,
      );
      return;
    }

    // 2. Fetch metadata for eligibility calculation (§5.2)
    final metaRes = await _repository.fetchMetadata(testId);
    if (metaRes.isFailure) {
      final err = metaRes.errorOrNull!;
      if (err.code == 'TEST_UNAVAILABLE_BACKEND_PENDING') {
        state = state.copyWith(
          status: TestSessionStatus.unavailableBackendPending,
          errorMessage: () => err.message,
        );
        return;
      }
      state = state.copyWith(
        status: TestSessionStatus.ineligibleGeneric,
        errorMessage: () => err.message,
      );
      return;
    }

    final metadata = metaRes.dataOrNull!;
    final studentIdFromMeta = metadata.studentId.isNotEmpty
        ? metadata.studentId
        : effectiveStudentId;

    state = state.copyWith(
      metadata: metadata,
      studentId: studentIdFromMeta,
    );

    // 3. Evaluate Eligibility predicate (§5.2)
    // A: Already completed?
    if (metadata.submissionDate != null ||
        metadata.status.toLowerCase() == 'completed') {
      state = state.copyWith(status: TestSessionStatus.ineligibleCompleted);
      return;
    }

    // B: Status check
    final statusLower = metadata.status.toLowerCase();
    if (statusLower == 'cancelled' || statusLower == 'expired') {
      state = state.copyWith(
        status: TestSessionStatus.ineligibleGeneric,
        errorMessage: () => 'Test is $statusLower and cannot be taken.',
      );
      return;
    }

    // C: Not yet available: honor scheduledDate when present; otherwise fallback to generationDate + 1 day (UTC)
    DateTime? opensAt;
    if (metadata.scheduledDate != null && metadata.scheduledDate!.isNotEmpty) {
      opensAt = DateTime.tryParse(metadata.scheduledDate!)?.toUtc();
    } else if (metadata.generationDate != null) {
      final genDate = DateTime.tryParse(metadata.generationDate!);
      if (genDate != null) {
        opensAt = genDate.toUtc().add(const Duration(days: 1));
      }
    }
    if (opensAt != null) {
      final nowUtc = DateTime.now().toUtc();
      if (nowUtc.isBefore(opensAt)) {
        state = state.copyWith(
          status: TestSessionStatus.ineligibleNotYetAvailable,
          opensAt: () => opensAt,
        );
        return;
      }
    }

    // 4. Full test fetch & Capability gate (§6)
    final testRes = await _repository.fetchTest(testId);
    if (testRes.isFailure) {
      final err = testRes.errorOrNull!;
      if (err.code == 'TEST_UNAVAILABLE_BACKEND_PENDING') {
        state = state.copyWith(
          status: TestSessionStatus.unavailableBackendPending,
          errorMessage: () => err.message,
        );
        return;
      }
      state = state.copyWith(
        status: TestSessionStatus.ineligibleGeneric,
        errorMessage: () => err.message,
      );
      return;
    }

    final diagnosticTest = testRes.dataOrNull!;
    final totalDurationSec = diagnosticTest.durationMinutes > 0
        ? diagnosticTest.durationMinutes * 60
        : 180 * 60;

    // 5. Check if local progress blob exists (§7.3)
    final savedBlob = await _localDataSource.getInProgress(testId);
    final hasSaved = savedBlob != null && savedBlob.answers.isNotEmpty;

    state = state.copyWith(
      status: TestSessionStatus.instructions,
      test: diagnosticTest,
      totalDurationSeconds: totalDurationSec,
      remainingSeconds: totalDurationSec,
      hasSavedProgress: hasSaved,
    );
  }

  void setDeclarationNonCheating(bool val) {
    state = state.copyWith(declarationNonCheating: val);
  }

  void setDeclarationDevice(bool val) {
    state = state.copyWith(declarationDevice: val);
  }

  void setDeclarationTiming(bool val) {
    state = state.copyWith(declarationTiming: val);
  }

  void setDeclarationGuardian(bool val) {
    state = state.copyWith(declarationGuardian: val);
  }

  /// Starts the test runner session.
  /// If [resume] is true, restores saved progress from [TestLocalDataSource].
  Future<void> startTest({bool resume = false}) async {
    _timer?.cancel();

    int remaining = state.totalDurationSeconds;
    Map<int, String> initialAnswers = {};
    Set<int> initialFlags = {};

    if (resume) {
      final savedBlob = await _localDataSource.getInProgress(state.testId);
      if (savedBlob != null) {
        remaining = savedBlob.remainingSeconds.clamp(0, state.totalDurationSeconds);
        initialAnswers = Map.from(savedBlob.answers);
        initialFlags = Set.from(savedBlob.flagged);
      }
    } else {
      await _localDataSource.clearInProgress(state.testId);
      await _repository.startTest(
        testId: state.testId,
        studentId: state.studentId,
      );
      if (state.test == null) {
        final refreshed = await _repository.fetchTest(state.testId);
        final fetchedTest = refreshed.dataOrNull;
        if (fetchedTest != null) {
          final durationSec = fetchedTest.durationMinutes > 0
              ? fetchedTest.durationMinutes * 60
              : state.totalDurationSeconds;
          remaining = durationSec;
          state = state.copyWith(
            test: fetchedTest,
            totalDurationSeconds: durationSec,
          );
        }
      }
    }

    state = state.copyWith(
      status: TestSessionStatus.inProgress,
      remainingSeconds: remaining,
      answers: initialAnswers,
      flaggedQuestions: initialFlags,
      currentQuestionIndex: 0,
    );

    _startCountdownTimer();
    unawaited(_saveProgress());
  }

  void _startCountdownTimer() {
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (state.status != TestSessionStatus.inProgress) {
        timer.cancel();
        return;
      }

      if (state.remainingSeconds <= 1) {
        timer.cancel();
        state = state.copyWith(remainingSeconds: 0);
        // Auto-submit at zero via same duplicate-safe path (§4 step 5 & §7.2)
        submitTest();
      } else {
        final nextSec = state.remainingSeconds - 1;
        state = state.copyWith(remainingSeconds: nextSec);
        if (nextSec % 30 == 0) {
          unawaited(_saveProgress());
        }
      }
    });
  }

  void goToQuestion(int index) {
    if (index >= 0 && index < state.totalQuestionsCount) {
      state = state.copyWith(currentQuestionIndex: index);
    }
  }

  void selectAnswer(int questionNumber, String answer) {
    final updated = Map<int, String>.from(state.answers);
    updated[questionNumber] = answer;
    state = state.copyWith(answers: updated);
    unawaited(_saveProgress());
  }

  void toggleFlag(int questionNumber) {
    final updated = Set<int>.from(state.flaggedQuestions);
    if (updated.contains(questionNumber)) {
      updated.remove(questionNumber);
    } else {
      updated.add(questionNumber);
    }
    state = state.copyWith(flaggedQuestions: updated);
    unawaited(_saveProgress());
  }

  Future<void> _saveProgress() async {
    if (state.testId.isEmpty) return;
    final blob = TestProgressBlob(
      testId: state.testId,
      answers: state.answers,
      flagged: state.flaggedQuestions,
      remainingSeconds: state.remainingSeconds,
      updatedAt: DateTime.now().toUtc(),
    );
    await _localDataSource.saveInProgress(blob);
  }

  /// Discards local progress blob and resets answers.
  Future<void> discardProgress() async {
    await _localDataSource.clearInProgress(state.testId);
    state = state.copyWith(
      answers: {},
      flaggedQuestions: {},
      hasSavedProgress: false,
    );
  }

  /// Submits the test. Safe against duplicate submission (§4).
  Future<void> submitTest() async {
    if (state.isSubmitting || state.status == TestSessionStatus.submitted) return;

    _timer?.cancel();
    state = state.copyWith(
      isSubmitting: true,
      status: TestSessionStatus.submitting,
    );

    // Map answers into strings with integer question keys per §3.5
    final answersPayload = <String, String>{};
    for (final q in state.allQuestions) {
      final key = q.questionNumber.toString();
      answersPayload[key] = state.answers[q.questionNumber] ?? '';
    }

    final req = TestSubmissionRequest(
      testId: state.testId,
      studentId: state.studentId,
      answers: answersPayload,
      timeTaken: state.timeTakenSeconds,
      submissionTime: DateTime.now().toUtc().toIso8601String(),
    );

    final res = await _repository.submitTest(testId: state.testId, request: req);

    if (res.isSuccess) {
      await _localDataSource.markSubmitted(state.testId);
      await _localDataSource.saveSubmittedAnswers(state.testId, answersPayload);
      await _localDataSource.clearInProgress(state.testId);
      state = state.copyWith(
        status: TestSessionStatus.submitted,
        results: () => res.dataOrNull,
        isSubmitting: false,
      );
      return;
    }

    final error = res.errorOrNull!;
    // If already submitted (409 or invalid state transition), fetch results (§4 step 4)
    if (error.code == 'ALREADY_SUBMITTED' || error.httpStatus == 409) {
      await _localDataSource.markSubmitted(state.testId);
      await _localDataSource.saveSubmittedAnswers(state.testId, answersPayload);
      await _localDataSource.clearInProgress(state.testId);
      final resultsRes = await _repository.fetchResults(state.testId);
      state = state.copyWith(
        status: TestSessionStatus.submitted,
        results: () => resultsRes.dataOrNull,
        isSubmitting: false,
      );
      return;
    }

    // Submission failed: keep answers locally on device (§7.4)
    state = state.copyWith(
      status: TestSessionStatus.submissionFailed,
      errorMessage: () => error.message,
      isSubmitting: false,
    );
  }

  /// Retries submission using preserved answers.
  Future<void> retrySubmission() async {
    await submitTest();
  }
}
