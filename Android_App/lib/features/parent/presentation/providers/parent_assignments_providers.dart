import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/network/api_error.dart';
import '../../../../core/network/api_error_mapper.dart';
import '../../../../core/network/api_result.dart';
import '../../../../core/network/dio_provider.dart';
import '../../data/datasources/parent_assignments_remote_data_source.dart';

/// Repository for parent homework assignments (Phase 17).
abstract interface class ParentAssignmentsRepository {
  Future<ApiResult<AssignmentCreatedDto>> createAssignment({
    required String title,
    required String subjectId,
    required List<String> questionIds,
    required String dueDate,
    required int timeLimitMinutes,
  });
  Future<ApiResult<ClassroomAnalyticsDto>> getAnalysis(String code);
}

class ParentAssignmentsRepositoryImpl implements ParentAssignmentsRepository {
  ParentAssignmentsRepositoryImpl({required ParentAssignmentsRemoteDataSource remoteDataSource})
      : _remote = remoteDataSource;

  final ParentAssignmentsRemoteDataSource _remote;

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
  Future<ApiResult<AssignmentCreatedDto>> createAssignment({
    required String title,
    required String subjectId,
    required List<String> questionIds,
    required String dueDate,
    required int timeLimitMinutes,
  }) =>
      _guard(() => _remote.createAssignment(
            title: title,
            subjectId: subjectId,
            questionIds: questionIds,
            dueDate: dueDate,
            timeLimitMinutes: timeLimitMinutes,
          ));

  @override
  Future<ApiResult<ClassroomAnalyticsDto>> getAnalysis(String code) =>
      _guard(() => _remote.getAnalysis(code));
}

/// Provider for [ParentAssignmentsRemoteDataSource].
final parentAssignmentsRemoteDataSourceProvider =
    Provider<ParentAssignmentsRemoteDataSource>((ref) {
  final dio = ref.watch(dioProvider);
  return ParentAssignmentsRemoteDataSourceImpl(dio: dio);
});

/// Provider for [ParentAssignmentsRepository].
final parentAssignmentsRepositoryProvider =
    Provider<ParentAssignmentsRepository>((ref) {
  final remote = ref.watch(parentAssignmentsRemoteDataSourceProvider);
  return ParentAssignmentsRepositoryImpl(remoteDataSource: remote);
});
