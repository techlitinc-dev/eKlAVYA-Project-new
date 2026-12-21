import 'package:dio/dio.dart';

import '../../../../core/network/sse_client.dart';
import '../dtos/mentor_dtos.dart';
import 'mentor_remote_data_source.dart';

/// Full Hermes Mentor & Session remote data source contract (Task 9.2).
abstract interface class HermesRemoteDataSource implements MentorRemoteDataSource {
  /// GET `/api/hermes/sessions` — persisted chat sessions (`F031`).
  Future<List<HermesSessionDto>> listSessions();

  /// GET `/api/hermes/sessions/{session_id}/messages` — persisted session messages (`F031`).
  Future<List<HermesMessageDto>> getSessionMessages(String sessionId);

  /// POST `/api/hermes/sessions/{session_id}/end` — rolls up session tutor memory.
  Future<void> endSession(String sessionId);

  /// GET `/api/hermes/today` — daily mentor turn cap, usage, and daily summary.
  Future<HermesTodayDto> getTodaySummary();
}

/// Concrete Dio implementation for Hermes Mentor endpoints (`PHASE_09` §9.2).
class HermesRemoteDataSourceImpl implements HermesRemoteDataSource {
  HermesRemoteDataSourceImpl({required Dio dio}) : _dio = dio;

  final Dio _dio;

  int? _parseIntHeader(Headers headers, String name) {
    final raw = headers.value(name);
    if (raw == null || raw.trim().isEmpty) return null;
    return int.tryParse(raw.trim());
  }

  @override
  Future<List<MentorTopicDto>> getTopics({String? exam}) async {
    final response = await _dio.get<dynamic>(
      '/api/hermes/topics',
      queryParameters: exam != null ? {'exam': exam} : null,
    );
    final data = response.data;
    if (data is List) {
      return data
          .whereType<Map<String, dynamic>>()
          .map(MentorTopicDto.fromJson)
          .toList();
    }
    if (data is Map<String, dynamic> && data['topics'] is List) {
      return (data['topics'] as List)
          .whereType<Map<String, dynamic>>()
          .map(MentorTopicDto.fromJson)
          .toList();
    }
    return const [];
  }

  @override
  Future<MentorProgressDto> getProgress() async {
    final response =
        await _dio.get<Map<String, dynamic>>('/api/hermes/progress');
    return MentorProgressDto.fromJson(response.data ?? const {});
  }

  @override
  Future<MentorChatResponseDto> sendChat(MentorChatRequest request) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/api/hermes/chat',
      data: request.toJson(),
    );
    final remaining = _parseIntHeader(response.headers, 'x-turns-remaining') ??
        _parseIntHeader(response.headers, 'x-ratelimit-remaining');
    final cap = _parseIntHeader(response.headers, 'x-daily-cap') ??
        _parseIntHeader(response.headers, 'x-ratelimit-limit');
    return MentorChatResponseDto.fromJson(
      response.data ?? const {},
      headerTurnsRemaining: remaining,
      headerDailyCap: cap,
    );
  }

  @override
  Future<List<HermesSessionDto>> listSessions() async {
    final response = await _dio.get<List<dynamic>>('/api/hermes/sessions');
    final list = response.data ?? const [];
    return list
        .whereType<Map>()
        .map((e) => HermesSessionDto.fromJson(Map<String, dynamic>.from(e)))
        .toList(growable: false);
  }

  @override
  Future<List<HermesMessageDto>> getSessionMessages(String sessionId) async {
    final response = await _dio.get<List<dynamic>>(
      '/api/hermes/sessions/$sessionId/messages',
    );
    final list = response.data ?? const [];
    return list
        .whereType<Map>()
        .map((e) => HermesMessageDto.fromJson(Map<String, dynamic>.from(e)))
        .toList(growable: false);
  }

  @override
  Future<void> endSession(String sessionId) async {
    await _dio.post<dynamic>('/api/hermes/sessions/$sessionId/end');
  }

  @override
  Future<HermesTodayDto> getTodaySummary() async {
    final response = await _dio.get<Map<String, dynamic>>('/api/hermes/today');
    return HermesTodayDto.fromJson(response.data ?? const {});
  }

  @override
  Future<MentorQuizResultDto> submitQuizAttempt(
    MentorQuizAttemptRequest request,
  ) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/api/hermes/quiz/attempt',
      data: request.toJson(),
    );
    return MentorQuizResultDto.fromJson(response.data ?? const {});
  }

  @override
  Future<MasteryQuizIssueResponseDto> issueMasteryQuiz({
    required String microTopicId,
    int count = 5,
  }) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/api/hermes/quiz/issue',
      data: {'micro_topic_id': microTopicId, 'count': count},
    );
    return MasteryQuizIssueResponseDto.fromJson(response.data ?? const {});
  }

  @override
  Future<MasteryQuizSubmitResponseDto> submitMasteryQuiz({
    required String attemptId,
    required Map<String, String?> answers,
  }) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/api/hermes/quiz/submit',
      data: {
        'attempt_id': attemptId,
        'answers': answers.entries
            .map((e) => {'questionId': e.key, 'selectedOption': e.value})
            .toList(),
      },
    );
    return MasteryQuizSubmitResponseDto.fromJson(response.data ?? const {});
  }

  @override
  Stream<DoubtSseChunkDto> streamDoubtSolution({
    required String query,
    required String subject,
    String exam = 'jee_main',
    String language = 'en',
    String mode = 'step_by_step',
  }) async* {
    final stream = SseClient(dio: _dio).streamEvents(
      path: '/api/ai-hub/chat/stream',
      body: {
        'query': query,
        'subject': subject,
        'exam': exam,
        'language': language,
        'mode': mode,
      },
    );
    await for (final ev in stream) {
      yield DoubtSseChunkDto(
        id: '',
        stage: ev.stage,
        delta: ev.delta,
        mock: ev.mock,
      );
    }
  }
}
