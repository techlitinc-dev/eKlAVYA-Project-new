import 'package:dio/dio.dart';

import '../../../../core/network/api_error.dart';
import '../../../../core/network/api_error_mapper.dart';
import '../../../../core/network/api_result.dart';
import '../../../../core/session/session_manager.dart';
import '../../../../core/session/session_scope.dart';
import '../../domain/models/schedule_models.dart';
import '../../domain/repositories/schedule_repository.dart';
import '../datasources/schedule_local_data_source.dart';
import '../datasources/schedule_remote_data_source.dart';
import '../dto/schedule_dtos.dart';

/// Concrete repository implementation for schedule operations with strict role scoping
/// (Phase 11 text.md §1 & §2).
class ScheduleRepositoryImpl implements ParentScheduleRepository, ChildScheduleRepository {
  const ScheduleRepositoryImpl({
    required ScheduleRemoteDataSource remoteDataSource,
    required ScheduleLocalDataSource localDataSource,
    required SessionManager sessionManager,
  })  : _remote = remoteDataSource,
        _local = localDataSource,
        _sessionManager = sessionManager;

  final ScheduleRemoteDataSource _remote;
  final ScheduleLocalDataSource _local;
  final SessionManager _sessionManager;

  Future<String?> _getTokenForActiveOrRole([Role? role]) async {
    try {
      if (role != null) {
        return await _sessionManager.requireToken(role);
      }
      final currentScope = _sessionManager.currentScope;
      if (currentScope != null) {
        return await _sessionManager.requireToken(currentScope);
      }
      return _sessionManager.currentSession?.token;
    } catch (_) {
      return null;
    }
  }

  // ==================== Parent Operations ====================

  @override
  Future<ApiResult<Schedule>> generateSchedule(ScheduleRequest request) async {
    try {
      final token = await _sessionManager.requireToken(Role.parent);
      final schedule = await _remote.generateSchedule(request, authToken: token);
      await _local.saveLastSchedule(schedule.studentId, schedule);
      return ApiSuccess(schedule);
    } on NoSessionException catch (e) {
      return ApiFailure(
        ApiError(
          code: 'UNAUTHORIZED',
          message: e.message,
          httpStatus: 401,
          type: ApiErrorType.authentication,
        ),
      );
    } on DioException catch (e) {
      return ApiFailure(ApiErrorMapper.fromDioException(e));
    } catch (e) {
      return ApiFailure(
        ApiError(
          code: 'GENERATE_FAILED',
          message: 'Failed to generate schedule: $e',
          httpStatus: 500,
          type: ApiErrorType.server,
        ),
      );
    }
  }

  @override
  Future<ApiResult<Schedule>> regenerateSchedule(
    String scheduleId,
    int currentDay, {
    String? reason,
  }) async {
    try {
      final token = await _sessionManager.requireToken(Role.parent);
      final request = RegenerateRequest(currentDay: currentDay, reason: reason);
      final schedule = await _remote.regenerateSchedule(
        scheduleId,
        request,
        authToken: token,
      );
      await _local.saveLastSchedule(schedule.studentId, schedule);
      return ApiSuccess(schedule);
    } on NoSessionException catch (e) {
      return ApiFailure(
        ApiError(
          code: 'UNAUTHORIZED',
          message: e.message,
          httpStatus: 401,
          type: ApiErrorType.authentication,
        ),
      );
    } on DioException catch (e) {
      return ApiFailure(ApiErrorMapper.fromDioException(e));
    } catch (e) {
      return ApiFailure(
        ApiError(
          code: 'REGENERATE_FAILED',
          message: 'Failed to regenerate schedule: $e',
          httpStatus: 500,
          type: ApiErrorType.server,
        ),
      );
    }
  }

  @override
  Future<ApiResult<Schedule>> updateSchedule(
    String scheduleId,
    Map<String, dynamic> updates,
  ) async {
    try {
      final token = await _sessionManager.requireToken(Role.parent);
      final request = UpdateScheduleRequest(updates: updates);
      final schedule = await _remote.updateSchedule(
        scheduleId,
        request,
        authToken: token,
      );
      await _local.saveLastSchedule(schedule.studentId, schedule);
      return ApiSuccess(schedule);
    } on NoSessionException catch (e) {
      return ApiFailure(
        ApiError(
          code: 'UNAUTHORIZED',
          message: e.message,
          httpStatus: 401,
          type: ApiErrorType.authentication,
        ),
      );
    } on DioException catch (e) {
      return ApiFailure(ApiErrorMapper.fromDioException(e));
    } catch (e) {
      return ApiFailure(
        ApiError(
          code: 'UPDATE_FAILED',
          message: 'Failed to update schedule: $e',
          httpStatus: 500,
          type: ApiErrorType.server,
        ),
      );
    }
  }

  // ==================== Child Operations ====================

  @override
  Future<ApiResult<ProgressUpdate>> updateProgress(ProgressUpdate update) async {
    try {
      final token = await _sessionManager.requireToken(Role.child);
      final result = await _remote.updateProgress(update, authToken: token);
      return ApiSuccess(result);
    } on NoSessionException catch (e) {
      return ApiFailure(
        ApiError(
          code: 'UNAUTHORIZED',
          message: e.message,
          httpStatus: 401,
          type: ApiErrorType.authentication,
        ),
      );
    } on DioException catch (e) {
      return ApiFailure(ApiErrorMapper.fromDioException(e));
    } catch (e) {
      return ApiFailure(
        ApiError(
          code: 'PROGRESS_UPDATE_FAILED',
          message: 'Failed to submit progress: $e',
          httpStatus: 500,
          type: ApiErrorType.server,
        ),
      );
    }
  }

  @override
  Future<ApiResult<void>> trackStudyMaterialProgress({
    required String studentId,
    required String materialId,
    required String action,
    int timeSpentMin = 0,
  }) async {
    try {
      final token = await _sessionManager.requireToken(Role.child);
      await _remote.trackStudyMaterialProgress(
        studentId: studentId,
        materialId: materialId,
        action: action,
        timeSpentMin: timeSpentMin,
        authToken: token,
      );
      return const ApiSuccess<void>(null);
    } on NoSessionException catch (e) {
      return ApiFailure(
        ApiError(
          code: 'UNAUTHORIZED',
          message: e.message,
          httpStatus: 401,
          type: ApiErrorType.authentication,
        ),
      );
    } on DioException catch (e) {
      return ApiFailure(ApiErrorMapper.fromDioException(e));
    } catch (e) {
      return ApiFailure(
        ApiError(
          code: 'MATERIAL_PROGRESS_FAILED',
          message: 'Failed to update material progress: $e',
          httpStatus: 500,
          type: ApiErrorType.server,
        ),
      );
    }
  }

  @override
  Future<ApiResult<MaterialPracticeGrade>> submitStudyMaterialPractice({
    required String setId,
    required Map<String, String> answers,
  }) async {
    try {
      final token = await _sessionManager.requireToken(Role.child);
      final grade = await _remote.submitStudyMaterialPractice(
        setId: setId,
        answers: answers,
        authToken: token,
      );
      return ApiSuccess(grade);
    } on NoSessionException catch (e) {
      return ApiFailure(
        ApiError(
          code: 'UNAUTHORIZED',
          message: e.message,
          httpStatus: 401,
          type: ApiErrorType.authentication,
        ),
      );
    } on DioException catch (e) {
      return ApiFailure(ApiErrorMapper.fromDioException(e));
    } catch (e) {
      return ApiFailure(
        ApiError(
          code: 'PRACTICE_SUBMIT_FAILED',
          message: 'Failed to submit practice set: $e',
          httpStatus: 500,
          type: ApiErrorType.server,
        ),
      );
    }
  }

  @override
  Future<ApiResult<void>> markRevisionComplete({
    required String studentId,
    required String topicId,
  }) async {
    try {
      final token = await _sessionManager.requireToken(Role.child);
      await _remote.markRevisionComplete(
        studentId: studentId,
        topicId: topicId,
        authToken: token,
      );
      return const ApiSuccess<void>(null);
    } on NoSessionException catch (e) {
      return ApiFailure(
        ApiError(
          code: 'UNAUTHORIZED',
          message: e.message,
          httpStatus: 401,
          type: ApiErrorType.authentication,
        ),
      );
    } on DioException catch (e) {
      return ApiFailure(ApiErrorMapper.fromDioException(e));
    } catch (e) {
      return ApiFailure(
        ApiError(
          code: 'REVISION_COMPLETE_FAILED',
          message: 'Failed to mark revision complete: $e',
          httpStatus: 500,
          type: ApiErrorType.server,
        ),
      );
    }
  }

  // ==================== Shared Operations ====================

  @override
  Future<ApiResult<Schedule>> getSchedule(String scheduleId) async {
    try {
      final token = await _getTokenForActiveOrRole();
      final schedule = await _remote.getSchedule(scheduleId, authToken: token);
      return ApiSuccess(schedule);
    } on DioException catch (e) {
      return ApiFailure(ApiErrorMapper.fromDioException(e));
    } catch (e) {
      return ApiFailure(
        ApiError(
          code: 'FETCH_FAILED',
          message: 'Failed to fetch schedule: $e',
          httpStatus: 500,
          type: ApiErrorType.server,
        ),
      );
    }
  }

  @override
  Future<ApiResult<Schedule?>> getActiveSchedule(String studentId) async {
    try {
      final token = await _getTokenForActiveOrRole();
      final schedule = await _remote.getActiveSchedule(
        studentId,
        statusFilter: 'active',
        authToken: token,
      );
      if (schedule != null) {
        await _local.saveLastSchedule(studentId, schedule);
      }
      return ApiSuccess(schedule);
    } on DioException catch (e) {
      return ApiFailure(ApiErrorMapper.fromDioException(e));
    } catch (e) {
      return ApiFailure(
        ApiError(
          code: 'FETCH_FAILED',
          message: 'Failed to fetch active schedule: $e',
          httpStatus: 500,
          type: ApiErrorType.server,
        ),
      );
    }
  }

  @override
  Future<ApiResult<List<Schedule>>> getStudentHistory(
    String studentId, {
    int limit = 10,
  }) async {
    try {
      final token = await _getTokenForActiveOrRole(Role.parent);
      final history = await _remote.getStudentHistory(
        studentId,
        limit: limit,
        authToken: token,
      );
      return ApiSuccess(history);
    } on DioException catch (e) {
      return ApiFailure(ApiErrorMapper.fromDioException(e));
    } catch (e) {
      return ApiFailure(
        ApiError(
          code: 'FETCH_FAILED',
          message: 'Failed to fetch schedule history: $e',
          httpStatus: 500,
          type: ApiErrorType.server,
        ),
      );
    }
  }

  @override
  Future<ApiResult<ProgressSummary>> getProgressSummary(String scheduleId) async {
    try {
      final token = await _getTokenForActiveOrRole();
      final summary = await _remote.getProgressSummary(scheduleId, authToken: token);
      return ApiSuccess(summary);
    } on DioException catch (e) {
      return ApiFailure(ApiErrorMapper.fromDioException(e));
    } catch (e) {
      return ApiFailure(
        ApiError(
          code: 'FETCH_FAILED',
          message: 'Failed to fetch progress summary: $e',
          httpStatus: 500,
          type: ApiErrorType.server,
        ),
      );
    }
  }

  @override
  Future<ApiResult<List<TodayTopicItem>>> getTodayEnrichment(String scheduleId) async {
    try {
      final token = await _getTokenForActiveOrRole();
      final items = await _remote.getTodayEnrichment(scheduleId, authToken: token);
      return ApiSuccess(items);
    } on DioException catch (e) {
      return ApiFailure(ApiErrorMapper.fromDioException(e));
    } catch (e) {
      return ApiFailure(
        ApiError(
          code: 'FETCH_FAILED',
          message: 'Failed to fetch today enrichment: $e',
          httpStatus: 500,
          type: ApiErrorType.server,
        ),
      );
    }
  }

  @override
  Future<ApiResult<ScheduleGenerationStatus>> getGenerationStatus(
    String scheduleOrJobId,
  ) async {
    try {
      final token = await _getTokenForActiveOrRole();
      final status = await _remote.getGenerationStatus(
        scheduleOrJobId,
        authToken: token,
      );
      return ApiSuccess(status);
    } on DioException catch (e) {
      return ApiFailure(ApiErrorMapper.fromDioException(e));
    } catch (e) {
      return ApiFailure(
        ApiError(
          code: 'STATUS_FAILED',
          message: 'Failed to fetch generation status: $e',
          httpStatus: 500,
          type: ApiErrorType.server,
        ),
      );
    }
  }

  @override
  Future<ApiResult<TopicMaterialBundle>> resolveStudyMaterials({
    required String examType,
    required String subject,
    required String topic,
    List<String> subtopics = const [],
    String? studentId,
  }) async {
    try {
      final token = await _getTokenForActiveOrRole();
      final bundle = await _remote.resolveStudyMaterials(
        examType: examType,
        subject: subject,
        topic: topic,
        subtopics: subtopics,
        studentId: studentId,
        authToken: token,
      );
      return ApiSuccess(bundle);
    } on DioException catch (e) {
      return ApiFailure(ApiErrorMapper.fromDioException(e));
    } catch (e) {
      return ApiFailure(
        ApiError(
          code: 'MATERIALS_FAILED',
          message: 'Failed to load study materials: $e',
          httpStatus: 500,
          type: ApiErrorType.server,
        ),
      );
    }
  }

  @override
  Future<ApiResult<List<DueRevisionItem>>> getDueRevisions(
    String studentId,
  ) async {
    try {
      final token = await _getTokenForActiveOrRole();
      final items = await _remote.getDueRevisions(studentId, authToken: token);
      return ApiSuccess(items);
    } on DioException catch (e) {
      return ApiFailure(ApiErrorMapper.fromDioException(e));
    } catch (e) {
      return ApiFailure(
        ApiError(
          code: 'REVISION_DUE_FAILED',
          message: 'Failed to fetch due revisions: $e',
          httpStatus: 500,
          type: ApiErrorType.server,
        ),
      );
    }
  }

  @override
  Future<Schedule?> getCachedSchedule(String studentId) {
    return _local.getLastSchedule(studentId);
  }

  @override
  Future<void> cacheSchedule(String studentId, Schedule schedule) {
    return _local.saveLastSchedule(studentId, schedule);
  }

  @override
  Future<void> clearCachedSchedule(String studentId) {
    return _local.clearLastSchedule(studentId);
  }
}
