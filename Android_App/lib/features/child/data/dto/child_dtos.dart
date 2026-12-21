import 'package:json_annotation/json_annotation.dart';

part 'child_dtos.g.dart';

String? _dateToString(dynamic val) {
  if (val == null) return null;
  return val.toString();
}

int _toInt(dynamic val) {
  if (val is int) return val;
  if (val is num) return val.toInt();
  if (val is String) return int.tryParse(val) ?? 0;
  return 0;
}

/// DTO for student profile records returned by `/api/parent/children`,
/// `/api/parent/children/create`, and `/api/onboarding/child`.
@JsonSerializable()
class ChildProfileDto {
  const ChildProfileDto({
    required this.childId,
    this.parentId,
    required this.name,
    required this.age,
    required this.grade,
    required this.currentLevel,
    required this.username,
    this.email,
    this.targetExam,
    this.createdAt,
    this.updatedAt,
  });

  @JsonKey(name: 'child_id')
  final String childId;

  @JsonKey(name: 'parent_id')
  final String? parentId;

  final String name;

  @JsonKey(fromJson: _toInt)
  final int age;

  @JsonKey(fromJson: _toInt)
  final int grade;

  @JsonKey(name: 'current_level')
  final String currentLevel;

  final String username;
  final String? email;

  @JsonKey(name: 'target_exam')
  final String? targetExam;

  @JsonKey(name: 'created_at', fromJson: _dateToString)
  final String? createdAt;

  @JsonKey(name: 'updated_at', fromJson: _dateToString)
  final String? updatedAt;

  factory ChildProfileDto.fromJson(Map<String, dynamic> json) =>
      _$ChildProfileDtoFromJson(json);

  Map<String, dynamic> toJson() => _$ChildProfileDtoToJson(this);
}

/// Request DTO for `POST /api/parent/children/create?parent_id=...`.
@JsonSerializable()
class StudentAccountCreateDto {
  const StudentAccountCreateDto({
    required this.name,
    required this.grade,
    required this.targetExam,
    required this.email,
    required this.password,
    required this.age,
    required this.currentLevel,
  });

  final String name;
  final int grade;

  @JsonKey(name: 'target_exam')
  final String targetExam;

  final String email;
  final String password;
  final int age;

  @JsonKey(name: 'current_level')
  final String currentLevel;

  factory StudentAccountCreateDto.fromJson(Map<String, dynamic> json) =>
      _$StudentAccountCreateDtoFromJson(json);

  Map<String, dynamic> toJson() => _$StudentAccountCreateDtoToJson(this);
}

/// Partial update DTO for `PUT /api/onboarding/child/{child_id}?parent_id=...`.
@JsonSerializable(includeIfNull: false)
class UpdateChildDto {
  const UpdateChildDto({
    this.name,
    this.age,
    this.grade,
    this.currentLevel,
    this.username,
    this.password,
  });

  final String? name;
  final int? age;
  final int? grade;

  @JsonKey(name: 'current_level')
  final String? currentLevel;

  final String? username;
  final String? password;

  factory UpdateChildDto.fromJson(Map<String, dynamic> json) =>
      _$UpdateChildDtoFromJson(json);

  Map<String, dynamic> toJson() => _$UpdateChildDtoToJson(this);
}

/// Response DTO for `DELETE /api/onboarding/child/{child_id}` and
/// `POST /api/parent/children/{child_id}/unlink`.
@JsonSerializable()
class ChildMutationMessageDto {
  const ChildMutationMessageDto({
    required this.message,
    this.childId,
    this.studentName,
  });

  final String message;

  @JsonKey(name: 'child_id')
  final String? childId;

  @JsonKey(name: 'student_name')
  final String? studentName;

  factory ChildMutationMessageDto.fromJson(Map<String, dynamic> json) =>
      _$ChildMutationMessageDtoFromJson(json);

  Map<String, dynamic> toJson() => _$ChildMutationMessageDtoToJson(this);
}

/// Request DTO for `POST /api/parent/children/link/request-otp?parent_id=...`.
@JsonSerializable()
class LinkStudentOtpRequestDto {
  const LinkStudentOtpRequestDto({required this.studentEmail});

  @JsonKey(name: 'student_email')
  final String studentEmail;

  factory LinkStudentOtpRequestDto.fromJson(Map<String, dynamic> json) =>
      _$LinkStudentOtpRequestDtoFromJson(json);

  Map<String, dynamic> toJson() => _$LinkStudentOtpRequestDtoToJson(this);
}

/// Response DTO for `POST /api/parent/children/link/request-otp`.
/// Never contains an OTP field (GAP-006 server-side secret protection).
@JsonSerializable()
class LinkStudentOtpResponseDto {
  const LinkStudentOtpResponseDto({
    required this.message,
    required this.studentEmail,
    this.expiresInMinutes = 10,
    this.deliveryStatus,
  });

  final String message;

  @JsonKey(name: 'student_email')
  final String studentEmail;

  @JsonKey(name: 'expires_in_minutes', fromJson: _toInt)
  final int expiresInMinutes;

  @JsonKey(name: 'delivery_status')
  final String? deliveryStatus;

  factory LinkStudentOtpResponseDto.fromJson(Map<String, dynamic> json) =>
      _$LinkStudentOtpResponseDtoFromJson(json);

  Map<String, dynamic> toJson() => _$LinkStudentOtpResponseDtoToJson(this);
}

/// Request DTO for `POST /api/parent/children/link/verify-otp?parent_id=...`.
@JsonSerializable()
class LinkStudentVerifyRequestDto {
  const LinkStudentVerifyRequestDto({
    required this.studentEmail,
    required this.otp,
  });

  @JsonKey(name: 'student_email')
  final String studentEmail;

  final String otp;

  factory LinkStudentVerifyRequestDto.fromJson(Map<String, dynamic> json) =>
      _$LinkStudentVerifyRequestDtoFromJson(json);

  Map<String, dynamic> toJson() => _$LinkStudentVerifyRequestDtoToJson(this);
}

/// Response DTO for `POST /api/parent/children/link/verify-otp`.
@JsonSerializable()
class LinkStudentVerifyResponseDto {
  const LinkStudentVerifyResponseDto({
    required this.message,
    required this.childId,
    required this.name,
    this.email,
  });

  final String message;

  @JsonKey(name: 'child_id')
  final String childId;

  final String name;
  final String? email;

  factory LinkStudentVerifyResponseDto.fromJson(Map<String, dynamic> json) =>
      _$LinkStudentVerifyResponseDtoFromJson(json);

  Map<String, dynamic> toJson() => _$LinkStudentVerifyResponseDtoToJson(this);
}
