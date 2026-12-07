import 'package:flutter_test/flutter_test.dart';
import 'package:eklavya_app/features/parent/data/dto/exam_dtos.dart';

void main() {
  group('AvailableExam & AvailableExamsResponse DTO Tests', () {
    test('AvailableExam correctly deserializes from JSON and serializes back', () {
      final json = {
        'exam_type': 'JEE_MAIN',
        'exam_name': 'JEE Main',
        'available_dates': ['2026-01-15', '2026-04-15'],
        'subjects': ['Physics', 'Chemistry', 'Mathematics'],
      };

      final exam = AvailableExam.fromJson(json);
      expect(exam.examType, 'JEE_MAIN');
      expect(exam.examName, 'JEE Main');
      expect(exam.availableDates, ['2026-01-15', '2026-04-15']);
      expect(exam.subjects, ['Physics', 'Chemistry', 'Mathematics']);

      final serialized = exam.toJson();
      expect(serialized['exam_type'], 'JEE_MAIN');
      expect(serialized['available_dates'], hasLength(2));
    });

    test('AvailableExamsResponse deserializes list of available exams', () {
      final json = {
        'exams': [
          {
            'exam_type': 'JEE_MAIN',
            'exam_name': 'JEE Main',
            'available_dates': ['2026-01-15', '2026-04-15'],
            'subjects': ['Physics', 'Chemistry', 'Mathematics'],
          },
          {
            'exam_type': 'NEET',
            'exam_name': 'NEET',
            'available_dates': ['2026-05-05'],
            'subjects': ['Physics', 'Chemistry', 'Biology'],
          },
        ]
      };

      final response = AvailableExamsResponse.fromJson(json);
      expect(response.exams, hasLength(2));
      expect(response.exams[0].examType, 'JEE_MAIN');
      expect(response.exams[1].examType, 'NEET');
      expect(response.exams[1].subjects, contains('Biology'));
    });
  });

  group('ExamSelectionRequest & ExamSelectionResponse DTO Tests', () {
    test('ExamSelectionRequest serializes exact keys and types', () {
      const request = ExamSelectionRequest(
        examType: 'JEE_MAIN',
        examDate: '2026-04-15T09:00:00+05:30',
        subjectPreferences: {
          'Physics': 35,
          'Chemistry': 30,
          'Mathematics': 35,
        },
      );

      final json = request.toJson();
      expect(json['exam_type'], 'JEE_MAIN');
      expect(json['exam_date'], '2026-04-15T09:00:00+05:30');
      expect(json['subject_preferences'], {
        'Physics': 35,
        'Chemistry': 30,
        'Mathematics': 35,
      });

      final deserialized = ExamSelectionRequest.fromJson(json);
      expect(deserialized.examType, 'JEE_MAIN');
      expect(deserialized.subjectPreferences['Physics'], 35);
    });

    test('ExamSelectionResponse deserializes 201 response with number/string coercion', () {
      final json = {
        'child_id': 'child_abc123',
        'exam_type': 'JEE_MAIN',
        'exam_date': '2026-04-15T09:00:00+05:30',
        'subject_preferences': {
          'Physics': 35,
          'Chemistry': 30,
          'Mathematics': 35,
        },
        'days_until_exam': 148,
        'diagnostic_test_id': 'test_xyz789ghi012',
        'created_at': '2026-01-01T12:00:00Z',
      };

      final response = ExamSelectionResponse.fromJson(json);
      expect(response.childId, 'child_abc123');
      expect(response.examType, 'JEE_MAIN');
      expect(response.examDate, '2026-04-15T09:00:00+05:30');
      expect(response.daysUntilExam, 148);
      expect(response.diagnosticTestId, 'test_xyz789ghi012');
      expect(response.subjectPreferences['Chemistry'], 30);
      expect(response.createdAt, '2026-01-01T12:00:00Z');

      final serialized = response.toJson();
      expect(serialized['child_id'], 'child_abc123');
      expect(serialized['diagnostic_test_id'], 'test_xyz789ghi012');
    });

    test('ExamSelectionResponse handles string or num days_until_exam defensively', () {
      final json = {
        'child_id': 'child_abc123',
        'exam_type': 'NEET',
        'exam_date': '2026-05-05T00:00:00Z',
        'subject_preferences': {
          'Physics': 33,
          'Chemistry': 33,
          'Biology': 34,
        },
        'days_until_exam': '162',
        'diagnostic_test_id': 'test_neet001',
        'created_at': '2026-01-01T00:00:00Z',
      };

      final response = ExamSelectionResponse.fromJson(json);
      expect(response.daysUntilExam, 162);
      expect(response.diagnosticTestId, 'test_neet001');
    });
  });
}
