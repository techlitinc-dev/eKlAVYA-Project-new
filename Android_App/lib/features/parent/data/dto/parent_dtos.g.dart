// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'parent_dtos.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

SimpleRegisterRequest _$SimpleRegisterRequestFromJson(
  Map<String, dynamic> json,
) => SimpleRegisterRequest(
  name: json['name'] as String,
  emailAddress: json['email_address'] as String,
  password: json['password'] as String,
  repeatPassword: json['repeat_password'] as String,
  mobileNumber: json['mobile_number'] as String? ?? '+91XXXXXXXXXX',
);

Map<String, dynamic> _$SimpleRegisterRequestToJson(
  SimpleRegisterRequest instance,
) => <String, dynamic>{
  'name': instance.name,
  'email_address': instance.emailAddress,
  'password': instance.password,
  'repeat_password': instance.repeatPassword,
  'mobile_number': instance.mobileNumber,
};

EmailRegisterRequest _$EmailRegisterRequestFromJson(
  Map<String, dynamic> json,
) => EmailRegisterRequest(
  email: json['email'] as String,
  password: json['password'] as String,
  language: json['language'] as String? ?? 'en',
);

Map<String, dynamic> _$EmailRegisterRequestToJson(
  EmailRegisterRequest instance,
) => <String, dynamic>{
  'email': instance.email,
  'password': instance.password,
  'language': instance.language,
};

PhoneRegisterRequest _$PhoneRegisterRequestFromJson(
  Map<String, dynamic> json,
) => PhoneRegisterRequest(
  phone: json['phone'] as String,
  language: json['language'] as String? ?? 'en',
);

Map<String, dynamic> _$PhoneRegisterRequestToJson(
  PhoneRegisterRequest instance,
) => <String, dynamic>{'phone': instance.phone, 'language': instance.language};

GoogleRegisterRequest _$GoogleRegisterRequestFromJson(
  Map<String, dynamic> json,
) => GoogleRegisterRequest(
  idToken: json['id_token'] as String,
  language: json['language'] as String? ?? 'en',
);

Map<String, dynamic> _$GoogleRegisterRequestToJson(
  GoogleRegisterRequest instance,
) => <String, dynamic>{
  'id_token': instance.idToken,
  'language': instance.language,
};

AuthResponse _$AuthResponseFromJson(Map<String, dynamic> json) => AuthResponse(
  parentId: json['parent_id'] as String,
  email: json['email'] as String?,
  phone: json['phone'] as String?,
  verificationRequired: json['verification_required'] as bool? ?? false,
  message: json['message'] as String?,
);

Map<String, dynamic> _$AuthResponseToJson(AuthResponse instance) =>
    <String, dynamic>{
      'parent_id': instance.parentId,
      'email': instance.email,
      'phone': instance.phone,
      'verification_required': instance.verificationRequired,
      'message': instance.message,
    };

EmailVerificationSendRequest _$EmailVerificationSendRequestFromJson(
  Map<String, dynamic> json,
) => EmailVerificationSendRequest(email: json['email'] as String);

Map<String, dynamic> _$EmailVerificationSendRequestToJson(
  EmailVerificationSendRequest instance,
) => <String, dynamic>{'email': instance.email};

EmailVerificationSendResponse _$EmailVerificationSendResponseFromJson(
  Map<String, dynamic> json,
) => EmailVerificationSendResponse(
  message: json['message'] as String?,
  code: json['code'] as String?,
);

Map<String, dynamic> _$EmailVerificationSendResponseToJson(
  EmailVerificationSendResponse instance,
) => <String, dynamic>{'message': instance.message, 'code': instance.code};

EmailVerificationConfirmRequest _$EmailVerificationConfirmRequestFromJson(
  Map<String, dynamic> json,
) => EmailVerificationConfirmRequest(
  email: json['email'] as String,
  code: json['code'] as String,
);

Map<String, dynamic> _$EmailVerificationConfirmRequestToJson(
  EmailVerificationConfirmRequest instance,
) => <String, dynamic>{'email': instance.email, 'code': instance.code};

VerificationResponse _$VerificationResponseFromJson(
  Map<String, dynamic> json,
) => VerificationResponse(
  verified: json['verified'] as bool,
  message: json['message'] as String?,
);

Map<String, dynamic> _$VerificationResponseToJson(
  VerificationResponse instance,
) => <String, dynamic>{
  'verified': instance.verified,
  'message': instance.message,
};

PhoneOtpSendRequest _$PhoneOtpSendRequestFromJson(Map<String, dynamic> json) =>
    PhoneOtpSendRequest(phone: json['phone'] as String);

Map<String, dynamic> _$PhoneOtpSendRequestToJson(
  PhoneOtpSendRequest instance,
) => <String, dynamic>{'phone': instance.phone};

PhoneOtpSendResponse _$PhoneOtpSendResponseFromJson(
  Map<String, dynamic> json,
) => PhoneOtpSendResponse(
  message: json['message'] as String?,
  otp: json['otp'] as String?,
);

Map<String, dynamic> _$PhoneOtpSendResponseToJson(
  PhoneOtpSendResponse instance,
) => <String, dynamic>{'message': instance.message, 'otp': instance.otp};

PhoneOtpConfirmRequest _$PhoneOtpConfirmRequestFromJson(
  Map<String, dynamic> json,
) => PhoneOtpConfirmRequest(
  phone: json['phone'] as String,
  otp: json['otp'] as String,
);

Map<String, dynamic> _$PhoneOtpConfirmRequestToJson(
  PhoneOtpConfirmRequest instance,
) => <String, dynamic>{'phone': instance.phone, 'otp': instance.otp};

ChildDashboard _$ChildDashboardFromJson(Map<String, dynamic> json) =>
    ChildDashboard(
      childId: json['child_id'] as String,
      childName: json['child_name'] as String?,
      overallProgress: (json['overall_progress'] as num?)?.toDouble(),
      currentStreak: (json['current_streak'] as num?)?.toInt(),
      hoursStudiedToday: (json['hours_studied_today'] as num?)?.toDouble(),
      hoursStudiedWeek: (json['hours_studied_week'] as num?)?.toDouble(),
      scheduleStatus: json['schedule_status'] as String?,
      daysUntilExam: (json['days_until_exam'] as num?)?.toInt(),
      weakAreas:
          (json['weak_areas'] as List<dynamic>?)
              ?.map((e) => e as Map<String, dynamic>)
              .toList() ??
          const [],
      upcomingTasks:
          (json['upcoming_tasks'] as List<dynamic>?)
              ?.map((e) => e as Map<String, dynamic>)
              .toList() ??
          const [],
      recentTestScore: (json['recent_test_score'] as num?)?.toDouble(),
      lastActive: json['last_active'] as String?,
    );

Map<String, dynamic> _$ChildDashboardToJson(ChildDashboard instance) =>
    <String, dynamic>{
      'child_id': instance.childId,
      'child_name': instance.childName,
      'overall_progress': instance.overallProgress,
      'current_streak': instance.currentStreak,
      'hours_studied_today': instance.hoursStudiedToday,
      'hours_studied_week': instance.hoursStudiedWeek,
      'schedule_status': instance.scheduleStatus,
      'days_until_exam': instance.daysUntilExam,
      'weak_areas': instance.weakAreas,
      'upcoming_tasks': instance.upcomingTasks,
      'recent_test_score': instance.recentTestScore,
      'last_active': instance.lastActive,
    };

WeeklyReport _$WeeklyReportFromJson(Map<String, dynamic> json) => WeeklyReport(
  childId: json['child_id'] as String,
  weekStart: json['week_start'] as String,
  weekEnd: json['week_end'] as String,
  totalHoursStudied: (json['total_hours_studied'] as num?)?.toDouble(),
  previousWeekHours: (json['previous_week_hours'] as num?)?.toDouble(),
  topicsCompleted: (json['topics_completed'] as num?)?.toInt(),
  testsTaken: (json['tests_taken'] as num?)?.toInt(),
  averageTestScore: (json['average_test_score'] as num?)?.toDouble(),
  attendanceRate: (json['attendance_rate'] as num?)?.toDouble(),
  subjectBreakdown: json['subject_breakdown'] as Map<String, dynamic>?,
  achievements:
      (json['achievements'] as List<dynamic>?)
          ?.map((e) => e as String)
          .toList() ??
      const [],
  areasOfConcern:
      (json['areas_of_concern'] as List<dynamic>?)
          ?.map((e) => e as String)
          .toList() ??
      const [],
);

Map<String, dynamic> _$WeeklyReportToJson(WeeklyReport instance) =>
    <String, dynamic>{
      'child_id': instance.childId,
      'week_start': instance.weekStart,
      'week_end': instance.weekEnd,
      'total_hours_studied': instance.totalHoursStudied,
      'previous_week_hours': instance.previousWeekHours,
      'topics_completed': instance.topicsCompleted,
      'tests_taken': instance.testsTaken,
      'average_test_score': instance.averageTestScore,
      'attendance_rate': instance.attendanceRate,
      'subject_breakdown': instance.subjectBreakdown,
      'achievements': instance.achievements,
      'areas_of_concern': instance.areasOfConcern,
    };

Goal _$GoalFromJson(Map<String, dynamic> json) => Goal(
  goalId: json['goal_id'] as String,
  childId: json['child_id'] as String,
  goalType: json['goal_type'] as String,
  targetValue: (json['target_value'] as num).toDouble(),
  currentValue: (json['current_value'] as num?)?.toDouble() ?? 0.0,
  status: json['status'] as String? ?? 'active',
  deadline: json['deadline'] as String?,
  createdAt: json['created_at'] as String?,
  completedAt: json['completed_at'] as String?,
);

Map<String, dynamic> _$GoalToJson(Goal instance) => <String, dynamic>{
  'goal_id': instance.goalId,
  'child_id': instance.childId,
  'goal_type': instance.goalType,
  'target_value': instance.targetValue,
  'current_value': instance.currentValue,
  'status': instance.status,
  'deadline': instance.deadline,
  'created_at': instance.createdAt,
  'completed_at': instance.completedAt,
};

GoalRequest _$GoalRequestFromJson(Map<String, dynamic> json) => GoalRequest(
  childId: json['child_id'] as String,
  goalType: json['goal_type'] as String,
  targetValue: (json['target_value'] as num).toDouble(),
  deadline: json['deadline'] as String?,
);

Map<String, dynamic> _$GoalRequestToJson(GoalRequest instance) =>
    <String, dynamic>{
      'child_id': instance.childId,
      'goal_type': instance.goalType,
      'target_value': instance.targetValue,
      'deadline': instance.deadline,
    };

GoalUpdateRequest _$GoalUpdateRequestFromJson(Map<String, dynamic> json) =>
    GoalUpdateRequest(
      targetValue: (json['target_value'] as num?)?.toDouble(),
      deadline: json['deadline'] as String?,
      status: json['status'] as String?,
    );

Map<String, dynamic> _$GoalUpdateRequestToJson(GoalUpdateRequest instance) =>
    <String, dynamic>{
      'target_value': ?instance.targetValue,
      'deadline': ?instance.deadline,
      'status': ?instance.status,
    };

NotificationSettings _$NotificationSettingsFromJson(
  Map<String, dynamic> json,
) => NotificationSettings(
  parentId: json['parent_id'] as String,
  missedDaysAlert: json['missed_days_alert'] as bool? ?? true,
  dailySummary: json['daily_summary'] as bool? ?? false,
  testCompletion: json['test_completion'] as bool? ?? true,
  scheduleMilestones: json['schedule_milestones'] as bool? ?? true,
  weeklyReport: json['weekly_report'] as bool? ?? true,
  lowPerformanceAlert: json['low_performance_alert'] as bool? ?? true,
  achievementNotifications: json['achievement_notifications'] as bool? ?? true,
  emailNotifications: json['email_notifications'] as bool? ?? true,
  pushNotifications: json['push_notifications'] as bool? ?? false,
);

Map<String, dynamic> _$NotificationSettingsToJson(
  NotificationSettings instance,
) => <String, dynamic>{
  'parent_id': instance.parentId,
  'missed_days_alert': instance.missedDaysAlert,
  'daily_summary': instance.dailySummary,
  'test_completion': instance.testCompletion,
  'schedule_milestones': instance.scheduleMilestones,
  'weekly_report': instance.weeklyReport,
  'low_performance_alert': instance.lowPerformanceAlert,
  'achievement_notifications': instance.achievementNotifications,
  'email_notifications': instance.emailNotifications,
  'push_notifications': instance.pushNotifications,
};
