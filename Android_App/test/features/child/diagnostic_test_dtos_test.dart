import 'package:flutter_test/flutter_test.dart';
import 'package:eklavya_app/features/child/data/dto/diagnostic_test_dtos.dart';

void main() {
  group('DiagnosticTest DTO Tests', () {
    test('Question correctly deserializes from JSON with options and defaults', () {
      final json = {
        'question_id': 'q_001',
        'question_number': 1,
        'question_text': 'What is the acceleration due to gravity on Earth?',
        'options': {
          'A': '9.8 m/s²',
          'B': '10 m/s²',
          'C': '8.9 m/s²',
          'D': '11 m/s²',
        },
        'correct_answer': 'A',
        'question_type': 'single_correct',
        'marks': 4,
        'negative_marks': -1,
        'difficulty': 'easy',
        'topic': 'Mechanics',
        'subject': 'Physics',
      };

      final q = Question.fromJson(json);
      expect(q.questionId, 'q_001');
      expect(q.questionNumber, 1);
      expect(q.questionText, 'What is the acceleration due to gravity on Earth?');
      expect(q.options?['A'], '9.8 m/s²');
      expect(q.options?['D'], '11 m/s²');
      expect(q.isMcq, isTrue);
      expect(q.marks, 4);
      expect(q.negativeMarks, -1);
      expect(q.topic, 'Mechanics');
      expect(q.subject, 'Physics');

      final serialized = q.toJson();
      expect(serialized['question_id'], 'q_001');
      expect(serialized['options']['A'], '9.8 m/s²');
    });

    test('DiagnosticTest deserializes full test with sections and questions', () {
      final json = {
        'test_id': 'test_xyz789',
        'instructions': 'Read all instructions carefully.',
        'sections': [
          {
            'section_name': 'Section A - Physics',
            'subject': 'Physics',
            'questions': [
              {
                'question_id': 'q_001',
                'question_number': 1,
                'question_text': 'What is velocity?',
                'options': {'A': 'Opt A', 'B': 'Opt B'},
                'question_type': 'single_correct',
                'marks': 4,
                'negative_marks': -1,
              },
            ],
            'total_marks': 120,
            'duration_minutes': 60,
            'instructions': 'Section instructions',
          },
        ],
        'total_marks': 360,
        'duration_minutes': 180,
      };

      final test = DiagnosticTest.fromJson(json);
      expect(test.testId, 'test_xyz789');
      expect(test.instructions, 'Read all instructions carefully.');
      expect(test.totalMarks, 360);
      expect(test.durationMinutes, 180);
      expect(test.sections, hasLength(1));
      expect(test.allQuestions, hasLength(1));
      expect(test.totalQuestions, 1);
      expect(test.allQuestions.first.questionText, 'What is velocity?');
    });

    test('TestSubmissionRequest serializes integer answer keys as strings per contract', () {
      const request = TestSubmissionRequest(
        testId: 'test_xyz789',
        studentId: 'child_abc123',
        answers: {
          '1': 'B',
          '2': '',
          '3': '42.5',
        },
        timeTaken: 5400,
        submissionTime: '2026-11-02T10:00:00Z',
      );

      final json = request.toJson();
      expect(json['test_id'], 'test_xyz789');
      expect(json['student_id'], 'child_abc123');
      expect(json['answers'], {
        '1': 'B',
        '2': '',
        '3': '42.5',
      });
      expect(json['time_taken'], 5400);
      expect(json['submission_time'], '2026-11-02T10:00:00Z');
    });

    test('TestResults deserializes score breakdown and section scores', () {
      final json = {
        'test_id': 'test_xyz789',
        'student_id': 'child_abc123',
        'total_score': 280,
        'total_marks': 360,
        'percentage': 77.78,
        'section_scores': {
          'Physics': {
            'section_name': 'Section - Physics',
            'score': 96,
            'total_marks': 120,
            'correct': 25,
            'incorrect': 3,
            'unattempted': 2,
          },
        },
        'correct_count': 72,
        'incorrect_count': 10,
        'unattempted_count': 8,
      };

      final results = TestResults.fromJson(json);
      expect(results.testId, 'test_xyz789');
      expect(results.totalScore, 280);
      expect(results.totalMarks, 360);
      expect(results.percentage, closeTo(77.78, 0.01));
      expect(results.sectionScores['Physics']?.sectionName, 'Section - Physics');
      expect(results.sectionScores['Physics']?.score, 96);
      expect(results.correctCount, 72);
      expect(results.incorrectCount, 10);
      expect(results.unattemptedCount, 8);
    });
  });
}
