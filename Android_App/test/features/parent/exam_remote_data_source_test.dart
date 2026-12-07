import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eklavya_app/features/parent/data/datasources/exam_remote_data_source.dart';
import 'package:eklavya_app/features/parent/data/dto/exam_dtos.dart';

void main() {
  late Dio dio;
  late ExamRemoteDataSource dataSource;

  setUp(() {
    dio = Dio(BaseOptions(baseUrl: 'http://localhost:8000'));
    dataSource = ExamRemoteDataSourceImpl(dio: dio);
  });

  group('ExamRemoteDataSource S1: Available exams', () {
    test('getAvailableExams returns catalog of exams and dates', () async {
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            expect(options.path, '/api/onboarding/exams/available');
            expect(options.method, 'GET');
            return handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 200,
                data: {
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
                  ],
                },
              ),
            );
          },
        ),
      );

      final result = await dataSource.getAvailableExams();
      expect(result.exams, hasLength(2));
      expect(result.exams.first.examType, 'JEE_MAIN');
      expect(result.exams.last.subjects, contains('Biology'));
    });
  });

  group('ExamRemoteDataSource S2: Select Exam (201 Created)', () {
    test('selectExam calls POST with parent_id and child_id query params and body', () async {
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            expect(options.path, '/api/onboarding/exam/select');
            expect(options.method, 'POST');
            expect(options.queryParameters['parent_id'], 'parent_123');
            expect(options.queryParameters['child_id'], 'child_456');

            final body = options.data as Map<String, dynamic>;
            expect(body['exam_type'], 'JEE_MAIN');
            expect(body['exam_date'], '2026-04-15T09:00:00Z');
            expect(body['subject_preferences'], {
              'Physics': 35,
              'Chemistry': 30,
              'Mathematics': 35,
            });

            return handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 201,
                data: {
                  'child_id': 'child_456',
                  'exam_type': 'JEE_MAIN',
                  'exam_date': '2026-04-15T09:00:00Z',
                  'subject_preferences': {
                    'Physics': 35,
                    'Chemistry': 30,
                    'Mathematics': 35,
                  },
                  'days_until_exam': 148,
                  'diagnostic_test_id': 'test_diag_999',
                  'created_at': '2026-01-01T10:00:00Z',
                },
              ),
            );
          },
        ),
      );

      final response = await dataSource.selectExam(
        parentId: 'parent_123',
        childId: 'child_456',
        request: const ExamSelectionRequest(
          examType: 'JEE_MAIN',
          examDate: '2026-04-15T09:00:00Z',
          subjectPreferences: {
            'Physics': 35,
            'Chemistry': 30,
            'Mathematics': 35,
          },
        ),
      );

      expect(response.diagnosticTestId, 'test_diag_999');
      expect(response.daysUntilExam, 148);
      expect(response.childId, 'child_456');
    });
  });

  group('ExamRemoteDataSource S3: Get Preferences & 404 Handling', () {
    test('getExamPreferences returns response when selection exists', () async {
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            expect(options.path, '/api/onboarding/exam/preferences');
            expect(options.queryParameters['child_id'], 'child_456');
            return handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 200,
                data: {
                  'child_id': 'child_456',
                  'exam_type': 'JEE_MAIN',
                  'exam_date': '2026-04-15T09:00:00Z',
                  'subject_preferences': {
                    'Physics': 40,
                    'Chemistry': 30,
                    'Mathematics': 30,
                  },
                  'days_until_exam': 148,
                  'diagnostic_test_id': 'test_diag_999',
                  'created_at': '2026-01-01T10:00:00Z',
                },
              ),
            );
          },
        ),
      );

      final response = await dataSource.getExamPreferences(childId: 'child_456');
      expect(response, isNotNull);
      expect(response!.examType, 'JEE_MAIN');
    });

    test('getExamPreferences returns null cleanly on 404 Not Found', () async {
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            return handler.reject(
              DioException(
                requestOptions: options,
                response: Response(
                  requestOptions: options,
                  statusCode: 404,
                  data: {'detail': 'Exam selection not found for child: child_456'},
                ),
                type: DioExceptionType.badResponse,
              ),
            );
          },
        ),
      );

      final response = await dataSource.getExamPreferences(childId: 'child_456');
      expect(response, isNull);
    });
  });

  group('ExamRemoteDataSource S4: Update Preferences (PUT)', () {
    test('updateExamPreferences sends raw weights map and returns response', () async {
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            expect(options.path, '/api/onboarding/exam/preferences');
            expect(options.method, 'PUT');
            expect(options.queryParameters['parent_id'], 'parent_123');
            expect(options.queryParameters['child_id'], 'child_456');

            final body = options.data as Map<String, int>;
            expect(body['Physics'], 50);
            expect(body['Chemistry'], 25);
            expect(body['Mathematics'], 25);

            return handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 200,
                data: {
                  'child_id': 'child_456',
                  'exam_type': 'JEE_MAIN',
                  'exam_date': '2026-04-15T09:00:00Z',
                  'subject_preferences': {
                    'Physics': 50,
                    'Chemistry': 25,
                    'Mathematics': 25,
                  },
                  'days_until_exam': 148,
                  'diagnostic_test_id': 'test_diag_999',
                  'created_at': '2026-01-01T10:00:00Z',
                },
              ),
            );
          },
        ),
      );

      final response = await dataSource.updateExamPreferences(
        parentId: 'parent_123',
        childId: 'child_456',
        subjectPreferences: {
          'Physics': 50,
          'Chemistry': 25,
          'Mathematics': 25,
        },
      );

      expect(response.subjectPreferences['Physics'], 50);
    });
  });

  group('ExamRemoteDataSource S5: Onboarding Status', () {
    test('getOnboardingStatus retrieves flags', () async {
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            expect(options.path, '/api/onboarding/status');
            expect(options.queryParameters['parent_id'], 'parent_123');
            return handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 200,
                data: {
                  'preferences_completed': true,
                  'child_profile_completed': true,
                  'exam_selected': true,
                  'onboarding_complete': true,
                },
              ),
            );
          },
        ),
      );

      final status = await dataSource.getOnboardingStatus(parentId: 'parent_123');
      expect(status.examSelected, isTrue);
      expect(status.onboardingComplete, isTrue);
    });
  });

  group('ExamRemoteDataSource S6: Student Diagnostic Tests', () {
    test('getStudentDiagnosticTests fetches list with query parameters', () async {
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            expect(options.path, '/api/diagnostic-test/student/student_789');
            expect(options.queryParameters['limit'], 10);
            expect(options.queryParameters['offset'], 0);
            return handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 200,
                data: [
                  {
                    'test_id': 'test_001',
                    'exam_type': 'JEE_MAIN',
                    'student_id': 'student_789',
                    'status': 'scheduled',
                    'generation_date': '2026-01-01T12:00:00Z',
                  },
                ],
              ),
            );
          },
        ),
      );

      final tests = await dataSource.getStudentDiagnosticTests(
        studentId: 'student_789',
      );
      expect(tests, hasLength(1));
      expect(tests.first.testId, 'test_001');
      expect(tests.first.status, 'scheduled');
    });
  });
}
