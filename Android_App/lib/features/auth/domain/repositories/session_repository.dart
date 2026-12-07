import '../../../../core/network/api_result.dart';
import '../../../../core/session/session.dart';
import '../../../../core/session/session_scope.dart';
import '../../data/dto/auth_dtos.dart';

/// Repository contract for authentication, token rotation, profile restore,
/// and session management per Phase 04 text.md §7 & instructions.md Step 7.
abstract interface class SessionRepository {
  /// Logs in parent via email & password.
  Future<ApiResult<Session>> loginWithEmail(String email, String password);

  /// Logs in parent via phone number & OTP.
  Future<ApiResult<Session>> loginWithPhone(String phone, String otp);

  /// Logs in parent via Google OAuth ID token.
  Future<ApiResult<Session>> loginWithGoogle(String idToken);

  /// Logs in child student via username/email & password.
  Future<ApiResult<Session>> loginChild(String username, String password, {String? name});

  /// Rotates access and refresh tokens for [role].
  Future<ApiResult<TokenResponse>> refresh(Role role);

  /// Restores profile information for [role] using active session.
  Future<ApiResult<dynamic>> restoreProfile(Role role);

  /// Logs out of [role], calling server revocation and clearing local state.
  Future<ApiResult<LogoutResponse>> logout(Role role);

  /// Synchronously or locally clears the given [role] session.
  Future<void> clearLocalSession(Role role);
}

