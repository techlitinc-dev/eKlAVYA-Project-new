import 'package:flutter_test/flutter_test.dart';
import 'package:eklavya_app/features/schedule/data/dto/schedule_dtos.dart';

void main() {
  group('Schedule DTOs Serialization Tests', () {
    test('ScheduleRequest serializes and deserializes correctly', () {
      const request = ScheduleRequest(
        studentId: 'child_123',
        analyticsId: 'analytics_456',
        examType: 'JEE_MAIN',
        examDate: '2027-04-15',
        dailyStudyHours: 4.5,
        preferences: {'preferred_subject': 'Physics'},
      );

      final json = request.toJson();
      expect(json['student_id'], 'child_123');
      expect(json['analytics_id'], 'analytics_456');
      expect(json['exam_type'], 'JEE_MAIN');
      expect(json['exam_date'], '2027-04-15');
      expect(json['daily_study_hours'], 4.5);
      expect(json['preferences'], {'preferred_subject': 'Physics'});

      final fromJson = ScheduleRequest.fromJson(json);
      expect(fromJson.studentId, 'child_123');
      expect(fromJson.dailyStudyHours, 4.5);
    });

    test('TopicPriority parses valid JSON and handles num conversion', () {
      final json = {
        'topic': 'Thermodynamics',
        'subject': 'Physics',
        'priority_score': '300.5',
        'current_accuracy': 25,
        'target_accuracy': 75.0,
        'weightage': 4,
        'estimated_hours': '12.0',
        'difficulty': 'medium',
        'priority_level': 'critical',
      };

      final topic = TopicPriority.fromJson(json);
      expect(topic.topic, 'Thermodynamics');
      expect(topic.subject, 'Physics');
      expect(topic.priorityScore, 300.5);
      expect(topic.currentAccuracy, 25.0);
      expect(topic.targetAccuracy, 75.0);
      expect(topic.weightage, 4.0);
      expect(topic.estimatedHours, 12.0);
      expect(topic.difficulty, 'medium');
      expect(topic.priorityLevel, 'critical');
    });

    test('DailyTopic and ScheduleDay serialize with defensive defaults', () {
      final dayJson = {
        'day_number': '1',
        'schedule_date': '2026-11-20',
        'subjects': ['Physics', 'Chemistry'],
        'topics': [
          {
            'topic': 'Rotational Motion',
            'subject': 'Physics',
            'priority': 'high',
            'estimated_hours': 2.5,
            'subtopics': ['Moment of Inertia', 'Torque'],
            'resources': ['NCERT Chapter 7'],
            'goals': ['Master angular momentum'],
          }
        ],
        'total_hours': '4.0',
        'milestones': ['Complete basic problems'],
        'completed': 'true',
        'completion_percentage': '100',
      };

      final day = ScheduleDay.fromJson(dayJson);
      expect(day.dayNumber, 1);
      expect(day.scheduleDate, '2026-11-20');
      expect(day.subjects, ['Physics', 'Chemistry']);
      expect(day.topics.length, 1);
      expect(day.topics.first.topic, 'Rotational Motion');
      expect(day.topics.first.priority, 'high');
      expect(day.topics.first.subtopics, ['Moment of Inertia', 'Torque']);
      expect(day.totalHours, 4.0);
      expect(day.completed, true);
      expect(day.completionPercentage, 100.0);
    });

    test('Schedule parses complete plan and handles nullable/optional lists', () {
      final scheduleJson = {
        'schedule_id': 'schedule_101',
        'student_id': 'student_202',
        'analytics_id': 'analytics_303',
        'exam_type': 'NEET',
        'exam_date': '2027-05-02',
        'generated_date': '2026-11-17T12:00:00Z',
        'total_days': 150,
        'daily_study_hours': 5.0,
        'status': 'active',
        'days': [
          {
            'day_number': 1,
            'schedule_date': '2026-11-18',
            'subjects': ['Biology'],
            'topics': [],
            'total_hours': 5.0,
            'milestones': [],
            'completed': false,
            'completion_percentage': 0.0,
          }
        ],
        'revision_days': [140, 141],
        'practice_test_days': [142, 143],
        'buffer_days': [30, 60],
        'priority_topics': [],
      };

      final schedule = Schedule.fromJson(scheduleJson);
      expect(schedule.scheduleId, 'schedule_101');
      expect(schedule.examType, 'NEET');
      expect(schedule.totalDays, 150);
      expect(schedule.status, 'active');
      expect(schedule.revisionDays, [140, 141]);
      expect(schedule.practiceTestDays, [142, 143]);
      expect(schedule.bufferDays, [30, 60]);
      expect(schedule.days.length, 1);
    });

    test('ProgressUpdate and ProgressSummary serialize cleanly', () {
      final progressJson = {
        'schedule_id': 'schedule_101',
        'day_number': 3,
        'update_date': '2026-11-20',
        'status': 'partial',
        'topics_completed': [
          {
            'topic': 'Kinematics',
            'time_spent': 2.0,
            'completion_percentage': 80.0,
            'notes': 'Reviewed 1D motion',
          }
        ],
        'total_time_spent': 3.5,
        'completion_percentage': 70.0,
        'next_day_adjustments': ['Spend 30 mins more on projectile motion'],
      };

      final progress = ProgressUpdate.fromJson(progressJson);
      expect(progress.scheduleId, 'schedule_101');
      expect(progress.dayNumber, 3);
      expect(progress.status, 'partial');
      expect(progress.totalTimeSpent, 3.5);
      expect(progress.completionPercentage, 70.0);
      expect(progress.topicsCompleted.length, 1);
      expect(progress.nextDayAdjustments.first, 'Spend 30 mins more on projectile motion');

      final summaryJson = {
        'schedule_id': 'schedule_101',
        'total_days': 100,
        'days_completed': 10,
        'days_remaining': 90,
        'total_topics': 60,
        'topics_completed': 6,
        'topics_remaining': 54,
        'total_hours_studied': 40.5,
        'completion_percentage': 10.0,
        'days_behind': 1,
        'days_ahead': 0,
        'average_daily_study_time': 4.05,
        'current_study_streak': 4,
        'status': 'active',
        'exam_date': '2027-04-15',
        'days_until_exam': 148,
      };

      final summary = ProgressSummary.fromJson(summaryJson);
      expect(summary.totalDays, 100);
      expect(summary.daysCompleted, 10);
      expect(summary.completionPercentage, 10.0);
      expect(summary.currentStudyStreak, 4);
      expect(summary.daysUntilExam, 148);
    });

    test('RegenerateRequest and UpdateScheduleRequest serialize correctly', () {
      const regen = RegenerateRequest(currentDay: 15);
      expect(regen.toJson(), {'current_day': 15});

      const update = UpdateScheduleRequest(updates: {
        'status': 'completed',
        'daily_study_hours': 6.0,
      });
      expect(update.toJson()['updates'], {
        'status': 'completed',
        'daily_study_hours': 6.0,
      });
    });

    test('TodayTopicItem parses enriched today payload', () {
      final json = {
        'topic': 'Electrostatics',
        'subject': 'Physics',
        'estimated_hours': '2.0',
        'subtopics': ['Coulombs Law', 'Electric Field'],
        'resources': ['Video: Electric Charges'],
        'goals': ['Derive Gauss theorem'],
        'priority': 'critical',
        'difficulty': 'hard',
      };

      final item = TodayTopicItem.fromJson(json);
      expect(item.topic, 'Electrostatics');
      expect(item.estimatedHours, 2.0);
      expect(item.priority, 'critical');
      expect(item.difficulty, 'hard');
    });
  });
}
