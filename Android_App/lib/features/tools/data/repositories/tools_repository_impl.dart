import 'dart:io';

import 'package:dio/dio.dart';
import '../../../../core/network/api_error.dart';
import '../../../../core/network/api_error_mapper.dart';
import '../../../../core/network/api_result.dart';
import '../../data/datasources/tools_remote_data_source.dart';
import '../../data/dtos/tools_dtos.dart';
import '../../domain/repositories/tools_repository.dart';

class ToolsRepositoryImpl implements ToolsRepository {
  ToolsRepositoryImpl({required ToolsRemoteDataSource remoteDataSource})
      : _remote = remoteDataSource;

  final ToolsRemoteDataSource _remote;

  Future<ApiResult<T>> _guard<T>(Future<T> Function() call) async {
    try {
      return ApiSuccess(await call());
    } on DioException catch (e) {
      return ApiFailure(ApiErrorMapper.fromDioException(e));
    } catch (e) {
      return ApiFailure(ApiError(code: 'INTERNAL_ERROR', message: e.toString()));
    }
  }

  @override
  Future<ApiResult<OmrResultDto>> evaluateOmr({
    File? omrImage,
    required String templateId,
    String? scannedAnswersJson,
  }) =>
      _guard(() => _remote.evaluateOmr(
            omrImage: omrImage,
            templateId: templateId,
            scannedAnswersJson: scannedAnswersJson,
          ));

  @override
  Future<ApiResult<RankPredictionDto>> predictRank({
    required String exam,
    required double rawMarks,
    required double maxMarks,
    required String category,
    String shiftDifficulty = 'moderate',
  }) =>
      _guard(() => _remote.predictRank(
            exam: exam,
            rawMarks: rawMarks,
            maxMarks: maxMarks,
            category: category,
            shiftDifficulty: shiftDifficulty,
          ));

  @override
  Future<ApiResult<List<CollegeCutoffDto>>> getCutoffs({
    String? exam,
    String category = 'General',
    int? studentAir,
  }) =>
      _guard(() => _remote.getCutoffs(
            exam: exam,
            category: category,
            studentAir: studentAir,
          ));
}
