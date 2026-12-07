import 'package:json_annotation/json_annotation.dart';

part 'parent_dtos.g.dart';

/// Request model for simple parent registration.
@JsonSerializable()
class SimpleRegisterRequest {
  const SimpleRegisterRequest({
    required this.name,
    required this.emailAddress,
    required this.password,
    required this.repeatPassword,
    this.mobileNumber = '+91XXXXXXXXXX',
  });

  factory SimpleRegisterRequest.fromJson(Map<String, dynamic> json) =>
      _$SimpleRegisterRequestFromJson(json);

  final String name;

  @JsonKey(name: 'email_address')
  final String emailAddress;

  final String password;

  @JsonKey(name: 'repeat_password')
  final String repeatPassword;

  @JsonKey(name: 'mobile_number')
  final String mobileNumber;

  Map<String, dynamic> toJson() => _$SimpleRegisterRequestToJson(this);
}

/// Request model for alternate email registration.
@JsonSerializable()
class EmailRegisterRequest {
  const EmailRegisterRequest({
    required this.email,
    required this.password,
    this.language = 'en',
  });

  factory EmailRegisterRequest.fromJson(Map<String, dynamic> json) =>
      _$EmailRegisterRequestFromJson(json);

  final String email;
  final String password;
  final String language;

  Map<String, dynamic> toJson() => _$EmailRegisterRequestToJson(this);
}

/// Request model for alternate phone registration.
@JsonSerializable()
class PhoneRegisterRequest {
  const PhoneRegisterRequest({
    required this.phone,
    this.language = 'en',
  });

  factory PhoneRegisterRequest.fromJson(Map<String, dynamic> json) =>
      _$PhoneRegisterRequestFromJson(json);

  final String phone;
  final String language;

  Map<String, dynamic> toJson() => _$PhoneRegisterRequestToJson(this);
}

/// Request model for alternate Google registration.
@JsonSerializable()
class GoogleRegisterRequest {
  const GoogleRegisterRequest({
    required this.idToken,
    this.language = 'en',
  });

  factory GoogleRegisterRequest.fromJson(Map<String, dynamic> json) =>
      _$GoogleRegisterRequestFromJson(json);

  @JsonKey(name: 'id_token')
  final String idToken;

  final String language;

  Map<String, dynamic> toJson() => _$GoogleRegisterRequestToJson(this);
}

/// Response model for registration endpoints.
@JsonSerializable()
class AuthResponse {
  const AuthResponse({
    required this.parentId,
    this.email,
    this.phone,
    this.verificationRequired = false,
    this.message,
  });

  factory AuthResponse.fromJson(Map<String, dynamic> json) =>
      _$AuthResponseFromJson(json);

  @JsonKey(name: 'parent_id')
  final String parentId;

  final String? email;
  final String? phone;

  @JsonKey(name: 'verification_required')
  final bool verificationRequired;

  final String? message;

  Map<String, dynamic> toJson() => _$AuthResponseToJson(this);
}

/// Request to send email verification code.
@JsonSerializable()
class EmailVerificationSendRequest {
  const EmailVerificationSendRequest({required this.email});

  factory EmailVerificationSendRequest.fromJson(Map<String, dynamic> json) =>
      _$EmailVerificationSendRequestFromJson(json);

  final String email;

  Map<String, dynamic> toJson() => _$EmailVerificationSendRequestToJson(this);
}

/// Response for email verification send.
@JsonSerializable()
class EmailVerificationSendResponse {
  const EmailVerificationSendResponse({
    this.message,
    this.code,
  });

  factory EmailVerificationSendResponse.fromJson(Map<String, dynamic> json) =>
      _$EmailVerificationSendResponseFromJson(json);

  final String? message;
  final String? code;

  Map<String, dynamic> toJson() => _$EmailVerificationSendResponseToJson(this);
}

/// Request to confirm email verification code.
@JsonSerializable()
class EmailVerificationConfirmRequest {
  const EmailVerificationConfirmRequest({
    required this.email,
    required this.code,
  });

  factory EmailVerificationConfirmRequest.fromJson(Map<String, dynamic> json) =>
      _$EmailVerificationConfirmRequestFromJson(json);

  final String email;
  final String code;

  Map<String, dynamic> toJson() => _$EmailVerificationConfirmRequestToJson(this);
}

/// General verification confirmation response.
@JsonSerializable()
class VerificationResponse {
  const VerificationResponse({
    required this.verified,
    this.message,
  });

  factory VerificationResponse.fromJson(Map<String, dynamic> json) =>
      _$VerificationResponseFromJson(json);

  final bool verified;
  final String? message;

  Map<String, dynamic> toJson() => _$VerificationResponseToJson(this);
}

/// Request to send phone verification OTP.
@JsonSerializable()
class PhoneOtpSendRequest {
  const PhoneOtpSendRequest({required this.phone});

  factory PhoneOtpSendRequest.fromJson(Map<String, dynamic> json) =>
      _$PhoneOtpSendRequestFromJson(json);

  final String phone;

  Map<String, dynamic> toJson() => _$PhoneOtpSendRequestToJson(this);
}

/// Response for phone OTP send.
@JsonSerializable()
class PhoneOtpSendResponse {
  const PhoneOtpSendResponse({
    this.message,
    this.otp,
  });

  factory PhoneOtpSendResponse.fromJson(Map<String, dynamic> json) =>
      _$PhoneOtpSendResponseFromJson(json);

  final String? message;
  final String? otp;

  Map<String, dynamic> toJson() => _$PhoneOtpSendResponseToJson(this);
}

/// Request to confirm phone OTP.
@JsonSerializable()
class PhoneOtpConfirmRequest {
  const PhoneOtpConfirmRequest({
    required this.phone,
    required this.otp,
  });

  factory PhoneOtpConfirmRequest.fromJson(Map<String, dynamic> json) =>
      _$PhoneOtpConfirmRequestFromJson(json);

  final String phone;
  final String otp;

  Map<String, dynamic> toJson() => _$PhoneOtpConfirmRequestToJson(this);
}

/// Dashboard data for a child.
@JsonSerializable()
class ChildDashboard {
  const ChildDashboard({
    required this.childId,
    this.childName,
    this.overallProgress,
    this.currentStreak,
    this.hoursStudiedToday,
    this.hoursStudiedWeek,
    this.scheduleStatus,
    this.daysUntilExam,
    this.weakAreas = const [],
    this.upcomingTasks = const [],
    this.recentTestScore,
    this.lastActive,
  });

  factory ChildDashboard.fromJson(Map<String, dynamic> json) =>
      _$ChildDashboardFromJson(json);

  @JsonKey(name: 'child_id')
  final String childId;

  @JsonKey(name: 'child_name')
  final String? childName;

  @JsonKey(name: 'overall_progress')
  final double? overallProgress;

  @JsonKey(name: 'current_streak')
  final int? currentStreak;

  @JsonKey(name: 'hours_studied_today')
  final double? hoursStudiedToday;

  @JsonKey(name: 'hours_studied_week')
  final double? hoursStudiedWeek;

  @JsonKey(name: 'schedule_status')
  final String? scheduleStatus;

  @JsonKey(name: 'days_until_exam')
  final int? daysUntilExam;

  @JsonKey(name: 'weak_areas')
  final List<Map<String, dynamic>> weakAreas;

  @JsonKey(name: 'upcoming_tasks')
  final List<Map<String, dynamic>> upcomingTasks;

  @JsonKey(name: 'recent_test_score')
  final double? recentTestScore;

  @JsonKey(name: 'last_active')
  final String? lastActive;

  Map<String, dynamic> toJson() => _$ChildDashboardToJson(this);
}

/// Weekly report data.
@JsonSerializable()
class WeeklyReport {
  const WeeklyReport({
    required this.childId,
    required this.weekStart,
    required this.weekEnd,
    this.totalHoursStudied,
    this.previousWeekHours,
    this.topicsCompleted,
    this.testsTaken,
    this.averageTestScore,
    this.attendanceRate,
    this.subjectBreakdown,
    this.achievements = const [],
    this.areasOfConcern = const [],
  });

  factory WeeklyReport.fromJson(Map<String, dynamic> json) =>
      _$WeeklyReportFromJson(json);

  @JsonKey(name: 'child_id')
  final String childId;

  @JsonKey(name: 'week_start')
  final String weekStart;

  @JsonKey(name: 'week_end')
  final String weekEnd;

  @JsonKey(name: 'total_hours_studied')
  final double? totalHoursStudied;

  @JsonKey(name: 'previous_week_hours')
  final double? previousWeekHours;

  @JsonKey(name: 'topics_completed')
  final int? topicsCompleted;

  @JsonKey(name: 'tests_taken')
  final int? testsTaken;

  @JsonKey(name: 'average_test_score')
  final double? averageTestScore;

  @JsonKey(name: 'attendance_rate')
  final double? attendanceRate;

  @JsonKey(name: 'subject_breakdown')
  final Map<String, dynamic>? subjectBreakdown;

  final List<String> achievements;

  @JsonKey(name: 'areas_of_concern')
  final List<String> areasOfConcern;

  Map<String, dynamic> toJson() => _$WeeklyReportToJson(this);
}

/// Goal representation.
@JsonSerializable()
class Goal {
  const Goal({
    required this.goalId,
    required this.childId,
    required this.goalType,
    required this.targetValue,
    this.currentValue = 0.0,
    this.status = 'active',
    this.deadline,
    this.createdAt,
    this.completedAt,
  });

  factory Goal.fromJson(Map<String, dynamic> json) => _$GoalFromJson(json);

  @JsonKey(name: 'goal_id')
  final String goalId;

  @JsonKey(name: 'child_id')
  final String childId;

  @JsonKey(name: 'goal_type')
  final String goalType;

  @JsonKey(name: 'target_value')
  final double targetValue;

  @JsonKey(name: 'current_value', defaultValue: 0.0)
  final double currentValue;

  @JsonKey(defaultValue: 'active')
  final String status;

  final String? deadline;

  @JsonKey(name: 'created_at')
  final String? createdAt;

  @JsonKey(name: 'completed_at')
  final String? completedAt;

  Map<String, dynamic> toJson() => _$GoalToJson(this);
}

/// Request to create a new goal.
@JsonSerializable()
class GoalRequest {
  const GoalRequest({
    required this.childId,
    required this.goalType,
    required this.targetValue,
    this.deadline,
  });

  factory GoalRequest.fromJson(Map<String, dynamic> json) =>
      _$GoalRequestFromJson(json);

  @JsonKey(name: 'child_id')
  final String childId;

  @JsonKey(name: 'goal_type')
  final String goalType;

  @JsonKey(name: 'target_value')
  final double targetValue;

  final String? deadline;

  Map<String, dynamic> toJson() => _$GoalRequestToJson(this);
}

/// Request to update an existing goal.
@JsonSerializable(includeIfNull: false)
class GoalUpdateRequest {
  const GoalUpdateRequest({
    this.targetValue,
    this.deadline,
    this.status,
  });

  factory GoalUpdateRequest.fromJson(Map<String, dynamic> json) =>
      _$GoalUpdateRequestFromJson(json);

  @JsonKey(name: 'target_value')
  final double? targetValue;

  final String? deadline;
  final String? status;

  Map<String, dynamic> toJson() => _$GoalUpdateRequestToJson(this);
}

/// Notification settings for a parent.
@JsonSerializable()
class NotificationSettings {
  const NotificationSettings({
    required this.parentId,
    this.missedDaysAlert = true,
    this.dailySummary = false,
    this.testCompletion = true,
    this.scheduleMilestones = true,
    this.weeklyReport = true,
    this.lowPerformanceAlert = true,
    this.achievementNotifications = true,
    this.emailNotifications = true,
    this.pushNotifications = false,
  });

  factory NotificationSettings.fromJson(Map<String, dynamic> json) =>
      _$NotificationSettingsFromJson(json);

  @JsonKey(name: 'parent_id')
  final String parentId;

  @JsonKey(name: 'missed_days_alert', defaultValue: true)
  final bool missedDaysAlert;

  @JsonKey(name: 'daily_summary', defaultValue: false)
  final bool dailySummary;

  @JsonKey(name: 'test_completion', defaultValue: true)
  final bool testCompletion;

  @JsonKey(name: 'schedule_milestones', defaultValue: true)
  final bool scheduleMilestones;

  @JsonKey(name: 'weekly_report', defaultValue: true)
  final bool weeklyReport;

  @JsonKey(name: 'low_performance_alert', defaultValue: true)
  final bool lowPerformanceAlert;

  @JsonKey(name: 'achievement_notifications', defaultValue: true)
  final bool achievementNotifications;

  @JsonKey(name: 'email_notifications', defaultValue: true)
  final bool emailNotifications;

  @JsonKey(name: 'push_notifications', defaultValue: false)
  final bool pushNotifications;

  NotificationSettings copyWith({
    String? parentId,
    bool? missedDaysAlert,
    bool? dailySummary,
    bool? testCompletion,
    bool? scheduleMilestones,
    bool? weeklyReport,
    bool? lowPerformanceAlert,
    bool? achievementNotifications,
    bool? emailNotifications,
    bool? pushNotifications,
  }) {
    return NotificationSettings(
      parentId: parentId ?? this.parentId,
      missedDaysAlert: missedDaysAlert ?? this.missedDaysAlert,
      dailySummary: dailySummary ?? this.dailySummary,
      testCompletion: testCompletion ?? this.testCompletion,
      scheduleMilestones: scheduleMilestones ?? this.scheduleMilestones,
      weeklyReport: weeklyReport ?? this.weeklyReport,
      lowPerformanceAlert: lowPerformanceAlert ?? this.lowPerformanceAlert,
      achievementNotifications: achievementNotifications ?? this.achievementNotifications,
      emailNotifications: emailNotifications ?? this.emailNotifications,
      pushNotifications: pushNotifications ?? this.pushNotifications,
    );
  }

  Map<String, dynamic> toJson() => _$NotificationSettingsToJson(this);
}
