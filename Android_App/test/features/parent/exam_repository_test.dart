import 'package:flutter_test/flutter_test.dart';
import 'package:eklavya_app/core/network/api_error.dart';
import 'package:eklavya_app/core/network/api_result.dart';
import 'package:eklavya_app/features/child/data/dto/child_home_dtos.dart';
import 'package:eklavya_app/features/parent/data/datasources/exam_remote_data_source.dart';
import 'package:eklavya_app/features/parent/data/dto/exam_dtos.dart';
import 'package:eklavya_app/features/parent/data/dto/onboarding_dtos.dart';
import 'package:eklavya_app/features/parent/data/repositories/exam_repository_impl.dart';
import 'package:eklavya_app/features/parent/domain/exam_validators.dart';
import 'package:eklavya_app/features/parent/domain/repositories/exam_repository.dart';

class MockExamRemoteDataSource implements ExamRemoteDataSource {
  int selectExamCallCount = 0;
  int updatePreferencesCallCount = 0;
  ExamSelectionRequest? lastSelectRequest;
  Map<String, int>? lastUpdatePreferences;

  AvailableExamsResponse? mockAvailableExams;
  ExamSelectionResponse? mockSelectionResponse;
  List<TestMetadata>? mockDiagnosticTests;

  @override
  Future<AvailableExamsResponse> getAvailableExams() async {
    return mockAvailableExams ?? const AvailableExamsResponse(exams: []);
  }

  @override
  Future<ExamSelectionResponse> selectExam({
    required String parentId,
    required String childId,
    required ExamSelectionRequest request,
  }) async {
    selectExamCallCount++;
    lastSelectRequest = request;
    return mockSelectionResponse ??
        ExamSelectionResponse(
          childId: childId,
          examType: request.examType,
          examDate: request.examDate,
          subjectPreferences: request.subjectPreferences,
          daysUntilExam: 45,
          diagnosticTestId: 'test_generated_123',
          createdAt: DateTime.now().toIso8601String(),
        );
  }

  @override
  Future<ExamSelectionResponse?> getExamPreferences({required String childId}) async {
    return mockSelectionResponse;
  }

  @override
  Future<ExamSelectionResponse> updateExamPreferences({
    required String parentId,
    required String childId,
    required Map<String, int> subjectPreferences,
  }) async {
    updatePreferencesCallCount++;
    lastUpdatePreferences = subjectPreferences;
    return mockSelectionResponse ??
        ExamSelectionResponse(
          childId: childId,
          examType: 'JEE_MAIN',
          examDate: '2026-05-15T00:00:00Z',
          subjectPreferences: subjectPreferences,
          daysUntilExam: 45,
          diagnosticTestId: 'test_generated_123',
          createdAt: DateTime.now().toIso8601String(),
        );
  }

  @override
  Future<OnboardingStatusResponse> getOnboardingStatus({required String parentId}) {
    throw UnimplementedError();
  }

  @override
  Future<List<TestMetadata>> getStudentDiagnosticTests({
    required String studentId,
    String? status,
    int limit = 10,
    int offset = 0,
  }) async {
    return mockDiagnosticTests ?? const [];
  }

  @override
  Future<void> rescheduleDiagnosticTest({
    required String testId,
    required String scheduledDate,
  }) async {}
}

void main() {
  group('ExamValidators Unit Tests', () {
    final fixedNow = DateTime(2026, 1, 1);

    test('validates exam type correctly', () {
      expect(ExamValidators.validateExamType('JEE_MAIN'), isNull);
      expect(ExamValidators.validateExamType('JEE_ADVANCED'), isNull);
      expect(ExamValidators.validateExamType('JEE_COMBO'), isNull);
      expect(ExamValidators.validateExamType('NEET'), isNull);

      expect(ExamValidators.validateExamType('INVALID'), contains('Invalid exam type'));
      expect(ExamValidators.validateExamType(''), contains('Exam type is required'));
      expect(ExamValidators.validateExamType(null), contains('Exam type is required'));
    });

    test('validates exam date boundaries and ≥30-day rule', () {
      // 29 days ahead -> fails
      final day29 = fixedNow.add(const Duration(days: 29));
      expect(
        ExamValidators.validateExamDate(day29, fixedNow),
        'Exam date must be at least 30 days in the future',
      );

      // Exactly 30 days ahead -> passes
      final day30 = fixedNow.add(const Duration(days: 30));
      expect(ExamValidators.validateExamDate(day30, fixedNow), isNull);

      // 45 days ahead -> passes
      final day45 = fixedNow.add(const Duration(days: 45));
      expect(ExamValidators.validateExamDate(day45, fixedNow), isNull);

      // Past date -> fails
      final pastDate = fixedNow.subtract(const Duration(days: 1));
      expect(
        ExamValidators.validateExamDate(pastDate, fixedNow),
        'Exam date must be in the future',
      );

      // Null -> fails
      expect(
        ExamValidators.validateExamDate(null, fixedNow),
        'Target exam date is required',
      );
    });

    test('validates JEE subject sets (Physics, Chemistry, Mathematics)', () {
      final validJeePreferences = {
        'Physics': 35,
        'Chemistry': 30,
        'Mathematics': 35,
      };

      expect(
        ExamValidators.validateSubjectPreferences('JEE_MAIN', validJeePreferences),
        isNull,
      );
      expect(
        ExamValidators.validateSubjectPreferences('JEE_ADVANCED', validJeePreferences),
        isNull,
      );
      expect(
        ExamValidators.validateSubjectPreferences('JEE_COMBO', validJeePreferences),
        isNull,
      );

      // Passing Biology to JEE fails
      final invalidJeePreferences = {
        'Physics': 35,
        'Chemistry': 30,
        'Biology': 35,
      };
      expect(
        ExamValidators.validateSubjectPreferences('JEE_MAIN', invalidJeePreferences),
        contains('Invalid subjects for JEE_MAIN'),
      );
    });

    test('validates NEET subject sets (Physics, Chemistry, Biology)', () {
      final validNeetPreferences = {
        'Physics': 35,
        'Chemistry': 35,
        'Biology': 30,
      };

      expect(
        ExamValidators.validateSubjectPreferences('NEET', validNeetPreferences),
        isNull,
      );

      // Passing Mathematics to NEET fails
      final invalidNeetPreferences = {
        'Physics': 35,
        'Chemistry': 35,
        'Mathematics': 30,
      };
      expect(
        ExamValidators.validateSubjectPreferences('NEET', invalidNeetPreferences),
        contains('Invalid subjects for NEET'),
      );
    });

    test('validates totals: 99, 100, 101', () {
      final sum99 = {'Physics': 33, 'Chemistry': 33, 'Mathematics': 33};
      expect(
        ExamValidators.validateSubjectPreferences('JEE_MAIN', sum99),
        'Subject weightages must sum to 100. Current total: 99',
      );

      final sum100 = {'Physics': 34, 'Chemistry': 33, 'Mathematics': 33};
      expect(ExamValidators.validateSubjectPreferences('JEE_MAIN', sum100), isNull);

      final sum101 = {'Physics': 35, 'Chemistry': 33, 'Mathematics': 33};
      expect(
        ExamValidators.validateSubjectPreferences('JEE_MAIN', sum101),
        'Subject weightages must sum to 100. Current total: 101',
      );
    });

    test('validates negative values and missing subjects', () {
      final negativePref = {'Physics': 110, 'Chemistry': -10, 'Mathematics': 0};
      expect(
        ExamValidators.validateSubjectPreferences('JEE_MAIN', negativePref),
        contains('Subject weightage cannot be negative'),
      );

      final missingSubject = {'Physics': 50, 'Chemistry': 50};
      expect(
        ExamValidators.validateSubjectPreferences('JEE_MAIN', missingSubject),
        contains('Invalid subjects for JEE_MAIN'),
      );
    });
  });

  group('ExamRepositoryImpl Unit Tests', () {
    late MockExamRemoteDataSource mockRemote;
    late ExamRepository repository;

    setUp(() {
      mockRemote = MockExamRemoteDataSource();
      repository = ExamRepositoryImpl(remoteDataSource: mockRemote);
    });

    test('selectExam blocks submission when date is less than 30 days ahead', () async {
      final now = DateTime.now();
      final invalidDate = now.add(const Duration(days: 10)); // < 30 days

      final result = await repository.selectExam(
        parentId: 'p1',
        childId: 'c1',
        request: ExamSelectionRequest(
          examType: 'JEE_MAIN',
          examDate: invalidDate.toIso8601String(),
          subjectPreferences: const {
            'Physics': 34,
            'Chemistry': 33,
            'Mathematics': 33,
          },
        ),
      );

      expect(result, isA<ApiFailure<ExamSelectionResponse>>());
      final failure = result as ApiFailure<ExamSelectionResponse>;
      expect(failure.error.type, ApiErrorType.validation);
      expect(failure.error.message, contains('at least 30 days'));
      expect(mockRemote.selectExamCallCount, 0); // Network call was never made
    });

    test('selectExam blocks submission when weights sum is not 100', () async {
      final validDate = DateTime.now().add(const Duration(days: 45));

      final result = await repository.selectExam(
        parentId: 'p1',
        childId: 'c1',
        request: ExamSelectionRequest(
          examType: 'JEE_MAIN',
          examDate: validDate.toIso8601String(),
          subjectPreferences: const {
            'Physics': 30,
            'Chemistry': 30,
            'Mathematics': 30, // Sum = 90
          },
        ),
      );

      expect(result, isA<ApiFailure<ExamSelectionResponse>>());
      final failure = result as ApiFailure<ExamSelectionResponse>;
      expect(failure.error.type, ApiErrorType.validation);
      expect(failure.error.message, contains('must sum to 100'));
      expect(mockRemote.selectExamCallCount, 0);
    });

    test('selectExam calls remote and returns 201 response when valid', () async {
      final validDate = DateTime.now().add(const Duration(days: 45));

      final result = await repository.selectExam(
        parentId: 'p1',
        childId: 'c1',
        request: ExamSelectionRequest(
          examType: 'JEE_MAIN',
          examDate: validDate.toIso8601String(),
          subjectPreferences: const {
            'Physics': 34,
            'Chemistry': 33,
            'Mathematics': 33,
          },
        ),
      );

      expect(result, isA<ApiSuccess<ExamSelectionResponse>>());
      final success = result as ApiSuccess<ExamSelectionResponse>;
      expect(success.data.diagnosticTestId, 'test_generated_123');
      expect(mockRemote.selectExamCallCount, 1);
      expect(mockRemote.lastSelectRequest?.subjectPreferences['Physics'], 34);
    });

    test('updateExamPreferences enforces subject set and sum=100 before calling remote', () async {
      // Invalid subject for NEET
      final invalidResult = await repository.updateExamPreferences(
        parentId: 'p1',
        childId: 'c1',
        examType: 'NEET',
        preferences: const {
          'Physics': 40,
          'Chemistry': 30,
          'Mathematics': 30, // Wrong subject for NEET
        },
      );

      expect(invalidResult, isA<ApiFailure<ExamSelectionResponse>>());
      expect(mockRemote.updatePreferencesCallCount, 0);

      // Valid preferences for NEET
      final validResult = await repository.updateExamPreferences(
        parentId: 'p1',
        childId: 'c1',
        examType: 'NEET',
        preferences: const {
          'Physics': 40,
          'Chemistry': 30,
          'Biology': 30,
        },
      );

      expect(validResult, isA<ApiSuccess<ExamSelectionResponse>>());
      expect(mockRemote.updatePreferencesCallCount, 1);
    });
  });
}
