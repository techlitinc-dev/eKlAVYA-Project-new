import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';

import '../../../../core/design_system/components/latex_renderer.dart';
import '../../../../core/network/api_result.dart';
import '../../data/cache/pyq_page_cache.dart';
import '../../data/datasources/pyq_remote_data_source.dart';
import '../../data/dtos/pyq_dtos.dart';
import '../../domain/models/pyq_models.dart';
import '../../domain/repositories/pyq_repository.dart';

/// State for [PracticeController] (`Task 10.2–10.5`).
@immutable
class PracticeState {
  const PracticeState({
    this.examId = '',
    this.subjectId = '',
    this.chapterId = '',
    this.topicId = '',
    this.selectedYears = const <int>{},
    this.qType = '',
    this.attemptFilter = 'all',
    this.revisionZone = '',
    this.pageSize = 20,
    this.listAsync = const AsyncLoading<PyqListResponseDto>(),
    this.isLoadingMore = false,
    this.metadata,
    this.stats,
    this.queue = const <PyqQuestion>[],
    this.totalCount = 0,
    this.currentIndex = 0,
    this.inWorkspace = false,
    this.userAnswer = '',
    this.elapsedSeconds = 0,
    this.isSubmitting = false,
    this.attemptResult,
    this.attemptError,
    this.solutionRevealed = false,
    this.savedToErrorNotebook = false,
    this.isGeneratingSimilar = false,
    this.similarQuestions = const <SimilarQuestionDto>[],
    this.similarIsMockFallback = false,
    this.similarError,
    this.notebooks = const <NotebookSummaryDto>[],
    this.bookmarkMessage,
    this.isReporting = false,
    this.reportMessage,
    this.ncertSubject = 'biology',
    this.isLoadingNcert = false,
    this.ncertModules = const <NcertModule>[],
    this.ncertError,
  });

  final String examId;
  final String subjectId;
  final String chapterId;
  final String topicId;
  final Set<int> selectedYears;
  final String qType;
  final String attemptFilter;
  final String revisionZone;
  final int pageSize;

  final AsyncValue<PyqListResponseDto> listAsync;
  final bool isLoadingMore;
  final PyqFilterMetadataDto? metadata;
  final PyqStatsDto? stats;

  final List<PyqQuestion> queue;
  final int totalCount;
  final int currentIndex;
  final bool inWorkspace;

  final String userAnswer;
  final int elapsedSeconds;
  final bool isSubmitting;
  final PracticeResultDto? attemptResult;
  final String? attemptError;
  final bool solutionRevealed;
  final bool savedToErrorNotebook;

  final bool isGeneratingSimilar;
  final List<SimilarQuestionDto> similarQuestions;
  final bool similarIsMockFallback;
  final String? similarError;

  final List<NotebookSummaryDto> notebooks;
  final String? bookmarkMessage;

  final bool isReporting;
  final String? reportMessage;

  final String ncertSubject;
  final bool isLoadingNcert;
  final List<NcertModule> ncertModules;
  final String? ncertError;

  bool get hasMore => queue.length < totalCount;
  bool get isNeetSelected => examId == 'neet';

  PyqQuestion? get currentQuestion =>
      (currentIndex >= 0 && currentIndex < queue.length)
          ? queue[currentIndex]
          : null;

  bool get hasPrevious => currentIndex > 0;
  bool get hasNext => currentIndex >= 0 && currentIndex < queue.length - 1;

  List<String> get topicOptions {
    final seen = <String>{};
    for (final q in queue) {
      if (q.topic.trim().isNotEmpty) {
        seen.add(q.topic.trim());
      }
    }
    return seen.toList(growable: false);
  }

  PyqQuery toQuery({int offset = 0}) {
    final sortedYears = selectedYears.toList()..sort((a, b) => b.compareTo(a));
    return PyqQuery(
      examId: examId.isEmpty ? null : examId,
      subjectId: subjectId.isEmpty ? null : subjectId,
      chapterId: chapterId.isEmpty ? null : chapterId,
      topicId: topicId.isEmpty ? null : topicId,
      pyqFilter: attemptFilter,
      qType: qType.isEmpty ? null : qType,
      revisionZone: revisionZone.isEmpty ? null : revisionZone,
      years: sortedYears.isEmpty ? null : sortedYears.join(','),
      offset: offset,
      limit: pageSize,
    );
  }

  static const _sentinel = Object();

  PracticeState copyWith({
    String? examId,
    String? subjectId,
    String? chapterId,
    String? topicId,
    Set<int>? selectedYears,
    String? qType,
    String? attemptFilter,
    String? revisionZone,
    int? pageSize,
    AsyncValue<PyqListResponseDto>? listAsync,
    bool? isLoadingMore,
    Object? metadata = _sentinel,
    Object? stats = _sentinel,
    List<PyqQuestion>? queue,
    int? totalCount,
    int? currentIndex,
    bool? inWorkspace,
    String? userAnswer,
    int? elapsedSeconds,
    bool? isSubmitting,
    Object? attemptResult = _sentinel,
    Object? attemptError = _sentinel,
    bool? solutionRevealed,
    bool? savedToErrorNotebook,
    bool? isGeneratingSimilar,
    List<SimilarQuestionDto>? similarQuestions,
    bool? similarIsMockFallback,
    Object? similarError = _sentinel,
    List<NotebookSummaryDto>? notebooks,
    Object? bookmarkMessage = _sentinel,
    bool? isReporting,
    Object? reportMessage = _sentinel,
    String? ncertSubject,
    bool? isLoadingNcert,
    List<NcertModule>? ncertModules,
    Object? ncertError = _sentinel,
  }) {
    return PracticeState(
      examId: examId ?? this.examId,
      subjectId: subjectId ?? this.subjectId,
      chapterId: chapterId ?? this.chapterId,
      topicId: topicId ?? this.topicId,
      selectedYears: selectedYears ?? this.selectedYears,
      qType: qType ?? this.qType,
      attemptFilter: attemptFilter ?? this.attemptFilter,
      revisionZone: revisionZone ?? this.revisionZone,
      pageSize: pageSize ?? this.pageSize,
      listAsync: listAsync ?? this.listAsync,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      metadata: identical(metadata, _sentinel)
          ? this.metadata
          : metadata as PyqFilterMetadataDto?,
      stats: identical(stats, _sentinel) ? this.stats : stats as PyqStatsDto?,
      queue: queue ?? this.queue,
      totalCount: totalCount ?? this.totalCount,
      currentIndex: currentIndex ?? this.currentIndex,
      inWorkspace: inWorkspace ?? this.inWorkspace,
      userAnswer: userAnswer ?? this.userAnswer,
      elapsedSeconds: elapsedSeconds ?? this.elapsedSeconds,
      isSubmitting: isSubmitting ?? this.isSubmitting,
      attemptResult: identical(attemptResult, _sentinel)
          ? this.attemptResult
          : attemptResult as PracticeResultDto?,
      attemptError: identical(attemptError, _sentinel)
          ? this.attemptError
          : attemptError as String?,
      solutionRevealed: solutionRevealed ?? this.solutionRevealed,
      savedToErrorNotebook: savedToErrorNotebook ?? this.savedToErrorNotebook,
      isGeneratingSimilar: isGeneratingSimilar ?? this.isGeneratingSimilar,
      similarQuestions: similarQuestions ?? this.similarQuestions,
      similarIsMockFallback:
          similarIsMockFallback ?? this.similarIsMockFallback,
      similarError: identical(similarError, _sentinel)
          ? this.similarError
          : similarError as String?,
      notebooks: notebooks ?? this.notebooks,
      bookmarkMessage: identical(bookmarkMessage, _sentinel)
          ? this.bookmarkMessage
          : bookmarkMessage as String?,
      isReporting: isReporting ?? this.isReporting,
      reportMessage: identical(reportMessage, _sentinel)
          ? this.reportMessage
          : reportMessage as String?,
      ncertSubject: ncertSubject ?? this.ncertSubject,
      isLoadingNcert: isLoadingNcert ?? this.isLoadingNcert,
      ncertModules: ncertModules ?? this.ncertModules,
      ncertError: identical(ncertError, _sentinel)
          ? this.ncertError
          : ncertError as String?,
    );
  }
}

/// Phase 10 controller managing paged PYQ filtering with 60 s caching,
/// MCQ/NAT practice queue, per-question timer, server grading & solution reveal,
/// error-notebook tracking, similar questions, bookmarks, reporting, and NCERT
/// modules (`Task 10.2–10.5`).
class PracticeController extends StateNotifier<PracticeState> {
  PracticeController({
    required PyqBankRepository repository,
    PyqPageCache? cache,
    bool enableTicker = true,
  })  : _repository = repository,
        _cache = cache ?? PyqPageCache(),
        _enableTicker = enableTicker,
        super(const PracticeState());

  final PyqBankRepository _repository;
  final PyqPageCache _cache;
  final bool _enableTicker;
  Timer? _questionTimer;

  /// Loads page 0 (`append: false`) or the next page (`append: true`) using
  /// [PyqPageCache] (60 s TTL).
  Future<void> loadQuestions({bool append = false}) async {
    if (append) {
      if (state.isLoadingMore || !state.hasMore) return;
      state = state.copyWith(isLoadingMore: true);
    } else {
      state = state.copyWith(
        listAsync: const AsyncLoading<PyqListResponseDto>(),
      );
    }

    final offset = append ? state.queue.length : 0;
    final query = state.toQuery(offset: offset);
    final cached = _cache.get(query);

    if (cached != null && cached.hasValue) {
      final data = cached.requireValue;
      final mapped = data.questions.map(PyqQuestion.fromDto).toList();
      state = state.copyWith(
        listAsync: cached,
        isLoadingMore: false,
        queue: append ? [...state.queue, ...mapped] : mapped,
        totalCount: data.totalCount,
      );
      return;
    }

    final result = await _repository.getQuestions(query);
    if (!mounted) return;

    switch (result) {
      case ApiSuccess(:final data):
        final asyncData = AsyncData<PyqListResponseDto>(data);
        _cache.put(query, asyncData);
        final mapped = data.questions.map(PyqQuestion.fromDto).toList();
        state = state.copyWith(
          listAsync: asyncData,
          isLoadingMore: false,
          queue: append ? [...state.queue, ...mapped] : mapped,
          totalCount: data.totalCount,
        );
      case ApiFailure(:final error):
        if (append) {
          state = state.copyWith(isLoadingMore: false);
        } else {
          state = state.copyWith(
            listAsync: AsyncError<PyqListResponseDto>(
              error,
              StackTrace.current,
            ),
            isLoadingMore: false,
          );
        }
    }
  }

  /// Loads independent full-bank chapter/year choices (`GET /api/cpyqb/filter-metadata`).
  Future<void> loadFilterMetadata() async {
    final res = await _repository.getFilterMetadata(
      examId: state.examId.isEmpty ? null : state.examId,
      subjectId: state.subjectId.isEmpty ? null : state.subjectId,
    );
    if (!mounted) return;
    if (res case ApiSuccess(:final data)) {
      state = state.copyWith(metadata: data);
    }
  }

  Future<void> loadStats() async {
    final res = await _repository.getStats();
    if (!mounted) return;
    if (res case ApiSuccess(:final data)) {
      state = state.copyWith(stats: data);
    }
  }

  /// Loads initial PYQ bank list, filter metadata, and stats together.
  Future<void> initialize() async {
    await Future.wait([
      loadQuestions(),
      loadFilterMetadata(),
      loadStats(),
    ]);
  }

  Future<void> setExam(String examId) async {
    final next = state.examId == examId ? '' : examId;
    state = state.copyWith(
      examId: next,
      subjectId: '',
      chapterId: '',
      topicId: '',
      selectedYears: const <int>{},
    );
    await Future.wait([
      loadQuestions(),
      loadFilterMetadata(),
      if (next == 'neet') loadNcertModules(),
    ]);
  }

  Future<void> setSubject(String subjectId) async {
    final next = state.subjectId == subjectId ? '' : subjectId;
    state = state.copyWith(
      subjectId: next,
      chapterId: '',
      topicId: '',
    );
    await Future.wait([
      loadQuestions(),
      loadFilterMetadata(),
    ]);
  }

  Future<void> setChapter(String chapterId) async {
    final next = state.chapterId == chapterId ? '' : chapterId;
    state = state.copyWith(chapterId: next, topicId: '');
    await loadQuestions();
  }

  Future<void> setTopic(String topic) async {
    final next = state.topicId == topic ? '' : topic;
    state = state.copyWith(topicId: next);
    await loadQuestions();
  }

  Future<void> applyFilters({
    Set<int>? years,
    String? qType,
    String? attemptFilter,
    String? revisionZone,
  }) async {
    state = state.copyWith(
      selectedYears: years ?? state.selectedYears,
      qType: qType ?? state.qType,
      attemptFilter: attemptFilter ?? state.attemptFilter,
      revisionZone: revisionZone ?? state.revisionZone,
    );
    await loadQuestions();
  }

  Future<void> resetFilters() async {
    state = state.copyWith(
      chapterId: '',
      topicId: '',
      selectedYears: const <int>{},
      qType: '',
      attemptFilter: 'all',
      revisionZone: '',
    );
    await loadQuestions();
  }

  // ── Practice Workspace & Timer ──────────────────────────────────────────

  void openQuestionAt(int index) {
    if (index < 0 || index >= state.queue.length) return;
    _stopTimer();
    state = state.copyWith(
      currentIndex: index,
      inWorkspace: true,
      userAnswer: '',
      elapsedSeconds: 0,
      attemptResult: null,
      attemptError: null,
      solutionRevealed: false,
      savedToErrorNotebook: false,
      similarQuestions: const <SimilarQuestionDto>[],
      similarIsMockFallback: false,
      similarError: null,
      bookmarkMessage: null,
      reportMessage: null,
    );
    startQuestionTimer();
  }

  void openQuestionById(String questionId) {
    final idx = state.queue.indexWhere((q) => q.id == questionId);
    if (idx >= 0) openQuestionAt(idx);
  }

  void closeWorkspace() {
    _stopTimer();
    state = state.copyWith(inWorkspace: false);
  }

  void nextQuestion() {
    if (state.hasNext) {
      openQuestionAt(state.currentIndex + 1);
    }
  }

  void previousQuestion() {
    if (state.hasPrevious) {
      openQuestionAt(state.currentIndex - 1);
    }
  }

  void startQuestionTimer() {
    if (!_enableTicker) return;
    _stopTimer();
    _questionTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      state = state.copyWith(elapsedSeconds: state.elapsedSeconds + 1);
    });
  }

  void _stopTimer() {
    _questionTimer?.cancel();
    _questionTimer = null;
  }

  void selectOption(String optionKey) {
    state = state.copyWith(userAnswer: optionKey);
  }

  void setNatInput(String value) {
    state = state.copyWith(userAnswer: value);
  }

  void appendNatChar(String char) {
    final cur = state.userAnswer;
    if (char == '-' && cur.isNotEmpty) return;
    if (char == '.' && cur.contains('.')) return;
    state = state.copyWith(userAnswer: '$cur$char');
  }

  void backspaceNat() {
    final cur = state.userAnswer;
    if (cur.isEmpty) return;
    state = state.copyWith(userAnswer: cur.substring(0, cur.length - 1));
  }

  void clearAnswer() => state = state.copyWith(userAnswer: '');

  /// Submits the current question's answer for server grading, reveals the
  /// solution, invalidates the 60 s page cache, and surfaces Error Notebook logging.
  Future<bool> submitAttempt() async {
    final question = state.currentQuestion;
    final trimmed = state.userAnswer.trim();
    if (question == null || trimmed.isEmpty || state.isSubmitting) return false;

    double? numericalValue;
    if (question.isNat) {
      numericalValue = double.tryParse(trimmed);
      if (numericalValue == null) {
        state = state.copyWith(
          attemptError: 'Enter a valid numeric answer before submitting.',
        );
        return false;
      }
    }

    _stopTimer();
    state = state.copyWith(isSubmitting: true, attemptError: null);

    final result = await _repository.submitPracticeAttempt(
      questionId: question.id,
      selectedOption: question.isNat ? null : trimmed.toUpperCase(),
      numericalAnswer: numericalValue,
      timeSpentSeconds: state.elapsedSeconds > 0 ? state.elapsedSeconds : 1,
    );
    if (!mounted) return false;

    switch (result) {
      case ApiSuccess(:final data):
        _cache.invalidateAll();
        final updatedQueue = List<PyqQuestion>.from(state.queue);
        updatedQueue[state.currentIndex] = question.copyWith(
          userAttemptStatus: data.isCorrect
              ? PyqQuestionAttemptStatus.correct
              : PyqQuestionAttemptStatus.incorrect,
        );
        state = state.copyWith(
          isSubmitting: false,
          attemptResult: data,
          solutionRevealed: true,
          savedToErrorNotebook: data.loggedToErrorNotebook,
          queue: updatedQueue,
        );
        return true;
      case ApiFailure(:final error):
        state = state.copyWith(
          isSubmitting: false,
          attemptError: error.message,
        );
        return false;
    }
  }

  /// Generates similar questions using the full question statement (`GAP-019`)
  /// and surfaces fallback badges if `mock: true` (`GAP-049`).
  Future<void> generateSimilar() async {
    final question = state.currentQuestion;
    if (question == null || state.isGeneratingSimilar) return;

    state = state.copyWith(
      isGeneratingSimilar: true,
      similarError: null,
    );

    final statementText = stripSimpleHtml(question.statementHtml);
    final res = await _repository.generateSimilarQuestionsWithStatement(
      questionId: question.id,
      questionText: statementText,
      subject: question.subject,
      chapter: question.chapter,
      difficulty: question.difficulty,
    );
    if (!mounted) return;

    switch (res) {
      case ApiSuccess(:final data):
        state = state.copyWith(
          isGeneratingSimilar: false,
          similarQuestions: data.questions,
          similarIsMockFallback: data.isMockFallback,
        );
      case ApiFailure(:final error):
        state = state.copyWith(
          isGeneratingSimilar: false,
          similarError: error.message,
        );
    }
  }

  Future<bool> reportCurrentQuestion({
    required String reason,
    String? note,
  }) async {
    final question = state.currentQuestion;
    if (question == null || state.isReporting) return false;
    state = state.copyWith(isReporting: true, reportMessage: null);

    final res = await _repository.reportQuestion(
      questionId: question.id,
      reason: reason,
      note: note,
    );
    if (!mounted) return false;

    switch (res) {
      case ApiSuccess(:final data):
        state = state.copyWith(isReporting: false, reportMessage: data);
        return true;
      case ApiFailure(:final error):
        state = state.copyWith(isReporting: false, reportMessage: error.message);
        return false;
    }
  }

  Future<void> loadNotebooks() async {
    final res = await _repository.getNotebooks();
    if (!mounted) return;
    if (res case ApiSuccess(:final data)) {
      state = state.copyWith(notebooks: data);
    }
  }

  Future<bool> bookmarkCurrentQuestion({
    required String notebookId,
    String? personalNote,
  }) async {
    final question = state.currentQuestion;
    if (question == null) return false;
    final res = await _repository.bookmarkQuestion(
      questionId: question.id,
      notebookId: notebookId,
      personalNote: personalNote ??
          'Saved from ${question.exam} (${question.year}) — ${question.chapter}',
    );
    if (!mounted) return false;
    switch (res) {
      case ApiSuccess():
        final updatedQueue = List<PyqQuestion>.from(state.queue);
        updatedQueue[state.currentIndex] = question.copyWith(isStarred: true);
        state = state.copyWith(
          queue: updatedQueue,
          bookmarkMessage: 'Saved to Smart Notebook!',
        );
        return true;
      case ApiFailure(:final error):
        state = state.copyWith(bookmarkMessage: error.message);
        return false;
    }
  }

  // ── NEET NCERT Modules (Task 10.5) ──────────────────────────────────────

  Future<void> loadNcertModules([String? subject]) async {
    final target = (subject ?? state.ncertSubject).toLowerCase();
    state = state.copyWith(
      ncertSubject: target,
      isLoadingNcert: true,
      ncertError: null,
    );
    final res = await _repository.getNcertModules(target);
    if (!mounted) return;
    switch (res) {
      case ApiSuccess(:final data):
        state = state.copyWith(
          isLoadingNcert: false,
          ncertModules: data.modules.map(NcertModule.fromDto).toList(),
        );
      case ApiFailure(:final error):
        state = state.copyWith(
          isLoadingNcert: false,
          ncertError: error.message,
        );
    }
  }

  @override
  void dispose() {
    _stopTimer();
    super.dispose();
  }
}
