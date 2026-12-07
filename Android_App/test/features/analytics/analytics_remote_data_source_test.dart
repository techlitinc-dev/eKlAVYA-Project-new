import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eklavya_app/features/analytics/data/datasources/analytics_remote_data_source.dart';
import 'package:eklavya_app/features/analytics/data/dto/analytics_dtos.dart';

void main() {
  late Dio dio;
  late AnalyticsRemoteDataSource dataSource;

  setUp(() {
    dio = Dio(BaseOptions(baseUrl: 'http://localhost:8000'));
    dataSource = AnalyticsRemoteDataSourceImpl(dio: dio);
  });

  group('AnalyticsRemoteDataSource Endpoint Tests', () {
    test('generateAnalytics calls POST /api/analytics/generate with actual answers map', () async {
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            expect(options.path, '/api/analytics/generate');
            expect(options.method, 'POST');
            final body = options.data as Map<String, dynamic>;
            expect(body['test_id'], 'test_123');
            expect(body['student_id'], 'child_456');
            expect(body['answers'], {'1': 'A', '2': 'C'});
            expect(body['include_ai_insights'], isTrue);
            expect(body['use_cache'], isTrue);

            return handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 202,
                data: {
                  'analytics_id': 'analytics_test_123_child_456_1699999999',
                  'status': 'pending',
                  'message': 'Analytics generation in progress',
                },
              ),
            );
          },
        ),
      );

      const req = AnalyticsRequest(
        testId: 'test_123',
        studentId: 'child_456',
        answers: {'1': 'A', '2': 'C'},
        includeAiInsights: true,
        useCache: true,
      );

      final res = await dataSource.generateAnalytics(req);
      expect(res.analyticsId, 'analytics_test_123_child_456_1699999999');
      expect(res.status, 'pending');
    });

    test('getReport calls GET /api/analytics/{id} and decodes bare report', () async {
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            expect(options.path, '/api/analytics/analytics_123');
            expect(options.method, 'GET');

            return handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 200,
                data: {
                  'analytics_id': 'analytics_123',
                  'overview': {
                    'test_id': 'test_123',
                    'student_id': 'child_456',
                    'exam_type': 'JEE_MAIN',
                    'total_score': 150,
                    'max_score': 300,
                    'percentage': 50.0,
                    'accuracy': 65.0,
                    'total_questions': 75,
                    'attempted': 50,
                    'correct': 35,
                    'incorrect': 15,
                    'unattempted': 25,
                  },
                  'subject_analysis': [],
                  'topic_analysis': [],
                  'ai_insights': null,
                  'priority_topics': [],
                },
              ),
            );
          },
        ),
      );

      final report = await dataSource.getReport('analytics_123');
      expect(report.analyticsId, 'analytics_123');
      expect(report.overview.totalScore, 150);
      expect(report.overview.percentage, 50.0);
    });

    test('getStudentHistory calls GET /api/analytics/student/{id} with pagination', () async {
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            expect(options.path, '/api/analytics/student/child_456');
            expect(options.method, 'GET');
            expect(options.queryParameters['limit'], 10);
            expect(options.queryParameters['offset'], 0);

            return handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 200,
                data: [
                  {
                    'analytics_id': 'analytics_item_1',
                    'overview': {
                      'test_id': 'test_1',
                      'student_id': 'child_456',
                      'exam_type': 'JEE_MAIN',
                      'total_score': 120,
                      'max_score': 300,
                      'percentage': 40.0,
                      'accuracy': 55.0,
                      'total_questions': 75,
                      'attempted': 45,
                      'correct': 28,
                      'incorrect': 17,
                      'unattempted': 30,
                    },
                    'subject_analysis': [],
                    'topic_analysis': [],
                    'ai_insights': null,
                    'priority_topics': [],
                  }
                ],
              ),
            );
          },
        ),
      );

      final history = await dataSource.getStudentHistory('child_456');
      expect(history.length, 1);
      expect(history.first.analyticsId, 'analytics_item_1');
      expect(history.first.overview.percentage, 40.0);
    });

    test('getInsights calls GET /api/analytics/{id}/insights', () async {
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            expect(options.path, '/api/analytics/analytics_123/insights');
            expect(options.method, 'GET');

            return handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 200,
                data: {
                  'strengths': [
                    {'topic': 'Kinematics', 'reason': 'Strong graph analysis'}
                  ],
                  'weaknesses': [],
                  'learning_patterns': ['Consistent speed in Section A'],
                  'overall_assessment': 'Good effort',
                  'study_strategy': 'Focus on organic chemistry',
                },
              ),
            );
          },
        ),
      );

      final insights = await dataSource.getInsights('analytics_123');
      expect(insights.overallAssessment, 'Good effort');
      expect(insights.strengths.first['topic'], 'Kinematics');
    });

    test('getWeakTopics calls GET /api/analytics/{id}/weak-topics', () async {
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            expect(options.path, '/api/analytics/analytics_123/weak-topics');
            expect(options.method, 'GET');

            return handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 200,
                data: [
                  {
                    'topic': 'Thermodynamics',
                    'subject': 'Physics',
                    'priority': 'HIGH',
                    'reason': 'Carnot cycle concepts require review',
                    'estimated_hours': 6.0,
                    'current_accuracy': 20.0,
                    'target_accuracy': 70.0,
                    'action_items': ['Review heat engine efficiency formula'],
                  }
                ],
              ),
            );
          },
        ),
      );

      final weakTopics = await dataSource.getWeakTopics('analytics_123');
      expect(weakTopics.length, 1);
      expect(weakTopics.first.priority, 'HIGH');
      expect(weakTopics.first.topic, 'Thermodynamics');
    });
  });
}
