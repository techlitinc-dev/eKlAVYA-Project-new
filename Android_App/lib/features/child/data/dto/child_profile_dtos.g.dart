// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'child_profile_dtos.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

ChildProfileRequest _$ChildProfileRequestFromJson(Map<String, dynamic> json) =>
    ChildProfileRequest(
      name: json['name'] as String,
      age: _toInt(json['age']),
      grade: _toInt(json['grade']),
      currentLevel: json['current_level'] as String,
      username: json['username'] as String,
      password: json['password'] as String,
    );

Map<String, dynamic> _$ChildProfileRequestToJson(
  ChildProfileRequest instance,
) => <String, dynamic>{
  'name': instance.name,
  'age': instance.age,
  'grade': instance.grade,
  'current_level': instance.currentLevel,
  'username': instance.username,
  'password': instance.password,
};

ChildProfileResponse _$ChildProfileResponseFromJson(
  Map<String, dynamic> json,
) => ChildProfileResponse(
  childId: json['child_id'] as String,
  parentId: json['parent_id'] as String,
  name: json['name'] as String,
  age: _toInt(json['age']),
  grade: _toInt(json['grade']),
  currentLevel: json['current_level'] as String,
  username: json['username'] as String,
  createdAt: _dateToString(json['created_at']),
  updatedAt: _dateToString(json['updated_at']),
);

Map<String, dynamic> _$ChildProfileResponseToJson(
  ChildProfileResponse instance,
) => <String, dynamic>{
  'child_id': instance.childId,
  'parent_id': instance.parentId,
  'name': instance.name,
  'age': instance.age,
  'grade': instance.grade,
  'current_level': instance.currentLevel,
  'username': instance.username,
  'created_at': instance.createdAt,
  'updated_at': instance.updatedAt,
};

ChildProfileUpdate _$ChildProfileUpdateFromJson(Map<String, dynamic> json) =>
    ChildProfileUpdate(
      name: json['name'] as String?,
      age: (json['age'] as num?)?.toInt(),
      grade: (json['grade'] as num?)?.toInt(),
      currentLevel: json['current_level'] as String?,
      username: json['username'] as String?,
      password: json['password'] as String?,
    );

Map<String, dynamic> _$ChildProfileUpdateToJson(ChildProfileUpdate instance) =>
    <String, dynamic>{
      'name': ?instance.name,
      'age': ?instance.age,
      'grade': ?instance.grade,
      'current_level': ?instance.currentLevel,
      'username': ?instance.username,
      'password': ?instance.password,
    };

ChildProfileDeleteResponse _$ChildProfileDeleteResponseFromJson(
  Map<String, dynamic> json,
) => ChildProfileDeleteResponse(message: json['message'] as String);

Map<String, dynamic> _$ChildProfileDeleteResponseToJson(
  ChildProfileDeleteResponse instance,
) => <String, dynamic>{'message': instance.message};
