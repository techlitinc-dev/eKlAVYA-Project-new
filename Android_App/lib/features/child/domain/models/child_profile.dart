import 'package:flutter/foundation.dart';

/// Academic class/grade choices supported by parent child management forms.
enum ChildGradeOption {
  class6(6, 'Class 6'),
  class7(7, 'Class 7'),
  class8(8, 'Class 8'),
  class9(9, 'Class 9'),
  class10(10, 'Class 10'),
  class11(11, 'Class 11'),
  class12(12, 'Class 12'),
  dropper(13, 'Dropper (13)');

  const ChildGradeOption(this.value, this.label);

  final int value;
  final String label;

  static ChildGradeOption? fromValue(int? grade) {
    if (grade == null) return null;
    for (final option in ChildGradeOption.values) {
      if (option.value == grade) return option;
    }
    return null;
  }
}

/// Preparation level enum matching backend `current_level` values.
enum ChildLevelOption {
  beginner('beginner', 'Beginner'),
  intermediate('intermediate', 'Intermediate'),
  advanced('advanced', 'Advanced');

  const ChildLevelOption(this.wireValue, this.label);

  final String wireValue;
  final String label;

  static ChildLevelOption? fromWireValue(String? raw) {
    if (raw == null) return null;
    final clean = raw.trim().toLowerCase();
    for (final option in ChildLevelOption.values) {
      if (option.wireValue == clean) return option;
    }
    return null;
  }
}

/// Target competitive exam choices.
enum ChildExamOption {
  jee('JEE', 'JEE Main & Advanced', 'JEE'),
  neet('NEET', 'NEET UG', 'NEET'),
  mhtCet('MHT_CET', 'MHT-CET', 'MHT-CET'),
  foundation('FOUNDATION', 'Foundation', 'Foundation');

  const ChildExamOption(this.wireValue, this.label, this.shortLabel);

  final String wireValue;
  final String label;
  final String shortLabel;

  static ChildExamOption fromWireValue(String? raw) {
    final clean = (raw ?? '').trim().toUpperCase();
    for (final option in ChildExamOption.values) {
      if (option.wireValue == clean) return option;
    }
    return ChildExamOption.jee;
  }
}

/// Domain model representing a parent-managed child/student profile.
@immutable
class ChildProfile {
  const ChildProfile({
    required this.childId,
    required this.name,
    required this.age,
    required this.grade,
    required this.currentLevel,
    this.exam,
    required this.username,
    this.email,
    this.parentId,
    this.createdAt,
    this.updatedAt,
  });

  final String childId;
  final String name;
  final int age;
  final int grade;
  final String currentLevel;
  final String? exam;
  final String username;
  final String? email;
  final String? parentId;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  String get initial {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return '?';
    return trimmed[0].toUpperCase();
  }

  ChildProfile copyWith({
    String? childId,
    String? name,
    int? age,
    int? grade,
    String? currentLevel,
    String? Function()? exam,
    String? username,
    String? Function()? email,
    String? Function()? parentId,
    DateTime? Function()? createdAt,
    DateTime? Function()? updatedAt,
  }) {
    return ChildProfile(
      childId: childId ?? this.childId,
      name: name ?? this.name,
      age: age ?? this.age,
      grade: grade ?? this.grade,
      currentLevel: currentLevel ?? this.currentLevel,
      exam: exam != null ? exam() : this.exam,
      username: username ?? this.username,
      email: email != null ? email() : this.email,
      parentId: parentId != null ? parentId() : this.parentId,
      createdAt: createdAt != null ? createdAt() : this.createdAt,
      updatedAt: updatedAt != null ? updatedAt() : this.updatedAt,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ChildProfile &&
          runtimeType == other.runtimeType &&
          childId == other.childId &&
          name == other.name &&
          age == other.age &&
          grade == other.grade &&
          currentLevel == other.currentLevel &&
          exam == other.exam &&
          username == other.username &&
          email == other.email &&
          parentId == other.parentId &&
          createdAt == other.createdAt &&
          updatedAt == other.updatedAt;

  @override
  int get hashCode => Object.hash(
        childId,
        name,
        age,
        grade,
        currentLevel,
        exam,
        username,
        email,
        parentId,
        createdAt,
        updatedAt,
      );
}

/// One-time credential payload returned to the parent immediately upon creation.
@immutable
class CreateChildResult {
  const CreateChildResult({
    required this.profile,
    required this.username,
    required this.temporaryPassword,
  });

  final ChildProfile profile;
  final String username;
  final String temporaryPassword;
}

/// Metadata returned when requesting a link OTP (never includes the code).
@immutable
class LinkOtpChallenge {
  const LinkOtpChallenge({
    required this.message,
    required this.studentEmail,
    required this.expiresInMinutes,
    this.deliveryStatus,
  });

  final String message;
  final String studentEmail;
  final int expiresInMinutes;
  final String? deliveryStatus;
}

/// Result returned when linking an existing student succeeds.
@immutable
class LinkChildOutcome {
  const LinkChildOutcome({
    required this.message,
    required this.childId,
    required this.name,
    this.email,
  });

  final String message;
  final String childId;
  final String name;
  final String? email;
}
