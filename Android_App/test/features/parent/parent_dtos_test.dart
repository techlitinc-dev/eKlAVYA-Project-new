import 'package:flutter_test/flutter_test.dart';
import 'package:eklavya_app/features/parent/data/dto/onboarding_dtos.dart';
import 'package:eklavya_app/features/parent/data/dto/parent_dtos.dart';

void main() {
  group('Parent DTOs Serialization & Deserialization', () {
    test('SimpleRegisterRequest toJson retains exact wire names', () {
      const req = SimpleRegisterRequest(
        name: 'Rajesh Sharma',
        emailAddress: 'rajesh@example.com',
        password: 'Passw0rd123',
        repeatPassword: 'Passw0rd123',
        mobileNumber: '+919876543210',
      );

      final json = req.toJson();
      expect(json['name'], 'Rajesh Sharma');
      expect(json['email_address'], 'rajesh@example.com');
      expect(json['password'], 'Passw0rd123');
      expect(json['repeat_password'], 'Passw0rd123');
      expect(json['mobile_number'], '+919876543210');
    });

    test('AuthResponse decodes wire fields and ignores unknown keys', () {
      final json = {
        'parent_id': 'parent_uid_abc123',
        'email': 'rajesh@example.com',
        'phone': '+919876543210',
        'verification_required': false,
        'message': 'Registration successful',
        'unexpected_backend_key': 'ignore_me',
      };

      final resp = AuthResponse.fromJson(json);
      expect(resp.parentId, 'parent_uid_abc123');
      expect(resp.email, 'rajesh@example.com');
      expect(resp.phone, '+919876543210');
      expect(resp.verificationRequired, isFalse);
      expect(resp.message, 'Registration successful');
    });

    test('Verification responses decode codes and flags', () {
      final emailSend = EmailVerificationSendResponse.fromJson({
        'message': 'Verification email sent',
        'code': 'A3B7C9',
      });
      expect(emailSend.code, 'A3B7C9');

      final phoneSend = PhoneOtpSendResponse.fromJson({
        'message': 'OTP sent',
        'otp': '123456',
      });
      expect(phoneSend.otp, '123456');

      final confirm = VerificationResponse.fromJson({
        'verified': true,
        'message': 'Phone verified successfully',
      });
      expect(confirm.verified, isTrue);
    });

    test('ChildDashboard decodes full payload and tolerates nulls and empty lists', () {
      final fullJson = {
        'child_id': 'child_abc123',
        'child_name': 'Aarav Sharma',
        'overall_progress': 67.5,
        'current_streak': 5,
        'hours_studied_today': 3.5,
        'hours_studied_week': 22.0,
        'schedule_status': 'on_track',
        'days_until_exam': 45,
        'weak_areas': [
          {'subject': 'Physics', 'topic': 'Thermodynamics', 'accuracy': '45%'}
        ],
        'upcoming_tasks': [
          {'date': '2024-01-16', 'topic': 'Physics - Optics', 'duration': '2 hours'}
        ],
        'recent_test_score': 78.5,
        'last_active': '2024-01-15T18:30:00Z',
      };

      final dashboard = ChildDashboard.fromJson(fullJson);
      expect(dashboard.childId, 'child_abc123');
      expect(dashboard.childName, 'Aarav Sharma');
      expect(dashboard.overallProgress, 67.5);
      expect(dashboard.currentStreak, 5);
      expect(dashboard.weakAreas.length, 1);
      expect(dashboard.weakAreas.first['subject'], 'Physics');
      expect(dashboard.upcomingTasks.first['duration'], '2 hours');
      expect(dashboard.recentTestScore, 78.5);

      // Nullable / empty test
      final minimalJson = {
        'child_id': 'child_abc123',
      };
      final minDashboard = ChildDashboard.fromJson(minimalJson);
      expect(minDashboard.childId, 'child_abc123');
      expect(minDashboard.childName, isNull);
      expect(minDashboard.overallProgress, isNull);
      expect(minDashboard.weakAreas, isEmpty);
      expect(minDashboard.upcomingTasks, isEmpty);
      expect(minDashboard.recentTestScore, isNull);
    });

    test('WeeklyReport decodes canonical wire response', () {
      final json = {
        'child_id': 'child_abc123',
        'week_start': '2026-10-26',
        'week_end': '2026-11-01',
        'total_hours_studied': 28.5,
        'previous_week_hours': 25.0,
        'topics_completed': 12,
        'tests_taken': 3,
        'average_test_score': 76.5,
        'attendance_rate': 85.7,
        'subject_breakdown': {
          'Physics': {'hours': 10.0, 'score': 72.0}
        },
        'achievements': ['7-day streak'],
        'areas_of_concern': ['Low study attendance'],
      };

      final report = WeeklyReport.fromJson(json);
      expect(report.childId, 'child_abc123');
      expect(report.totalHoursStudied, 28.5);
      expect(report.achievements, contains('7-day streak'));
      expect(report.areasOfConcern, contains('Low study attendance'));
    });

    test('Goal and GoalUpdateRequest decode and round-trip', () {
      final goal = Goal.fromJson({
        'goal_id': 'goal_child123_1730000000',
        'child_id': 'child123',
        'goal_type': 'daily_hours',
        'target_value': 4.0,
        'current_value': 2.5,
        'status': 'active',
        'deadline': '2026-11-15',
      });
      expect(goal.goalId, 'goal_child123_1730000000');
      expect(goal.targetValue, 4.0);
      expect(goal.currentValue, 2.5);
      expect(goal.status, 'active');

      const update = GoalUpdateRequest(targetValue: 5.0, status: 'completed');
      final updateJson = update.toJson();
      expect(updateJson['target_value'], 5.0);
      expect(updateJson['status'], 'completed');
      expect(updateJson.containsKey('deadline'), isFalse);
    });

    test('NotificationSettings decodes 9 boolean toggles and copyWith works', () {
      final json = {
        'parent_id': 'parent_001',
        'missed_days_alert': true,
        'daily_summary': true,
        'test_completion': true,
        'schedule_milestones': false,
        'weekly_report': true,
        'low_performance_alert': true,
        'achievement_notifications': false,
        'email_notifications': true,
        'push_notifications': true,
      };

      final settings = NotificationSettings.fromJson(json);
      expect(settings.parentId, 'parent_001');
      expect(settings.dailySummary, isTrue);
      expect(settings.scheduleMilestones, isFalse);

      final updated = settings.copyWith(scheduleMilestones: true);
      expect(updated.scheduleMilestones, isTrue);
      expect(updated.dailySummary, isTrue);
    });

    test('OnboardingStatusResponse decodes status flags correctly', () {
      final json = {
        'preferences_completed': true,
        'child_profile_completed': true,
        'exam_selected': false,
        'onboarding_complete': false,
      };

      final status = OnboardingStatusResponse.fromJson(json);
      expect(status.preferencesCompleted, isTrue);
      expect(status.childProfileCompleted, isTrue);
      expect(status.examSelected, isFalse);
      expect(status.onboardingComplete, isFalse);
    });
  });
}

