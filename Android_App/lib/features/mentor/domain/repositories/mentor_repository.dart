import '../../../../core/network/api_result.dart';
import '../../data/dtos/mentor_dtos.dart';

/// Domain repository contract for the Hermes mentor feature (Phase 11).
abstract interface class MentorRepository {
  Future<ApiResult<List<MentorTopicDto>>> getTopics({String? exam});
  Future<ApiResult<MentorProgressDto>> getProgress();
  Future<ApiResult<MentorChatResponseDto>> sendChat(MentorChatRequest request);
  Future<ApiResult<MentorQuizResultDto>> submitQuizAttempt(
    MentorQuizAttemptRequest request,
  );
}
