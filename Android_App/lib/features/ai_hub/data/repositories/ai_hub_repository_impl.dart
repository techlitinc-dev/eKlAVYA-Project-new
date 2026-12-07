import 'dart:io';

import 'package:dio/dio.dart';
import '../../../../core/network/api_error.dart';
import '../../../../core/network/api_error_mapper.dart';
import '../../../../core/network/api_result.dart';
import '../../../../core/network/sse_client.dart';
import '../../data/datasources/ai_hub_remote_data_source.dart';
import '../../data/dtos/ai_hub_dtos.dart';
import '../../domain/repositories/ai_hub_repository.dart';

class AiHubRepositoryImpl implements AiHubRepository {
  AiHubRepositoryImpl({required AiHubRemoteDataSource remoteDataSource})
      : _remote = remoteDataSource;

  final AiHubRemoteDataSource _remote;

  @override
  Future<ApiResult<OcrResultDto>> extractOcr({
    required File imageFile,
    String? textHint,
    String language = 'en',
  }) async {
    try {
      return ApiSuccess(await _remote.extractOcr(
        imageFile: imageFile,
        textHint: textHint,
        language: language,
      ));
    } on DioException catch (e) {
      return ApiFailure(ApiErrorMapper.fromDioException(e));
    } catch (e) {
      return ApiFailure(ApiError(code: 'INTERNAL_ERROR', message: e.toString()));
    }
  }

  @override
  Stream<SseEvent> streamExplanation({
    required String query,
    required String subject,
    String exam = 'jee_main',
    String language = 'en',
    String mode = 'step_by_step',
  }) =>
      _remote.streamExplanation(
        query: query,
        subject: subject,
        exam: exam,
        language: language,
        mode: mode,
      );
}
