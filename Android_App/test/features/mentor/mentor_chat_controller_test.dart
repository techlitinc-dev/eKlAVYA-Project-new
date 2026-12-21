import 'package:dio/dio.dart';
import 'package:eklavya_app/core/network/api_error.dart';
import 'package:eklavya_app/core/network/api_result.dart';
import 'package:eklavya_app/features/mentor/data/datasources/hermes_remote_data_source.dart';
import 'package:eklavya_app/features/mentor/data/dtos/mentor_dtos.dart';
import 'package:eklavya_app/features/mentor/domain/models/mentor_models.dart';
import 'package:eklavya_app/features/mentor/domain/repositories/mentor_repository.dart';
import 'package:eklavya_app/features/mentor/presentation/controllers/mentor_chat_controller.dart';
import 'package:eklavya_app/features/mentor/presentation/widgets/mentor_language_sheet.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _RecordingAdapter implements HttpClientAdapter {
  _RecordingAdapter(this._handler);

  final ResponseBody Function(RequestOptions options) _handler;
  final List<RequestOptions> requests = [];

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return _handler(options);
  }
}

class _FakeHermesRepository implements HermesRepository {
  List<MentorSession> sessions = const [];
  List<ChatMessage> sessionMessages = const [];
  HermesDailySummary todaySummary = const HermesDailySummary(
    chatTurnsToday: 1,
    chatDailyCap: 5,
    plan: 'free',
  );
  ApiResult<MentorChatResponseDto>? nextChatResult;
  ApiResult<List<ChatMessage>>? nextMessagesResult;
  MentorChatRequest? lastChatRequest;
  String? lastEndedSessionId;

  @override
  Future<ApiResult<List<MentorSession>>> listSessions() async =>
      ApiSuccess(sessions);

  @override
  Future<ApiResult<List<ChatMessage>>> getSessionMessages(
    String sessionId,
  ) async {
    if (nextMessagesResult != null) return nextMessagesResult!;
    return ApiSuccess(sessionMessages);
  }

  @override
  Future<ApiResult<void>> endSession(String sessionId) async {
    lastEndedSessionId = sessionId;
    return const ApiSuccess(null);
  }

  @override
  Future<ApiResult<HermesDailySummary>> getTodaySummary() async =>
      ApiSuccess(todaySummary);

  @override
  Future<ApiResult<MentorChatResponseDto>> sendChat(
    MentorChatRequest request,
  ) async {
    lastChatRequest = request;
    return nextChatResult ??
        const ApiSuccess(
          MentorChatResponseDto(
            messageId: 'msg_100',
            sessionId: 'sess_new',
            answer: 'What law connects force, mass, and acceleration?',
            language: 'en',
            tokensUsed: 42,
            mock: false,
          ),
        );
  }

  @override
  Future<ApiResult<MentorProgressDto>> getProgress() =>
      throw UnimplementedError();

  @override
  Future<ApiResult<List<MentorTopicDto>>> getTopics({String? exam}) =>
      throw UnimplementedError();

  @override
  Future<ApiResult<MasteryQuizIssueResponseDto>> issueMasteryQuiz({
    required String microTopicId,
    int count = 5,
  }) =>
      throw UnimplementedError();

  @override
  Future<ApiResult<MentorQuizResultDto>> submitQuizAttempt(
    MentorQuizAttemptRequest request,
  ) =>
      throw UnimplementedError();

  @override
  Future<ApiResult<MasteryQuizSubmitResponseDto>> submitMasteryQuiz({
    required String attemptId,
    required Map<String, String?> answers,
  }) =>
      throw UnimplementedError();
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('HermesRemoteDataSourceImpl', () {
    test('sendChat sends language/topic/session & parses headers + mock flag',
        () async {
      final adapter = _RecordingAdapter((options) {
        return ResponseBody.fromString(
          '{"message_id":"m1","session_id":"s1","answer":"Hint step 1","language":"hi","tokens_used":18,"mock":true}',
          200,
          headers: {
            Headers.contentTypeHeader: ['application/json'],
            'x-turns-remaining': ['4'],
            'x-daily-cap': ['5'],
          },
        );
      });
      final dio = Dio(BaseOptions(baseUrl: 'http://localhost'))
        ..httpClientAdapter = adapter;
      final ds = HermesRemoteDataSourceImpl(dio: dio);

      final dto = await ds.sendChat(
        const MentorChatRequest(
          message: 'Explain Gauss law',
          language: 'hi',
          microTopicId: 'phy_em_gauss',
          sessionId: 's1',
        ),
      );

      expect(adapter.requests.single.path, '/api/hermes/chat');
      expect(adapter.requests.single.data, {
        'message': 'Explain Gauss law',
        'micro_topic_id': 'phy_em_gauss',
        'language': 'hi',
        'session_id': 's1',
      });
      expect(dto.mock, isTrue);
      expect(dto.turnsRemaining, 4);
      expect(dto.dailyCap, 5);
      expect(dto.language, 'hi');
    });

    test('listSessions, getSessionMessages, endSession, getTodaySummary hit expected paths',
        () async {
      final adapter = _RecordingAdapter((options) {
        if (options.path == '/api/hermes/sessions') {
          return ResponseBody.fromString(
            '[{"session_id":"s_1","child_id":"c1","created_at":"2026-04-10T10:00:00Z","updated_at":"2026-04-10T10:05:00Z","message_count":2,"status":"active","title":"Kinematics"}]',
            200,
            headers: {
              Headers.contentTypeHeader: ['application/json'],
            },
          );
        }
        if (options.path == '/api/hermes/sessions/s_1/messages') {
          return ResponseBody.fromString(
            '[{"message_id":"m1","session_id":"s_1","role":"student","content":"Hi","created_at":"2026-04-10T10:00:00Z"},{"message_id":"m2","session_id":"s_1","role":"hermes","content":"Hello!","created_at":"2026-04-10T10:00:05Z","mock":true}]',
            200,
            headers: {
              Headers.contentTypeHeader: ['application/json'],
            },
          );
        }
        if (options.path == '/api/hermes/today') {
          return ResponseBody.fromString(
            '{"child_id":"c1","chat_turns_today":12,"chat_daily_cap":50,"plan":"premium","summary_available":true}',
            200,
            headers: {
              Headers.contentTypeHeader: ['application/json'],
            },
          );
        }
        return ResponseBody.fromString(
          '{"status":"ended"}',
          200,
          headers: {
            Headers.contentTypeHeader: ['application/json'],
          },
        );
      });
      final dio = Dio(BaseOptions(baseUrl: 'http://localhost'))
        ..httpClientAdapter = adapter;
      final ds = HermesRemoteDataSourceImpl(dio: dio);

      final sessions = await ds.listSessions();
      final messages = await ds.getSessionMessages('s_1');
      final today = await ds.getTodaySummary();
      await ds.endSession('s_1');

      expect(sessions.single.sessionId, 's_1');
      expect(messages.length, 2);
      expect(messages.last.metadata['mock'], isTrue);
      expect(today.plan, 'premium');
      expect(today.chatDailyCap, 50);
      expect(adapter.requests.last.path, '/api/hermes/sessions/s_1/end');
    });
  });

  group('MentorChatController', () {
    test('loadSessions hydrates sessions and free/premium turn caps', () async {
      final prefs = await SharedPreferences.getInstance();
      final repo = _FakeHermesRepository()
        ..sessions = [
          MentorSession(
            sessionId: 'sess_1',
            title: 'Electrostatics',
            createdAt: DateTime(2026, 4, 10),
            language: 'en',
            messageCount: 4,
          ),
        ]
        ..todaySummary = const HermesDailySummary(
          chatTurnsToday: 12,
          chatDailyCap: 50,
          plan: 'premium',
        );

      final controller = MentorChatController(repository: repo, prefs: prefs);
      await controller.loadSessions();

      expect(controller.state.sessions.length, 1);
      expect(controller.state.dailyCap, 50);
      expect(controller.state.turnsUsed, 12);
      expect(controller.state.turnsRemaining, 38);
      expect(controller.state.plan, 'premium');
      expect(controller.state.turnCapExhausted, isFalse);
    });

    test('send appends optimistic user bubble, preserves mock metadata & decrements cap',
        () async {
      final prefs = await SharedPreferences.getInstance();
      final repo = _FakeHermesRepository()
        ..todaySummary = const HermesDailySummary(
          chatTurnsToday: 3,
          chatDailyCap: 5,
          plan: 'free',
        )
        ..nextChatResult = const ApiSuccess(
          MentorChatResponseDto(
            messageId: 'm_9',
            sessionId: 'sess_42',
            answer: 'Think about energy conservation first.',
            language: 'hi',
            tokensUsed: 31,
            mock: true,
          ),
        );

      final controller = MentorChatController(repository: repo, prefs: prefs);
      await controller.loadSessions();
      await controller.setLanguage('hi');
      controller.selectMicroTopic('phy_wpe');

      await controller.send('How do I solve pendulum velocity?');

      expect(repo.lastChatRequest?.language, 'hi');
      expect(repo.lastChatRequest?.microTopicId, 'phy_wpe');
      expect(controller.state.activeSessionId, 'sess_42');
      expect(controller.state.messages.length, 2);
      expect(controller.state.messages[0].role, ChatMessageRole.user);
      expect(controller.state.messages[1].role, ChatMessageRole.mentor);
      expect(controller.state.messages[1].isMockFallback, isTrue);
      expect(controller.state.turnsUsed, 4);
      expect(controller.state.turnsRemaining, 1);
    });

    test('send on API failure appends explicit error bubble and never fabricates answer',
        () async {
      final prefs = await SharedPreferences.getInstance();
      final repo = _FakeHermesRepository()
        ..nextChatResult = const ApiFailure(
          ApiError(
            code: 'SERVICE_UNAVAILABLE',
            message: 'LLM gateway timeout',
            httpStatus: 503,
          ),
        );

      final controller = MentorChatController(repository: repo, prefs: prefs);
      await controller.send('Explain rotational inertia');

      expect(controller.state.messages.length, 2);
      expect(controller.state.messages.first.role, ChatMessageRole.user);
      final errMsg = controller.state.messages.last;
      expect(errMsg.isError, isTrue);
      expect(errMsg.text, kMentorUnavailableMessage);
      expect(controller.state.isSending, isFalse);
    });

    test('429 rate-limit response sets turnsRemaining=0 and turnCapExhausted=true',
        () async {
      final prefs = await SharedPreferences.getInstance();
      final repo = _FakeHermesRepository()
        ..todaySummary = const HermesDailySummary(
          chatTurnsToday: 5,
          chatDailyCap: 5,
          plan: 'free',
        )
        ..nextChatResult = const ApiFailure(
          ApiError(
            code: 'RATE_LIMITED',
            message: 'Daily limit exceeded',
            httpStatus: 429,
          ),
        );

      final controller = MentorChatController(repository: repo, prefs: prefs);
      await controller.loadSessions();
      await controller.send('One more question');

      expect(controller.state.turnsRemaining, 0);
      expect(controller.state.turnCapExhausted, isTrue);
      expect(controller.state.messages.last.isError, isTrue);
      expect(
        controller.state.messages.last.text,
        contains(kMentorUnavailableMessage),
      );
    });

    test('openSession restores persisted messages and per-session language (F031)',
        () async {
      final prefs = await SharedPreferences.getInstance();
      final repo = _FakeHermesRepository()
        ..sessions = [
          MentorSession(
            sessionId: 'sess_prev',
            title: 'Thermodynamics',
            createdAt: DateTime(2026, 4, 12),
            language: 'en',
            messageCount: 2,
          ),
        ]
        ..sessionMessages = [
          ChatMessage(
            id: 'h1',
            role: ChatMessageRole.user,
            text: 'What is enthalpy?',
            createdAt: DateTime(2026, 4, 12, 9),
          ),
          ChatMessage(
            id: 'h2',
            role: ChatMessageRole.mentor,
            text: 'H = U + PV — what does U represent here?',
            createdAt: DateTime(2026, 4, 12, 9, 1),
          ),
        ];

      final controller1 = MentorChatController(repository: repo, prefs: prefs);
      await controller1.loadSessions();
      await controller1.openSession('sess_prev');
      await controller1.setLanguage('mr');

      // Re-instantiate controller to verify SharedPreferences persistence & session restore.
      final controller2 = MentorChatController(repository: repo, prefs: prefs);
      await controller2.loadSessions();
      await controller2.openSession('sess_prev');

      expect(controller2.state.language, 'mr');
      expect(controller2.state.messages.length, 2);
      expect(controller2.state.messages.last.text, contains('H = U + PV'));
    });
  });

  group('MentorLanguageSheet', () {
    testWidgets('renders all 11 supported languages and emits selected code',
        (tester) async {
      String? picked;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MentorLanguageSheet(
              selectedCode: 'en',
              onSelected: (code) => picked = code,
            ),
          ),
        ),
      );

      expect(kHermesLanguages.length, 11);
      for (final lang in kHermesLanguages) {
        final itemFinder = find.byKey(Key('mentor_lang_${lang.code}'));
        await tester.scrollUntilVisible(itemFinder, 120);
        expect(itemFinder, findsOneWidget);
        expect(find.text(lang.nativeLabel), findsWidgets);
      }

      final tamilFinder = find.byKey(const Key('mentor_lang_ta'));
      await tester.scrollUntilVisible(tamilFinder, -120);
      await tester.tap(tamilFinder);
      await tester.pump();

      expect(picked, 'ta');
    });
  });
}
