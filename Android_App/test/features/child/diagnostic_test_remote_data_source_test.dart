import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eklavya_app/features/child/data/datasources/diagnostic_test_remote_data_source.dart';
import 'package:eklavya_app/features/child/data/dto/diagnostic_test_dtos.dart';

void main() {
  late Dio dio;
  late DiagnosticTestRemoteDataSource dataSource;

  setUp(() {
    dio = Dio(BaseOptions(baseUrl: 'http://localhost:8000'));
    dataSource = DiagnosticTestRemoteDataSourceImpl(dio: dio);
  });

  group('DiagnosticTestRemoteDataSource Endpoint Tests', () {
    test('getTest calls GET /api/diagnostic-test/{test_id} and decodes DiagnosticTest', () async {
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            expect(options.path, '/api/diagnostic-test/test_123');
            expect(options.method, 'GET');
            return handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 200,
                data: {
                  'test_id': 'test_123',
                  'instructions': 'Test Instructions',
                  'sections': [
                    {
                      'section_name': 'Section 1',
                      'subject': 'Physics',
                      'questions': [
                        {
                          'question_id': 'q_1',
                          'question_number': 1,
                          'question_text': 'What is Force?',
                          'options': {'A': 'Mass * Accel', 'B': 'Energy'},
                          'marks': 4,
                          'negative_marks': -1,
                        }
                      ],
                      'total_marks': 4,
                    }
                  ],
                  'total_marks': 4,
                  'duration_minutes': 60,
                },
              ),
            );
          },
        ),
      );

      final test = await dataSource.getTest('test_123');
      expect(test.testId, 'test_123');
      expect(test.durationMinutes, 60);
      expect(test.totalQuestions, 1);
    });

    test('getTestMetadata calls GET /api/diagnostic-test/{test_id}/metadata', () async {
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            expect(options.path, '/api/diagnostic-test/test_123/metadata');
            expect(options.method, 'GET');
            return handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 200,
                data: {
                  'test_id': 'test_123',
                  'exam_type': 'JEE_MAIN',
                  'student_id': 'student_abc',
                  'status': 'scheduled',
                  'generation_date': '2026-01-01T00:00:00Z',
                },
              ),
            );
          },
        ),
      );

      final meta = await dataSource.getTestMetadata('test_123');
      expect(meta.testId, 'test_123');
      expect(meta.status, 'scheduled');
    });

    test('startTest calls POST /api/diagnostic-test/{test_id}/start with student_id body', () async {
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            expect(options.path, '/api/diagnostic-test/test_123/start');
            expect(options.method, 'POST');
            expect(options.data, {'student_id': 'student_abc'});
            return handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 200,
                data: {
                  'test_id': 'test_123',
                  'student_id': 'student_abc',
                  'start_time': '2026-01-01T10:00:00Z',
                  'status': 'in_progress',
                  'duration_minutes': 180,
                  'total_questions': 90,
                },
              ),
            );
          },
        ),
      );

      final response = await dataSource.startTest(
        testId: 'test_123',
        studentId: 'student_abc',
      );
      expect(response.testId, 'test_123');
      expect(response.status, 'in_progress');
    });

    test('submitTest calls POST /api/diagnostic-test/{test_id}/submit with answers payload', () async {
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            expect(options.path, '/api/diagnostic-test/test_123/submit');
            expect(options.method, 'POST');
            final data = options.data as Map<String, dynamic>;
            expect(data['test_id'], 'test_123');
            expect(data['student_id'], 'student_abc');
            expect(data['answers'], {'1': 'A', '2': 'B'});
            expect(data['time_taken'], 3600);

            return handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 200,
                data: {
                  'test_id': 'test_123',
                  'student_id': 'student_abc',
                  'total_score': 100,
                  'total_marks': 120,
                  'percentage': 83.33,
                  'section_scores': {},
                  'correct_count': 25,
                  'incorrect_count': 5,
                  'unattempted_count': 0,
                },
              ),
            );
          },
        ),
      );

      final result = await dataSource.submitTest(
        testId: 'test_123',
        request: const TestSubmissionRequest(
          testId: 'test_123',
          studentId: 'student_abc',
          answers: {'1': 'A', '2': 'B'},
          timeTaken: 3600,
          submissionTime: '2026-01-01T11:00:00Z',
        ),
      );

      expect(result.testId, 'test_123');
      expect(result.totalScore, 100);
      expect(result.percentage, closeTo(83.33, 0.01));
    });

    test('getTestResults calls GET /api/diagnostic-test/{test_id}/results', () async {
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            expect(options.path, '/api/diagnostic-test/test_123/results');
            expect(options.method, 'GET');
            return handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 200,
                data: {
                  'test_id': 'test_123',
                  'student_id': 'student_abc',
                  'total_score': 100,
                  'total_marks': 120,
                  'percentage': 83.33,
                  'section_scores': {},
                  'correct_count': 25,
                  'incorrect_count': 5,
                  'unattempted_count': 0,
                },
              ),
            );
          },
        ),
      );

      final results = await dataSource.getTestResults('test_123');
      expect(results.totalScore, 100);
    });
  });
}
