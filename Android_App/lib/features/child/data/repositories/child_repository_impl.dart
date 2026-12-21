import 'package:dio/dio.dart';
import '../../../../core/network/api_error.dart';
import '../../../../core/network/api_error_mapper.dart';
import '../../../../core/network/api_result.dart';
import '../../domain/models/child_profile.dart';
import '../../domain/repositories/child_repository.dart';
import '../datasources/child_remote_data_source.dart';
import '../dto/child_dtos.dart';

/// Concrete [ChildRepository] backed by [ChildRemoteDataSource].
class ChildRepositoryImpl implements ChildRepository {
  const ChildRepositoryImpl({required ChildRemoteDataSource remoteDataSource})
      : _remote = remoteDataSource;

  final ChildRemoteDataSource _remote;

  ChildProfile _mapDto(ChildProfileDto dto) {
    return ChildProfile(
      childId: dto.childId,
      parentId: dto.parentId,
      name: dto.name,
      age: dto.age,
      grade: dto.grade,
      currentLevel: dto.currentLevel,
      exam: dto.targetExam,
      username: dto.username,
      email: dto.email,
      createdAt:
          dto.createdAt != null ? DateTime.tryParse(dto.createdAt!) : null,
      updatedAt:
          dto.updatedAt != null ? DateTime.tryParse(dto.updatedAt!) : null,
    );
  }

  Future<ApiResult<T>> _guard<T>(Future<T> Function() run) async {
    try {
      return ApiSuccess<T>(await run());
    } on DioException catch (e) {
      return ApiFailure<T>(ApiErrorMapper.mapDioException(e));
    } catch (e) {
      return ApiFailure<T>(
        ApiError(
          code: 'UNKNOWN_ERROR',
          message: e.toString(),
          type: ApiErrorType.unknown,
        ),
      );
    }
  }

  @override
  Future<ApiResult<List<ChildProfile>>> listChildren({
    required String parentId,
  }) =>
      _guard(() async {
        final items = await _remote.listChildren(parentId: parentId);
        return items.map(_mapDto).toList();
      });

  @override
  Future<ApiResult<CreateChildResult>> createChild({
    required String parentId,
    required String name,
    required int age,
    required ChildGradeOption grade,
    required ChildLevelOption level,
    required ChildExamOption exam,
    required String email,
    required String password,
  }) async {
    try {
      final dto = await _remote.createChild(
        parentId: parentId,
        request: StudentAccountCreateDto(
          name: name.trim(),
          grade: grade.value,
          targetExam: exam.wireValue,
          email: email.trim().toLowerCase(),
          password: password,
          age: age,
          currentLevel: level.wireValue,
        ),
      );

      // GAP-030 invariant: backend must return a valid child_id before proceeding.
      if (dto.childId.trim().isEmpty) {
        return const ApiFailure<CreateChildResult>(
          ApiError(
            code: 'INVALID_CHILD_RESPONSE',
            message: 'Child creation succeeded without a valid child ID.',
            type: ApiErrorType.decode,
          ),
        );
      }

      return ApiSuccess<CreateChildResult>(
        CreateChildResult(
          profile: _mapDto(dto),
          username: dto.username.isNotEmpty
              ? dto.username
              : (dto.email ?? email.trim().toLowerCase()),
          temporaryPassword: password,
        ),
      );
    } on DioException catch (e) {
      return ApiFailure<CreateChildResult>(ApiErrorMapper.mapDioException(e));
    } catch (e) {
      return ApiFailure<CreateChildResult>(
        ApiError(
          code: 'UNKNOWN_ERROR',
          message: e.toString(),
          type: ApiErrorType.unknown,
        ),
      );
    }
  }

  @override
  Future<ApiResult<ChildProfile>> updateChild({
    required String parentId,
    required String childId,
    String? name,
    int? age,
    ChildGradeOption? grade,
    ChildLevelOption? level,
    String? username,
    String? password,
  }) =>
      _guard(() async {
        final dto = await _remote.updateChild(
          parentId: parentId,
          childId: childId,
          update: UpdateChildDto(
            name: name?.trim(),
            age: age,
            grade: grade?.value,
            currentLevel: level?.wireValue,
            username: username?.trim(),
            password: password,
          ),
        );
        return _mapDto(dto);
      });

  @override
  Future<ApiResult<String>> deleteChild({
    required String parentId,
    required String childId,
  }) =>
      _guard(() async {
        final res = await _remote.deleteChild(
          parentId: parentId,
          childId: childId,
        );
        return res.message;
      });

  @override
  Future<ApiResult<String>> unlinkChild({
    required String parentId,
    required String childId,
  }) =>
      _guard(() async {
        final res = await _remote.unlinkChild(
          parentId: parentId,
          childId: childId,
        );
        return res.message;
      });

  @override
  Future<ApiResult<LinkOtpChallenge>> requestLinkOtp({
    required String parentId,
    required String studentEmail,
  }) =>
      _guard(() async {
        final res = await _remote.requestLinkOtp(
          parentId: parentId,
          studentEmail: studentEmail.trim().toLowerCase(),
        );
        return LinkOtpChallenge(
          message: res.message,
          studentEmail: res.studentEmail,
          expiresInMinutes: res.expiresInMinutes,
          deliveryStatus: res.deliveryStatus,
        );
      });

  @override
  Future<ApiResult<LinkChildOutcome>> verifyLinkOtp({
    required String parentId,
    required String studentEmail,
    required String otp,
  }) =>
      _guard(() async {
        final res = await _remote.verifyLinkOtp(
          parentId: parentId,
          studentEmail: studentEmail.trim().toLowerCase(),
          otp: otp.trim(),
        );
        return LinkChildOutcome(
          message: res.message,
          childId: res.childId,
          name: res.name,
          email: res.email,
        );
      });

  @override
  Future<ApiResult<void>> resetCredentials({
    required String parentId,
    required String childId,
  }) async {
    try {
      await _remote.resetCredentials(parentId: parentId, childId: childId);
      return const ApiSuccess<void>(null);
    } on DioException catch (e) {
      final mapped = ApiErrorMapper.mapDioException(e);
      if (mapped.httpStatus == 404 ||
          mapped.httpStatus == 405 ||
          mapped.httpStatus == 501) {
        return ApiFailure<void>(
          ApiError(
            code: 'UNSUPPORTED_BY_BACKEND',
            message:
                'Parent-initiated credential reset is not available yet.',
            httpStatus: mapped.httpStatus,
            type: mapped.type,
            requestId: mapped.requestId,
          ),
        );
      }
      return ApiFailure<void>(mapped);
    } catch (e) {
      return ApiFailure<void>(
        ApiError(
          code: 'UNKNOWN_ERROR',
          message: e.toString(),
          type: ApiErrorType.unknown,
        ),
      );
    }
  }
}
