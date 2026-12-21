// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'child_dtos.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

ChildProfileDto _$ChildProfileDtoFromJson(Map<String, dynamic> json) =>
    ChildProfileDto(
      childId: json['child_id'] as String,
      parentId: json['parent_id'] as String?,
      name: json['name'] as String,
      age: _toInt(json['age']),
      grade: _toInt(json['grade']),
      currentLevel: json['current_level'] as String,
      username: json['username'] as String,
      email: json['email'] as String?,
      targetExam: json['target_exam'] as String?,
      createdAt: _dateToString(json['created_at']),
      updatedAt: _dateToString(json['updated_at']),
    );

Map<String, dynamic> _$ChildProfileDtoToJson(ChildProfileDto instance) =>
    <String, dynamic>{
      'child_id': instance.childId,
      'parent_id': instance.parentId,
      'name': instance.name,
      'age': instance.age,
      'grade': instance.grade,
      'current_level': instance.currentLevel,
      'username': instance.username,
      'email': instance.email,
      'target_exam': instance.targetExam,
      'created_at': instance.createdAt,
      'updated_at': instance.updatedAt,
    };

StudentAccountCreateDto _$StudentAccountCreateDtoFromJson(
  Map<String, dynamic> json,
) => StudentAccountCreateDto(
  name: json['name'] as String,
  grade: (json['grade'] as num).toInt(),
  targetExam: json['target_exam'] as String,
  email: json['email'] as String,
  password: json['password'] as String,
  age: (json['age'] as num).toInt(),
  currentLevel: json['current_level'] as String,
);

Map<String, dynamic> _$StudentAccountCreateDtoToJson(
  StudentAccountCreateDto instance,
) => <String, dynamic>{
  'name': instance.name,
  'grade': instance.grade,
  'target_exam': instance.targetExam,
  'email': instance.email,
  'password': instance.password,
  'age': instance.age,
  'current_level': instance.currentLevel,
};

UpdateChildDto _$UpdateChildDtoFromJson(Map<String, dynamic> json) =>
    UpdateChildDto(
      name: json['name'] as String?,
      age: (json['age'] as num?)?.toInt(),
      grade: (json['grade'] as num?)?.toInt(),
      currentLevel: json['current_level'] as String?,
      username: json['username'] as String?,
      password: json['password'] as String?,
    );

Map<String, dynamic> _$UpdateChildDtoToJson(UpdateChildDto instance) =>
    <String, dynamic>{
      'name': ?instance.name,
      'age': ?instance.age,
      'grade': ?instance.grade,
      'current_level': ?instance.currentLevel,
      'username': ?instance.username,
      'password': ?instance.password,
    };

ChildMutationMessageDto _$ChildMutationMessageDtoFromJson(
  Map<String, dynamic> json,
) => ChildMutationMessageDto(
  message: json['message'] as String,
  childId: json['child_id'] as String?,
  studentName: json['student_name'] as String?,
);

Map<String, dynamic> _$ChildMutationMessageDtoToJson(
  ChildMutationMessageDto instance,
) => <String, dynamic>{
  'message': instance.message,
  'child_id': instance.childId,
  'student_name': instance.studentName,
};

LinkStudentOtpRequestDto _$LinkStudentOtpRequestDtoFromJson(
  Map<String, dynamic> json,
) => LinkStudentOtpRequestDto(studentEmail: json['student_email'] as String);

Map<String, dynamic> _$LinkStudentOtpRequestDtoToJson(
  LinkStudentOtpRequestDto instance,
) => <String, dynamic>{'student_email': instance.studentEmail};

LinkStudentOtpResponseDto _$LinkStudentOtpResponseDtoFromJson(
  Map<String, dynamic> json,
) => LinkStudentOtpResponseDto(
  message: json['message'] as String,
  studentEmail: json['student_email'] as String,
  expiresInMinutes: json['expires_in_minutes'] == null
      ? 10
      : _toInt(json['expires_in_minutes']),
  deliveryStatus: json['delivery_status'] as String?,
);

Map<String, dynamic> _$LinkStudentOtpResponseDtoToJson(
  LinkStudentOtpResponseDto instance,
) => <String, dynamic>{
  'message': instance.message,
  'student_email': instance.studentEmail,
  'expires_in_minutes': instance.expiresInMinutes,
  'delivery_status': instance.deliveryStatus,
};

LinkStudentVerifyRequestDto _$LinkStudentVerifyRequestDtoFromJson(
  Map<String, dynamic> json,
) => LinkStudentVerifyRequestDto(
  studentEmail: json['student_email'] as String,
  otp: json['otp'] as String,
);

Map<String, dynamic> _$LinkStudentVerifyRequestDtoToJson(
  LinkStudentVerifyRequestDto instance,
) => <String, dynamic>{
  'student_email': instance.studentEmail,
  'otp': instance.otp,
};

LinkStudentVerifyResponseDto _$LinkStudentVerifyResponseDtoFromJson(
  Map<String, dynamic> json,
) => LinkStudentVerifyResponseDto(
  message: json['message'] as String,
  childId: json['child_id'] as String,
  name: json['name'] as String,
  email: json['email'] as String?,
);

Map<String, dynamic> _$LinkStudentVerifyResponseDtoToJson(
  LinkStudentVerifyResponseDto instance,
) => <String, dynamic>{
  'message': instance.message,
  'child_id': instance.childId,
  'name': instance.name,
  'email': instance.email,
};
