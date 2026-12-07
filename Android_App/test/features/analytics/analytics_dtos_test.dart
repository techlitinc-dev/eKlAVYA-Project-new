import 'package:flutter_test/flutter_test.dart';
import 'package:eklavya_app/features/analytics/data/dto/analytics_dtos.dart';

void main() {
  group('Analytics DTOs Tests', () {
    test('AnalyticsRequest serializes answers map properly', () {
      const req = AnalyticsRequest(
        testId: 'test_xyz789',
        studentId: 'child_abc123',
        answers: {'1': 'B', '2': 'D', '3': '42.5'},
        includeAiInsights: true,
        useCache: true,
      );

      final json = req.toJson();
      expect(json['test_id'], 'test_xyz789');
      expect(json['student_id'], 'child_abc123');
      expect(json['answers'], {'1': 'B', '2': 'D', '3': '42.5'});
      expect(json['include_ai_insights'], isTrue);
      expect(json['use_cache'], isTrue);
    });

    test('AnalyticsResponse deserializes 202 pending response', () {
      final json = {
        'analytics_id': 'analytics_test_xyz789_child_abc123_1699999999',
        'status': 'pending',
        'message': 'Analytics generation in progress',
        'report': null,
        'error': null,
        'progress': null,
      };

      final res = AnalyticsResponse.fromJson(json);
      expect(res.analyticsId, 'analytics_test_xyz789_child_abc123_1699999999');
      expect(res.status, 'pending');
      expect(res.message, 'Analytics generation in progress');
      expect(res.report, isNull);
    });

    test('AnalyticsReport decodes bare report with nested objects and lists', () {
      final json = {
        'analytics_id': 'analytics_101',
        'overview': {
          'test_id': 'test_xyz',
          'student_id': 'child_abc',
          'exam_type': 'JEE_MAIN',
          'total_score': 180,
          'max_score': 300,
          'percentage': 60.0,
          'percentile': 85.5,
          'accuracy': 72.0,
          'time_taken': 3600,
          'total_questions': 75,
          'attempted': 60,
          'correct': 45,
          'incorrect': 15,
          'unattempted': 15,
        },
        'subject_analysis': [
          {
            'subject': 'Physics',
            'score': 60,
            'max_score': 100,
            'percentage': 60.0,
            'accuracy': 70.0,
            'total_questions': 25,
            'attempted': 20,
            'correct': 15,
            'incorrect': 5,
            'strengths': ['Optics', 'Kinematics'],
            'weaknesses': ['Rotational Motion'],
            'ai_insights': 'Consistent in formula-based questions.',
            'top_topics': ['Optics'],
            'weak_topics': ['Rotational Motion'],
          }
        ],
        'topic_analysis': [
          {
            'topic': 'Rotational Motion',
            'subject': 'Physics',
            'accuracy': 35.0,
            'total_questions': 5,
            'correct': 1,
            'incorrect': 4,
            'priority': 'HIGH',
            'estimated_hours': 12.0,
            'recommendation': 'Review moment of inertia theorems.',
            'performance_level': 'weak',
            'gap_from_benchmark': 25.0,
          }
        ],
        'ai_insights': {
          'strengths': [
            {'topic': 'Optics', 'reason': 'High precision in ray diagrams'}
          ],
          'weaknesses': [
            {
              'topic': 'Rotational Motion',
              'reason': 'Formula confusion in torque questions'
            }
          ],
          'learning_patterns': ['Faster on numericals, slower on conceptual'],
          'overall_assessment': 'Good foundation, needs targeted focus in mechanics.',
          'study_strategy': 'Allocate 2 hours daily to weak topics.',
        },
        'priority_topics': [
          {
            'topic': 'Rotational Motion',
            'subject': 'Physics',
            'priority': 'HIGH',
            'reason': 'Foundational for advanced mechanics',
            'estimated_hours': 12.0,
            'current_accuracy': 35.0,
            'target_accuracy': 75.0,
            'action_items': ['Practice 30 standard torque problems'],
          }
        ],
        'visualization_data': null,
        'metadata': {'version': '1.0'},
        'generated_at': '2026-11-02T10:00:00Z',
      };

      final report = AnalyticsReport.fromJson(json);
      expect(report.analyticsId, 'analytics_101');
      expect(report.overview.examType, 'JEE_MAIN');
      expect(report.overview.totalScore, 180);
      expect(report.overview.percentile, 85.5);
      expect(report.subjectAnalysis.length, 1);
      expect(report.subjectAnalysis.first.subject, 'Physics');
      expect(report.subjectAnalysis.first.strengths, ['Optics', 'Kinematics']);
      expect(report.topicAnalysis.first.priority, 'HIGH');
      expect(report.topicAnalysis.first.performanceLevel, 'weak');
      expect(report.aiInsights, isNotNull);
      expect(report.aiInsights!.overallAssessment,
          'Good foundation, needs targeted focus in mechanics.');
      expect(report.priorityTopics.first.targetAccuracy, 75.0);
      expect(report.generatedAt, '2026-11-02T10:00:00Z');
    });

    test('AnalyticsReport tolerates null ai_insights and empty lists', () {
      final json = {
        'analytics_id': 'analytics_102',
        'overview': {
          'test_id': 'test_xyz',
          'student_id': 'child_abc',
          'exam_type': 'NEET',
          'total_score': 450,
          'max_score': 720,
          'percentage': 62.5,
          'accuracy': 80.0,
          'total_questions': 180,
          'attempted': 150,
          'correct': 120,
          'incorrect': 30,
          'unattempted': 30,
        },
        'subject_analysis': [],
        'topic_analysis': [],
        'ai_insights': null,
        'priority_topics': [],
        'visualization_data': null,
        'generated_at': null,
      };

      final report = AnalyticsReport.fromJson(json);
      expect(report.analyticsId, 'analytics_102');
      expect(report.aiInsights, isNull);
      expect(report.subjectAnalysis, isEmpty);
      expect(report.topicAnalysis, isEmpty);
      expect(report.priorityTopics, isEmpty);
      expect(report.overview.percentile, isNull);
    });

    test('PriorityTopic decodes accurately with HIGH/MEDIUM/LOW priority', () {
      final json = {
        'topic': 'Chemical Bonding',
        'subject': 'Chemistry',
        'priority': 'HIGH',
        'reason': 'High weightage chapter',
        'estimated_hours': 8.5,
        'current_accuracy': 40.0,
        'target_accuracy': 80.0,
        'action_items': ['Review VSEPR theory', 'Solve 20 hybridisation problems'],
      };

      final pt = PriorityTopic.fromJson(json);
      expect(pt.topic, 'Chemical Bonding');
      expect(pt.priority, 'HIGH');
      expect(pt.estimatedHours, 8.5);
      expect(pt.currentAccuracy, 40.0);
      expect(pt.targetAccuracy, 80.0);
      expect(pt.actionItems.length, 2);
    });
  });
}
