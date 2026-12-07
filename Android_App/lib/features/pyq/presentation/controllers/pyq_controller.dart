import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/legacy.dart';
import '../../../../core/network/api_result.dart';
import '../../data/datasources/pyq_remote_data_source.dart';
import '../../data/dtos/pyq_dtos.dart';
import '../../domain/repositories/pyq_repository.dart';

/// Static filter options (query-param values per the backend contract).
const List<({String value, String label})> kExamFilters = [
  (value: 'jee_main', label: 'JEE Main'),
  (value: 'jee_advanced', label: 'JEE Advanced'),
  (value: 'neet', label: 'NEET-UG'),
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

/// State for the PYQ bank screen (task.md 12.3).
@immutable
class PyqState {
  const PyqState({
    this.examFilter = '',
    this.subjectFilter = '',
    this.chapterFilter = '',
    this.yearFilter = '',
    this.typeFilter = '',
    this.zoneFilter = '',
    this.isLoadingList = true,
    this.questions = const [],
    this.totalCount = 0,
    this.listError,
    this.selectedQuestionId,
    this.userAnswer = '',
    this.isSubmitting = false,
    this.attemptResult,
    this.attemptError,
    this.isGeneratingSimilar = false,
    this.similarQuestions = const [],
    this.similarError,
    this.bookmarkMessage,
  });

  final String examFilter;
  final String subjectFilter;
  final String chapterFilter;
  final String yearFilter;
  final String typeFilter;
  final String zoneFilter;

  final bool isLoadingList;
  final List<PyqQuestionDto> questions;
  final int totalCount;
  final String? listError;

  final String? selectedQuestionId;
  final String userAnswer;
  final bool isSubmitting;
  final PracticeResultDto? attemptResult;
  final String? attemptError;

  final bool isGeneratingSimilar;
  final List<SimilarQuestionDto> similarQuestions;
  final String? similarError;

  final String? bookmarkMessage;

  bool get showWorkspace => selectedQuestionId != null;

  PyqQuestionDto? get selectedQuestion {
    for (final q in questions) {
      if (q.id == selectedQuestionId) return q;
    }
    return null;
  }

  /// Chapter chips derived from the loaded list (label → chapterId).
  List<({String id, String label})> get chapterOptions {
    final seen = <String, String>{};
    for (final q in questions) {
      seen.putIfAbsent(q.chapterId, () => q.chapter);
    }
    return [for (final e in seen.entries) (id: e.key, label: e.value)];
  }

  /// Year chips derived from the loaded list, newest first.
  List<int> get yearOptions {
    final years = questions.map((q) => q.year).toSet().toList()
      ..sort((a, b) => b.compareTo(a));
    return years;
  }

  PyqState copyWith({
    String? examFilter,
    String? subjectFilter,
    String? chapterFilter,
    String? yearFilter,
    String? typeFilter,
    String? zoneFilter,
    bool? isLoadingList,
    List<PyqQuestionDto>? questions,
    int? totalCount,
    String? Function()? listError,
    String? Function()? selectedQuestionId,
    String? userAnswer,
    bool? isSubmitting,
    PracticeResultDto? Function()? attemptResult,
    String? Function()? attemptError,
    bool? isGeneratingSimilar,
    List<SimilarQuestionDto>? similarQuestions,
    String? Function()? similarError,
    String? Function()? bookmarkMessage,
  }) {
    return PyqState(
      examFilter: examFilter ?? this.examFilter,
      subjectFilter: subjectFilter ?? this.subjectFilter,
      chapterFilter: chapterFilter ?? this.chapterFilter,
      yearFilter: yearFilter ?? this.yearFilter,
      typeFilter: typeFilter ?? this.typeFilter,
      zoneFilter: zoneFilter ?? this.zoneFilter,
      isLoadingList: isLoadingList ?? this.isLoadingList,
      questions: questions ?? this.questions,
      totalCount: totalCount ?? this.totalCount,
      listError: listError != null ? listError() : this.listError,
      selectedQuestionId: selectedQuestionId != null
          ? selectedQuestionId()
          : this.selectedQuestionId,
      userAnswer: userAnswer ?? this.userAnswer,
      isSubmitting: isSubmitting ?? this.isSubmitting,
      attemptResult:
          attemptResult != null ? attemptResult() : this.attemptResult,
      attemptError: attemptError != null ? attemptError() : this.attemptError,
      isGeneratingSimilar: isGeneratingSimilar ?? this.isGeneratingSimilar,
      similarQuestions: similarQuestions ?? this.similarQuestions,
      similarError:
          similarError != null ? similarError() : this.similarError,
      bookmarkMessage:
          bookmarkMessage != null ? bookmarkMessage() : this.bookmarkMessage,
    );
  }
}

/// Controller for the Phase 12 PYQ bank (task.md 12.3).
class PyqController extends StateNotifier<PyqState> {
  PyqController({required PyqRepository repository})
      : _repository = repository,
        super(const PyqState()) {
    loadQuestions();
  }

  final PyqRepository _repository;

  Future<void> loadQuestions() async {
    state = state.copyWith(isLoadingList: true, listError: () => null);
    final result = await _repository.getQuestions(PyqQuery(
      examId: state.examFilter,
      subjectId: state.subjectFilter,
      chapterId: state.chapterFilter,
      qType: state.typeFilter,
      revisionZone: state.zoneFilter,
      years: state.yearFilter,
    ));
    switch (result) {
      case ApiSuccess(:final data):
        // Keep the current selection only if it survives the new list.
        final stillThere =
            data.questions.any((q) => q.id == state.selectedQuestionId);
        state = state.copyWith(
          isLoadingList: false,
          questions: data.questions,
          totalCount: data.totalCount,
          listError: () => null,
          selectedQuestionId: () => stillThere ? state.selectedQuestionId : null,
        );
      case ApiFailure(:final error):
        state = state.copyWith(
          isLoadingList: false,
          listError: () => error.message,
        );
    }
  }

  void setExamFilter(String value) =>
      state = state.copyWith(examFilter: value == state.examFilter ? '' : value);
  void setSubjectFilter(String value) => state =
      state.copyWith(subjectFilter: value == state.subjectFilter ? '' : value);
  void setChapterFilter(String value) => state =
      state.copyWith(chapterFilter: value == state.chapterFilter ? '' : value);
  void setYearFilter(String value) =>
      state = state.copyWith(yearFilter: value == state.yearFilter ? '' : value);
  void setTypeFilter(String value) =>
      state = state.copyWith(typeFilter: value == state.typeFilter ? '' : value);
  void setZoneFilter(String value) =>
      state = state.copyWith(zoneFilter: value == state.zoneFilter ? '' : value);

  // ── Workspace ────────────────────────────────────────────────────────────

  void openQuestion(String questionId) {
    state = state.copyWith(
      selectedQuestionId: () => questionId,
      userAnswer: '',
      attemptResult: () => null,
      attemptError: () => null,
      similarQuestions: const [],
      similarError: () => null,
    );
  }

  void closeWorkspace() =>
      state = state.copyWith(selectedQuestionId: () => null);

  void onAnswerChanged(String answer) =>
      state = state.copyWith(userAnswer: answer);

  void keyDigit(String digit) =>
      state = state.copyWith(userAnswer: state.userAnswer + digit);
  void keyBackspace() => state = state.copyWith(
      userAnswer: state.userAnswer.isEmpty
          ? ''
          : state.userAnswer.substring(0, state.userAnswer.length - 1));
  void clearAnswer() => state = state.copyWith(userAnswer: '');

  /// Submits the selected answer for server grading (FR-J4-3/J4-5).
  Future<bool> submitAnswer() async {
    final question = state.selectedQuestion;
    final answer = state.userAnswer.trim();
    if (question == null || answer.isEmpty || state.isSubmitting) return false;

    state = state.copyWith(isSubmitting: true, attemptError: () => null);
    final isMcq = question.type == 'MCQ';
    final result = await _repository.submitPracticeAttempt(
      questionId: question.id,
      selectedOption: isMcq ? answer.toUpperCase() : null,
      numericalAnswer: isMcq ? null : double.tryParse(answer),
      timeSpentSeconds: 60,
    );
    switch (result) {
      case ApiSuccess(:final data):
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

  /// Generates 3 AI twin questions (shown after a wrong attempt).
  Future<void> generateSimilar() async {
    final question = state.selectedQuestion;
    if (question == null || state.isGeneratingSimilar) return;
    state = state.copyWith(
      isGeneratingSimilar: true,
      similarError: () => null,
    );
    final result = await _repository.generateSimilarQuestions(
      questionId: question.id,
      subject: question.subject,
      chapter: question.chapter,
      difficulty: question.difficulty,
    );
    switch (result) {
      case ApiSuccess(:final data):
        state = state.copyWith(
          isGeneratingSimilar: false,
          similarQuestions: data,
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
