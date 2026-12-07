import 'package:json_annotation/json_annotation.dart';

export '../../../parent/data/dto/onboarding_dtos.dart' show OnboardingStatusResponse;

part 'child_profile_dtos.g.dart';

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

/// Request body for POST `/api/onboarding/child?parent_id=<parent_id>`.
@JsonSerializable()
class ChildProfileRequest {
  const ChildProfileRequest({
    required this.name,
    required this.age,
    required this.grade,
    required this.currentLevel,
    required this.username,
    required this.password,
  });

  final String name;

  @JsonKey(fromJson: _toInt)
  final int age;

  @JsonKey(fromJson: _toInt)
  final int grade;

  @JsonKey(name: 'current_level')
  final String currentLevel;

  final String username;
  final String password;

  factory ChildProfileRequest.fromJson(Map<String, dynamic> json) =>
      _$ChildProfileRequestFromJson(json);

  Map<String, dynamic> toJson() => _$ChildProfileRequestToJson(this);
}

/// Response model for child profile (POST 201, GET 200, PUT 200).
/// Never contains a password field.
@JsonSerializable()
class ChildProfileResponse {
  const ChildProfileResponse({
    required this.childId,
    required this.parentId,
    required this.name,
    required this.age,
    required this.grade,
    required this.currentLevel,
    required this.username,
    this.createdAt,
    this.updatedAt,
  });

  @JsonKey(name: 'child_id')
  final String childId;

  @JsonKey(name: 'parent_id')
  final String parentId;

  final String name;

  @JsonKey(fromJson: _toInt)
  final int age;

  @JsonKey(fromJson: _toInt)
  final int grade;

  @JsonKey(name: 'current_level')
  final String currentLevel;

  final String username;

  @JsonKey(name: 'created_at', fromJson: _dateToString)
  final String? createdAt;

  @JsonKey(name: 'updated_at', fromJson: _dateToString)
  final String? updatedAt;

  factory ChildProfileResponse.fromJson(Map<String, dynamic> json) =>
      _$ChildProfileResponseFromJson(json);

  Map<String, dynamic> toJson() => _$ChildProfileResponseToJson(this);
}

/// Partial update request for PUT `/api/onboarding/child/{child_id}?parent_id=<parent_id>`.
/// All fields are optional. Null fields are omitted from JSON serialization.
@JsonSerializable(includeIfNull: false)
class ChildProfileUpdate {
  const ChildProfileUpdate({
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

  factory ChildProfileUpdate.fromJson(Map<String, dynamic> json) =>
      _$ChildProfileUpdateFromJson(json);

  Map<String, dynamic> toJson() => _$ChildProfileUpdateToJson(this);
}

/// Response model for DELETE `/api/onboarding/child/{child_id}?parent_id=<parent_id>`.
@JsonSerializable()
class ChildProfileDeleteResponse {
  const ChildProfileDeleteResponse({
    required this.message,
  });

  final String message;

  factory ChildProfileDeleteResponse.fromJson(Map<String, dynamic> json) =>
      _$ChildProfileDeleteResponseFromJson(json);

  Map<String, dynamic> toJson() => _$ChildProfileDeleteResponseToJson(this);
}
