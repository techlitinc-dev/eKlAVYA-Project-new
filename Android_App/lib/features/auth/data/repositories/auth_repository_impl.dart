import 'package:dio/dio.dart';
import '../../../../core/network/api_error.dart';
import '../../../../core/network/api_error_mapper.dart';
import '../../../../core/network/api_result.dart';
import '../../../../core/session/session.dart';
import '../../../../core/session/session_events.dart';
import '../../../../core/session/session_manager.dart';
import '../../../../core/session/session_scope.dart';
import '../../domain/models/auth_user.dart';
import '../../domain/models/verification_result.dart';
import '../../domain/repositories/auth_repository.dart';
import '../datasources/auth_remote_data_source.dart';
import '../dto/auth_dtos.dart';

/// Real [AuthRepository] mapping backend auth responses and errors to [ApiResult].
class AuthRepositoryImpl implements AuthRepository {
  AuthRepositoryImpl({
    required AuthRemoteDataSource remoteDataSource,
    required SessionManager sessionManager,
  })  : _remote = remoteDataSource,
        _sessionManager = sessionManager;

  final AuthRemoteDataSource _remote;
  final SessionManager _sessionManager;

  Future<ApiResult<T>> _guard<T>(Future<ApiResult<T>> Function() action) async {
    try {
      return await action();
    } on DioException catch (e) {
      return ApiFailure(ApiErrorMapper.mapDioException(e));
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
  Future<ApiResult<AuthUser>> registerParentSimple({
    required String name,
    required String email,
    required String password,
    required String repeatPassword,
    required String mobileNumber,
  }) {
    return _guard(() async {
      final res = await _remote.registerSimple(
        SimpleRegisterRequest(
          name: name.trim(),
          emailAddress: email.trim().toLowerCase(),
          password: password,
          repeatPassword: repeatPassword,
          mobileNumber: mobileNumber.trim(),
        ),
      );
      return ApiSuccess(
        AuthUser(
          id: res.parentId,
          role: Role.parent,
          name: name.trim(),
          email: res.email ?? email.trim().toLowerCase(),
          phone: res.phone ?? mobileNumber.trim(),
          verificationRequired: res.verificationRequired,
        ),
      );
    });
  }

  @override
  Future<ApiResult<VerificationResult>> sendEmailVerification(String email) {
    final target = email.trim().toLowerCase();
    return _guard(() async {
      final res = await _remote.sendEmailVerification(
        EmailVerificationSendRequest(email: target),
      );
      return ApiSuccess(
        VerificationResult(
          target: target,
          sent: true,
          message: res.message,
          devCode: res.code,
        ),
      );
    });
  }

  @override
  Future<ApiResult<VerificationResult>> confirmEmailVerification(
    String email,
    String code,
  ) {
    final target = email.trim().toLowerCase();
    return _guard(() async {
      final res = await _remote.confirmEmailVerification(
        EmailVerificationConfirmRequest(email: target, code: code.trim()),
      );
      return ApiSuccess(
        VerificationResult(
          target: target,
          verified: res.verified,
          message: res.message,
        ),
      );
    });
  }

  @override
  Future<ApiResult<VerificationResult>> sendPhoneVerification(String phone) {
    final target = phone.trim();
    return _guard(() async {
      final res = await _remote.sendPhoneOtp(
        PhoneOtpSendRequest(phone: target),
      );
      return ApiSuccess(
        VerificationResult(
          target: target,
          sent: true,
          message: res.message,
          devCode: res.otp,
        ),
      );
    });
  }

  @override
  Future<ApiResult<VerificationResult>> confirmPhoneVerification(
    String phone,
    String otp,
  ) {
    final target = phone.trim();
    return _guard(() async {
      final res = await _remote.confirmPhoneOtp(
        PhoneOtpConfirmRequest(phone: target, otp: otp.trim()),
      );
      return ApiSuccess(
        VerificationResult(
          target: target,
          verified: res.verified,
          message: res.message,
        ),
      );
    });
  }

  @override
  Future<ApiResult<Session>> loginParent({
    required String email,
    required String password,
  }) {
    return _guard(() async {
      final res = await _remote.loginWithEmail(
        EmailLoginRequest(email: email.trim().toLowerCase(), password: password),
      );
      if (res.token.isEmpty ||
          res.refreshToken.isEmpty ||
          res.parentId == null ||
          res.parentId!.isEmpty ||
          res.isStudent == true) {
        return const ApiFailure(
          ApiError(
            code: 'VALIDATION_ERROR',
            message: 'Invalid parent session payload received from server.',
            httpStatus: 422,
            type: ApiErrorType.decode,
          ),
        );
      }

      final session = Session(
        token: res.token,
        refreshToken: res.refreshToken,
        actorId: res.parentId!,
        displayName: res.effectiveDisplayName,
        email: res.email ?? email.trim().toLowerCase(),
        isStudent: false,
        obtainedAtEpochMs: DateTime.now().millisecondsSinceEpoch,
        expiresInSeconds: res.expiresIn ?? 86400,
      );
      await _sessionManager.saveParentSession(session);
      return ApiSuccess(session);
    });
  }

  @override
  Future<ApiResult<VerificationResult>> forgotPassword(String email) {
    final target = email.trim().toLowerCase();
    return _guard(() async {
      final res = await _remote.forgotPassword(
        ForgotPasswordRequest(email: target),
      );
      return ApiSuccess(
        VerificationResult(
          target: target,
          sent: true,
          message: res.message,
          devCode: res.code,
        ),
      );
    });
  }

  @override
  Future<ApiResult<String>> resetPassword({
    required String email,
    required String code,
    required String newPassword,
  }) {
    return _guard(() async {
      final res = await _remote.resetPassword(
        ResetPasswordRequest(
          email: email.trim().toLowerCase(),
          code: code.trim(),
          newPassword: newPassword,
        ),
      );
      return ApiSuccess(res.message ?? 'Password updated successfully.');
    });
  }

  @override
  Future<ApiResult<VerificationResult>> forgotChildPassword(String username) {
    final target = username.trim().toLowerCase();
    return _guard(() async {
      final res = await _remote.forgotChildPassword(target);
      return ApiSuccess(
        VerificationResult(
          target: target,
          sent: true,
          message: res.message,
          devCode: res.code,
        ),
      );
    });
  }

  @override
  Future<ApiResult<String>> resetChildPassword({
    required String username,
    required String code,
    required String newPassword,
  }) {
    return _guard(() async {
      final res = await _remote.resetChildPassword(
        username: username.trim().toLowerCase(),
        code: code.trim(),
        newPassword: newPassword,
      );
      return ApiSuccess(res.message ?? 'Student password updated successfully.');
    });
  }

  @override
  Future<ApiResult<void>> logoutParent() {
    return _guard(() async {
      final existing = await _sessionManager.getSession(Role.parent);
      if (existing != null && existing.token.isNotEmpty) {
        try {
          await _remote.logout(explicitToken: existing.token);
        } on DioException catch (_) {
          // Local clear still proceeds on network/expired errors.
        }
      }
      await _sessionManager.clear(Role.parent);
      SessionEventBus.emit(const LoggedOut(Role.parent));
      return const ApiSuccess<void>(null);
    });
  }
}
