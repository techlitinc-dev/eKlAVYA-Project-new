import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eklavya_app/core/design_system/components/latex_renderer.dart';
import 'package:eklavya_app/core/network/api_error.dart';
import 'package:eklavya_app/core/network/api_result.dart';
import 'package:eklavya_app/features/mentor/data/datasources/mentor_remote_data_source.dart';
import 'package:eklavya_app/features/mentor/data/dtos/mentor_dtos.dart';
import 'package:eklavya_app/features/mentor/domain/repositories/mentor_repository.dart';
import 'package:eklavya_app/features/mentor/presentation/controllers/mentor_controller.dart';
import 'package:eklavya_app/features/mentor/presentation/pages/hermes_mentor_page.dart';
import 'package:eklavya_app/features/mentor/presentation/providers/mentor_providers.dart';

class MockMentorRepository implements MentorRepository {
  List<MentorTopicDto> mockTopics = const [];
  MentorProgressDto? mockProgress;
  MentorChatResponseDto? mockChat;
  MentorQuizResultDto? mockQuiz;
  bool failChat = false;
  String? lastChatMessage;
  String? lastChatTopicId;
  String? lastQuizTopicId;
  double? lastQuizScore;

  @override
  Future<ApiResult<List<MentorTopicDto>>> getTopics({String? exam}) async =>
      ApiSuccess(mockTopics);

  @override
  Future<ApiResult<MentorProgressDto>> getProgress() async => ApiSuccess(
        mockProgress ??
            const MentorProgressDto(
              childId: 'child_1',
              examScope: ['JEE_MAIN'],
              totalInScope: 126,
              counts: {'UNTOUCHED': 120, 'LEARNING': 6},
              completionPct: 4.7,
              lockedTopics: ['Periodic Properties'],
            ),
      );

  @override
  Future<ApiResult<MentorChatResponseDto>> sendChat(
    MentorChatRequest request,
  ) async {
    lastChatMessage = request.message;
    lastChatTopicId = request.microTopicId;
    if (failChat) {
      return const ApiFailure(
        ApiError(code: 'RATE_LIMITED', message: 'Daily cap reached'),
      );
    }
    return ApiSuccess(
      mockChat ??
          const MentorChatResponseDto(
            messageId: 'msg_1',
            sessionId: 'sess_1',
            answer: r'Think about $$\tau = I\alpha$$ first.',
            language: 'en',
            tokensUsed: 120,
          ),
    );
  }

  @override
  Future<ApiResult<MentorQuizResultDto>> submitQuizAttempt(
    MentorQuizAttemptRequest request,
  ) async {
    lastQuizTopicId = request.microTopicId;
    lastQuizScore = request.scorePct;
    return ApiSuccess(
      mockQuiz ??
          const MentorQuizResultDto(
            microTopicId: 'mt_1',
            passed: true,
            state: 'LEARNING',
            consecutivePasses: 1,
            consecutiveFailures: 0,
            conceptWallLocked: false,
            events: ['attempt_recorded'],
          ),
    );
  }
}

void main() {
  late MockMentorRepository repo;

  MentorController buildController() => MentorController(
        repository: repo,
        remoteDataSource: _NoopRemote(),
      );

  setUp(() {
    repo = MockMentorRepository();
    repo.mockTopics = const [
      MentorTopicDto(
        microTopicId: 'mt_1',
        name: 'Moment of Inertia',
        subject: 'Physics',
        chapter: 'Rotational Motion',
        topic: 'Moment of Inertia',
        examCodes: ['JEE_MAIN'],
        state: 'LEARNING',
        conceptWallLocked: false,
      ),
      MentorTopicDto(
        microTopicId: 'mt_2',
        name: 'Periodic Properties',
        subject: 'Chemistry',
        chapter: 'Inorganic Chemistry',
        topic: 'Classification of Elements',
        examCodes: ['JEE_ADVANCED'],
        state: 'LEARNING',
        conceptWallLocked: true,
      ),
    ];
  });

  group('LatexRenderer tokenize', () {
    test('splits inline and display math', () {
      final segs = LatexRenderer.tokenize(
          r'The torque $$\tau = I\alpha$$ equals $rF$ here.');
      expect(segs.where((s) => s.isMath).length, 2);
      expect(segs.firstWhere((s) => s.display).text, '\\tau = I\\alpha');
      expect(segs.firstWhere((s) => s.isMath && !s.display).text, 'rF');
    });

    test('plain text yields a single non-math segment', () {
      final segs = LatexRenderer.tokenize('Hello <b>world</b>');
      expect(segs, hasLength(1));
      expect(segs.single.isMath, isFalse);
      expect(segs.single.text, contains('world'));
    });
  });

  group('MentorController', () {
    test('loads topics and auto-selects the first node', () async {
      final controller = buildController();
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(controller.state.topics, hasLength(2));
      expect(controller.state.selectedTopicId, 'mt_1');
    });

    test('sendMessage posts micro_topic_id and appends the answer', () async {
      final controller = buildController();
      await Future<void>.delayed(Duration.zero);
      await controller.sendMessage('What is torque?');
      expect(repo.lastChatMessage, 'What is torque?');
      expect(repo.lastChatTopicId, 'mt_1');
      expect(controller.state.messages.last.role, 'assistant');
      expect(controller.state.messages.last.text, contains('tau'));
      expect(controller.state.sessionId, 'sess_1');
      expect(controller.state.turnsUsed, 1);
    });

    test('chat failure surfaces the error without appending an answer', () async {
      repo.failChat = true;
      final controller = buildController();
      await Future<void>.delayed(Duration.zero);
      await controller.sendMessage('hello?');
      expect(controller.state.chatError, 'Daily cap reached');
      expect(controller.state.messages.where((m) => m.role == 'assistant'),
          isEmpty);
    });

    test('submitQuiz posts score_pct and stores the state-machine result', () async {
      final controller = buildController();
      await Future<void>.delayed(Duration.zero);
      controller.onQuizScoreChanged(85);
      await controller.submitQuiz();
      expect(repo.lastQuizTopicId, 'mt_1');
      expect(repo.lastQuizScore, 85);
      expect(controller.state.quizResult?.passed, isTrue);
      expect(controller.state.quizResult?.state, 'LEARNING');
    });
  });

  group('HermesMentorPage', () {
    Widget buildPage() => ProviderScope(
          overrides: [
            mentorRepositoryProvider.overrideWithValue(repo),
            mentorRemoteDataSourceProvider.overrideWithValue(_NoopRemote()),
          ],
          child: const MaterialApp(home: HermesMentorPage()),
        );

    testWidgets('renders chat tab, language selector and wall banner',
        (tester) async {
      await tester.pumpWidget(buildPage());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('Hermes AI Mentor'), findsOneWidget);
      expect(find.text('Socratic Chat'), findsOneWidget);
      expect(find.text('Doubt Solver'), findsOneWidget);
      expect(find.text('Mastery Quiz'), findsOneWidget);
      // mt_2 is wall-locked → banner shows
      expect(find.textContaining('Concept Wall active'), findsOneWidget);
      // language dropdown with 11 options
      expect(find.byType(DropdownButton<String>), findsOneWidget);
    });

    testWidgets('renders quiz result badge after a submit', (tester) async {
      await tester.pumpWidget(buildPage());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      await tester.tap(find.text('Mastery Quiz'));
      await tester.pumpAndSettle();
      expect(find.text('Mastery Gate Quiz'), findsOneWidget);

      await tester.tap(find.text('Submit Mastery Attempt'));
      await tester.pumpAndSettle();

      expect(find.textContaining('State: LEARNING'), findsOneWidget);
    });
  });
}

/// Minimal [MentorRemoteDataSource] stand-in for unit tests (SSE unused).
class _NoopRemote implements MentorRemoteDataSource {
  @override
  Future<List<MentorTopicDto>> getTopics({String? exam}) async => const [];
  @override
  Future<MentorProgressDto> getProgress() async => const MentorProgressDto(
        childId: '',
        examScope: [],
        totalInScope: 0,
        counts: {},
        completionPct: 0,
        lockedTopics: [],
      );
  @override
  Future<MentorChatResponseDto> sendChat(MentorChatRequest request) async =>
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
