import 'package:json_annotation/json_annotation.dart';
export '../../../parent/data/dto/parent_dtos.dart'
    show
        AuthResponse,
        EmailVerificationConfirmRequest,
        EmailVerificationSendRequest,
        EmailVerificationSendResponse,
        PhoneOtpConfirmRequest,
        PhoneOtpSendRequest,
        PhoneOtpSendResponse,
        SimpleRegisterRequest,
        VerificationResponse;

part 'auth_dtos.g.dart';

/// Request DTO for parent email login (POST /api/auth/login/email).
@JsonSerializable()
class EmailLoginRequest {
  const EmailLoginRequest({
    required this.email,
    required this.password,
  });

  final String email;
  final String password;

  factory EmailLoginRequest.fromJson(Map<String, dynamic> json) =>
      _$EmailLoginRequestFromJson(json);

  Map<String, dynamic> toJson() => _$EmailLoginRequestToJson(this);
}

/// Request DTO for parent phone + OTP login (POST /api/auth/login/phone).
@JsonSerializable()
class PhoneLoginRequest {
  const PhoneLoginRequest({
    required this.phone,
    required this.otp,
  });

  final String phone;
  final String otp;

  factory PhoneLoginRequest.fromJson(Map<String, dynamic> json) =>
      _$PhoneLoginRequestFromJson(json);

  Map<String, dynamic> toJson() => _$PhoneLoginRequestToJson(this);
}

/// Request DTO for parent Google login (POST /api/auth/login/google).
@JsonSerializable()
class GoogleLoginRequest {
  const GoogleLoginRequest({
    required this.idToken,
  });

  @JsonKey(name: 'id_token')
  final String idToken;

  factory GoogleLoginRequest.fromJson(Map<String, dynamic> json) =>
      _$GoogleLoginRequestFromJson(json);

  Map<String, dynamic> toJson() => _$GoogleLoginRequestToJson(this);
}

/// Request DTO for child student login (POST /api/auth/login/child).
@JsonSerializable()
class ChildLoginRequest {
  const ChildLoginRequest({
    this.username,
    this.email,
    this.name,
    required this.password,
  });

  final String? username;
  final String? email;
  final String? name;
  final String password;

  factory ChildLoginRequest.fromJson(Map<String, dynamic> json) =>
      _$ChildLoginRequestFromJson(json);

  Map<String, dynamic> toJson() {
    final map = <String, dynamic>{
      'password': password,
    };
    if (username != null && username!.isNotEmpty) {
      map['username'] = username;
    }
    if (email != null && email!.isNotEmpty) {
      map['email'] = email;
    }
    if (name != null && name!.isNotEmpty) {
      map['name'] = name;
    }
    return map;
  }
}

/// Request DTO for token rotation (POST /api/auth/token/refresh and /child).
@JsonSerializable()
class TokenRefreshRequest {
  const TokenRefreshRequest({
    required this.refreshToken,
  });

  @JsonKey(name: 'refresh_token')
  final String refreshToken;

  factory TokenRefreshRequest.fromJson(Map<String, dynamic> json) =>
      _$TokenRefreshRequestFromJson(json);

  Map<String, dynamic> toJson() => _$TokenRefreshRequestToJson(this);
}

/// Response DTO returned by all login endpoints (email, phone, google, child).
///
/// Contains tokens, actor identifiers, and session expiry.
/// Never fabricates default values when fields are missing.
@JsonSerializable()
class LoginResponse {
  const LoginResponse({
    required this.token,
    required this.refreshToken,
    this.parentId,
    this.email,
    this.phone,
    this.expiresIn,
    this.studentId,
    this.childId,
    this.username,
    this.name,
    this.isStudent,
    this.message,
  });

  final String token;

  @JsonKey(name: 'refresh_token')
  final String refreshToken;

  @JsonKey(name: 'parent_id')
  final String? parentId;

  final String? email;
  final String? phone;

  @JsonKey(name: 'expires_in')
  final int? expiresIn;

  @JsonKey(name: 'student_id')
  final String? studentId;

  @JsonKey(name: 'child_id')
  final String? childId;

  final String? username;
  final String? name;

  @JsonKey(name: 'is_student')
  final bool? isStudent;

  final String? message;

  /// Effective actor ID: `child_id` (or `student_id`) for child, `parent_id` for parent.
  String? get effectiveActorId => (isStudent == true) ? (childId ?? studentId) : parentId;

  /// Effective display name for the user.
  String? get effectiveDisplayName => name ?? username ?? email ?? phone;

  factory LoginResponse.fromJson(Map<String, dynamic> json) =>
      _$LoginResponseFromJson(json);

  Map<String, dynamic> toJson() => _$LoginResponseToJson(this);
}

/// Response DTO returned by token refresh endpoints.
@JsonSerializable()
class TokenResponse {
  const TokenResponse({
    required this.token,
    required this.refreshToken,
    this.expiresIn,
  });

  final String token;

  @JsonKey(name: 'refresh_token')
  final String refreshToken;

  @JsonKey(name: 'expires_in')
  final int? expiresIn;

  factory TokenResponse.fromJson(Map<String, dynamic> json) =>
      _$TokenResponseFromJson(json);

  Map<String, dynamic> toJson() => _$TokenResponseToJson(this);
}

/// Response DTO returned by logout endpoints.
@JsonSerializable()
class LogoutResponse {
  const LogoutResponse({
    required this.message,
  });

  final String message;

  factory LogoutResponse.fromJson(Map<String, dynamic> json) =>
      _$LogoutResponseFromJson(json);

  Map<String, dynamic> toJson() => _$LogoutResponseToJson(this);
}

/// Flexible parent profile response (GET /api/auth/me).
///
/// Varies based on registration method (simple, email, phone, google).
/// Treats every field as optional and normalizes key variations.
@JsonSerializable()
class ParentProfileResponse {
  const ParentProfileResponse({
    this.parentId,
    this.name,
    this.email,
    this.emailAddress,
    this.phone,
    this.mobileNumber,
    this.language,
    this.role,
    this.createdAt,
    this.lastLogin,
    this.emailVerified,
    this.phoneVerified,
    this.registrationMethod,
  });

  @JsonKey(name: 'parent_id')
  final String? parentId;

  final String? name;
  final String? email;

  @JsonKey(name: 'email_address')
  final String? emailAddress;

  final String? phone;

  @JsonKey(name: 'mobile_number')
  final String? mobileNumber;

  final String? language;
  final String? role;

  @JsonKey(name: 'created_at')
  final dynamic createdAt;

  @JsonKey(name: 'last_login')
  final dynamic lastLogin;

  @JsonKey(name: 'email_verified')
  final bool? emailVerified;

  @JsonKey(name: 'phone_verified')
  final bool? phoneVerified;

  @JsonKey(name: 'registration_method')
  final String? registrationMethod;

  /// Effective email handling both `email` and `email_address` wire keys.
  String? get effectiveEmail => email ?? emailAddress;

  /// Effective phone handling both `phone` and `mobile_number` wire keys.
  String? get effectivePhone => phone ?? mobileNumber;

  factory ParentProfileResponse.fromJson(Map<String, dynamic> json) =>
      _$ParentProfileResponseFromJson(json);

  Map<String, dynamic> toJson() => _$ParentProfileResponseToJson(this);
}

/// Child profile response (GET /api/auth/me/child).
///
/// Never maps or decodes child password.
@JsonSerializable()
class ChildProfileResponse {
  const ChildProfileResponse({
    this.childId,
    this.studentId,
    this.parentId,
    this.name,
    this.username,
    this.grade,
    this.targetExam,
    this.createdAt,
    this.isActive,
    this.isStudent,
  });

  @JsonKey(name: 'child_id')
  final String? childId;

  @JsonKey(name: 'student_id')
  final String? studentId;

  @JsonKey(name: 'parent_id')
  final String? parentId;

  final String? name;
  final String? username;
  final dynamic grade;

  @JsonKey(name: 'target_exam')
  final String? targetExam;

  @JsonKey(name: 'created_at')
  final dynamic createdAt;

  @JsonKey(name: 'is_active')
  final bool? isActive;

  @JsonKey(name: 'is_student')
  final bool? isStudent;

  /// Effective child ID.
  String? get effectiveChildId => childId ?? studentId;

  factory ChildProfileResponse.fromJson(Map<String, dynamic> json) =>
      _$ChildProfileResponseFromJson(json);

  Map<String, dynamic> toJson() => _$ChildProfileResponseToJson(this);
}

/// Request DTO for parent password reset code dispatch (POST /api/auth/password/forgot).
@JsonSerializable()
class ForgotPasswordRequest {
  const ForgotPasswordRequest({required this.email});

  final String email;

  factory ForgotPasswordRequest.fromJson(Map<String, dynamic> json) =>
      _$ForgotPasswordRequestFromJson(json);

  Map<String, dynamic> toJson() => _$ForgotPasswordRequestToJson(this);
}

/// Response DTO for parent password reset code dispatch.
@JsonSerializable()
class ForgotPasswordResponse {
  const ForgotPasswordResponse({
    this.message,
    this.code,
  });

  final String? message;
  final String? code;

  factory ForgotPasswordResponse.fromJson(Map<String, dynamic> json) =>
      _$ForgotPasswordResponseFromJson(json);

  Map<String, dynamic> toJson() => _$ForgotPasswordResponseToJson(this);
}

/// Request DTO for resetting a parent password (POST /api/auth/password/reset).
@JsonSerializable()
class ResetPasswordRequest {
  const ResetPasswordRequest({
    required this.email,
    required this.code,
    required this.newPassword,
  });

  final String email;
  final String code;

  @JsonKey(name: 'new_password')
  final String newPassword;

  factory ResetPasswordRequest.fromJson(Map<String, dynamic> json) =>
      _$ResetPasswordRequestFromJson(json);

  Map<String, dynamic> toJson() => _$ResetPasswordRequestToJson(this);
}

/// Response DTO for completing a password reset.
@JsonSerializable()
class ResetPasswordResponse {
  const ResetPasswordResponse({this.message});

  final String? message;

  factory ResetPasswordResponse.fromJson(Map<String, dynamic> json) =>
      _$ResetPasswordResponseFromJson(json);

  Map<String, dynamic> toJson() => _$ResetPasswordResponseToJson(this);
}

