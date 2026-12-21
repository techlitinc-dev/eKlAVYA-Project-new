import 'dart:async';

import 'package:eklavya_app/core/design_system/components/latex_renderer.dart';
import 'package:eklavya_app/core/network/api_error.dart';
import 'package:eklavya_app/core/network/api_result.dart';
import 'package:eklavya_app/features/mentor/data/datasources/mentor_remote_data_source.dart';
import 'package:eklavya_app/features/mentor/data/dtos/mentor_dtos.dart';
import 'package:eklavya_app/features/mentor/domain/models/mentor_models.dart';
import 'package:eklavya_app/features/mentor/domain/repositories/mentor_repository.dart';
import 'package:eklavya_app/features/mentor/presentation/pages/hermes_mentor_page.dart';
import 'package:eklavya_app/features/mentor/presentation/providers/mentor_providers.dart';
import 'package:eklavya_app/features/mentor/presentation/widgets/mentor_chat_bubbles.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _HermesFakeRepository implements HermesRepository {
  List<MentorTopicDto> topics = const [
    MentorTopicDto(
      microTopicId: 'mt_1',
      name: 'Rotational Dynamics',
      subject: 'Physics',
      chapter: 'Mechanics',
      topic: 'Torque',
      examCodes: ['JEE_MAIN'],
      state: 'LEARNING',
      conceptWallLocked: false,
    ),
    MentorTopicDto(
      microTopicId: 'mt_2',
      name: 'Periodic Properties',
      subject: 'Chemistry',
      chapter: 'Inorganic',
      topic: 'Trends',
      examCodes: ['JEE_MAIN'],
      state: 'WALL',
      conceptWallLocked: true,
    ),
    MentorTopicDto(
      microTopicId: 'mt_3',
      name: 'Limits',
      subject: 'Maths',
      chapter: 'Calculus',
      topic: 'Limits & Continuity',
      examCodes: ['JEE_MAIN'],
      state: 'MASTERED',
      conceptWallLocked: false,
    ),
  ];

  HermesDailySummary summary = const HermesDailySummary(
    chatTurnsToday: 2,
    chatDailyCap: 5,
    plan: 'free',
    summaryAvailable: true,
    summaryText: 'Reviewed rotational torque and moment of inertia today.',
  );

  Completer<ApiResult<MentorChatResponseDto>>? pendingChatCompleter;
  ApiResult<MentorChatResponseDto>? nextChatResult;
  Map<String, String?>? lastSubmittedAnswers;

  @override
  Future<ApiResult<List<MentorTopicDto>>> getTopics({String? exam}) async =>
      ApiSuccess(topics);

  @override
  Future<ApiResult<MentorProgressDto>> getProgress() async => const ApiSuccess(
        MentorProgressDto(
          childId: 'child_1',
          examScope: ['JEE_MAIN'],
          totalInScope: 3,
          counts: {'LEARNING': 1, 'WALL': 1, 'MASTERED': 1},
          completionPct: 33.3,
          lockedTopics: ['Periodic Properties'],
        ),
      );

  @override
  Future<ApiResult<HermesDailySummary>> getTodaySummary() async =>
      ApiSuccess(summary);

  @override
  Future<ApiResult<List<MentorSession>>> listSessions() async =>
      const ApiSuccess([]);

  @override
  Future<ApiResult<List<ChatMessage>>> getSessionMessages(String id) async =>
      const ApiSuccess([]);

  @override
  Future<ApiResult<void>> endSession(String sessionId) async =>
      const ApiSuccess(null);

  @override
  Future<ApiResult<MentorChatResponseDto>> sendChat(
    MentorChatRequest request,
  ) async {
    if (pendingChatCompleter != null) {
      return pendingChatCompleter!.future;
    }
    return nextChatResult ??
        const ApiSuccess(
          MentorChatResponseDto(
            messageId: 'm_1',
            sessionId: 's_1',
            answer: r'Apply $$\tau = I\alpha$$ about the pivot.',
            language: 'en',
            tokensUsed: 48,
            mock: true,
            turnsUsed: 3,
            dailyCap: 5,
            turnsRemaining: 2,
          ),
        );
  }

  @override
  Future<ApiResult<MasteryQuizIssueResponseDto>> issueMasteryQuiz({
    required String microTopicId,
    int count = 5,
  }) async =>
      const ApiSuccess(
        MasteryQuizIssueResponseDto(
          attemptId: 'att_sheet_1',
          microTopicId: 'mt_1',
          questions: [
            MasteryQuizQuestionDto(
              questionId: 'q_1',
              type: 'MCQ',
              statementHtml: 'SI unit of torque is?',
              options: [
                {'key': 'A', 'html': 'N m'},
                {'key': 'B', 'html': 'J / s'},
              ],
            ),
          ],
        ),
      );

  @override
  Future<ApiResult<MasteryQuizSubmitResponseDto>> submitMasteryQuiz({
    required String attemptId,
    required Map<String, String?> answers,
  }) async {
    lastSubmittedAnswers = answers;
    return const ApiSuccess(
      MasteryQuizSubmitResponseDto(
        attemptId: 'att_sheet_1',
        scorePct: 100.0,
        correct: 1,
        totalQuestions: 1,
        passed: true,
        state: 'MASTERED',
      ),
    );
  }

  @override
  Future<ApiResult<MentorQuizResultDto>> submitQuizAttempt(
    MentorQuizAttemptRequest request,
  ) =>
      throw UnimplementedError();
}

class _StubRemote implements MentorRemoteDataSource {
  @override
  Future<List<MentorTopicDto>> getTopics({String? exam}) async => const [];
  @override
  Future<MentorProgressDto> getProgress() => throw UnimplementedError();
  @override
  Future<MentorChatResponseDto> sendChat(MentorChatRequest request) =>
      throw UnimplementedError();
  @override
  Future<MasteryQuizIssueResponseDto> issueMasteryQuiz({
    required String microTopicId,
    int count = 5,
  }) =>
      throw UnimplementedError();
  @override
  Future<MasteryQuizSubmitResponseDto> submitMasteryQuiz({
    required String attemptId,
    required Map<String, String?> answers,
  }) =>
      throw UnimplementedError();
  @override
  Future<MentorQuizResultDto> submitQuizAttempt(
    MentorQuizAttemptRequest request,
  ) =>
      throw UnimplementedError();
  @override
  Stream<DoubtSseChunkDto> streamDoubtSolution({
    required String query,
    required String subject,
    String exam = 'jee_main',
    String language = 'en',
    String mode = 'step_by_step',
  }) =>
      const Stream.empty();
}

void main() {
  Widget buildPage(_HermesFakeRepository repo) => ProviderScope(
        overrides: [
          mentorRepositoryProvider.overrideWithValue(repo),
          mentorRemoteDataSourceProvider.overrideWithValue(_StubRemote()),
        ],
        child: const MaterialApp(home: HermesMentorPage()),
      );

  testWidgets(
      'role bubble alignment, LaTeX render, mock fallback badge, date divider & typing indicator',
      (tester) async {
    final repo = _HermesFakeRepository();
    final completer = Completer<ApiResult<MentorChatResponseDto>>();
    repo.pendingChatCompleter = completer;

    await tester.pumpWidget(buildPage(repo));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    // Daily summary card rendered from /api/hermes/today.
    expect(find.byKey(const Key('hermes_daily_summary_card')), findsOneWidget);
    expect(find.textContaining('Reviewed rotational torque'), findsOneWidget);
    expect(find.byKey(const Key('mentor_turn_cap_chip')), findsOneWidget);
    expect(find.text('3 turns left'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'How to find torque?');
    await tester.tap(find.text('Ask'));
    await tester.pump();

    // Typing indicator is visible while request is in flight.
    expect(find.byType(ThreeDotTypingIndicator), findsOneWidget);

    completer.complete(
      const ApiSuccess(
        MentorChatResponseDto(
          messageId: 'm_1',
          sessionId: 's_1',
          answer: r'Apply $$\tau = I\alpha$$ about the pivot.',
          language: 'en',
          tokensUsed: 48,
          mock: true,
          turnsUsed: 3,
          dailyCap: 5,
          turnsRemaining: 2,
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    // Typing indicator cleared; user bubble on right, mentor bubble on left.
    expect(find.byType(ThreeDotTypingIndicator), findsNothing);
    expect(find.byType(MentorDateDivider), findsOneWidget);
    expect(find.text('Today'), findsOneWidget);

    final bubbles =
        tester.widgetList<MentorChatBubble>(find.byType(MentorChatBubble)).toList();
    expect(bubbles.length, 2);
    expect(bubbles[0].isUser, isTrue);
    expect(bubbles[1].isUser, isFalse);
    expect(bubbles[1].isMockFallback, isTrue);

    final aligns = bubbles
        .map((b) => tester.widget<Align>(
              find.descendant(
                of: find.byWidget(b),
                matching: find.byType(Align),
              ).first,
            ))
        .toList();
    expect(aligns[0].alignment, Alignment.centerRight);
    expect(aligns[1].alignment, Alignment.centerLeft);

    expect(find.byType(LatexRenderer), findsWidgets);
    expect(find.text('AI fallback'), findsOneWidget);
    expect(find.text('2 turns left'), findsOneWidget);
  });

  testWidgets('collapsible micro-topic panel opens Concept Wall sheet on locked chip',
      (tester) async {
    final repo = _HermesFakeRepository();
    await tester.pumpWidget(buildPage(repo));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    // Initially collapsed; expand panel to reveal chips.
    expect(find.byKey(const Key('micro_topic_chip_mt_2')), findsNothing);
    await tester.tap(find.byKey(const Key('micro_topic_panel_toggle')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('micro_topic_chip_mt_1')), findsOneWidget);
    expect(find.byKey(const Key('micro_topic_chip_mt_2')), findsOneWidget);
    expect(find.byKey(const Key('micro_topic_chip_mt_3')), findsOneWidget);

    // Tap locked topic chip -> opens Concept Wall explainer sheet.
    await tester.tap(find.byKey(const Key('micro_topic_chip_mt_2')));
    await tester.pumpAndSettle();

    expect(find.text('Concept Wall Locked'), findsOneWidget);
    expect(find.textContaining('How to unlock:'), findsOneWidget);
  });

  testWidgets('turn-cap chip opens budget sheet and shows exhausted state on 429',
      (tester) async {
    final repo = _HermesFakeRepository()
      ..summary = const HermesDailySummary(
        chatTurnsToday: 5,
        chatDailyCap: 5,
        plan: 'free',
        summaryAvailable: false,
      )
      ..nextChatResult = const ApiFailure(
        ApiError(
          code: 'RATE_LIMITED',
          message: 'Daily cap reached',
          httpStatus: 429,
        ),
      );

    await tester.pumpWidget(buildPage(repo));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('0 left • Upgrade'), findsOneWidget);

    await tester.tap(find.byKey(const Key('mentor_turn_cap_chip')));
    await tester.pumpAndSettle();
    expect(find.text('Daily Turn Limit Reached'), findsOneWidget);
    await tester.tap(find.text('Got it'));
    await tester.pumpAndSettle();

    // Send triggers explicit error bubble in chat feed.
    await tester.enterText(find.byType(TextField), 'Another doubt');
    await tester.tap(find.text('Ask'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.byKey(const Key('mentor_error_bubble')), findsOneWidget);
    expect(
      find.textContaining('Mentor unavailable — try again'),
      findsOneWidget,
    );
  });

  testWidgets('mastery quiz sheet submits answers and renders server score',
      (tester) async {
    final repo = _HermesFakeRepository();
    await tester.pumpWidget(buildPage(repo));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    await tester.tap(find.byKey(const Key('mentor_open_quiz_sheet_btn')));
    await tester.pumpAndSettle();

    expect(find.text('Mastery Gate Quiz'), findsOneWidget);
    await tester.tap(find.text('Start 5-question mastery quiz'));
    await tester.pumpAndSettle();

    expect(find.text('SI unit of torque is?'), findsOneWidget);
    await tester.tap(find.text('A. N m'));
    await tester.pump();

    await tester.tap(find.text('Submit answers for grading'));
    await tester.pumpAndSettle();

    expect(repo.lastSubmittedAnswers, {'q_1': 'A'});
    expect(find.text('Server-graded score: 100.0%'), findsOneWidget);
  });
}
