// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'auth_dtos.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

EmailLoginRequest _$EmailLoginRequestFromJson(Map<String, dynamic> json) =>
    EmailLoginRequest(
      email: json['email'] as String,
      password: json['password'] as String,
    );

Map<String, dynamic> _$EmailLoginRequestToJson(EmailLoginRequest instance) =>
    <String, dynamic>{'email': instance.email, 'password': instance.password};

PhoneLoginRequest _$PhoneLoginRequestFromJson(Map<String, dynamic> json) =>
    PhoneLoginRequest(
      phone: json['phone'] as String,
      otp: json['otp'] as String,
    );

Map<String, dynamic> _$PhoneLoginRequestToJson(PhoneLoginRequest instance) =>
    <String, dynamic>{'phone': instance.phone, 'otp': instance.otp};

GoogleLoginRequest _$GoogleLoginRequestFromJson(Map<String, dynamic> json) =>
    GoogleLoginRequest(idToken: json['id_token'] as String);

Map<String, dynamic> _$GoogleLoginRequestToJson(GoogleLoginRequest instance) =>
    <String, dynamic>{'id_token': instance.idToken};

ChildLoginRequest _$ChildLoginRequestFromJson(Map<String, dynamic> json) =>
    ChildLoginRequest(
      username: json['username'] as String?,
      email: json['email'] as String?,
      name: json['name'] as String?,
      password: json['password'] as String,
    );

Map<String, dynamic> _$ChildLoginRequestToJson(ChildLoginRequest instance) =>
    <String, dynamic>{
      'username': instance.username,
      'email': instance.email,
      'name': instance.name,
      'password': instance.password,
    };

TokenRefreshRequest _$TokenRefreshRequestFromJson(Map<String, dynamic> json) =>
    TokenRefreshRequest(refreshToken: json['refresh_token'] as String);

Map<String, dynamic> _$TokenRefreshRequestToJson(
  TokenRefreshRequest instance,
) => <String, dynamic>{'refresh_token': instance.refreshToken};

LoginResponse _$LoginResponseFromJson(Map<String, dynamic> json) =>
    LoginResponse(
      token: json['token'] as String,
      refreshToken: json['refresh_token'] as String,
      parentId: json['parent_id'] as String?,
      email: json['email'] as String?,
      phone: json['phone'] as String?,
      expiresIn: (json['expires_in'] as num?)?.toInt(),
      studentId: json['student_id'] as String?,
      childId: json['child_id'] as String?,
      username: json['username'] as String?,
      name: json['name'] as String?,
      isStudent: json['is_student'] as bool?,
      message: json['message'] as String?,
    );

Map<String, dynamic> _$LoginResponseToJson(LoginResponse instance) =>
    <String, dynamic>{
      'token': instance.token,
      'refresh_token': instance.refreshToken,
      'parent_id': instance.parentId,
      'email': instance.email,
      'phone': instance.phone,
      'expires_in': instance.expiresIn,
      'student_id': instance.studentId,
      'child_id': instance.childId,
      'username': instance.username,
      'name': instance.name,
      'is_student': instance.isStudent,
      'message': instance.message,
    };

TokenResponse _$TokenResponseFromJson(Map<String, dynamic> json) =>
    TokenResponse(
      token: json['token'] as String,
      refreshToken: json['refresh_token'] as String,
      expiresIn: (json['expires_in'] as num?)?.toInt(),
    );

Map<String, dynamic> _$TokenResponseToJson(TokenResponse instance) =>
    <String, dynamic>{
      'token': instance.token,
      'refresh_token': instance.refreshToken,
      'expires_in': instance.expiresIn,
    };

LogoutResponse _$LogoutResponseFromJson(Map<String, dynamic> json) =>
    LogoutResponse(message: json['message'] as String);

Map<String, dynamic> _$LogoutResponseToJson(LogoutResponse instance) =>
    <String, dynamic>{'message': instance.message};

ParentProfileResponse _$ParentProfileResponseFromJson(
  Map<String, dynamic> json,
) => ParentProfileResponse(
  parentId: json['parent_id'] as String?,
  name: json['name'] as String?,
  email: json['email'] as String?,
  emailAddress: json['email_address'] as String?,
  phone: json['phone'] as String?,
  mobileNumber: json['mobile_number'] as String?,
  language: json['language'] as String?,
  role: json['role'] as String?,
  createdAt: json['created_at'],
  lastLogin: json['last_login'],
  emailVerified: json['email_verified'] as bool?,
  phoneVerified: json['phone_verified'] as bool?,
  registrationMethod: json['registration_method'] as String?,
);

Map<String, dynamic> _$ParentProfileResponseToJson(
  ParentProfileResponse instance,
) => <String, dynamic>{
  'parent_id': instance.parentId,
  'name': instance.name,
  'email': instance.email,
  'email_address': instance.emailAddress,
  'phone': instance.phone,
  'mobile_number': instance.mobileNumber,
  'language': instance.language,
  'role': instance.role,
  'created_at': instance.createdAt,
  'last_login': instance.lastLogin,
  'email_verified': instance.emailVerified,
  'phone_verified': instance.phoneVerified,
  'registration_method': instance.registrationMethod,
};

ChildProfileResponse _$ChildProfileResponseFromJson(
  Map<String, dynamic> json,
) => ChildProfileResponse(
  childId: json['child_id'] as String?,
  studentId: json['student_id'] as String?,
  parentId: json['parent_id'] as String?,
  name: json['name'] as String?,
  username: json['username'] as String?,
  grade: json['grade'],
  targetExam: json['target_exam'] as String?,
  createdAt: json['created_at'],
  isActive: json['is_active'] as bool?,
  isStudent: json['is_student'] as bool?,
);

Map<String, dynamic> _$ChildProfileResponseToJson(
  ChildProfileResponse instance,
) => <String, dynamic>{
  'child_id': instance.childId,
  'student_id': instance.studentId,
  'parent_id': instance.parentId,
  'name': instance.name,
  'username': instance.username,
  'grade': instance.grade,
  'target_exam': instance.targetExam,
  'created_at': instance.createdAt,
  'is_active': instance.isActive,
  'is_student': instance.isStudent,
};

ForgotPasswordRequest _$ForgotPasswordRequestFromJson(
  Map<String, dynamic> json,
) => ForgotPasswordRequest(email: json['email'] as String);

Map<String, dynamic> _$ForgotPasswordRequestToJson(
  ForgotPasswordRequest instance,
) => <String, dynamic>{'email': instance.email};

ForgotPasswordResponse _$ForgotPasswordResponseFromJson(
  Map<String, dynamic> json,
) => ForgotPasswordResponse(
  message: json['message'] as String?,
  code: json['code'] as String?,
);

Map<String, dynamic> _$ForgotPasswordResponseToJson(
  ForgotPasswordResponse instance,
) => <String, dynamic>{'message': instance.message, 'code': instance.code};

ResetPasswordRequest _$ResetPasswordRequestFromJson(
  Map<String, dynamic> json,
) => ResetPasswordRequest(
  email: json['email'] as String,
  code: json['code'] as String,
  newPassword: json['new_password'] as String,
);

Map<String, dynamic> _$ResetPasswordRequestToJson(
  ResetPasswordRequest instance,
) => <String, dynamic>{
  'email': instance.email,
  'code': instance.code,
  'new_password': instance.newPassword,
};

ResetPasswordResponse _$ResetPasswordResponseFromJson(
  Map<String, dynamic> json,
) => ResetPasswordResponse(message: json['message'] as String?);

Map<String, dynamic> _$ResetPasswordResponseToJson(
  ResetPasswordResponse instance,
) => <String, dynamic>{'message': instance.message};
