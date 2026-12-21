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

/// Static filter options (query-param values per the backend contract).
const List<({String value, String label})> kExamFilters = [
  (value: 'jee_main', label: 'JEE Main'),
  (value: 'jee_advanced', label: 'JEE Advanced'),
  (value: 'neet', label: 'NEET-UG'),
  (value: 'mht_cet', label: 'MHT-CET'),
];
const List<({String value, String label})> kSubjectFilters = [
  (value: 'physics', label: 'Physics'),
  (value: 'chemistry', label: 'Chemistry'),
  (value: 'mathematics', label: 'Mathematics'),
  (value: 'biology', label: 'Biology'),
];
const List<({String value, String label})> kTypeFilters = [
  (value: 'MCQ', label: 'MCQ'),
  (value: 'NAT', label: 'NAT'),
];
const List<({String value, String label})> kZoneFilters = [
  (value: 'high_yield', label: 'High-Yield'),
  (value: 'must_revise', label: 'Must-Revise'),
  (value: 'trap_zone', label: 'Trap Zone'),
];
const List<({String value, String label})> kAttemptStateFilters = [
  (value: 'all', label: 'All'),
  (value: 'unattempted', label: 'Unattempted'),
  (value: 'incorrect', label: 'Incorrect'),
  (value: 'starred', label: 'Starred'),
];

/// State for the PYQ bank screen (task.md 12.3).
@immutable
class PyqState {
  const PyqState({
    this.examFilter = '',
    this.subjectFilter = '',
    this.chapterFilter = '',
    this.topicFilter = '',
    this.yearFilter = '',
    this.selectedYears = const <int>{},
    this.typeFilter = '',
    this.zoneFilter = '',
    this.attemptStateFilter = 'all',
    this.filterMetadata,
    this.isLoadingList = true,
    this.isLoadingMore = false,
    this.questions = const [],
    this.totalCount = 0,
    this.listError,
    this.selectedQuestionId,
    this.userAnswer = '',
    this.elapsedSeconds = 0,
    this.isSubmitting = false,
    this.attemptResult,
    this.attemptError,
    this.isGeneratingSimilar = false,
    this.similarQuestions = const [],
    this.similarIsMockFallback = false,
    this.similarError,
    this.notebooks = const [],
    this.bookmarkMessage,
    this.isReporting = false,
    this.reportMessage,
    this.activeBankTab = 0,
    this.ncertSubject = 'biology',
    this.isLoadingNcert = false,
    this.ncertModules = const <NcertModule>[],
    this.ncertError,
  });

  final String examFilter;
  final String subjectFilter;
  final String chapterFilter;
  final String topicFilter;
  final String yearFilter;
  final Set<int> selectedYears;
  final String typeFilter;
  final String zoneFilter;
  final String attemptStateFilter;
  final PyqFilterMetadataDto? filterMetadata;

  final bool isLoadingList;
  final bool isLoadingMore;
  final List<PyqQuestionDto> questions;
  final int totalCount;
  final String? listError;

  final String? selectedQuestionId;
  final String userAnswer;
  final int elapsedSeconds;
  final bool isSubmitting;
  final PracticeResultDto? attemptResult;
  final String? attemptError;

  final bool isGeneratingSimilar;
  final List<SimilarQuestionDto> similarQuestions;
  final bool similarIsMockFallback;
  final String? similarError;

  final List<NotebookSummaryDto> notebooks;
  final String? bookmarkMessage;

  final bool isReporting;
  final String? reportMessage;

  final int activeBankTab; // 0 = PYQ bank | 1 = NEET NCERT modules
  final String ncertSubject;
  final bool isLoadingNcert;
  final List<NcertModule> ncertModules;
  final String? ncertError;

  bool get showWorkspace => selectedQuestionId != null;
  bool get showNcertTab => examFilter == 'neet';
  bool get hasMore => questions.length < totalCount;

  int get selectedIndex =>
      questions.indexWhere((q) => q.id == selectedQuestionId);

  bool get hasPrevious => selectedIndex > 0;
  bool get hasNext =>
      selectedIndex >= 0 && selectedIndex < questions.length - 1;

  String get natRangeHint {
    switch (selectedQuestion?.examId) {
      case 'jee_advanced':
        return 'JEE Advanced NAT: integer or decimal up to 2 places (-9999 to 9999)';
      case 'jee_main':
        return 'JEE Main NAT: integer or decimal (-99999 to 99999)';
      default:
        return 'Numerical value: digits, decimal point, and optional leading minus';
    }
  }

  String get effectiveYearsQuery {
    if (selectedYears.isNotEmpty) {
      final sorted = selectedYears.toList()..sort((a, b) => b.compareTo(a));
      return sorted.join(',');
    }
    return yearFilter;
  }

  PyqQuestionDto? get selectedQuestion {
    for (final q in questions) {
      if (q.id == selectedQuestionId) return q;
    }
    return null;
  }

  /// Chapter chips with question counts (`filter-metadata` first, page fallback).
  List<({String id, String label, int count})> get chapterOptions {
    final counts = <String, int>{};
    for (final q in questions) {
      counts[q.chapterId] = (counts[q.chapterId] ?? 0) + 1;
    }
    final metaChapters = filterMetadata?.chapters ?? const <PyqChapterMetaDto>[];
    if (metaChapters.isNotEmpty) {
      return [
        for (final c in metaChapters)
          (
            id: c.chapterId,
            label: c.chapter,
            count: c.questionCount > 0 ? c.questionCount : (counts[c.chapterId] ?? 0),
          ),
      ];
    }
    final seen = <String, String>{};
    for (final q in questions) {
      seen.putIfAbsent(q.chapterId, () => q.chapter);
    }
    return [
      for (final e in seen.entries)
        (id: e.key, label: e.value, count: counts[e.key] ?? 0),
    ];
  }

  /// Topic chips derived from the loaded bank slice.
  List<String> get topicOptions {
    final seen = <String>{};
    for (final q in questions) {
      final t = q.topic.trim();
      if (t.isNotEmpty) seen.add(t);
    }
    return seen.toList(growable: false);
  }

  /// Year chips from full-bank metadata or loaded questions, newest first.
  List<int> get yearOptions {
    final metaYears = filterMetadata?.years ?? const <int>[];
    if (metaYears.isNotEmpty) {
      return List<int>.from(metaYears)..sort((a, b) => b.compareTo(a));
    }
    final years = questions.map((q) => q.year).toSet().toList()
      ..sort((a, b) => b.compareTo(a));
    return years;
  }

  PyqState copyWith({
    String? examFilter,
    String? subjectFilter,
    String? chapterFilter,
    String? topicFilter,
    String? yearFilter,
    Set<int>? selectedYears,
    String? typeFilter,
    String? zoneFilter,
    String? attemptStateFilter,
    PyqFilterMetadataDto? Function()? filterMetadata,
    bool? isLoadingList,
    bool? isLoadingMore,
    List<PyqQuestionDto>? questions,
    int? totalCount,
    String? Function()? listError,
    String? Function()? selectedQuestionId,
    String? userAnswer,
    int? elapsedSeconds,
    bool? isSubmitting,
    PracticeResultDto? Function()? attemptResult,
    String? Function()? attemptError,
    bool? isGeneratingSimilar,
    List<SimilarQuestionDto>? similarQuestions,
    bool? similarIsMockFallback,
    String? Function()? similarError,
    List<NotebookSummaryDto>? notebooks,
    String? Function()? bookmarkMessage,
    bool? isReporting,
    String? Function()? reportMessage,
    int? activeBankTab,
    String? ncertSubject,
    bool? isLoadingNcert,
    List<NcertModule>? ncertModules,
    String? Function()? ncertError,
  }) {
    return PyqState(
      examFilter: examFilter ?? this.examFilter,
      subjectFilter: subjectFilter ?? this.subjectFilter,
      chapterFilter: chapterFilter ?? this.chapterFilter,
      topicFilter: topicFilter ?? this.topicFilter,
      yearFilter: yearFilter ?? this.yearFilter,
      selectedYears: selectedYears ?? this.selectedYears,
      typeFilter: typeFilter ?? this.typeFilter,
      zoneFilter: zoneFilter ?? this.zoneFilter,
      attemptStateFilter: attemptStateFilter ?? this.attemptStateFilter,
      filterMetadata:
          filterMetadata != null ? filterMetadata() : this.filterMetadata,
      isLoadingList: isLoadingList ?? this.isLoadingList,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      questions: questions ?? this.questions,
      totalCount: totalCount ?? this.totalCount,
      listError: listError != null ? listError() : this.listError,
      selectedQuestionId: selectedQuestionId != null
          ? selectedQuestionId()
          : this.selectedQuestionId,
      userAnswer: userAnswer ?? this.userAnswer,
      elapsedSeconds: elapsedSeconds ?? this.elapsedSeconds,
      isSubmitting: isSubmitting ?? this.isSubmitting,
      attemptResult:
          attemptResult != null ? attemptResult() : this.attemptResult,
      attemptError: attemptError != null ? attemptError() : this.attemptError,
      isGeneratingSimilar: isGeneratingSimilar ?? this.isGeneratingSimilar,
      similarQuestions: similarQuestions ?? this.similarQuestions,
      similarIsMockFallback:
          similarIsMockFallback ?? this.similarIsMockFallback,
      similarError:
          similarError != null ? similarError() : this.similarError,
      notebooks: notebooks ?? this.notebooks,
      bookmarkMessage:
          bookmarkMessage != null ? bookmarkMessage() : this.bookmarkMessage,
      isReporting: isReporting ?? this.isReporting,
      reportMessage:
          reportMessage != null ? reportMessage() : this.reportMessage,
      activeBankTab: activeBankTab ?? this.activeBankTab,
      ncertSubject: ncertSubject ?? this.ncertSubject,
      isLoadingNcert: isLoadingNcert ?? this.isLoadingNcert,
      ncertModules: ncertModules ?? this.ncertModules,
      ncertError: ncertError != null ? ncertError() : this.ncertError,
    );
  }
}

/// Controller for the Phase 12 PYQ bank (task.md 12.3).
class PyqController extends StateNotifier<PyqState> {
  PyqController({
    required PyqRepository repository,
    PyqPageCache? cache,
  })  : _repository = repository,
        _cache = cache,
        super(const PyqState()) {
    loadQuestions();
    loadFilterMetadata();
  }

  final PyqRepository _repository;
  final PyqPageCache? _cache;

  Future<void> loadFilterMetadata() async {
    final repo = _repository;
    if (repo is! PyqBankRepository) return;
    final res = await repo.getFilterMetadata(
      examId: state.examFilter.isEmpty ? null : state.examFilter,
      subjectId: state.subjectFilter.isEmpty ? null : state.subjectFilter,
    );
    if (!mounted) return;
    if (res case ApiSuccess(:final data)) {
      state = state.copyWith(filterMetadata: () => data);
    }
  }

  Future<void> loadQuestions({bool append = false}) async {
    if (append) {
      if (state.isLoadingMore || !state.hasMore) return;
      state = state.copyWith(isLoadingMore: true);
    } else {
      state = state.copyWith(isLoadingList: true, listError: () => null);
    }

    final query = PyqQuery(
      examId: state.examFilter,
      subjectId: state.subjectFilter,
      chapterId: state.chapterFilter,
      topicId: state.topicFilter,
      pyqFilter: state.attemptStateFilter,
      qType: state.typeFilter,
      revisionZone: state.zoneFilter,
      years: state.effectiveYearsQuery,
      offset: append ? state.questions.length : 0,
      limit: 20,
    );

    final cached = _cache?.get(query);
    if (cached != null && cached.hasValue) {
      final data = cached.requireValue;
      final merged =
          append ? [...state.questions, ...data.questions] : data.questions;
      final stillThere =
          merged.any((q) => q.id == state.selectedQuestionId);
      state = state.copyWith(
        isLoadingList: false,
        isLoadingMore: false,
        questions: merged,
        totalCount: data.totalCount,
        listError: () => null,
        selectedQuestionId: () => stillThere ? state.selectedQuestionId : null,
      );
      return;
    }

    final result = await _repository.getQuestions(query);
    if (!mounted) return;

    switch (result) {
      case ApiSuccess(:final data):
        _cache?.put(query, AsyncData<PyqListResponseDto>(data));
        final merged =
            append ? [...state.questions, ...data.questions] : data.questions;
        // Keep the current selection only if it survives the new list.
        final stillThere =
            merged.any((q) => q.id == state.selectedQuestionId);
        state = state.copyWith(
          isLoadingList: false,
          isLoadingMore: false,
          questions: merged,
          totalCount: data.totalCount,
          listError: () => null,
          selectedQuestionId: () => stillThere ? state.selectedQuestionId : null,
        );
      case ApiFailure(:final error):
        state = state.copyWith(
          isLoadingList: false,
          isLoadingMore: false,
          listError: () => append ? state.listError : error.message,
        );
    }
  }

  void setExamFilter(String value) {
    final next = value == state.examFilter ? '' : value;
    state = state.copyWith(
      examFilter: next,
      chapterFilter: '',
      topicFilter: '',
      activeBankTab: next == 'neet' ? state.activeBankTab : 0,
    );
    if (next == 'neet') {
      loadNcertModules();
    }
  }

  void setActiveBankTab(int tab) {
    state = state.copyWith(activeBankTab: tab);
    if (tab == 1 && state.ncertModules.isEmpty && !state.isLoadingNcert) {
      loadNcertModules();
    }
  }

  Future<void> loadNcertModules([String? subject]) async {
    final target = (subject ?? state.ncertSubject).toLowerCase();
    state = state.copyWith(
      ncertSubject: target,
      isLoadingNcert: true,
      ncertError: () => null,
    );
    final repo = _repository;
    if (repo is! PyqBankRepository) {
      state = state.copyWith(isLoadingNcert: false, ncertModules: const []);
      return;
    }
    final res = await repo.getNcertModules(target);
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
          ncertError: () => error.message,
        );
    }
  }

  Future<void> openNcertModule(NcertModule module) async {
    state = state.copyWith(
      subjectFilter: module.subjectId,
      chapterFilter: module.chapterId,
      topicFilter: '',
      activeBankTab: 0,
    );
    await loadQuestions();
  }
  void setSubjectFilter(String value) => state = state.copyWith(
        subjectFilter: value == state.subjectFilter ? '' : value,
        chapterFilter: '',
        topicFilter: '',
      );
  void setChapterFilter(String value) => state = state.copyWith(
        chapterFilter: value == state.chapterFilter ? '' : value,
        topicFilter: '',
      );
  void setTopicFilter(String value) =>
      state = state.copyWith(topicFilter: value == state.topicFilter ? '' : value);
  void setYearFilter(String value) {
    final parsed = int.tryParse(value);
    if (parsed == null) {
      state = state.copyWith(
        yearFilter: value == state.yearFilter ? '' : value,
        selectedYears: const <int>{},
      );
      return;
    }
    final nextYears = Set<int>.from(state.selectedYears);
    if (!nextYears.add(parsed)) nextYears.remove(parsed);
    state = state.copyWith(
      selectedYears: nextYears,
      yearFilter: nextYears.join(','),
    );
  }

  void setTypeFilter(String value) =>
      state = state.copyWith(typeFilter: value == state.typeFilter ? '' : value);
  void setZoneFilter(String value) =>
      state = state.copyWith(zoneFilter: value == state.zoneFilter ? '' : value);
  void setAttemptStateFilter(String value) =>
      state = state.copyWith(attemptStateFilter: value);

  void applySheetFilters({
    required Set<int> years,
    required String qType,
    required String attemptState,
    required String zone,
  }) {
    final sorted = years.toList()..sort((a, b) => b.compareTo(a));
    state = state.copyWith(
      selectedYears: years,
      yearFilter: sorted.join(','),
      typeFilter: qType,
      attemptStateFilter: attemptState,
      zoneFilter: zone,
    );
  }

  void resetAllFilters() {
    state = state.copyWith(
      chapterFilter: '',
      topicFilter: '',
      selectedYears: const <int>{},
      yearFilter: '',
      typeFilter: '',
      zoneFilter: '',
      attemptStateFilter: 'all',
    );
  }

  // ── Workspace ────────────────────────────────────────────────────────────

  void openQuestion(String questionId) {
    state = state.copyWith(
      selectedQuestionId: () => questionId,
      userAnswer: '',
      elapsedSeconds: 0,
      attemptResult: () => null,
      attemptError: () => null,
      similarQuestions: const [],
      similarIsMockFallback: false,
      similarError: () => null,
      bookmarkMessage: () => null,
      reportMessage: () => null,
    );
  }

  void nextQuestion() {
    if (!state.hasNext) return;
    openQuestion(state.questions[state.selectedIndex + 1].id);
  }

  void previousQuestion() {
    if (!state.hasPrevious) return;
    openQuestion(state.questions[state.selectedIndex - 1].id);
  }

  void tickSecond() {
    if (!state.showWorkspace || state.attemptResult != null) return;
    state = state.copyWith(elapsedSeconds: state.elapsedSeconds + 1);
  }

  void closeWorkspace() =>
      state = state.copyWith(selectedQuestionId: () => null);

  void onAnswerChanged(String answer) =>
      state = state.copyWith(userAnswer: answer, attemptError: () => null);

  void keyDigit(String digit) {
    final cur = state.userAnswer;
    if (digit == '-' && cur.isNotEmpty) return;
    if (digit == '.' && cur.contains('.')) return;
    state = state.copyWith(userAnswer: '$cur$digit', attemptError: () => null);
  }

  void keyBackspace() => state = state.copyWith(
      userAnswer: state.userAnswer.isEmpty
          ? ''
          : state.userAnswer.substring(0, state.userAnswer.length - 1),
      attemptError: () => null);
  void clearAnswer() =>
      state = state.copyWith(userAnswer: '', attemptError: () => null);

  /// Submits the selected answer for server grading (FR-J4-3/J4-5).
  Future<bool> submitAnswer() async {
    final question = state.selectedQuestion;
    final answer = state.userAnswer.trim();
    if (question == null || answer.isEmpty || state.isSubmitting) return false;

    final isMcq = question.type == 'MCQ';
    double? parsedNum;
    if (!isMcq) {
      parsedNum = double.tryParse(answer);
      if (parsedNum == null || !parsedNum.isFinite) {
        state = state.copyWith(
          attemptError: () => 'Enter a valid numeric answer (e.g. 12 or -3.5).',
        );
        return false;
      }
    }

    state = state.copyWith(isSubmitting: true, attemptError: () => null);
    final result = await _repository.submitPracticeAttempt(
      questionId: question.id,
      selectedOption: isMcq ? answer.toUpperCase() : null,
      numericalAnswer: isMcq ? null : parsedNum,
      timeSpentSeconds: state.elapsedSeconds > 0 ? state.elapsedSeconds : 1,
    );
    switch (result) {
      case ApiSuccess(:final data):
        _cache?.invalidateAll();
        state = state.copyWith(
          isSubmitting: false,
          attemptResult: () => data,
        );
        await loadQuestions(); // refresh attempt-status badges
        return true;
      case ApiFailure(:final error):
        state = state.copyWith(
          isSubmitting: false,
          attemptError: () => error.message,
        );
        return false;
    }
  }

  /// Generates 3 AI twin questions sending full statement text (`GAP-019`) and
  /// preserving fallback flags (`GAP-049`).
  Future<void> generateSimilar() async {
    final question = state.selectedQuestion;
    if (question == null || state.isGeneratingSimilar) return;
    state = state.copyWith(
      isGeneratingSimilar: true,
      similarError: () => null,
    );

    final repo = _repository;
    if (repo is PyqBankRepository) {
      final result = await repo.generateSimilarQuestionsWithStatement(
        questionId: question.id,
        questionText: stripSimpleHtml(question.statementHtml),
        subject: question.subject,
        chapter: question.chapter,
        difficulty: question.difficulty,
      );
      if (!mounted) return;
      switch (result) {
        case ApiSuccess(:final data):
          state = state.copyWith(
            isGeneratingSimilar: false,
            similarQuestions: data.questions,
            similarIsMockFallback: data.isMockFallback,
          );
        case ApiFailure(:final error):
          state = state.copyWith(
            isGeneratingSimilar: false,
            similarError: () => error.message,
          );
      }
      return;
    }

    final result = await _repository.generateSimilarQuestions(
      questionId: question.id,
      subject: question.subject,
      chapter: question.chapter,
      difficulty: question.difficulty,
    );
    if (!mounted) return;
    switch (result) {
      case ApiSuccess(:final data):
        state = state.copyWith(
          isGeneratingSimilar: false,
          similarQuestions: data,
          similarIsMockFallback: false,
        );
      case ApiFailure(:final error):
        state = state.copyWith(
          isGeneratingSimilar: false,
          similarError: () => error.message,
        );
    }
  }

  void clearBookmarkMessage() =>
      state = state.copyWith(bookmarkMessage: () => null);

  void clearReportMessage() =>
      state = state.copyWith(reportMessage: () => null);

  Future<void> loadNotebooks() async {
    final notebooks = await _repository.getNotebooks();
    if (!mounted) return;
    if (notebooks case ApiSuccess(:final data)) {
      state = state.copyWith(notebooks: data);
    }
  }

  /// Bookmarks the selected question into a chosen smart notebook.
  Future<bool> bookmarkToNotebook({
    required String notebookId,
    String? personalNote,
  }) async {
    final question = state.selectedQuestion;
    if (question == null) return false;
    final res = await _repository.bookmarkQuestion(
      questionId: question.id,
      notebookId: notebookId,
      personalNote: (personalNote ?? '').trim().isNotEmpty
          ? personalNote!.trim()
          : 'Saved from ${question.exam} (${question.year}) — ${question.chapter}',
    );
    if (!mounted) return false;
    switch (res) {
      case ApiSuccess():
        state = state.copyWith(
          bookmarkMessage: () => 'Saved to Smart Notebook!',
        );
        return true;
      case ApiFailure(:final error):
        state = state.copyWith(bookmarkMessage: () => error.message);
        return false;
    }
  }

  /// Submits a student issue report (`POST /api/cpyqb/questions/{id}/report`).
  Future<bool> reportSelectedQuestion({
    required String reason,
    String? note,
  }) async {
    final question = state.selectedQuestion;
    if (question == null || state.isReporting) return false;
    final repo = _repository;
    if (repo is! PyqBankRepository) {
      state = state.copyWith(
        reportMessage: () => 'Report submitted. Our team will review this question.',
      );
      return true;
    }

    state = state.copyWith(isReporting: true, reportMessage: () => null);
    final res = await repo.reportQuestion(
      questionId: question.id,
      reason: reason,
      note: note,
    );
    if (!mounted) return false;
    switch (res) {
      case ApiSuccess(:final data):
        state = state.copyWith(
          isReporting: false,
          reportMessage: () => data,
        );
        return true;
      case ApiFailure(:final error):
        state = state.copyWith(
          isReporting: false,
          reportMessage: () => error.message,
        );
        return false;
    }
  }

  /// Bookmarks the selected question into the first smart notebook.
  Future<void> bookmarkSelected() async {
    final question = state.selectedQuestion;
    if (question == null) return;
    final notebooks = await _repository.getNotebooks();
    switch (notebooks) {
      case ApiSuccess(:final data):
        if (data.isEmpty) {
          state = state.copyWith(
              bookmarkMessage: () => 'No smart notebook available yet.');
          return;
        }
        final res = await _repository.bookmarkQuestion(
          questionId: question.id,
          notebookId: data.first.notebookId,
          personalNote:
              'Saved from ${question.exam} (${question.year}) — ${question.chapter}',
        );
        switch (res) {
          case ApiSuccess():
            state = state.copyWith(
                bookmarkMessage: () => 'Saved to Smart Notebook!');
          case ApiFailure(:final error):
            state = state.copyWith(bookmarkMessage: () => error.message);
        }
      case ApiFailure(:final error):
        state = state.copyWith(bookmarkMessage: () => error.message);
    }
  }
}
