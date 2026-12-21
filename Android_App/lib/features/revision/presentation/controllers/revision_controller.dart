import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/legacy.dart';
import '../../../../core/network/api_result.dart';
import '../../data/dtos/revision_dtos.dart';
import '../../domain/repositories/revision_repository.dart';

/// Flashcard deck subjects + chapters for the deck browser.
const List<({String value, String label})> kRevisionSubjects = [
  (value: 'physics', label: 'Physics'),
  (value: 'chemistry', label: 'Chemistry'),
  (value: 'mathematics', label: 'Mathematics'),
  (value: 'biology', label: 'Biology'),
];

const List<({String value, String label})> kRevisionChapters = [
  (value: 'all', label: 'All Chapters'),
  (value: 'rotational_motion', label: 'Rotational Motion'),
  (value: 'chemical_kinetics', label: 'Chemical Kinetics'),
  (value: 'electrochemistry', label: 'Electrochemistry'),
  (value: 'modern_physics', label: 'Modern Physics'),
  (value: 'equilibrium', label: 'Equilibrium'),
];

/// Mistake-type filter chips for the error notebook.
const List<String> kMistakeTypes = [
  'formula_mixup',
  'calculation',
  'conceptual',
  'silly',
];

@immutable
class RevisionState {
  const RevisionState({
    this.activeTab = 0,
    // Flashcards
    this.deckSubject = 'physics',
    this.deckChapter = 'all',
    this.isLoadingDeck = true,
    this.deck,
    this.deckError,
    this.masteryByCard = const {},
    this.masteryMessage,
    // Notebooks
    this.isLoadingNotebooks = true,
    this.notebooks = const [],
    this.notebooksError,
    this.isCreatingNotebook = false,
    this.notebookMessage,
    // Notebook questions
    this.openNotebookId,
    this.isLoadingNotebookQuestions = false,
    this.notebookQuestions = const [],
    this.notebookQuestionsError,
    // Errors
    this.isLoadingErrors = true,
    this.errors = const [],
    this.errorsError,
    this.errorMistakeFilter = '',
    this.resolvingErrorId,
    this.resolveMessage,
  });

  final int activeTab;

  final String deckSubject;
  final String deckChapter;
  final bool isLoadingDeck;
  final RfcDeckDto? deck;
  final String? deckError;
  final Map<String, String> masteryByCard;
  final String? masteryMessage;

  final bool isLoadingNotebooks;
  final List<SmartNotebookDto> notebooks;
  final String? notebooksError;
  final bool isCreatingNotebook;
  final String? notebookMessage;

  final String? openNotebookId;
  final bool isLoadingNotebookQuestions;
  final List<NotebookQuestionDto> notebookQuestions;
  final String? notebookQuestionsError;

  final bool isLoadingErrors;
  final List<ErrorNotebookItemDto> errors;
  final String? errorsError;
  final String errorMistakeFilter;
  final String? resolvingErrorId;
  final String? resolveMessage;

  RevisionState copyWith({
    int? activeTab,
    String? deckSubject,
    String? deckChapter,
    bool? isLoadingDeck,
    RfcDeckDto? Function()? deck,
    String? Function()? deckError,
    Map<String, String>? masteryByCard,
    String? Function()? masteryMessage,
    bool? isLoadingNotebooks,
    List<SmartNotebookDto>? notebooks,
    String? Function()? notebooksError,
    bool? isCreatingNotebook,
    String? Function()? notebookMessage,
    String? Function()? openNotebookId,
    bool? isLoadingNotebookQuestions,
    List<NotebookQuestionDto>? notebookQuestions,
    String? Function()? notebookQuestionsError,
    bool? isLoadingErrors,
    List<ErrorNotebookItemDto>? errors,
    String? Function()? errorsError,
    String? errorMistakeFilter,
    String? Function()? resolvingErrorId,
    String? Function()? resolveMessage,
  }) {
    return RevisionState(
      activeTab: activeTab ?? this.activeTab,
      deckSubject: deckSubject ?? this.deckSubject,
      deckChapter: deckChapter ?? this.deckChapter,
      isLoadingDeck: isLoadingDeck ?? this.isLoadingDeck,
      deck: deck != null ? deck() : this.deck,
      deckError: deckError != null ? deckError() : this.deckError,
      masteryByCard: masteryByCard ?? this.masteryByCard,
      masteryMessage:
          masteryMessage != null ? masteryMessage() : this.masteryMessage,
      isLoadingNotebooks: isLoadingNotebooks ?? this.isLoadingNotebooks,
      notebooks: notebooks ?? this.notebooks,
      notebooksError:
          notebooksError != null ? notebooksError() : this.notebooksError,
      isCreatingNotebook: isCreatingNotebook ?? this.isCreatingNotebook,
      notebookMessage:
          notebookMessage != null ? notebookMessage() : this.notebookMessage,
      openNotebookId:
          openNotebookId != null ? openNotebookId() : this.openNotebookId,
      isLoadingNotebookQuestions:
          isLoadingNotebookQuestions ?? this.isLoadingNotebookQuestions,
      notebookQuestions: notebookQuestions ?? this.notebookQuestions,
      notebookQuestionsError: notebookQuestionsError != null
          ? notebookQuestionsError()
          : this.notebookQuestionsError,
      isLoadingErrors: isLoadingErrors ?? this.isLoadingErrors,
      errors: errors ?? this.errors,
      errorsError: errorsError != null ? errorsError() : this.errorsError,
      errorMistakeFilter: errorMistakeFilter ?? this.errorMistakeFilter,
      resolvingErrorId:
          resolvingErrorId != null ? resolvingErrorId() : this.resolvingErrorId,
      resolveMessage:
          resolveMessage != null ? resolveMessage() : this.resolveMessage,
    );
  }
}

/// Controller for the Phase 15 Revision Hub.
class RevisionController extends StateNotifier<RevisionState> {
  RevisionController({required RevisionRepository repository})
      : _repository = repository,
        super(const RevisionState()) {
    loadDeck();
    loadNotebooks();
    loadErrors();
  }

  final RevisionRepository _repository;

  void onTabChanged(int tab) => state = state.copyWith(activeTab: tab);

  // ── Flashcards (task.md 15.4) ────────────────────────────────────────────

  void onDeckSubjectChanged(String subject) {
    state = state.copyWith(deckSubject: subject);
    loadDeck();
  }

  void onDeckChapterChanged(String chapter) {
    state = state.copyWith(deckChapter: chapter);
    loadDeck();
  }

  static int _masteryPriority(String level) => switch (level) {
        'needs_revision' => 0,
        'unseen' => 1,
        'mastered' => 2,
        _ => 1,
      };

  Future<void> loadDeck() async {
    state = state.copyWith(isLoadingDeck: true, deckError: () => null);
    final result = await _repository.getFlashcards(
      state.deckSubject,
      state.deckChapter,
    );
    switch (result) {
      case ApiSuccess(:final data):
        // Spaced-repetition order: unseen & needs_revision first, mastered last.
        final sorted = List<RfcCardDto>.from(data.cards)
          ..sort((a, b) => _masteryPriority(a.userMasteryLevel)
              .compareTo(_masteryPriority(b.userMasteryLevel)));
        final seededMastery = Map<String, String>.from(state.masteryByCard);
        for (final c in sorted) {
          if (c.userMasteryLevel != 'unseen' &&
              !seededMastery.containsKey(c.cardId)) {
            seededMastery[c.cardId] = c.userMasteryLevel;
          }
        }
        final orderedDeck = RfcDeckDto(
          totalCards: data.totalCards > 0 ? data.totalCards : sorted.length,
          masteredCount: data.masteredCount,
          needsRevisionCount: data.needsRevisionCount,
          cards: sorted,
        );
        state = state.copyWith(
          isLoadingDeck: false,
          deck: () => orderedDeck,
          deckError: () => null,
          masteryByCard: seededMastery,
        );
      case ApiFailure(:final error):
        state = state.copyWith(
          isLoadingDeck: false,
          deckError: () => error.message,
        );
    }
  }

  Future<void> markMastery(String cardId, {required bool mastered}) async {
    final level = mastered ? 'mastered' : 'needs_revision';
    final previousMastery = Map<String, String>.from(state.masteryByCard);
    final nextMastery = {...previousMastery, cardId: level};
    state = state.copyWith(masteryByCard: nextMastery);

    final result = await _repository.markCardMastery(
      cardId: cardId,
      masteryLevel: level,
    );
    switch (result) {
      case ApiSuccess():
        final currentDeck = state.deck;
        RfcDeckDto? updatedDeck = currentDeck;
        if (currentDeck != null) {
          var masteredCount = 0;
          var needsRevCount = 0;
          for (final card in currentDeck.cards) {
            final effective =
                nextMastery[card.cardId] ?? card.userMasteryLevel;
            if (effective == 'mastered') {
              masteredCount++;
            } else if (effective == 'needs_revision') {
              needsRevCount++;
            }
          }
          updatedDeck = RfcDeckDto(
            totalCards: currentDeck.totalCards,
            masteredCount: masteredCount,
            needsRevisionCount: needsRevCount,
            cards: currentDeck.cards,
          );
        }
        state = state.copyWith(
          deck: () => updatedDeck,
          masteryMessage: () =>
              mastered ? 'Marked as mastered' : 'Queued for revision',
        );
      case ApiFailure(:final error):
        // GAP-008: revert optimistic mastery when backend persistence fails.
        state = state.copyWith(
          masteryByCard: previousMastery,
          masteryMessage: () => error.message,
        );
    }
  }

  void clearMasteryMessage() =>
      state = state.copyWith(masteryMessage: () => null);

  // ── Smart notebooks (task.md 15.5) ───────────────────────────────────────

  Future<void> loadNotebooks() async {
    state = state.copyWith(isLoadingNotebooks: true, notebooksError: () => null);
    final result = await _repository.getNotebooks();
    switch (result) {
      case ApiSuccess(:final data):
        state = state.copyWith(
          isLoadingNotebooks: false,
          notebooks: data,
          notebooksError: () => null,
        );
      case ApiFailure(:final error):
        state = state.copyWith(
          isLoadingNotebooks: false,
          notebooksError: () => error.message,
        );
    }
  }

  Future<bool> createNotebook({
    required String title,
    required String colorHex,
  }) async {
    if (title.trim().isEmpty || state.isCreatingNotebook) return false;
    state = state.copyWith(isCreatingNotebook: true, notebookMessage: () => null);
    final result = await _repository.createNotebook(
      title: title.trim(),
      colorHex: colorHex,
    );
    switch (result) {
      case ApiSuccess():
        state = state.copyWith(
          isCreatingNotebook: false,
          notebookMessage: () => 'Notebook created',
        );
        await loadNotebooks();
        return true;
      case ApiFailure(:final error):
        state = state.copyWith(
          isCreatingNotebook: false,
          notebookMessage: () => error.message,
        );
        return false;
    }
  }

  void clearNotebookMessage() =>
      state = state.copyWith(notebookMessage: () => null);

  Future<void> openNotebook(String notebookId) async {
    state = state.copyWith(
      openNotebookId: () => notebookId,
      isLoadingNotebookQuestions: true,
      notebookQuestionsError: () => null,
    );
    final result = await _repository.getNotebookQuestions(notebookId);
    switch (result) {
      case ApiSuccess(:final data):
        state = state.copyWith(
          isLoadingNotebookQuestions: false,
          notebookQuestions: data,
        );
      case ApiFailure(:final error):
        state = state.copyWith(
          isLoadingNotebookQuestions: false,
          notebookQuestionsError: () => error.message,
        );
    }
  }

  /// Removes a bookmarked question from the open notebook view and updates
  /// the notebook's question count (`Task 12.3`).
  void removeQuestionFromNotebook({
    required String notebookId,
    required String questionId,
  }) {
    final updatedQuestions = state.notebookQuestions
        .where((q) => q.questionId != questionId)
        .toList();
    final updatedNotebooks = [
      for (final nb in state.notebooks)
        if (nb.notebookId == notebookId)
          SmartNotebookDto(
            notebookId: nb.notebookId,
            title: nb.title,
            colorHex: nb.colorHex,
            subjectId: nb.subjectId,
            questionCount: (nb.questionCount - 1).clamp(0, 99999),
            isPinned: nb.isPinned,
            isArchived: nb.isArchived,
          )
        else
          nb,
    ];
    state = state.copyWith(
      notebookQuestions: updatedQuestions,
      notebooks: updatedNotebooks,
    );
  }

  void closeNotebook() =>
      state = state.copyWith(openNotebookId: () => null, notebookQuestions: const []);

  // ── Error notebook (task.md 15.6) ────────────────────────────────────────

  void onMistakeFilterChanged(String filter) {
    state = state.copyWith(
        errorMistakeFilter: filter == state.errorMistakeFilter ? '' : filter);
    loadErrors();
  }

  Future<void> loadErrors() async {
    state = state.copyWith(isLoadingErrors: true, errorsError: () => null);
    final result = await _repository.getErrors(
      status: 'unresolved',
      mistakeType:
          state.errorMistakeFilter.isEmpty ? null : state.errorMistakeFilter,
    );
    switch (result) {
      case ApiSuccess(:final data):
        state = state.copyWith(
          isLoadingErrors: false,
          errors: data,
          errorsError: () => null,
        );
      case ApiFailure(:final error):
        state = state.copyWith(
          isLoadingErrors: false,
          errorsError: () => error.message,
        );
    }
  }

  /// Marks an error resolved (+10 pts) and removes its card.
  Future<void> resolveError(String errorId) async {
    state = state.copyWith(resolvingErrorId: () => errorId);
    final result = await _repository.resolveError(errorId);
    switch (result) {
      case ApiSuccess():
        state = state.copyWith(
          resolvingErrorId: () => null,
          errors: state.errors.where((e) => e.errorId != errorId).toList(),
          resolveMessage: () => '+10 pts — error marked mastered',
        );
      case ApiFailure(:final error):
        state = state.copyWith(
          resolvingErrorId: () => null,
          resolveMessage: () => error.message,
        );
    }
  }

  void clearResolveMessage() =>
      state = state.copyWith(resolveMessage: () => null);
}
