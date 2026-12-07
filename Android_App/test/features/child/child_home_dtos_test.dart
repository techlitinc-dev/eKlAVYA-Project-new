import 'package:flutter_test/flutter_test.dart';
import 'package:eklavya_app/features/child/data/dto/child_home_dtos.dart';

void main() {
  group('TestMetadata DTO', () {
    test('serializes and deserializes standard test metadata correctly', () {
      final json = {
        'test_id': 'test_uuid_123',
        'exam_type': 'JEE_MAIN',
        'student_id': 'child_abc123',
        'generation_date': '2026-11-02T09:00:00Z',
        'start_date': null,
        'submission_date': null,
        'status': 'pending',
      };

      final metadata = TestMetadata.fromJson(json);
      expect(metadata.testId, 'test_uuid_123');
      expect(metadata.examType, 'JEE_MAIN');
      expect(metadata.studentId, 'child_abc123');
      expect(metadata.generationDate, '2026-11-02T09:00:00Z');
      expect(metadata.startDate, isNull);
      expect(metadata.submissionDate, isNull);
      expect(metadata.status, 'pending');
      expect(metadata.isUpcoming, isTrue);
      expect(metadata.isCompleted, isFalse);

      final outJson = metadata.toJson();
      expect(outJson['test_id'], 'test_uuid_123');
      expect(outJson['exam_type'], 'JEE_MAIN');
      expect(outJson['status'], 'pending');
    });

    test('accepts real-world "scheduled" status literal without crashing (Gap #4)', () {
      final json = {
        'test_id': 'test_mock_1',
        'exam_type': 'NEET',
        'student_id': 'child_xyz789',
        'generation_date': '2026-11-02T10:00:00Z',
        'status': 'scheduled',
      };

      final metadata = TestMetadata.fromJson(json);
      expect(metadata.status, 'scheduled');
      expect(metadata.normalizedStatus, 'scheduled');
      expect(metadata.isUpcoming, isTrue);
      expect(metadata.isCompleted, isFalse);
    });

    test('handles unknown statuses gracefully without inventing data', () {
      final json = {
        'test_id': 'test_mock_2',
        'exam_type': 'JEE_ADVANCED',
        'student_id': 'child_xyz789',
        'status': 'custom_future_status',
      };

      final metadata = TestMetadata.fromJson(json);
      expect(metadata.status, 'custom_future_status');
      expect(metadata.isUpcoming, isFalse);
      expect(metadata.isCompleted, isFalse);
    });

    test('correctly identifies completed tests', () {
      final json = {
        'test_id': 'test_completed_1',
        'exam_type': 'JEE_MAIN',
        'student_id': 'child_123',
        'generation_date': '2026-11-01T10:00:00Z',
        'submission_date': '2026-11-01T13:00:00Z',
        'status': 'completed',
      };

      final metadata = TestMetadata.fromJson(json);
      expect(metadata.isCompleted, isTrue);
      expect(metadata.isUpcoming, isFalse);
    });
  });

  group('AnalyticsReportSummary DTO', () {
    test('parses report presence data for readiness check', () {
      final json = {
        'analytics_id': 'analytics_test123_child456',
        'test_id': 'test_123',
        'student_id': 'child_456',
        'generated_at': '2026-11-02T14:30:00Z',
        'extra_overview': {'accuracy': 78.5},
      };

      final summary = AnalyticsReportSummary.fromJson(json);
      expect(summary.analyticsId, 'analytics_test123_child456');
      expect(summary.testId, 'test_123');
      expect(summary.studentId, 'child_456');
      expect(summary.generatedAt, '2026-11-02T14:30:00Z');
    });
  });

  group('ScheduleSummary DTO', () {
    test('parses active schedule presence data correctly', () {
      final json = {
        'schedule_id': 'sched_999',
        'student_id': 'child_456',
        'exam_type': 'JEE_MAIN',
        'total_days': 75,
        'daily_study_hours': 5.5,
        'exam_date': '2027-04-15',
        'status': 'active',
      };

      final schedule = ScheduleSummary.fromJson(json);
      expect(schedule.scheduleId, 'sched_999');
      expect(schedule.studentId, 'child_456');
      expect(schedule.examType, 'JEE_MAIN');
      expect(schedule.totalDays, 75);
      expect(schedule.dailyStudyHours, 5.5);
      expect(schedule.status, 'active');
    });

    test('coerces string numbers in schedule data', () {
      final json = {
        'schedule_id': 'sched_999',
        'total_days': '60',
        'daily_study_hours': '4',
      };

      final schedule = ScheduleSummary.fromJson(json);
      expect(schedule.totalDays, 60);
      expect(schedule.dailyStudyHours, 4.0);
    });
  });
}
