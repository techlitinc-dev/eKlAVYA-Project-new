import 'package:dio/dio.dart';
import '../dto/auth_dtos.dart';

/// Contract and real implementation for authentication remote data source.
///
/// Communicates directly with the ten backend auth endpoints mounted under `/api/auth`.
/// Contains NO local fixtures, dummy data, or mock returns.
abstract interface class AuthRemoteDataSource {
  /// POST /api/auth/login/email
  Future<LoginResponse> loginWithEmail(EmailLoginRequest request);

  /// POST /api/auth/login/phone
  Future<LoginResponse> loginWithPhone(PhoneLoginRequest request);

  /// POST /api/auth/login/google
  Future<LoginResponse> loginWithGoogle(GoogleLoginRequest request);

  /// POST /api/auth/token/refresh (uses bare Dio)
  Future<TokenResponse> refreshToken(TokenRefreshRequest request);

  /// POST /api/auth/logout
  Future<LogoutResponse> logout({String? explicitToken});

  /// GET /api/auth/me
  Future<ParentProfileResponse> getParentProfile({String? explicitToken});

  /// POST /api/auth/login/child
  Future<LoginResponse> loginChild(ChildLoginRequest request);

  /// POST /api/auth/token/refresh/child (uses bare Dio)
  Future<TokenResponse> refreshChildToken(TokenRefreshRequest request);

  /// POST /api/auth/logout/child
  Future<LogoutResponse> logoutChild({String? explicitToken});

  /// POST /api/auth/register/simple
  Future<AuthResponse> registerSimple(SimpleRegisterRequest request);

  /// POST /api/verify/email/send
  Future<EmailVerificationSendResponse> sendEmailVerification(
    EmailVerificationSendRequest request,
  );

  /// POST /api/verify/email/confirm
  Future<VerificationResponse> confirmEmailVerification(
    EmailVerificationConfirmRequest request,
  );

  /// POST /api/verify/phone/send
  Future<PhoneOtpSendResponse> sendPhoneOtp(PhoneOtpSendRequest request);

  /// POST /api/verify/phone/confirm
  Future<VerificationResponse> confirmPhoneOtp(PhoneOtpConfirmRequest request);

  /// POST /api/auth/password/forgot
  Future<ForgotPasswordResponse> forgotPassword(ForgotPasswordRequest request);

  /// POST /api/auth/password/reset
  Future<ResetPasswordResponse> resetPassword(ResetPasswordRequest request);

  /// POST /api/auth/password/forgot/child
  Future<ForgotPasswordResponse> forgotChildPassword(String username);

  /// POST /api/auth/password/reset/child
  Future<ResetPasswordResponse> resetChildPassword({
    required String username,
    required String code,
    required String newPassword,
  });

  /// GET /api/auth/me/child
  Future<ChildProfileResponse> getChildProfile({String? explicitToken});
}

/// Concrete implementation of [AuthRemoteDataSource] making real Dio HTTP requests.
class AuthRemoteDataSourceImpl implements AuthRemoteDataSource {
  AuthRemoteDataSourceImpl({
    required Dio dio,
    Dio? refreshDio,
  })  : _dio = dio,
        _refreshDio = refreshDio ?? dio;

  final Dio _dio;
  final Dio _refreshDio;

  static const String _loginEmailPath = '/api/auth/login/email';
  static const String _loginPhonePath = '/api/auth/login/phone';
  static const String _loginGooglePath = '/api/auth/login/google';
  static const String _refreshTokenPath = '/api/auth/token/refresh';
  static const String _logoutPath = '/api/auth/logout';
  static const String _mePath = '/api/auth/me';

  static const String _loginChildPath = '/api/auth/login/child';
  static const String _refreshChildTokenPath = '/api/auth/token/refresh/child';
  static const String _logoutChildPath = '/api/auth/logout/child';
  static const String _meChildPath = '/api/auth/me/child';

  static const String _registerSimplePath = '/api/auth/register/simple';
  static const String _verifyEmailSendPath = '/api/verify/email/send';
  static const String _verifyEmailConfirmPath = '/api/verify/email/confirm';
  static const String _verifyPhoneSendPath = '/api/verify/phone/send';
  static const String _verifyPhoneConfirmPath = '/api/verify/phone/confirm';
  static const String _forgotPasswordPath = '/api/auth/password/forgot';
  static const String _resetPasswordPath = '/api/auth/password/reset';
  static const String _forgotChildPasswordPath = '/api/auth/password/forgot/child';
  static const String _resetChildPasswordPath = '/api/auth/password/reset/child';

  Options _authOptions(String? explicitToken) {
    if (explicitToken != null && explicitToken.isNotEmpty) {
      return Options(headers: {'Authorization': 'Bearer $explicitToken'});
    }
    return Options();
  }

  @override
  Future<LoginResponse> loginWithEmail(EmailLoginRequest request) async {
    final response = await _dio.post<Map<String, dynamic>>(
      _loginEmailPath,
      data: request.toJson(),
    );
    return LoginResponse.fromJson(response.data!);
  }

  @override
  Future<LoginResponse> loginWithPhone(PhoneLoginRequest request) async {
    final response = await _dio.post<Map<String, dynamic>>(
      _loginPhonePath,
      data: request.toJson(),
    );
    return LoginResponse.fromJson(response.data!);
  }

  @override
  Future<LoginResponse> loginWithGoogle(GoogleLoginRequest request) async {
    final response = await _dio.post<Map<String, dynamic>>(
      _loginGooglePath,
      data: request.toJson(),
    );
    return LoginResponse.fromJson(response.data!);
  }

  @override
  Future<TokenResponse> refreshToken(TokenRefreshRequest request) async {
    // Refresh calls use the separate bare Dio instance
    final response = await _refreshDio.post<Map<String, dynamic>>(
      _refreshTokenPath,
      data: request.toJson(),
    );
    return TokenResponse.fromJson(response.data!);
  }

  @override
  Future<LogoutResponse> logout({String? explicitToken}) async {
    final response = await _dio.post<Map<String, dynamic>>(
      _logoutPath,
      options: _authOptions(explicitToken),
    );
    return LogoutResponse.fromJson(response.data!);
  }

  @override
  Future<ParentProfileResponse> getParentProfile({String? explicitToken}) async {
    final response = await _dio.get<Map<String, dynamic>>(
      _mePath,
      options: _authOptions(explicitToken),
    );
    return ParentProfileResponse.fromJson(response.data!);
  }

  @override
  Future<LoginResponse> loginChild(ChildLoginRequest request) async {
    final response = await _dio.post<Map<String, dynamic>>(
      _loginChildPath,
      data: request.toJson(),
    );
    return LoginResponse.fromJson(response.data!);
  }

  @override
  Future<TokenResponse> refreshChildToken(TokenRefreshRequest request) async {
    // Refresh calls use the separate bare Dio instance
    final response = await _refreshDio.post<Map<String, dynamic>>(
      _refreshChildTokenPath,
      data: request.toJson(),
    );
    return TokenResponse.fromJson(response.data!);
  }

  @override
  Future<LogoutResponse> logoutChild({String? explicitToken}) async {
    final response = await _dio.post<Map<String, dynamic>>(
      _logoutChildPath,
      options: _authOptions(explicitToken),
    );
    return LogoutResponse.fromJson(response.data!);
  }

  @override
  Future<AuthResponse> registerSimple(SimpleRegisterRequest request) async {
    final response = await _dio.post<Map<String, dynamic>>(
      _registerSimplePath,
      data: request.toJson(),
    );
    return AuthResponse.fromJson(response.data!);
  }

  @override
  Future<EmailVerificationSendResponse> sendEmailVerification(
    EmailVerificationSendRequest request,
  ) async {
    final response = await _dio.post<Map<String, dynamic>>(
      _verifyEmailSendPath,
      data: request.toJson(),
    );
    return EmailVerificationSendResponse.fromJson(response.data!);
  }

  @override
  Future<VerificationResponse> confirmEmailVerification(
    EmailVerificationConfirmRequest request,
  ) async {
    final response = await _dio.post<Map<String, dynamic>>(
      _verifyEmailConfirmPath,
      data: request.toJson(),
    );
    return VerificationResponse.fromJson(response.data!);
  }

  @override
  Future<PhoneOtpSendResponse> sendPhoneOtp(PhoneOtpSendRequest request) async {
    final response = await _dio.post<Map<String, dynamic>>(
      _verifyPhoneSendPath,
      data: request.toJson(),
    );
    return PhoneOtpSendResponse.fromJson(response.data!);
  }

  @override
  Future<VerificationResponse> confirmPhoneOtp(
    PhoneOtpConfirmRequest request,
  ) async {
    final response = await _dio.post<Map<String, dynamic>>(
      _verifyPhoneConfirmPath,
      data: request.toJson(),
    );
    return VerificationResponse.fromJson(response.data!);
  }

  @override
  Future<ForgotPasswordResponse> forgotPassword(
    ForgotPasswordRequest request,
  ) async {
    final response = await _dio.post<Map<String, dynamic>>(
      _forgotPasswordPath,
      data: request.toJson(),
    );
    return ForgotPasswordResponse.fromJson(response.data!);
  }

  @override
  Future<ResetPasswordResponse> resetPassword(
    ResetPasswordRequest request,
  ) async {
    final response = await _dio.post<Map<String, dynamic>>(
      _resetPasswordPath,
      data: request.toJson(),
    );
    return ResetPasswordResponse.fromJson(response.data!);
  }

  @override
  Future<ForgotPasswordResponse> forgotChildPassword(String username) async {
    final response = await _dio.post<Map<String, dynamic>>(
      _forgotChildPasswordPath,
      data: {'username': username},
    );
    return ForgotPasswordResponse.fromJson(response.data!);
  }

  @override
  Future<ResetPasswordResponse> resetChildPassword({
    required String username,
    required String code,
    required String newPassword,
  }) async {
    final response = await _dio.post<Map<String, dynamic>>(
      _resetChildPasswordPath,
      data: {
        'username': username,
        'code': code,
        'new_password': newPassword,
      },
    );
    return ResetPasswordResponse.fromJson(response.data!);
  }

  @override
  Future<ChildProfileResponse> getChildProfile({String? explicitToken}) async {
    final response = await _dio.get<Map<String, dynamic>>(
      _meChildPath,
      options: _authOptions(explicitToken),
    );
    return ChildProfileResponse.fromJson(response.data!);
  }
}

