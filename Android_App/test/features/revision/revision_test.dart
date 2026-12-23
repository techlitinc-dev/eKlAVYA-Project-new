import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eklavya_app/core/network/api_error.dart';
import 'package:eklavya_app/core/network/api_result.dart';
import 'package:eklavya_app/features/revision/data/dtos/revision_dtos.dart';
import 'package:eklavya_app/features/revision/domain/repositories/revision_repository.dart';
import 'package:eklavya_app/features/revision/presentation/controllers/revision_controller.dart';
import 'package:eklavya_app/features/revision/presentation/pages/notebook_questions_page.dart';
import 'package:eklavya_app/features/revision/presentation/pages/revision_hub_page.dart';
import 'package:eklavya_app/features/revision/presentation/providers/revision_providers.dart';

class MockRevisionRepository implements RevisionRepository {
  RfcDeckDto mockDeck = const RfcDeckDto(
    totalCards: 2,
    masteredCount: 1,
    needsRevisionCount: 1,
    cards: [
      RfcCardDto(
        cardId: 'c1',
        subjectId: 'physics',
        chapterId: 'rotational_motion',
        chapterName: 'Rotational Motion',
        topicName: 'Moment of Inertia',
        title: 'Solid sphere MI',
        frontText: r'What is $I$ of a solid sphere?',
        backFormulaHtml: r'$$I = \frac{2}{5}MR^2$$',
        keyTakeaways: 'Axis through centre',
        userMasteryLevel: 'unseen',
      ),
      RfcCardDto(
        cardId: 'c2',
        subjectId: 'physics',
        chapterId: 'rotational_motion',
        chapterName: 'Rotational Motion',
        topicName: 'Torque',
        title: 'Torque',
        frontText: r'Define torque',
        backFormulaHtml: r'$$\tau = I\alpha$$',
        keyTakeaways: '',
        userMasteryLevel: 'unseen',
      ),
    ],
  );
  List<SmartNotebookDto> mockNotebooks = const [
    SmartNotebookDto(
      notebookId: 'nb_1',
      title: 'Physics Formulas',
      colorHex: '#1589EE',
      subjectId: 'physics',
      questionCount: 3,
      isPinned: true,
      isArchived: false,
    ),
  ];
  List<NotebookQuestionDto> mockNotebookQuestions = const [
    NotebookQuestionDto(
      questionId: 'q1',
      exam: 'JEE Main',
      year: 2024,
      subject: 'Physics',
      chapter: 'Rotational Motion',
      topic: 'MI',
      statementHtml: '<p>A solid sphere rolls…</p>',
      studentNote: 'revise before mocks',
    ),
  ];
  List<ErrorNotebookItemDto> mockErrors = const [
    ErrorNotebookItemDto(
      errorId: 'err_1',
      questionId: 'q_jee_2024_ph_01',
      testName: 'CPYQB Practice Mode',
      subject: 'Physics',
      chapter: 'Electrostatics',
      topic: "Gauss's Law",
      questionText: '<p>A charge q is placed…</p>',
      studentSelectedOption: 'A',
      correctOption: 'B',
      solutionText: '<p>By symmetry the field cancels…</p>',
      mistakeType: 'conceptual',
      attemptCount: 2,
      isMastered: false,
      createdAt: '2026-11-20',
    ),
  ];

  String? lastMasteryCardId;
  String? lastMasteryLevel;
  String? lastCreatedTitle;
  String? lastCreatedColor;
  String? resolvedErrorId;
  bool failDeck = false;

  @override
  Future<ApiResult<RfcDeckDto>> getFlashcards(
      String subjectId, String chapterId) async {
    if (failDeck) {
      return const ApiFailure(
          ApiError(code: 'INTERNAL_ERROR', message: 'deck unavailable'));
    }
    return ApiSuccess(mockDeck);
  }

  @override
  Future<ApiResult<void>> markCardMastery({
    required String cardId,
    required String masteryLevel,
  }) async {
    lastMasteryCardId = cardId;
    lastMasteryLevel = masteryLevel;
    return const ApiSuccess(null);
  }

  @override
  Future<ApiResult<List<SmartNotebookDto>>> getNotebooks() async =>
      ApiSuccess(mockNotebooks);

  @override
  Future<ApiResult<SmartNotebookDto>> createNotebook({
    required String title,
    String colorHex = '#1589EE',
    String? subjectId,
  }) async {
    lastCreatedTitle = title;
    lastCreatedColor = colorHex;
    return ApiSuccess(SmartNotebookDto(
      notebookId: 'nb_new',
      title: title,
      colorHex: colorHex,
      subjectId: subjectId,
      questionCount: 0,
      isPinned: false,
      isArchived: false,
    ));
  }

  @override
  Future<ApiResult<List<NotebookQuestionDto>>> getNotebookQuestions(
          String notebookId) async =>
      ApiSuccess(mockNotebookQuestions);

  @override
  Future<ApiResult<List<ErrorNotebookItemDto>>> getErrors({
    String status = 'unresolved',
    String? mistakeType,
  }) async =>
      ApiSuccess(mockErrors);

  @override
  Future<ApiResult<void>> resolveError(String errorId) async {
    resolvedErrorId = errorId;
    return const ApiSuccess(null);
  }
}

void main() {
  late MockRevisionRepository repo;

  setUp(() {
    repo = MockRevisionRepository();
  });

  RevisionController buildController() =>
      RevisionController(repository: repo);

  Future<void> settle(RevisionController c) async {
    for (var i = 0; i < 100 && (c.state.isLoadingDeck || c.state.isLoadingErrors || c.state.isLoadingNotebooks); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
  }

  group('RevisionController', () {
    test('loads deck, notebooks, and errors on start', () async {
      final controller = buildController();
      await settle(controller);
      expect(controller.state.deck?.totalCards, 2);
      expect(controller.state.notebooks, hasLength(1));
      expect(controller.state.errors, hasLength(1));
    });

    test('deck failure surfaces the error', () async {
      repo.failDeck = true;
      final controller = buildController();
      await settle(controller);
      expect(controller.state.deckError, 'deck unavailable');
    });

    test('mastery posts the wire value', () async {
      final controller = buildController();
      await settle(controller);
      await controller.markMastery('c1', mastered: true);
      expect(repo.lastMasteryCardId, 'c1');
      expect(repo.lastMasteryLevel, 'mastered');
      await controller.markMastery('c2', mastered: false);
      expect(repo.lastMasteryLevel, 'needs_revision');
    });

    test('create notebook posts title + colour and refreshes the list', () async {
      final controller = buildController();
      await settle(controller);
      final ok = await controller.createNotebook(
          title: 'Organic Reactions', colorHex: '#10B981');
      expect(ok, isTrue);
      expect(repo.lastCreatedTitle, 'Organic Reactions');
      expect(repo.lastCreatedColor, '#10B981');
    });

    test('open notebook loads its questions', () async {
      final controller = buildController();
      await settle(controller);
      await controller.openNotebook('nb_1');
      expect(controller.state.openNotebookId, 'nb_1');
      expect(controller.state.notebookQuestions.single.questionId, 'q1');
      expect(controller.state.notebookQuestions.single.studentNote,
          'revise before mocks');
    });

    test('resolve removes the card and reports +10 pts', () async {
      final controller = buildController();
      await settle(controller);
      await controller.resolveError('err_1');
      expect(repo.resolvedErrorId, 'err_1');
      expect(controller.state.errors, isEmpty);
      expect(controller.state.resolveMessage, contains('+10 pts'));
    });

    test('mistake filter toggles and refetches', () async {
      final controller = buildController();
      await settle(controller);
      controller.onMistakeFilterChanged('conceptual');
      expect(controller.state.errorMistakeFilter, 'conceptual');
      controller.onMistakeFilterChanged('conceptual');
      expect(controller.state.errorMistakeFilter, isEmpty);
    });
  });

  group('RevisionHubPage', () {
    Widget buildPage() => ProviderScope(
          overrides: [
            revisionRepositoryProvider.overrideWithValue(repo),
          ],
          child: const MaterialApp(home: RevisionHubPage()),
        );

    testWidgets('renders the three tabs and the flashcard deck',
        (tester) async {
      await tester.pumpWidget(buildPage());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Flashcards'), findsOneWidget);
      expect(find.text('Notebooks'), findsOneWidget);
      expect(find.text('Errors'), findsOneWidget);
      expect(find.text('Physics'), findsWidgets);
      expect(find.textContaining('2 cards'), findsOneWidget);
    });

    testWidgets('error tab shows the mistake badge and resolve action',
        (tester) async {
      await tester.pumpWidget(buildPage());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      await tester.tap(find.text('Errors'));
      await tester.pumpAndSettle();

      expect(find.text('Conceptual'), findsNWidgets(2));
      expect(find.textContaining('Your answer: A'), findsOneWidget);
      expect(find.text('+10 pts — Mark Mastered'), findsOneWidget);
    });

    testWidgets('notebooks tab lists the notebook with its count',
        (tester) async {
      await tester.pumpWidget(buildPage());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      await tester.tap(find.text('Notebooks'));
      await tester.pumpAndSettle();

      expect(find.text('Physics Formulas'), findsOneWidget);
      expect(find.textContaining('3 saved questions'), findsOneWidget);
      expect(find.text('New Notebook'), findsOneWidget);
    });
  });

  group('Task 12.2 FlashcardRunner & spaced-repetition ordering', () {
    test('loadDeck sorts unseen/needs_revision before mastered cards', () async {
      repo.mockDeck = const RfcDeckDto(
        totalCards: 3,
        masteredCount: 1,
        needsRevisionCount: 1,
        cards: [
          RfcCardDto(
            cardId: 'c_mastered',
            subjectId: 'physics',
            chapterId: 'rot',
            chapterName: 'Rotational Motion',
            topicName: 'MI',
            title: 'Mastered Card',
            frontText: 'Front M',
            backFormulaHtml: 'Back M',
            keyTakeaways: '',
            userMasteryLevel: 'mastered',
          ),
          RfcCardDto(
            cardId: 'c_rev',
            subjectId: 'physics',
            chapterId: 'rot',
            chapterName: 'Rotational Motion',
            topicName: 'Torque',
            title: 'Revision Card',
            frontText: 'Front R',
            backFormulaHtml: 'Back R',
            keyTakeaways: '',
            userMasteryLevel: 'needs_revision',
          ),
          RfcCardDto(
            cardId: 'c_unseen',
            subjectId: 'physics',
            chapterId: 'rot',
            chapterName: 'Rotational Motion',
            topicName: 'Angular',
            title: 'Unseen Card',
            frontText: 'Front U',
            backFormulaHtml: 'Back U',
            keyTakeaways: '',
            userMasteryLevel: 'unseen',
          ),
        ],
      );

      final controller = RevisionController(repository: repo);
      await Future<void>.delayed(const Duration(milliseconds: 30));

      expect(
        controller.state.deck!.cards.map((c) => c.cardId).toList(),
        ['c_rev', 'c_unseen', 'c_mastered'],
      );
    });

    testWidgets(
        'flip animation reaches 180° and Know it / Still learning buttons call mastery API',
        (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            revisionRepositoryProvider.overrideWithValue(repo),
          ],
          child: const MaterialApp(home: RevisionHubPage()),
        ),
      );
      await tester.pumpAndSettle();

      // Deck card with mastery ring and mastery chips
      expect(find.byKey(const Key('flashcard_deck_card')), findsOneWidget);
      expect(find.byKey(const Key('flashcard_mastery_ring')), findsOneWidget);
      expect(find.byKey(const Key('deck_mastered_chip')), findsOneWidget);
      expect(find.byKey(const Key('deck_revision_chip')), findsOneWidget);

      // Front face visible initially
      expect(find.byKey(const Key('card_front_c1')), findsOneWidget);
      expect(find.byKey(const Key('card_back_c1')), findsNothing);

      // Tap card -> flip animation completes 180° and reveals back face
      await tester.tap(find.byKey(const Key('flip_gesture_c1')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('card_back_c1')), findsOneWidget);
      expect(find.textContaining('Key takeaways:'), findsOneWidget);

      // Tap "Know it" -> calls markCardMastery with cardId and 'mastered'
      await tester.drag(find.byType(ListView).first, const Offset(0, -250));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('know_it_btn_c1')));
      await tester.pumpAndSettle();

      expect(repo.lastMasteryCardId, 'c1');
      expect(repo.lastMasteryLevel, 'mastered');
    });
  });

  group('Task 12.3 Smart Notebooks detail & GAP-048 info', () {
    testWidgets(
        'Notebooks tab displays GAP-048 internal-only notes notice',
        (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            revisionRepositoryProvider.overrideWithValue(repo),
          ],
          child: const MaterialApp(home: RevisionHubPage()),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Notebooks'));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('notebooks_gap048_info')), findsOneWidget);
      expect(
        find.textContaining('Freeform rich notes are internal-only'),
        findsOneWidget,
      );
    });

    testWidgets(
        'NotebookQuestionsPage renders question, note, Practice this, and Remove updates list',
        (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            revisionRepositoryProvider.overrideWithValue(repo),
          ],
          child: const MaterialApp(
            home: NotebookQuestionsPage(
              notebookId: 'nb_1',
              title: 'Physics Formulas',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Note: revise before mocks'), findsOneWidget);
      expect(find.byKey(const Key('nb_practice_q1')), findsOneWidget);
      expect(find.byKey(const Key('nb_remove_q1')), findsOneWidget);

      await tester.tap(find.byKey(const Key('nb_remove_q1')));
      await tester.pumpAndSettle();

      expect(find.text('No saved questions'), findsOneWidget);
    });
  });

  group('Task 12.4 Error Notebook source chips, re-attempt, resolve & empty state',
      () {
    testWidgets(
        'source chips filter errors, Re-attempt opens check, and Resolve removes entry',
        (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            revisionRepositoryProvider.overrideWithValue(repo),
          ],
          child: const MaterialApp(home: RevisionHubPage()),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Errors'));
      await tester.pumpAndSettle();

      // Source chips filter: Diagnostic hides CPYQB Practice Mode entry
      await tester.tap(find.byKey(const Key('err_source_diagnostic')));
      await tester.pumpAndSettle();
      expect(find.text('Wrong answers collect here automatically.'), findsOneWidget);

      // Switch back to Practice -> entry returns
      await tester.tap(find.byKey(const Key('err_source_practice')));
      await tester.pumpAndSettle();
      expect(find.text('Conceptual'), findsNWidgets(2));

      // Re-attempt opens inline prompt
      await tester.tap(find.byKey(const Key('err_reattempt_err_1')));
      await tester.pumpAndSettle();
      expect(find.text('Hide Re-attempt'), findsOneWidget);

      // Resolve calls API and removes entry -> empty state appears
      await tester.tap(find.byKey(const Key('err_resolve_err_1')));
      await tester.pumpAndSettle();

      expect(repo.resolvedErrorId, 'err_1');
      expect(find.text('Wrong answers collect here automatically.'), findsOneWidget);
    });
  });
}
