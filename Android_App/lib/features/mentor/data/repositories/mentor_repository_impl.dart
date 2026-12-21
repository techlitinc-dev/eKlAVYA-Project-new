import 'package:dio/dio.dart';
import '../../../../core/network/api_error.dart';
import '../../../../core/network/api_error_mapper.dart';
import '../../../../core/network/api_result.dart';
import '../../data/datasources/hermes_remote_data_source.dart';
import '../../data/datasources/mentor_remote_data_source.dart';
import '../../data/dtos/mentor_dtos.dart';
import '../../domain/models/mentor_models.dart';
import '../../domain/repositories/mentor_repository.dart';

class MentorRepositoryImpl implements HermesRepository {
  MentorRepositoryImpl({required MentorRemoteDataSource remoteDataSource})
      : _remote = remoteDataSource;

  final MentorRemoteDataSource _remote;

  Future<ApiResult<T>> _guard<T>(Future<T> Function() call) async {
    try {
      return ApiSuccess(await call());
    } on DioException catch (e) {
      return ApiFailure(ApiErrorMapper.fromDioException(e));
    } catch (e) {
      return ApiFailure(ApiError(code: 'INTERNAL_ERROR', message: e.toString()));
    }
  }

  HermesRemoteDataSource get _hermesRemote {
    final remote = _remote;
    if (remote is HermesRemoteDataSource) {
      return remote;
    }
    throw UnsupportedError(
      'Configured MentorRemoteDataSource does not implement HermesRemoteDataSource',
    );
  }

  @override
  Future<ApiResult<List<MentorTopicDto>>> getTopics({String? exam}) =>
      _guard(() => _remote.getTopics(exam: exam));

  @override
  Future<ApiResult<MentorProgressDto>> getProgress() =>
      _guard(_remote.getProgress);

  @override
  Future<ApiResult<MentorChatResponseDto>> sendChat(
    MentorChatRequest request,
  ) =>
      _guard(() => _remote.sendChat(request));

  @override
  Future<ApiResult<MentorQuizResultDto>> submitQuizAttempt(
    MentorQuizAttemptRequest request,
  ) =>
      _guard(() => _remote.submitQuizAttempt(request));

  @override
  Future<ApiResult<MasteryQuizIssueResponseDto>> issueMasteryQuiz({
    required String microTopicId,
    int count = 5,
  }) =>
      _guard(
        () => _remote.issueMasteryQuiz(microTopicId: microTopicId, count: count),
      );

  @override
  Future<ApiResult<MasteryQuizSubmitResponseDto>> submitMasteryQuiz({
    required String attemptId,
    required Map<String, String?> answers,
  }) =>
      _guard(
        () => _remote.submitMasteryQuiz(attemptId: attemptId, answers: answers),
      );

  @override
  Future<ApiResult<List<MentorSession>>> listSessions() => _guard(() async {
        final dtos = await _hermesRemote.listSessions();
        return dtos.map(MentorSession.fromDto).toList(growable: false);
      });

  @override
  Future<ApiResult<List<ChatMessage>>> getSessionMessages(String sessionId) =>
      _guard(() async {
        final dtos = await _hermesRemote.getSessionMessages(sessionId);
        return dtos
            .map(
              (dto) => ChatMessage(
                id: dto.messageId.isNotEmpty
                    ? dto.messageId
                    : '${dto.sessionId}_${dto.createdAt}',
                role: ChatMessageRole.fromRaw(dto.role),
                text: dto.content,
                createdAt: DateTime.tryParse(dto.createdAt) ?? DateTime.now(),
                metadata: dto.metadata,
              ),
            )
            .toList(growable: false);
      });

  @override
  Future<ApiResult<void>> endSession(String sessionId) =>
      _guard(() => _hermesRemote.endSession(sessionId));

  @override
  Future<ApiResult<HermesDailySummary>> getTodaySummary() => _guard(() async {
        final dto = await _hermesRemote.getTodaySummary();
        return HermesDailySummary.fromDto(dto);
      });
}
