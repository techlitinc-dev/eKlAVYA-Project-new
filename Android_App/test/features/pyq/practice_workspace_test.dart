import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:eklavya_app/core/design_system/components/ai_fallback_badge.dart';
import 'package:eklavya_app/core/network/api_result.dart';
import 'package:eklavya_app/core/network/sse_client.dart';
import 'package:eklavya_app/features/ai_hub/data/datasources/ai_hub_remote_data_source.dart';
import 'package:eklavya_app/features/ai_hub/data/dtos/ai_hub_dtos.dart';
import 'package:eklavya_app/features/ai_hub/presentation/providers/ai_hub_providers.dart';
import 'package:eklavya_app/features/pyq/data/datasources/pyq_remote_data_source.dart';
import 'package:eklavya_app/features/pyq/data/dtos/pyq_dtos.dart';
import 'package:eklavya_app/features/pyq/domain/repositories/pyq_repository.dart';
import 'package:eklavya_app/features/pyq/presentation/pages/pyq_bank_page.dart';
import 'package:eklavya_app/features/pyq/presentation/providers/pyq_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _WorkspaceFakeRepo implements PyqBankRepository {
  PracticeResultDto? nextResult;
  String? lastSubmittedOption;
  double? lastSubmittedNum;
  String? lastSimilarText;
  String? lastReportedId;
  String? lastReportedReason;
  String? lastReportedNote;
  String? lastBookmarkedNb;
  String? lastBookmarkedNote;

  @override
  Future<ApiResult<PyqFilterMetadataDto>> getFilterMetadata({
    String? examId,
    String? subjectId,
  }) async =>
      const ApiSuccess(PyqFilterMetadataDto());

  @override
  Future<ApiResult<PyqStatsDto>> getStats() async =>
      const ApiSuccess(PyqStatsDto());

  @override
  Future<ApiResult<NcertModuleListDto>> getNcertModules(String subjectId) async =>
      ApiSuccess(NcertModuleListDto(subjectId: subjectId, modules: const []));

  @override
  Future<ApiResult<PyqListResponseDto>> getQuestions(PyqQuery query) async =>
      const ApiSuccess(
        PyqListResponseDto(
          totalCount: 2,
          questions: [
            PyqQuestionDto(
              id: 'q_mcq',
              examId: 'jee_main',
              exam: 'JEE Main',
              subjectId: 'physics',
              subject: 'Physics',
              chapterId: 'ch_1',
              chapter: 'Electrostatics',
              topic: 'Gauss Law',
              year: 2024,
              shift: 'Shift 1',
              type: 'MCQ',
              difficulty: 'medium',
              revisionZone: 'high_yield',
              statementHtml: '<p>Net flux through closed surface?</p>',
              options: [
                PyqOptionDto(key: 'A', html: r'$$q/\varepsilon_0$$'),
                PyqOptionDto(key: 'B', html: '0'),
              ],
              userAttempt:
                  PyqUserAttemptDto(status: 'unattempted', isStarred: false),
            ),
            PyqQuestionDto(
              id: 'q_nat',
              examId: 'jee_advanced',
              exam: 'JEE Advanced',
              subjectId: 'chemistry',
              subject: 'Chemistry',
              chapterId: 'ch_2',
              chapter: 'Thermodynamics',
              topic: 'Enthalpy',
              year: 2023,
              shift: 'Paper 1',
              type: 'NAT',
              difficulty: 'hard',
              revisionZone: 'must_revise',
              statementHtml: '<p>Compute delta H in kJ:</p>',
              options: [],
              userAttempt:
                  PyqUserAttemptDto(status: 'unattempted', isStarred: false),
            ),
          ],
        ),
      );

  @override
  Future<ApiResult<PracticeResultDto>> submitPracticeAttempt({
    required String questionId,
    String? selectedOption,
    double? numericalAnswer,
    int timeSpentSeconds = 60,
  }) async {
    lastSubmittedOption = selectedOption;
    lastSubmittedNum = numericalAnswer;
    return ApiSuccess(
      nextResult ??
          PracticeResultDto(
            questionId: questionId,
            isCorrect: true,
            correctOption: 'A',
            marksAwarded: 4,
            solutionHtml: r'<p>By Gauss law $$\Phi = q/\varepsilon_0$$.</p>',
            userPointsEarned: 4,
            loggedToErrorNotebook: false,
          ),
    );
  }

  @override
  Future<ApiResult<SimilarQuestionsResultDto>>
      generateSimilarQuestionsWithStatement({
    required String questionId,
    required String questionText,
    required String subject,
    required String chapter,
    required String difficulty,
    int count = 3,
  }) async {
    lastSimilarText = questionText;
    return const ApiSuccess(
      SimilarQuestionsResultDto(
        isMockFallback: true,
        questions: [
          SimilarQuestionDto(
            id: 'sim_1',
            questionText: 'Flux for charge 2q?',
            correctOption: 'B',
            explanation: 'Doubles cleanly.',
          ),
        ],
      ),
    );
  }

  @override
  Future<ApiResult<List<SimilarQuestionDto>>> generateSimilarQuestions({
    required String questionId,
    required String subject,
    required String chapter,
    required String difficulty,
    int count = 3,
  }) =>
      throw UnimplementedError();

  @override
  Future<ApiResult<String>> reportQuestion({
    required String questionId,
    required String reason,
    String? note,
  }) async {
    lastReportedId = questionId;
    lastReportedReason = reason;
    lastReportedNote = note;
    return const ApiSuccess('Issue logged for review.');
  }

  @override
  Future<ApiResult<List<NotebookSummaryDto>>> getNotebooks() async =>
      const ApiSuccess([
        NotebookSummaryDto(notebookId: 'nb_electro', title: 'Electrostatics Notes'),
      ]);

  @override
  Future<ApiResult<void>> bookmarkQuestion({
    required String questionId,
    required String notebookId,
    String? personalNote,
  }) async {
    lastBookmarkedNb = notebookId;
    lastBookmarkedNote = personalNote;
    return const ApiSuccess(null);
  }
}

class _FakeDoubtRemote implements AiHubRemoteDataSource {
  ChatStreamRequest? lastRequest;

  @override
  Future<OcrResultDto> extractOcr({
    required File imageFile,
    String? textHint,
    String language = 'en',
  }) =>
      throw UnimplementedError();

  @override
  Stream<SseEvent> streamDoubtSolver(
    ChatStreamRequest request, {
    CancelToken? cancelToken,
  }) {
    lastRequest = request;
    return Stream<SseEvent>.fromIterable(const [
      SseEvent(stage: 'solution', delta: 'Closed surface encloses net charge q.'),
    ]);
  }

  @override
  Stream<SseEvent> streamExplanation({
    required String query,
    required String subject,
    String exam = 'jee_main',
    String language = 'en',
    String mode = 'step_by_step',
  }) =>
      streamDoubtSolver(ChatStreamRequest(query: query, subject: subject));
}

void main() {
  Widget buildApp(_WorkspaceFakeRepo repo, [_FakeDoubtRemote? doubtRemote]) =>
      ProviderScope(
        overrides: [
          pyqRepositoryProvider.overrideWithValue(repo),
          if (doubtRemote != null)
            aiHubRemoteDataSourceProvider.overrideWithValue(doubtRemote),
        ],
        child: const MaterialApp(home: PyqBankPage()),
      );

  testWidgets(
      'MCQ correct banner (+4), Explain with AI, Similar questions (GAP-019/049), Bookmark, Report & Exit confirm',
      (tester) async {
    final repo = _WorkspaceFakeRepo();
    final doubtRemote = _FakeDoubtRemote();

    await tester.pumpWidget(buildApp(repo, doubtRemote));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    // Open MCQ workspace.
    await tester.tap(find.byKey(const Key('pyq_question_card_q_mcq')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('practice_timer_chip')), findsOneWidget);

    await tester.tap(find.byKey(const Key('practice_mcq_option_A')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('practice_submit_btn')));
    await tester.pumpAndSettle();

    expect(repo.lastSubmittedOption, 'A');
    expect(find.textContaining('Correct! +4 marks'), findsOneWidget);
    expect(find.text('Step-by-step Solution'), findsOneWidget);

    // Report issue dialog.
    await tester.tap(find.byKey(const Key('practice_report_btn')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('report_reason_typo')));
    await tester.enterText(
      find.byKey(const Key('report_note_input')),
      'Symbol unclear',
    );
    await tester.tap(find.byKey(const Key('report_submit_btn')));
    await tester.pumpAndSettle();
    expect(repo.lastReportedId, 'q_mcq');
    expect(repo.lastReportedReason, 'typo');
    expect(repo.lastReportedNote, 'Symbol unclear');

    // Bookmark sheet opens and saves to chosen notebook.
    await tester.tap(find.byKey(const Key('practice_bookmark_btn')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('bookmark_note_input')),
      'Revise Gauss law',
    );
    await tester.tap(find.byKey(const Key('bookmark_nb_nb_electro')));
    await tester.pumpAndSettle();
    expect(repo.lastBookmarkedNb, 'nb_electro');
    expect(repo.lastBookmarkedNote, 'Revise Gauss law');

    // Similar questions sends statement text and renders AI fallback badge.
    await tester.ensureVisible(find.byKey(const Key('practice_similar_btn')));
    await tester.tap(find.byKey(const Key('practice_similar_btn')));
    await tester.pumpAndSettle();
    expect(repo.lastSimilarText, 'Net flux through closed surface?');
    expect(find.byType(AiFallbackBadge), findsOneWidget);
    expect(find.text('Twin Q1'), findsOneWidget);
    Navigator.of(tester.element(find.text('Twin Q1'))).pop();
    await tester.pumpAndSettle();

    // Explain with AI hands statement into Phase 09 DoubtSolverSheet.
    await tester.ensureVisible(find.byKey(const Key('practice_explain_ai_btn')));
    await tester.tap(find.byKey(const Key('practice_explain_ai_btn')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pumpAndSettle();
    expect(doubtRemote.lastRequest?.query, 'Net flux through closed surface?');
    Navigator.of(tester.element(find.text('SSE Doubt Solver'))).pop();
    await tester.pumpAndSettle();

    // Exit confirmation dialog returns to PYQ browser.
    await tester.tap(find.byKey(const Key('pyq_workspace_back_btn')));
    await tester.pumpAndSettle();
    expect(find.text('Exit Practice Workspace?'), findsOneWidget);
    await tester.tap(find.text('Exit'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('pyq_question_card_q_mcq')), findsOneWidget);
  });

  testWidgets('Next button navigates to NAT question, validates keypad & submits decimal negative',
      (tester) async {
    final repo = _WorkspaceFakeRepo()
      ..nextResult = const PracticeResultDto(
        questionId: 'q_nat',
        isCorrect: false,
        correctNumericalAnswer: -12.5,
        marksAwarded: -1,
        solutionHtml: '<p>Exothermic process.</p>',
        userPointsEarned: 0,
        loggedToErrorNotebook: true,
        errorId: 'err_9',
      );

    await tester.pumpWidget(buildApp(repo));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    await tester.tap(find.byKey(const Key('pyq_question_card_q_mcq')));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byKey(const Key('practice_next_btn')));
    await tester.tap(find.byKey(const Key('practice_next_btn')));
    await tester.pumpAndSettle();

    expect(find.text('Numerical Answer (NAT)'), findsOneWidget);
    expect(find.textContaining('JEE Advanced NAT'), findsOneWidget);

    await tester.tap(find.text('−'));
    await tester.tap(find.text('4'));
    await tester.tap(find.text('.'));
    await tester.tap(find.text('5'));
    await tester.pump();

    await tester.ensureVisible(find.byKey(const Key('practice_submit_btn')));
    await tester.tap(find.byKey(const Key('practice_submit_btn')));
    await tester.pumpAndSettle();

    expect(repo.lastSubmittedNum, -4.5);
    expect(find.textContaining('Incorrect — -1 marks'), findsOneWidget);
    expect(find.textContaining('Logged to Error Notebook'), findsOneWidget);
  });
}
