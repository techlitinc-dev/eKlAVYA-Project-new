import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/legacy.dart';
import '../../../../core/network/api_result.dart';
import '../../data/datasources/cbt_local_store.dart';
import '../../data/dtos/ctg_dtos.dart';
import '../../domain/repositories/custom_test_repository.dart';

/// NTA question-palette states (FR-J5-4).
enum CbtPaletteState { notVisited, unattempted, answered, markedForReview }

/// Immutable snapshot of the whole wizard + runner + report flow.
@immutable
class CtgState {
  const CtgState({
    // Wizard
    this.wizardStep = 1,
    this.isLoadingOptions = true,
    this.optionsError,
    this.exams = const [],
    this.selectedExamId = '',
    this.selectedSubjectIds = const {},
    this.isLoadingChapters = false,
    this.chaptersError,
    this.chapters = const [],
    this.suggestedDurations = const [30, 45, 60, 90, 180],
    this.allocations = const {},
    this.durationMinutes = 60,
    this.difficulty = 'mixed',
    this.isGenerating = false,
    this.generateError,
    // Runner
    this.test,
    this.answers = const {},
    this.palette = const {},
    this.currentIndex = 0,
    this.secondsLeft = 0,
    this.isSubmitting = false,
    this.submitResult,
    this.submitError,
    this.submissionQueuedOffline = false,
    this.restoredFromLocal = false,
    // Report
    this.isLoadingAnalysis = false,
    this.analysis,
    this.analysisError,
    // Homework
    this.homeworkCode = '',
    this.isLoadingHomework = false,
    this.homeworkError,
    this.homework,
    this.isSubmittingHomework = false,
    this.homeworkResult,
  });

  // Wizard
  final int wizardStep;
  final bool isLoadingOptions;
  final String? optionsError;
  final List<CtgExamOptionDto> exams;
  final String selectedExamId;
  final Set<String> selectedSubjectIds;
  final bool isLoadingChapters;
  final String? chaptersError;
  final List<CtgChapterInfoDto> chapters;
  final List<int> suggestedDurations;
  final Map<String, int> allocations;
  final int durationMinutes;
  final String difficulty;
  final bool isGenerating;
  final String? generateError;

  // Runner
  final CtgGeneratedTestDto? test;
  final Map<String, String> answers;
  final Map<String, CbtPaletteState> palette;
  final int currentIndex;
  final int secondsLeft;
  final bool isSubmitting;
  final CtgSubmitResultDto? submitResult;
  final String? submitError;
  final bool submissionQueuedOffline;
  final bool restoredFromLocal;

  // Report
  final bool isLoadingAnalysis;
  final CtgAnalysisDto? analysis;
  final String? analysisError;

  // Homework
  final String homeworkCode;
  final bool isLoadingHomework;
  final String? homeworkError;
  final HomeworkAssignmentDto? homework;
  final bool isSubmittingHomework;
  final HomeworkSubmitResultDto? homeworkResult;

  int get answeredCount =>
      answers.entries.where((e) => e.value.trim().isNotEmpty).length;

  int get totalAllocated =>
      allocations.values.fold<int>(0, (a, b) => a + b);

  CtgState copyWith({
    int? wizardStep,
    bool? isLoadingOptions,
    String? Function()? optionsError,
    List<CtgExamOptionDto>? exams,
    String? selectedExamId,
    Set<String>? selectedSubjectIds,
    bool? isLoadingChapters,
    String? Function()? chaptersError,
    List<CtgChapterInfoDto>? chapters,
    List<int>? suggestedDurations,
    Map<String, int>? allocations,
    int? durationMinutes,
    String? difficulty,
    bool? isGenerating,
    String? Function()? generateError,
    CtgGeneratedTestDto? Function()? test,
    Map<String, String>? answers,
    Map<String, CbtPaletteState>? palette,
    int? currentIndex,
    int? secondsLeft,
    bool? isSubmitting,
    CtgSubmitResultDto? Function()? submitResult,
    String? Function()? submitError,
    bool? submissionQueuedOffline,
    bool? restoredFromLocal,
    bool? isLoadingAnalysis,
    CtgAnalysisDto? Function()? analysis,
    String? Function()? analysisError,
    String? homeworkCode,
    bool? isLoadingHomework,
    String? Function()? homeworkError,
    HomeworkAssignmentDto? Function()? homework,
    bool? isSubmittingHomework,
    HomeworkSubmitResultDto? Function()? homeworkResult,
  }) {
    return CtgState(
      wizardStep: wizardStep ?? this.wizardStep,
      isLoadingOptions: isLoadingOptions ?? this.isLoadingOptions,
      optionsError: optionsError != null ? optionsError() : this.optionsError,
      exams: exams ?? this.exams,
      selectedExamId: selectedExamId ?? this.selectedExamId,
      selectedSubjectIds: selectedSubjectIds ?? this.selectedSubjectIds,
      isLoadingChapters: isLoadingChapters ?? this.isLoadingChapters,
      chaptersError:
          chaptersError != null ? chaptersError() : this.chaptersError,
      chapters: chapters ?? this.chapters,
      suggestedDurations: suggestedDurations ?? this.suggestedDurations,
      allocations: allocations ?? this.allocations,
      durationMinutes: durationMinutes ?? this.durationMinutes,
      difficulty: difficulty ?? this.difficulty,
      isGenerating: isGenerating ?? this.isGenerating,
      generateError:
          generateError != null ? generateError() : this.generateError,
      test: test != null ? test() : this.test,
      answers: answers ?? this.answers,
      palette: palette ?? this.palette,
      currentIndex: currentIndex ?? this.currentIndex,
      secondsLeft: secondsLeft ?? this.secondsLeft,
      isSubmitting: isSubmitting ?? this.isSubmitting,
      submitResult: submitResult != null ? submitResult() : this.submitResult,
      submitError: submitError != null ? submitError() : this.submitError,
      submissionQueuedOffline: submissionQueuedOffline ?? this.submissionQueuedOffline,
      restoredFromLocal: restoredFromLocal ?? this.restoredFromLocal,
      isLoadingAnalysis: isLoadingAnalysis ?? this.isLoadingAnalysis,
      analysis: analysis != null ? analysis() : this.analysis,
      analysisError:
          analysisError != null ? analysisError() : this.analysisError,
      homeworkCode: homeworkCode ?? this.homeworkCode,
      isLoadingHomework: isLoadingHomework ?? this.isLoadingHomework,
      homeworkError:
          homeworkError != null ? homeworkError() : this.homeworkError,
      homework: homework != null ? homework() : this.homework,
      isSubmittingHomework: isSubmittingHomework ?? this.isSubmittingHomework,
      homeworkResult:
          homeworkResult != null ? homeworkResult() : this.homeworkResult,
    );
  }
}

/// Controller for the Phase 13 Custom Test Generator, NTA CBT runner,
/// report card, and homework join flows.
class CtgController extends StateNotifier<CtgState> {
  CtgController({
    required CustomTestRepository repository,
    CbtLocalStore? localStore,
    String? ownerId,
  })  : _repository = repository,
        _ownerId = ownerId,
        _localStore = localStore ?? CbtLocalStore(ownerId: ownerId),
        super(const CtgState()) {
    loadStep1();
  }

  final CustomTestRepository _repository;
  final CbtLocalStore _localStore;
  // F052/F053: measured per-question elapsed seconds (never a constant).
  final Map<String, int> _timeSpent = <String, int>{};
  DateTime _questionStartedAt = DateTime.now().toUtc();

  void _flushQuestionTime() {
    final test = state.test;
    if (test == null || state.currentIndex >= test.questions.length) return;
    final now = DateTime.now().toUtc();
    final delta = now.difference(_questionStartedAt).inSeconds;
    _questionStartedAt = now;
    if (delta <= 0) return;
    final qid = test.questions[state.currentIndex].id;
    _timeSpent[qid] = (_timeSpent[qid] ?? 0) + delta;
  }
  final String? _ownerId;
  Timer? _timer;
  DateTime? _deadlineAt;

  // ── Wizard ───────────────────────────────────────────────────────────────

  Future<void> loadStep1() async {
    state = state.copyWith(isLoadingOptions: true, optionsError: () => null);
    final result = await _repository.getStep1Options();
    switch (result) {
      case ApiSuccess(:final data):
        state = state.copyWith(
          isLoadingOptions: false,
          exams: data.exams,
          selectedExamId:
              state.selectedExamId.isEmpty && data.exams.isNotEmpty
                  ? data.exams.first.id
                  : state.selectedExamId,
          optionsError: () => null,
        );
      case ApiFailure(:final error):
        state = state.copyWith(
          isLoadingOptions: false,
          optionsError: () => error.message,
        );
    }
  }

  void onExamSelected(String examId) {
    state = state.copyWith(
      selectedExamId: examId,
      selectedSubjectIds: const {},
      chapters: const [],
      allocations: const {},
    );
  }

  void toggleSubject(String subjectId) {
    final next = Set<String>.from(state.selectedSubjectIds);
    if (!next.remove(subjectId)) next.add(subjectId);
    state = state.copyWith(selectedSubjectIds: next);
  }

  /// Posts step 2; on success advances to the chapter-allocation page.
  Future<bool> goToStep2() async {
    if (state.selectedExamId.isEmpty || state.selectedSubjectIds.isEmpty) {
      state = state.copyWith(
        chaptersError: () => 'Select an exam and at least one subject.',
      );
      return false;
    }
    state = state.copyWith(isLoadingChapters: true, chaptersError: () => null);
    final result = await _repository.getStep2Chapters(
      examId: state.selectedExamId,
      subjectIds: state.selectedSubjectIds.toList(),
    );
    switch (result) {
      case ApiSuccess(:final data):
        state = state.copyWith(
          isLoadingChapters: false,
          wizardStep: 2,
          chapters: data.chapters,
          suggestedDurations: data.suggestedTimeDurations,
          // Default: up to 5 questions for the first 3 available chapters,
          // clamped to each chapter's totalQuestions so validateWizard() passes.
          allocations: {
            for (final c
                in data.chapters.where((c) => c.totalQuestions > 0).take(3))
              c.id: c.totalQuestions < 5 ? c.totalQuestions : 5,
          },
          durationMinutes: data.suggestedTimeDurations.length > 1
              ? data.suggestedTimeDurations[1]
              : (data.suggestedTimeDurations.isNotEmpty
                  ? data.suggestedTimeDurations.first
                  : 60),
          chaptersError: () => null,
          generateError: () => null,
        );
        return true;
      case ApiFailure(:final error):
        state = state.copyWith(
          isLoadingChapters: false,
          chaptersError: () => error.message,
        );
        return false;
    }
  }

  void backToStep1() => state = state.copyWith(wizardStep: 1);

  void setAllocation(String chapterId, int count) {
    final chapter = state.chapters
        .cast<CtgChapterInfoDto?>()
        .firstWhere((c) => c?.id == chapterId, orElse: () => null);
    final maxAllowed = chapter != null ? chapter.totalQuestions : count;
    final clamped = count.clamp(0, maxAllowed < 0 ? 0 : maxAllowed);

    final next = Map<String, int>.from(state.allocations);
    if (clamped <= 0) {
      next.remove(chapterId);
    } else {
      next[chapterId] = clamped;
    }
    state = state.copyWith(allocations: next, generateError: () => null);
  }

  void incrementAllocation(String chapterId) {
    final current = state.allocations[chapterId] ?? 0;
    setAllocation(chapterId, current + 1);
  }

  void decrementAllocation(String chapterId) {
    final current = state.allocations[chapterId] ?? 0;
    setAllocation(chapterId, current - 1);
  }

  void onDurationChanged(int minutes) => state = state.copyWith(
        durationMinutes: minutes,
        generateError: () => null,
      );

  void onDifficultyChanged(String difficulty) =>
      state = state.copyWith(difficulty: difficulty);

  /// Validates wizard state before calling `POST /api/custom-test/generate`.
  String? validateWizard() {
    if (state.totalAllocated < 1) {
      return 'Select at least 1 question across chapters.';
    }
    if (state.durationMinutes < 30 || state.durationMinutes > 180) {
      return 'Duration must be between 30 and 180 minutes.';
    }
    for (final chapter in state.chapters) {
      final allocated = state.allocations[chapter.id] ?? 0;
      if (allocated > chapter.totalQuestions) {
        return 'Allocation for ${chapter.name} exceeds available (${chapter.totalQuestions}).';
      }
    }
    return null;
  }

  /// Generates the test, persists it locally before the countdown
  /// (GAP-009 / NFR-2), and starts the runner. Returns the generated test.
  Future<CtgGeneratedTestDto?> generateTest() async {
    if (state.isGenerating) return null;
    final validationError = validateWizard();
    if (validationError != null) {
      state = state.copyWith(
        isGenerating: false,
        generateError: () => validationError,
      );
      return null;
    }
    state = state.copyWith(isGenerating: true, generateError: () => null);
    final result = await _repository.generateTest(
      examId: state.selectedExamId,
      subjectIds: state.selectedSubjectIds.toList(),
      chapterAllocations: [
        for (final e in state.allocations.entries)
          CtgChapterAllocation(chapterId: e.key, questionCount: e.value),
      ],
      durationMinutes: state.durationMinutes,
      difficulty: state.difficulty,
    );
    switch (result) {
      case ApiSuccess(:final data):
        await _localStore.persistTest(data);
        _startRunner(data, restoredFromLocal: false);
        return data;
      case ApiFailure(:final error):
        state = state.copyWith(
          isGenerating: false,
          generateError: () => error.message,
        );
        return null;
    }
  }

  // ── Runner ───────────────────────────────────────────────────────────────

  /// Restores a previously persisted test (deep-link safety, task 13.10).
  Future<bool> restoreTestFromLocal(String testId) async {
    final persisted = await _localStore.restoreTest(testId);
    if (persisted == null) return false;
    final savedState = await _localStore.restorePaletteState(testId);
    _startRunner(persisted, restoredFromLocal: true, savedState: savedState);
    await retryPendingSubmission(testId);
    return true;
  }

  void _startRunner(
    CtgGeneratedTestDto test, {
    required bool restoredFromLocal,
    Map<String, dynamic>? savedState,
  }) {
    _timer?.cancel();

    final now = DateTime.now().toUtc();
    final parsedDeadline = savedState == null
        ? null
        : DateTime.tryParse((savedState['deadlineAt'] ?? '').toString());
    final savedDeadline = parsedDeadline?.toUtc();
    _deadlineAt = savedDeadline != null && savedDeadline.isAfter(now)
        ? savedDeadline
        : now.add(Duration(minutes: test.durationMinutes));
    final secondsLeft = _deadlineAt!.difference(now).inSeconds.clamp(0, test.durationMinutes * 60);

    final savedPalette = <String, CbtPaletteState>{};
    final rawPalette = savedState?['palette'];
    if (rawPalette is Map) {
      for (final entry in rawPalette.entries) {
        final parsed = CbtPaletteState.values.asNameMap()[entry.value.toString()];
        if (parsed != null) savedPalette[entry.key.toString()] = parsed;
      }
    }
    final palette = savedPalette.isNotEmpty
        ? savedPalette
        : <String, CbtPaletteState>{
            for (var i = 0; i < test.questions.length; i++)
              test.questions[i].id: i == 0
                  ? CbtPaletteState.unattempted
                  : CbtPaletteState.notVisited,
          };

    final savedIndex = savedState == null ? 0 : (savedState['currentIndex'] as num?)?.toInt() ?? 0;
    final currentIndex = savedIndex >= 0 && savedIndex < test.questions.length ? savedIndex : 0;
    final answers = savedState == null
        ? const <String, String>{}
        : (savedState['answers'] as Map?)?.cast<String, String>() ?? const <String, String>{};

    // F052: restore measured per-question timing across restart.
    _timeSpent.clear();
    final rawTimeSpent = savedState?['timeSpent'];
    if (rawTimeSpent is Map) {
      for (final e in rawTimeSpent.entries) {
        final secs = (e.value as num?)?.toInt();
        if (secs != null && secs >= 0) _timeSpent[e.key.toString()] = secs;
      }
    }
    _questionStartedAt = DateTime.now().toUtc();

    state = state.copyWith(
      isGenerating: false,
      test: () => test,
      answers: answers,
      palette: palette,
      currentIndex: currentIndex,
      secondsLeft: secondsLeft,
      submitResult: () => null,
      submitError: () => null,
      submissionQueuedOffline: false,
      restoredFromLocal: restoredFromLocal,
    );

    if (secondsLeft <= 0) {
      submitTest();
      return;
    }
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      final remaining = _deadlineAt == null
          ? state.secondsLeft - 1
          : _deadlineAt!.difference(DateTime.now().toUtc()).inSeconds;
      final next = remaining < 0 ? 0 : remaining;
      state = state.copyWith(secondsLeft: next);
      if (next <= 0) {
        t.cancel();
        submitTest();
      }
    });
  }

  CbtPaletteState paletteStateOf(String questionId) =>
      state.palette[questionId] ?? CbtPaletteState.notVisited;

  void goToQuestion(int index) {
    final test = state.test;
    if (test == null || index < 0 || index >= test.questions.length) return;
    _flushQuestionTime();
    final palette = Map<String, CbtPaletteState>.from(state.palette);
    final qid = test.questions[index].id;
    if (palette[qid] == CbtPaletteState.notVisited) {
      palette[qid] = CbtPaletteState.unattempted;
    }
    state = state.copyWith(currentIndex: index, palette: palette);
    _persistPalette();
  }

  void answerCurrentQuestion(String answer) {
    final test = state.test;
    if (test == null) return;
    final qid = test.questions[state.currentIndex].id;
    final answers = Map<String, String>.from(state.answers)..[qid] = answer;
    final palette = Map<String, CbtPaletteState>.from(state.palette);
    palette[qid] = CbtPaletteState.answered;
    state = state.copyWith(answers: answers, palette: palette);
    _persistPalette();
  }

  /// NTA `Save & Next`: keeps the answer, marks answered, advances.
  void saveAndNext() {
    _advance(markForReview: false);
  }

  /// NTA `Mark for Review & Next`.
  void markForReviewAndNext() {
    _advance(markForReview: true);
  }

  /// NTA `Clear Response`.
  void clearResponse() {
    final test = state.test;
    if (test == null) return;
    final qid = test.questions[state.currentIndex].id;
    final answers = Map<String, String>.from(state.answers)..remove(qid);
    final palette = Map<String, CbtPaletteState>.from(state.palette);
    palette[qid] = CbtPaletteState.unattempted;
    state = state.copyWith(answers: answers, palette: palette);
    _persistPalette();
  }

  void _advance({required bool markForReview}) {
    final test = state.test;
    if (test == null) return;
    _flushQuestionTime();
    final qid = test.questions[state.currentIndex].id;
    final palette = Map<String, CbtPaletteState>.from(state.palette);
    final hasAnswer = (state.answers[qid] ?? '').trim().isNotEmpty;
    palette[qid] = markForReview
        ? CbtPaletteState.markedForReview
        : (hasAnswer ? CbtPaletteState.answered : CbtPaletteState.unattempted);
    final next = state.currentIndex + 1;
    if (next < test.questions.length) {
      final nextId = test.questions[next].id;
      if (palette[nextId] == CbtPaletteState.notVisited) {
        palette[nextId] = CbtPaletteState.unattempted;
      }
      state = state.copyWith(
        currentIndex: next,
        palette: palette,
      );
    } else {
      state = state.copyWith(palette: palette);
    }
    _persistPalette();
  }

  void _persistPalette() {
    final test = state.test;
    if (test == null) return;
    _localStore.persistPaletteStateDebounced(test.testId, {
      if (_ownerId != null) 'ownerId': _ownerId,
      'answers': state.answers,
      'palette': {
        for (final e in state.palette.entries) e.key: e.value.name,
      },
      'currentIndex': state.currentIndex,
      'secondsLeft': state.secondsLeft,
      'timeSpent': _timeSpent,
      'deadlineAt': (_deadlineAt ?? DateTime.now().toUtc()).toIso8601String(),
      'updatedAt': DateTime.now().toUtc().toIso8601String(),
    });
  }

  /// Submits the attempt. On a connection failure the payload is queued
  /// locally and retried automatically on the next successful submission
  /// attempt (NFR-2).
  Future<bool> submitTest() async {
    final test = state.test;
    if (test == null || state.isSubmitting) return false;
    _timer?.cancel();

    _flushQuestionTime();
    final responses = [
      for (final q in test.questions)
        CtgResponseItem(
          questionId: q.id,
          selectedOption: q.type == 'MCQ'
              ? ((state.answers[q.id] ?? '').trim().isEmpty
                  ? null
                  : state.answers[q.id]!.trim())
              : null,
          numericalValue: q.type == 'NAT'
              ? double.tryParse(state.answers[q.id] ?? '')
              : null,
          status: (state.answers[q.id] ?? '').trim().isEmpty
              ? 'unattempted'
              : 'answered',
          timeTaken: _timeSpent[q.id] ?? 0,
        ),
    ];

    final timeTaken = test.durationMinutes * 60 - state.secondsLeft;
    state = state.copyWith(isSubmitting: true, submitError: () => null);
    final result = await _repository.submitTest(
      testId: test.testId,
      timeTakenSeconds: timeTaken,
      responses: responses,
    );
    switch (result) {
      case ApiSuccess(:final data):
        await _localStore.clearPending(test.testId);
        state = state.copyWith(
          isSubmitting: false,
          submitResult: () => data,
        );
        await loadAnalysis(test.testId);
        return true;
      case ApiFailure(:final error):
        // Offline-safe queue (NFR-2)
        await _localStore.queueSubmission(test.testId, {
          'testId': test.testId,
          if (_ownerId != null) 'ownerId': _ownerId,
          'timeTakenSeconds': timeTaken,
          'responses': [for (final r in responses) r.toJson()],
        });
        state = state.copyWith(
          isSubmitting: false,
          submissionQueuedOffline: true,
          submitError: () => error.message,
        );
        return false;
    }
  }

  /// Retries a queued submission after connectivity returns or a restored
  /// deep-link is opened again. Duplicate server submissions are rejected by
  /// the backend idempotency guard.
  Future<bool> retryPendingSubmission(String testId) async {
    final pending = await _localStore.pendingSubmission(testId);
    if (pending == null) return false;
    final responsesRaw = pending['responses'];
    final responses = responsesRaw is List
        ? responsesRaw
            .whereType<Map>()
            .map((e) => CtgResponseItem(
                  questionId: e['questionId']?.toString() ?? '',
                  selectedOption: e['selectedOption']?.toString(),
                  numericalValue: e['numericalValue'] is num
                      ? (e['numericalValue'] as num).toDouble()
                      : double.tryParse((e['numericalValue'] ?? '').toString()),
                  status: e['status']?.toString() ?? 'answered',
                  timeTaken: (e['timeTaken'] as num?)?.toInt() ?? 60,
                ))
            .toList()
        : <CtgResponseItem>[];
    final result = await _repository.submitTest(
      testId: pending['testId']?.toString() ?? testId,
      timeTakenSeconds: (pending['timeTakenSeconds'] as num?)?.toInt() ?? 0,
      responses: responses,
    );
    switch (result) {
      case ApiSuccess(:final data):
        await _localStore.clearPending(testId);
        state = state.copyWith(
          submissionQueuedOffline: false,
          submitResult: () => data,
          submitError: () => null,
        );
        await loadAnalysis(testId);
        return true;
      case ApiFailure(:final error):
        state = state.copyWith(
          submissionQueuedOffline: true,
          submitError: () => error.message,
        );
        return false;
    }
  }

  // ── Report ───────────────────────────────────────────────────────────────

  Future<void> loadAnalysis(String testId) async {
    state = state.copyWith(isLoadingAnalysis: true, analysisError: () => null);
    final result = await _repository.getAnalysis(testId);
    switch (result) {
      case ApiSuccess(:final data):
        state = state.copyWith(
          isLoadingAnalysis: false,
          analysis: () => data,
        );
      case ApiFailure(:final error):
        state = state.copyWith(
          isLoadingAnalysis: false,
          analysisError: () => error.message,
        );
    }
  }

  // ── Homework join ────────────────────────────────────────────────────────

  void onHomeworkCodeChanged(String code) =>
      state = state.copyWith(homeworkCode: code);

  DateTime? _hwStartedAt;
  final Map<String, DateTime> _hwFirstAnswered = {};

  /// Records an answer for a homework question (separate from the CBT runner's
  /// index-based [answerCurrentQuestion]).
  void answerCurrentQuestionForHomework(String questionId, String answer) {
    _hwFirstAnswered.putIfAbsent(questionId, () => DateTime.now().toUtc());
    final answers = Map<String, String>.from(state.answers)
      ..[questionId] = answer;
    state = state.copyWith(answers: answers);
  }

  Future<bool> loadHomework(String code) async {
    if (code.trim().length != 6) {
      state = state.copyWith(
          homeworkError: () => 'Enter the 6-character join code.');
      return false;
    }
    state = state.copyWith(
      isLoadingHomework: true,
      homeworkError: () => null,
      homeworkResult: () => null,
    );
    final result = await _repository.getAssignment(code.trim().toUpperCase());
    switch (result) {
      case ApiSuccess(:final data):
        state = state.copyWith(
          isLoadingHomework: false,
          homework: () => data,
          homeworkError: () => null,
        );
        _hwStartedAt = DateTime.now().toUtc();
        _hwFirstAnswered.clear();
        return true;
      case ApiFailure(:final error):
        state = state.copyWith(
          isLoadingHomework: false,
          homeworkError: () => error.message,
        );
        return false;
    }
  }

  Future<bool> submitHomework() async {
    final assignment = state.homework;
    if (assignment == null || state.isSubmittingHomework) return false;
    final submittedAt = DateTime.now().toUtc();
    final responses = [
      for (final q in assignment.questions)
        CtgResponseItem(
          questionId: q.id,
          selectedOption: q.type == 'MCQ'
              ? ((state.answers[q.id] ?? '').trim().isEmpty
                  ? null
                  : state.answers[q.id]!.trim())
              : null,
          numericalValue: q.type == 'NAT'
              ? double.tryParse(state.answers[q.id] ?? '')
              : null,
          status: (state.answers[q.id] ?? '').trim().isEmpty
              ? 'unattempted'
              : 'answered',
          timeTaken: (state.answers[q.id] ?? '').trim().isNotEmpty &&
                  _hwFirstAnswered[q.id] != null
              ? submittedAt
                  .difference(_hwFirstAnswered[q.id]!)
                  .inSeconds
                  .clamp(5, 900)
              : 0,
        ),
    ];
    final totalElapsed = _hwStartedAt != null
        ? submittedAt.difference(_hwStartedAt!).inSeconds.clamp(1, 36000)
        : 0;
    state = state.copyWith(isSubmittingHomework: true, submitError: () => null);
    final result = await _repository.submitAssignment(
      code: assignment.joinCode,
      timeTakenSeconds: totalElapsed,
      responses: responses,
    );
    switch (result) {
      case ApiSuccess(:final data):
        state = state.copyWith(
          isSubmittingHomework: false,
          homeworkResult: () => data,
        );
        return true;
      case ApiFailure(:final error):
        state = state.copyWith(
          isSubmittingHomework: false,
          submitError: () => error.message,
        );
        return false;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}
