import 'package:dio/dio.dart';
import 'package:eklavya_app/core/network/api_error.dart';
import 'package:eklavya_app/features/child/data/datasources/diagnostic_test_remote_data_source.dart';
import 'package:eklavya_app/features/child/data/dto/child_home_dtos.dart';
import 'package:eklavya_app/features/child/data/dto/diagnostic_test_dtos.dart';
import 'package:eklavya_app/features/child/data/repositories/diagnostic_test_repository_impl.dart';
import 'package:flutter_test/flutter_test.dart';

class MockDiagnosticTestRemoteDataSource implements DiagnosticTestRemoteDataSource {
  DiagnosticTest? mockTest;
  TestMetadata? mockMetadata;
  Map<String, dynamic>? mockStatus;
  TestStartResponse? mockStartResponse;
  TestResults? mockResults;
  DioException? errorToThrow;
  Object? genericErrorToThrow;

  @override
  Future<DiagnosticTest> getTest(String testId) async {
    if (errorToThrow != null) throw errorToThrow!;
    if (genericErrorToThrow != null) throw genericErrorToThrow!;
    return mockTest!;
  }

  @override
  Future<TestMetadata> getTestMetadata(String testId) async {
    if (errorToThrow != null) throw errorToThrow!;
    if (genericErrorToThrow != null) throw genericErrorToThrow!;
    return mockMetadata!;
  }

  @override
  Future<Map<String, dynamic>> getTestStatus(String testId) async {
    if (errorToThrow != null) throw errorToThrow!;
    if (genericErrorToThrow != null) throw genericErrorToThrow!;
    return mockStatus!;
  }

  @override
  Future<TestStartResponse> startTest({required String testId, required String studentId}) async {
    if (errorToThrow != null) throw errorToThrow!;
    if (genericErrorToThrow != null) throw genericErrorToThrow!;
    return mockStartResponse!;
  }

  @override
  Future<TestResults> submitTest({required String testId, required TestSubmissionRequest request}) async {
    if (errorToThrow != null) throw errorToThrow!;
    if (genericErrorToThrow != null) throw genericErrorToThrow!;
    return mockResults!;
  }

  @override
  Future<TestResults> getTestResults(String testId) async {
    if (errorToThrow != null) throw errorToThrow!;
    if (genericErrorToThrow != null) throw genericErrorToThrow!;
    return mockResults!;
  }
}

void main() {
  group('DiagnosticTestRepository Capability Gate & Mapping Tests', () {
    late MockDiagnosticTestRemoteDataSource mockRemote;
    late DiagnosticTestRepositoryImpl repository;

    setUp(() {
      mockRemote = MockDiagnosticTestRemoteDataSource();
      repository = DiagnosticTestRepositoryImpl(remoteDataSource: mockRemote);
    });

    test('fetchTest maps 500 TypeError ("string indices must be integers") to TEST_UNAVAILABLE_BACKEND_PENDING', () async {
      final reqOptions = RequestOptions(path: '/api/diagnostic-test/test_123');
      mockRemote.errorToThrow = DioException(
        requestOptions: reqOptions,
        response: Response(
          requestOptions: reqOptions,
          statusCode: 500,
          data: {
            'success': false,
            'error': {
              'type': 'TypeError',
              'message': 'string indices must be integers',
              'detail': 'An internal server error occurred. Please try again later.',
            },
          },
        ),
        type: DioExceptionType.badResponse,
      );

      final result = await repository.fetchTest('test_123');
      expect(result.isFailure, isTrue);
      final error = result.errorOrNull!;
      expect(error.code, 'TEST_UNAVAILABLE_BACKEND_PENDING');
      expect(error.message, 'Test unavailable — backend change pending');
    });

    test('fetchTest maps 501 Not Implemented to TEST_UNAVAILABLE_BACKEND_PENDING', () async {
      final reqOptions = RequestOptions(path: '/api/diagnostic-test/test_123');
      mockRemote.errorToThrow = DioException(
        requestOptions: reqOptions,
        response: Response(
          requestOptions: reqOptions,
          statusCode: 501,
          data: {'detail': 'Not Implemented'},
        ),
        type: DioExceptionType.badResponse,
      );

      final result = await repository.fetchTest('test_123');
      expect(result.isFailure, isTrue);
      final error = result.errorOrNull!;
      expect(error.code, 'TEST_UNAVAILABLE_BACKEND_PENDING');
    });

    test('fetchTest maps 404 Not Found to TEST_UNAVAILABLE_BACKEND_PENDING', () async {
      final reqOptions = RequestOptions(path: '/api/diagnostic-test/test_123');
      mockRemote.errorToThrow = DioException(
        requestOptions: reqOptions,
        response: Response(
          requestOptions: reqOptions,
          statusCode: 404,
          data: {'detail': 'Test not found'},
        ),
        type: DioExceptionType.badResponse,
      );

      final result = await repository.fetchTest('test_123');
      expect(result.isFailure, isTrue);
      final error = result.errorOrNull!;
      expect(error.code, 'TEST_UNAVAILABLE_BACKEND_PENDING');
    });

    test('fetchTest retains generic 500 server error when not TypeError', () async {
      final reqOptions = RequestOptions(path: '/api/diagnostic-test/test_123');
      mockRemote.errorToThrow = DioException(
        requestOptions: reqOptions,
        response: Response(
          requestOptions: reqOptions,
          statusCode: 500,
          data: {
            'success': false,
            'error': {
              'type': 'DatabaseError',
              'message': 'Connection pool exhausted',
            },
          },
        ),
        type: DioExceptionType.badResponse,
      );

      final result = await repository.fetchTest('test_123');
      expect(result.isFailure, isTrue);
      final error = result.errorOrNull!;
      expect(error.code, 'DatabaseError');
      expect(error.httpStatus, 500);
      expect(error.code, isNot('TEST_UNAVAILABLE_BACKEND_PENDING'));
    });

    test('fetchTest returns DECODE_ERROR on malformed response parsing failure', () async {
      mockRemote.genericErrorToThrow = const FormatException('Invalid JSON payload');

      final result = await repository.fetchTest('test_123');
      expect(result.isFailure, isTrue);
      expect(result.errorOrNull!.code, 'DECODE_ERROR');
    });

    test('fetchTest returns ApiSuccess with unchanged DiagnosticTest on 200', () async {
      mockRemote.mockTest = const DiagnosticTest(
        testId: 'test_123',
        instructions: 'Test instructions',
        sections: [],
        totalMarks: 300,
        durationMinutes: 180,
      );

      final result = await repository.fetchTest('test_123');
      expect(result.isSuccess, isTrue);
      expect(result.dataOrNull!.testId, 'test_123');
      expect(result.dataOrNull!.durationMinutes, 180);
    });

    test('submitTest maps 409 Conflict to ALREADY_SUBMITTED', () async {
      final reqOptions = RequestOptions(path: '/api/diagnostic-test/test_123/submit');
      mockRemote.errorToThrow = DioException(
        requestOptions: reqOptions,
        response: Response(
          requestOptions: reqOptions,
          statusCode: 409,
          data: {'detail': 'Invalid state transition: already submitted'},
        ),
        type: DioExceptionType.badResponse,
      );

      final result = await repository.submitTest(
        testId: 'test_123',
        request: const TestSubmissionRequest(
          testId: 'test_123',
          studentId: 'student_123',
          answers: {},
          timeTaken: 120,
          submissionTime: '2026-01-01T10:00:00Z',
        ),
      );

      expect(result.isFailure, isTrue);
      final error = result.errorOrNull!;
      expect(error.code, 'ALREADY_SUBMITTED');
      expect(error.type, ApiErrorType.conflict);
    });
  });
}
