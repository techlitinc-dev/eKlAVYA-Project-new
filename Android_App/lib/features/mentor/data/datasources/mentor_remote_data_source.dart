import 'package:dio/dio.dart';
import '../../../../core/network/sse_client.dart';
import '../dtos/mentor_dtos.dart';

/// Remote data source for the Hermes mentor feature (Phase 11).
abstract interface class MentorRemoteDataSource {
  /// GET `/api/hermes/topics` — flat list of syllabus micro-topics with state.
  Future<List<MentorTopicDto>> getTopics({String? exam});

  /// GET `/api/hermes/progress` — completion summary + locked topics.
  Future<MentorProgressDto> getProgress();

  /// POST `/api/hermes/chat` — Socratic mentor turn.
  Future<MentorChatResponseDto> sendChat(MentorChatRequest request);

  /// POST `/api/hermes/quiz/attempt` — mastery quiz state transition.
  Future<MentorQuizResultDto> submitQuizAttempt(MentorQuizAttemptRequest request);

  Future<MasteryQuizIssueResponseDto> issueMasteryQuiz({
    required String microTopicId,
    int count = 5,
  });

  Future<MasteryQuizSubmitResponseDto> submitMasteryQuiz({
    required String attemptId,
    required Map<String, String?> answers,
  });

  /// POST `/api/ai-hub/chat/stream` — SSE doubt solver. Emits parsed chunks
  /// and completes on `data: [DONE]` (design.md §3.6).
  Stream<DoubtSseChunkDto> streamDoubtSolution({
    required String query,
    required String subject,
    String exam,
    String language,
    String mode,
  });
}

class MentorRemoteDataSourceImpl implements MentorRemoteDataSource {
  MentorRemoteDataSourceImpl({required Dio dio}) : _dio = dio;

  final Dio _dio;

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
    return MentorChatResponseDto.fromJson(response.data ?? const {});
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
  }) {
    // Shared chunked-SSE parser (design.md §3.6); the mentor feature keeps
    // its own event type for API stability.
    return SseClient(dio: _dio)
        .streamEvents(
          path: '/api/ai-hub/chat/stream',
          body: {
            'query': query,
            'subject': subject,
            'exam': exam,
            'language': language,
            'mode': mode,
          },
        )
        .map((e) => DoubtSseChunkDto(id: '', stage: e.stage, delta: e.delta));
  }
}
