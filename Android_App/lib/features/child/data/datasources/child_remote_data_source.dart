import 'package:dio/dio.dart';
import '../dto/child_dtos.dart';

/// Remote data source contract for parent-side child management & OTP linking.
abstract interface class ChildRemoteDataSource {
  /// `GET /api/parent/children?parent_id=...`
  Future<List<ChildProfileDto>> listChildren({required String parentId});

  /// `POST /api/parent/children/create?parent_id=...`
  Future<ChildProfileDto> createChild({
    required String parentId,
    required StudentAccountCreateDto request,
  });

  /// `PUT /api/onboarding/child/{child_id}?parent_id=...`
  Future<ChildProfileDto> updateChild({
    required String parentId,
    required String childId,
    required UpdateChildDto update,
  });

  /// `DELETE /api/onboarding/child/{child_id}?parent_id=...`
  Future<ChildMutationMessageDto> deleteChild({
    required String parentId,
    required String childId,
  });

  /// `POST /api/parent/children/{child_id}/unlink?parent_id=...`
  Future<ChildMutationMessageDto> unlinkChild({
    required String parentId,
    required String childId,
  });

  /// `POST /api/parent/children/link/request-otp?parent_id=...`
  Future<LinkStudentOtpResponseDto> requestLinkOtp({
    required String parentId,
    required String studentEmail,
  });

  /// `POST /api/parent/children/link/verify-otp?parent_id=...`
  Future<LinkStudentVerifyResponseDto> verifyLinkOtp({
    required String parentId,
    required String studentEmail,
    required String otp,
  });

  /// Parent-initiated student credential reset (currently `blocked-by-backend` per GAP/F009).
  Future<void> resetCredentials({
    required String parentId,
    required String childId,
  });
}

/// Concrete [Dio]-backed implementation of [ChildRemoteDataSource].
class ChildRemoteDataSourceImpl implements ChildRemoteDataSource {
  const ChildRemoteDataSourceImpl({required Dio dio}) : _dio = dio;

  final Dio _dio;

  @override
  Future<List<ChildProfileDto>> listChildren({required String parentId}) async {
    final response = await _dio.get<List<dynamic>>(
      '/api/parent/children',
      queryParameters: {'parent_id': parentId},
    );
    final raw = response.data ?? const <dynamic>[];
    return raw
        .whereType<Map<String, dynamic>>()
        .map(ChildProfileDto.fromJson)
        .toList();
  }

  @override
  Future<ChildProfileDto> createChild({
    required String parentId,
    required StudentAccountCreateDto request,
  }) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/api/parent/children/create',
      queryParameters: {'parent_id': parentId},
      data: request.toJson(),
    );
    return ChildProfileDto.fromJson(response.data!);
  }

  @override
  Future<ChildProfileDto> updateChild({
    required String parentId,
    required String childId,
    required UpdateChildDto update,
  }) async {
    final response = await _dio.put<Map<String, dynamic>>(
      '/api/onboarding/child/$childId',
      queryParameters: {'parent_id': parentId},
      data: update.toJson(),
    );
    return ChildProfileDto.fromJson(response.data!);
  }

  @override
  Future<ChildMutationMessageDto> deleteChild({
    required String parentId,
    required String childId,
  }) async {
    final response = await _dio.delete<Map<String, dynamic>>(
      '/api/onboarding/child/$childId',
      queryParameters: {'parent_id': parentId},
    );
    return ChildMutationMessageDto.fromJson(response.data!);
  }

  @override
  Future<ChildMutationMessageDto> unlinkChild({
    required String parentId,
    required String childId,
  }) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/api/parent/children/$childId/unlink',
      queryParameters: {'parent_id': parentId},
    );
    return ChildMutationMessageDto.fromJson(response.data!);
  }

  @override
  Future<LinkStudentOtpResponseDto> requestLinkOtp({
    required String parentId,
    required String studentEmail,
  }) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/api/parent/children/link/request-otp',
      queryParameters: {'parent_id': parentId},
      data: LinkStudentOtpRequestDto(studentEmail: studentEmail).toJson(),
    );
    return LinkStudentOtpResponseDto.fromJson(response.data!);
  }

  @override
  Future<LinkStudentVerifyResponseDto> verifyLinkOtp({
    required String parentId,
    required String studentEmail,
    required String otp,
  }) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/api/parent/children/link/verify-otp',
      queryParameters: {'parent_id': parentId},
      data: LinkStudentVerifyRequestDto(
        studentEmail: studentEmail,
        otp: otp,
      ).toJson(),
    );
    return LinkStudentVerifyResponseDto.fromJson(response.data!);
  }

  @override
  Future<void> resetCredentials({
    required String parentId,
    required String childId,
  }) async {
    await _dio.post<void>(
      '/api/parent/children/$childId/reset-credentials',
      queryParameters: {'parent_id': parentId},
    );
  }
}
