import 'package:dio/dio.dart';
import '../../../../core/network/api_error.dart';
import '../../../../core/network/api_error_mapper.dart';
import '../../../../core/network/api_result.dart';
import '../../domain/repositories/parent_repository.dart';
import '../datasources/parent_remote_data_source.dart';
import '../dto/parent_dtos.dart';

/// Concrete implementation of [ParentRepository] mapping DioExceptions to [ApiResult].
class ParentRepositoryImpl implements ParentRepository {
  ParentRepositoryImpl({required ParentRemoteDataSource remoteDataSource})
      : _remote = remoteDataSource;

  final ParentRemoteDataSource _remote;

  @override
  Future<ApiResult<AuthResponse>> registerSimple(SimpleRegisterRequest request) async {
    try {
      final res = await _remote.registerSimple(request);
      return ApiSuccess(res);
    } on DioException catch (e) {
      return ApiFailure(ApiErrorMapper.fromDioException(e));
    } catch (e) {
      return ApiFailure(
        ApiError(
          code: 'INTERNAL_ERROR',
          message: e.toString(),
          httpStatus: 500,
          type: ApiErrorType.unknown,
        ),
      );
    }
  }

  @override
  Future<ApiResult<AuthResponse>> registerWithEmail(EmailRegisterRequest request) async {
    try {
      final res = await _remote.registerWithEmail(request);
      return ApiSuccess(res);
    } on DioException catch (e) {
      return ApiFailure(ApiErrorMapper.fromDioException(e));
    } catch (e) {
      return ApiFailure(
        ApiError(
          code: 'INTERNAL_ERROR',
          message: e.toString(),
          httpStatus: 500,
          type: ApiErrorType.unknown,
        ),
      );
    }
  }

  @override
  Future<ApiResult<AuthResponse>> registerWithPhone(PhoneRegisterRequest request) async {
    try {
      final res = await _remote.registerWithPhone(request);
      return ApiSuccess(res);
    } on DioException catch (e) {
      return ApiFailure(ApiErrorMapper.fromDioException(e));
    } catch (e) {
      return ApiFailure(
        ApiError(
          code: 'INTERNAL_ERROR',
          message: e.toString(),
          httpStatus: 500,
          type: ApiErrorType.unknown,
        ),
      );
    }
  }

  @override
  Future<ApiResult<AuthResponse>> registerWithGoogle(GoogleRegisterRequest request) async {
    try {
      final res = await _remote.registerWithGoogle(request);
      return ApiSuccess(res);
    } on DioException catch (e) {
      return ApiFailure(ApiErrorMapper.fromDioException(e));
    } catch (e) {
      return ApiFailure(
        ApiError(
          code: 'INTERNAL_ERROR',
          message: e.toString(),
          httpStatus: 500,
          type: ApiErrorType.unknown,
        ),
      );
    }
  }

  @override
  Future<ApiResult<EmailVerificationSendResponse>> sendEmailCode(String email) async {
    try {
      final res = await _remote.sendEmailCode(EmailVerificationSendRequest(email: email));
      return ApiSuccess(res);
    } on DioException catch (e) {
      return ApiFailure(ApiErrorMapper.fromDioException(e));
    } catch (e) {
      return ApiFailure(
        ApiError(
          code: 'INTERNAL_ERROR',
          message: e.toString(),
          httpStatus: 500,
          type: ApiErrorType.unknown,
        ),
      );
    }
  }

  @override
  Future<ApiResult<VerificationResponse>> confirmEmailCode(String email, String code) async {
    try {
      final res = await _remote.confirmEmailCode(
        EmailVerificationConfirmRequest(email: email, code: code),
      );
      return ApiSuccess(res);
    } on DioException catch (e) {
      return ApiFailure(ApiErrorMapper.fromDioException(e));
    } catch (e) {
      return ApiFailure(
        ApiError(
          code: 'INTERNAL_ERROR',
          message: e.toString(),
          httpStatus: 500,
          type: ApiErrorType.unknown,
        ),
      );
    }
  }

  @override
  Future<ApiResult<PhoneOtpSendResponse>> sendPhoneOtp(String phone) async {
    try {
      final res = await _remote.sendPhoneOtp(PhoneOtpSendRequest(phone: phone));
      return ApiSuccess(res);
    } on DioException catch (e) {
      return ApiFailure(ApiErrorMapper.fromDioException(e));
    } catch (e) {
      return ApiFailure(
        ApiError(
          code: 'INTERNAL_ERROR',
          message: e.toString(),
          httpStatus: 500,
          type: ApiErrorType.unknown,
        ),
      );
    }
  }

  @override
  Future<ApiResult<VerificationResponse>> confirmPhoneOtp(String phone, String otp) async {
    try {
      final res = await _remote.confirmPhoneOtp(
        PhoneOtpConfirmRequest(phone: phone, otp: otp),
      );
      return ApiSuccess(res);
    } on DioException catch (e) {
      return ApiFailure(ApiErrorMapper.fromDioException(e));
    } catch (e) {
      return ApiFailure(
        ApiError(
          code: 'INTERNAL_ERROR',
          message: e.toString(),
          httpStatus: 500,
          type: ApiErrorType.unknown,
        ),
      );
    }
  }

  @override
  Future<ApiResult<ChildDashboard>> getDashboard(String childId) async {
    try {
      final res = await _remote.getDashboard(childId);
      return ApiSuccess(res);
    } on DioException catch (e) {
      return ApiFailure(ApiErrorMapper.fromDioException(e));
    } catch (e) {
      return ApiFailure(
        ApiError(
          code: 'INTERNAL_ERROR',
          message: e.toString(),
          httpStatus: 500,
          type: ApiErrorType.unknown,
        ),
      );
    }
  }

  @override
  Future<ApiResult<WeeklyReport>> getWeeklyReport(String childId, {String? weekStart}) async {
    try {
      final res = await _remote.getWeeklyReport(childId, weekStart: weekStart);
      return ApiSuccess(res);
    } on DioException catch (e) {
      return ApiFailure(ApiErrorMapper.fromDioException(e));
    } catch (e) {
      return ApiFailure(
        ApiError(
          code: 'INTERNAL_ERROR',
          message: e.toString(),
          httpStatus: 500,
          type: ApiErrorType.unknown,
        ),
      );
    }
  }

  @override
  Future<ApiResult<List<Goal>>> getGoals(String childId) async {
    try {
      final res = await _remote.getGoals(childId);
      return ApiSuccess(res);
    } on DioException catch (e) {
      return ApiFailure(ApiErrorMapper.fromDioException(e));
    } catch (e) {
      return ApiFailure(
        ApiError(
          code: 'INTERNAL_ERROR',
          message: e.toString(),
          httpStatus: 500,
          type: ApiErrorType.unknown,
        ),
      );
    }
  }

  @override
  Future<ApiResult<Goal>> createGoal(String childId, GoalRequest request) async {
    try {
      final res = await _remote.createGoal(childId, request);
      return ApiSuccess(res);
    } on DioException catch (e) {
      return ApiFailure(ApiErrorMapper.fromDioException(e));
    } catch (e) {
      return ApiFailure(
        ApiError(
          code: 'INTERNAL_ERROR',
          message: e.toString(),
          httpStatus: 500,
          type: ApiErrorType.unknown,
        ),
      );
    }
  }

  @override
  Future<ApiResult<Goal>> updateGoal(
      String childId, String goalId, GoalUpdateRequest request) async {
    try {
      final res = await _remote.updateGoal(childId, goalId, request);
      return ApiSuccess(res);
    } on DioException catch (e) {
      return ApiFailure(ApiErrorMapper.fromDioException(e));
    } catch (e) {
      return ApiFailure(
        ApiError(
          code: 'INTERNAL_ERROR',
          message: e.toString(),
          httpStatus: 500,
          type: ApiErrorType.unknown,
        ),
      );
    }
  }

  @override
  Future<ApiResult<NotificationSettings>> getNotificationSettings(String parentId) async {
    try {
      final res = await _remote.getNotificationSettings(parentId);
      return ApiSuccess(res);
    } on DioException catch (e) {
      return ApiFailure(ApiErrorMapper.fromDioException(e));
    } catch (e) {
      return ApiFailure(
        ApiError(
          code: 'INTERNAL_ERROR',
          message: e.toString(),
          httpStatus: 500,
          type: ApiErrorType.unknown,
        ),
      );
    }
  }

  @override
  Future<ApiResult<NotificationSettings>> updateNotificationSettings(
      NotificationSettings settings) async {
    try {
      final res = await _remote.updateNotificationSettings(settings);
      return ApiSuccess(res);
    } on DioException catch (e) {
      return ApiFailure(ApiErrorMapper.fromDioException(e));
    } catch (e) {
      return ApiFailure(
        ApiError(
          code: 'INTERNAL_ERROR',
          message: e.toString(),
          httpStatus: 500,
          type: ApiErrorType.unknown,
        ),
      );
    }
  }

  @override
  Future<ApiResult<List<Map<String, dynamic>>>> getStudentAnalytics(String studentId) async {
    try {
      final res = await _remote.getStudentAnalytics(studentId);
      return ApiSuccess(res);
    } on DioException catch (e) {
      return ApiFailure(ApiErrorMapper.fromDioException(e));
    } catch (e) {
      return ApiFailure(
        ApiError(
          code: 'INTERNAL_ERROR',
          message: e.toString(),
          httpStatus: 500,
          type: ApiErrorType.unknown,
        ),
      );
    }
  }

  @override
  Future<ApiResult<List<Map<String, dynamic>>>> getChildren(String parentId) async {
    try {
      final res = await _remote.getChildren(parentId);
      return ApiSuccess(res);
    } on DioException catch (e) {
      return ApiFailure(ApiErrorMapper.fromDioException(e));
    } catch (e) {
      return ApiFailure(
        ApiError(
          code: 'INTERNAL_ERROR',
          message: e.toString(),
          httpStatus: 500,
          type: ApiErrorType.unknown,
        ),
      );
    }
  }

  @override
  Future<ApiResult<Map<String, dynamic>>> createStudentAccount(
      String parentId, Map<String, dynamic> data) async {
    try {
      final res = await _remote.createStudentAccount(parentId, data);
      return ApiSuccess(res);
    } on DioException catch (e) {
      return ApiFailure(ApiErrorMapper.fromDioException(e));
    } catch (e) {
      return ApiFailure(
        ApiError(
          code: 'INTERNAL_ERROR',
          message: e.toString(),
          httpStatus: 500,
          type: ApiErrorType.unknown,
        ),
      );
    }
  }

  @override
  Future<ApiResult<Map<String, dynamic>>> requestStudentLinkOtp(
      String parentId, String studentEmail) async {
    try {
      final res = await _remote.requestStudentLinkOtp(parentId, studentEmail);
      return ApiSuccess(res);
    } on DioException catch (e) {
      return ApiFailure(ApiErrorMapper.fromDioException(e));
    } catch (e) {
      return ApiFailure(
        ApiError(
          code: 'INTERNAL_ERROR',
          message: e.toString(),
          httpStatus: 500,
          type: ApiErrorType.unknown,
        ),
      );
    }
  }

  @override
  Future<ApiResult<Map<String, dynamic>>> verifyStudentLinkOtp(
      String parentId, String studentEmail, String otp) async {
    try {
      final res = await _remote.verifyStudentLinkOtp(parentId, studentEmail, otp);
      return ApiSuccess(res);
    } on DioException catch (e) {
      return ApiFailure(ApiErrorMapper.fromDioException(e));
    } catch (e) {
      return ApiFailure(
        ApiError(
          code: 'INTERNAL_ERROR',
          message: e.toString(),
          httpStatus: 500,
          type: ApiErrorType.unknown,
        ),
      );
    }
  }

  @override
  Future<ApiResult<Map<String, dynamic>>> unlinkChild(
      String parentId, String childId) async {
    try {
      final res = await _remote.unlinkChild(parentId, childId);
      return ApiSuccess(res);
    } on DioException catch (e) {
      return ApiFailure(ApiErrorMapper.fromDioException(e));
    } catch (e) {
      return ApiFailure(
        ApiError(
          code: 'INTERNAL_ERROR',
          message: e.toString(),
          httpStatus: 500,
          type: ApiErrorType.unknown,
        ),
      );
    }
  }
}

