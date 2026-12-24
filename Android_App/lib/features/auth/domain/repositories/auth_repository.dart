import '../../../../core/network/api_result.dart';
import '../../../../core/session/session.dart';
import '../models/auth_user.dart';
import '../models/verification_result.dart';

/// Domain contract for parent authentication, verification, and password reset.
abstract interface class AuthRepository {
  Future<ApiResult<AuthUser>> registerParentSimple({
    required String name,
    required String email,
    required String password,
    required String repeatPassword,
    required String mobileNumber,
  });

  Future<ApiResult<VerificationResult>> sendEmailVerification(String email);

  Future<ApiResult<VerificationResult>> confirmEmailVerification(
    String email,
    String code,
  );

  Future<ApiResult<VerificationResult>> sendPhoneVerification(String phone);

  Future<ApiResult<VerificationResult>> confirmPhoneVerification(
    String phone,
    String otp,
  );

  Future<ApiResult<Session>> loginParent({
    required String email,
    required String password,
  });

  Future<ApiResult<VerificationResult>> forgotPassword(String email);

  Future<ApiResult<String>> resetPassword({
    required String email,
    required String code,
    required String newPassword,
  });

  Future<ApiResult<VerificationResult>> forgotChildPassword(String username);

  Future<ApiResult<String>> resetChildPassword({
    required String username,
    required String code,
    required String newPassword,
  });

  Future<ApiResult<void>> logoutParent();
}
