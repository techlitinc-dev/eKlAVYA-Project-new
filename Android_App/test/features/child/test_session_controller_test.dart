import 'package:eklavya_app/core/network/api_error.dart';
import 'package:eklavya_app/core/network/api_result.dart';
import 'package:eklavya_app/core/session/session.dart';
import 'package:eklavya_app/core/session/session_manager.dart';
import 'package:eklavya_app/core/session/session_scope.dart';
import 'package:eklavya_app/features/child/data/datasources/test_local_data_source.dart';
import 'package:eklavya_app/features/child/data/dto/child_home_dtos.dart';
import 'package:eklavya_app/features/child/data/dto/diagnostic_test_dtos.dart';
import 'package:eklavya_app/features/child/domain/repositories/diagnostic_test_repository.dart';
import 'package:eklavya_app/features/child/presentation/controllers/test_session_controller.dart';
import 'package:flutter_test/flutter_test.dart';

class MockTestRepository implements DiagnosticTestRepository {
  ApiResult<DiagnosticTest>? testResult;
  ApiResult<TestMetadata>? metadataResult;
  ApiResult<Map<String, dynamic>>? statusResult;
  ApiResult<TestStartResponse>? startResult;
  ApiResult<TestResults>? submitResult;
  ApiResult<TestResults>? resultsResult;

  int startCalls = 0;
  int submitCalls = 0;
  TestSubmissionRequest? lastSubmitRequest;

  @override
  Future<ApiResult<DiagnosticTest>> fetchTest(String testId) async {
    return testResult!;
  }

  @override
  Future<ApiResult<TestMetadata>> fetchMetadata(String testId) async {
    return metadataResult!;
  }

  @override
  Future<ApiResult<Map<String, dynamic>>> fetchStatus(String testId) async {
    return statusResult!;
  }

  @override
  Future<ApiResult<TestStartResponse>> startTest({
    required String testId,
    required String studentId,
  }) async {
    startCalls++;
    return startResult ??
        ApiSuccess(
          TestStartResponse(
            testId: testId,
            studentId: studentId,
            startTime: DateTime.now().toIso8601String(),
            status: 'in_progress',
            durationMinutes: 180,
            totalQuestions: 2,
          ),
        );
  }

  @override
  Future<ApiResult<TestResults>> submitTest({
    required String testId,
    required TestSubmissionRequest request,
  }) async {
    submitCalls++;
    lastSubmitRequest = request;
    return submitResult!;
  }

  @override
  Future<ApiResult<TestResults>> fetchResults(String testId) async {
    return resultsResult!;
  }
}

class MockTestLocalDataSource implements TestLocalDataSource {
  TestProgressBlob? inProgressBlob;
  bool submitted = false;

  @override
  Future<void> clearInProgress(String testId) async {
    inProgressBlob = null;
  }

  @override
  Future<TestProgressBlob?> getInProgress(String testId) async {
    return inProgressBlob;
  }

  @override
  Future<bool> isSubmitted(String testId) async {
    return submitted;
  }

  @override
  Future<void> markSubmitted(String testId) async {
    submitted = true;
  }

  @override
  Future<void> saveInProgress(TestProgressBlob blob) async {
    inProgressBlob = blob;
  }

  Map<String, String>? submittedAnswers;

  @override
  Future<void> saveSubmittedAnswers(String testId, Map<String, String> answers) async {
    submittedAnswers = answers;
  }

  @override
  Future<Map<String, String>?> getSubmittedAnswers(String testId) async => submittedAnswers;

  @override
  Future<void> clearSubmittedAnswers(String testId) async => submittedAnswers = null;
}

class MockSessionManager implements SessionManager {
  Session? current = const Session(
    actorId: 'student_123',
    token: 'token',
    refreshToken: 'refresh',
    isStudent: true,
    obtainedAtEpochMs: 0,
    expiresInSeconds: 3600,
  );

  @override
  Session? get currentSession => current;

  @override
  Stream<Session?> get activeSession => Stream.value(current);

  @override
  Role? get currentScope => Role.child;

  @override
  Future<void> clear(Role role) async {}

  @override
  Future<Session?> getSession(Role role) async => current;

  @override
  Future<String> requireToken(Role role) async => 'token';

  @override
  Future<void> saveChildSession(Session session) async {}

  @override
  Future<void> saveParentSession(Session session) async {}

  @override
  Future<void> saveSession(Role role, Session session) async {}

  @override
  Future<void> switchTo(Role role) async {}

  @override
  Future<void> updateTokens(Role role, String token, String refreshToken, {int? expiresInSeconds}) async {}
}

void main() {
  group('TestSessionController State Machine & Lifecycle Tests', () {
    late MockTestRepository mockRepo;
    late MockTestLocalDataSource mockLocal;
    late MockSessionManager mockSession;
    late TestSessionController controller;

    setUp(() {
      mockRepo = MockTestRepository();
      mockLocal = MockTestLocalDataSource();
      mockSession = MockSessionManager();
      controller = TestSessionController(
        repository: mockRepo,
        localDataSource: mockLocal,
        sessionManager: mockSession,
      );
    });

    tearDown(() {
      controller.dispose();
    });

    test('init transitions to unavailableBackendPending on capability check gate', () async {
      mockRepo.metadataResult = const ApiFailure(
        ApiError(
          code: 'TEST_UNAVAILABLE_BACKEND_PENDING',
          message: 'Test unavailable — backend change pending',
          httpStatus: 500,
          type: ApiErrorType.server,
        ),
      );

      await controller.init('test_blocked');

      expect(controller.state.status, TestSessionStatus.unavailableBackendPending);
      expect(controller.state.errorMessage, 'Test unavailable — backend change pending');
    });

    test('init transitions to ineligibleCompleted if submissionDate non-null', () async {
      mockRepo.metadataResult = ApiSuccess(
        TestMetadata(
          testId: 'test_done',
          examType: 'JEE_MAIN',
          studentId: 'student_123',
          generationDate: DateTime.now().subtract(const Duration(days: 2)).toIso8601String(),
          submissionDate: DateTime.now().subtract(const Duration(days: 1)).toIso8601String(),
          status: 'completed',
        ),
      );

      await controller.init('test_done');

      expect(controller.state.status, TestSessionStatus.ineligibleCompleted);
    });

    test('init transitions to ineligibleNotYetAvailable when now < generationDate + 1 day', () async {
      mockRepo.metadataResult = ApiSuccess(
        TestMetadata(
          testId: 'test_future',
          examType: 'JEE_MAIN',
          studentId: 'student_123',
          generationDate: DateTime.now().toIso8601String(), // 1 day hasn't passed
          status: 'scheduled',
        ),
      );

      await controller.init('test_future');

      expect(controller.state.status, TestSessionStatus.ineligibleNotYetAvailable);
      expect(controller.state.opensAt, isNotNull);
    });

    test('init transitions to instructions when test is fully eligible', () async {
      final genDate = DateTime.now().subtract(const Duration(days: 2)).toIso8601String();
      mockRepo.metadataResult = ApiSuccess(
        TestMetadata(
          testId: 'test_eligible',
          examType: 'JEE_MAIN',
          studentId: 'student_123',
          generationDate: genDate,
          status: 'scheduled',
        ),
      );

      mockRepo.testResult = const ApiSuccess(
        DiagnosticTest(
          testId: 'test_eligible',
          instructions: 'Read carefully.',
          totalMarks: 8,
          durationMinutes: 60,
          sections: [
            TestSection(
              sectionName: 'Physics',
              subject: 'Physics',
              totalMarks: 8,
              durationMinutes: 60,
              questions: [
                Question(
                  questionId: 'q1',
                  questionNumber: 1,
                  questionText: 'Question 1',
                  options: {'A': 'Option 1', 'B': 'Option 2'},
                  marks: 4,
                  negativeMarks: -1,
                ),
                Question(
                  questionId: 'q2',
                  questionNumber: 2,
                  questionText: 'Question 2',
                  options: {'A': 'Option 3', 'B': 'Option 4'},
                  marks: 4,
                  negativeMarks: -1,
                ),
              ],
            ),
          ],
        ),
      );

      await controller.init('test_eligible');

      expect(controller.state.status, TestSessionStatus.instructions);
      expect(controller.state.totalQuestionsCount, 2);
      expect(controller.state.markingSchemeText, '+4 / -1');
      expect(controller.state.totalDurationSeconds, 3600);
      expect(controller.state.allDeclarationsChecked, isFalse);
    });

    test('declarations toggle correctly and enable start readiness', () async {
      final genDate = DateTime.now().subtract(const Duration(days: 2)).toIso8601String();
      mockRepo.metadataResult = ApiSuccess(
        TestMetadata(
          testId: 'test_123',
          examType: 'JEE_MAIN',
          studentId: 'student_123',
          generationDate: genDate,
          status: 'scheduled',
        ),
      );
      mockRepo.testResult = const ApiSuccess(
        DiagnosticTest(
          testId: 'test_123',
          instructions: 'Instructions',
          totalMarks: 4,
          durationMinutes: 60,
          sections: [],
        ),
      );

      await controller.init('test_123');
      expect(controller.state.allDeclarationsChecked, isFalse);

      controller.setDeclarationNonCheating(true);
      controller.setDeclarationDevice(true);
      controller.setDeclarationTiming(true);
      expect(controller.state.allDeclarationsChecked, isFalse);

      controller.setDeclarationGuardian(true);
      expect(controller.state.allDeclarationsChecked, isTrue);
    });

    test('startTest enters inProgress, selectAnswer updates answers and saves locally', () async {
      final genDate = DateTime.now().subtract(const Duration(days: 2)).toIso8601String();
      mockRepo.metadataResult = ApiSuccess(
        TestMetadata(
          testId: 'test_123',
          examType: 'JEE_MAIN',
          studentId: 'student_123',
          generationDate: genDate,
          status: 'scheduled',
        ),
      );
      mockRepo.testResult = const ApiSuccess(
        DiagnosticTest(
          testId: 'test_123',
          instructions: 'Instructions',
          totalMarks: 4,
          durationMinutes: 60,
          sections: [
            TestSection(
              sectionName: 'Physics',
              subject: 'Physics',
              totalMarks: 4,
              durationMinutes: 60,
              questions: [
                Question(
                  questionId: 'q1',
                  questionNumber: 1,
                  questionText: 'Question 1',
                  marks: 4,
                  negativeMarks: -1,
                ),
              ],
            ),
          ],
        ),
      );

      await controller.init('test_123');
      await controller.startTest();

      expect(controller.state.status, TestSessionStatus.inProgress);
      expect(mockRepo.startCalls, 1);

      controller.selectAnswer(1, 'B');
      expect(controller.state.answers[1], 'B');
      expect(controller.state.answeredCount, 1);
      expect(controller.state.unansweredCount, 0);

      // Verify local persistence
      expect(mockLocal.inProgressBlob, isNotNull);
      expect(mockLocal.inProgressBlob!.answers[1], 'B');

      controller.toggleFlag(1);
      expect(controller.state.flaggedQuestions.contains(1), isTrue);
      expect(mockLocal.inProgressBlob!.flagged.contains(1), isTrue);
    });

    test('submitTest sends correct answers map, sets submitted, clears local in-progress, and is duplicate safe', () async {
      final genDate = DateTime.now().subtract(const Duration(days: 2)).toIso8601String();
      mockRepo.metadataResult = ApiSuccess(
        TestMetadata(
          testId: 'test_123',
          examType: 'JEE_MAIN',
          studentId: 'student_123',
          generationDate: genDate,
          status: 'scheduled',
        ),
      );
      mockRepo.testResult = const ApiSuccess(
        DiagnosticTest(
          testId: 'test_123',
          instructions: 'Instructions',
          totalMarks: 8,
          durationMinutes: 60,
          sections: [
            TestSection(
              sectionName: 'Physics',
              subject: 'Physics',
              totalMarks: 8,
              durationMinutes: 60,
              questions: [
                Question(
                  questionId: 'q1',
                  questionNumber: 1,
                  questionText: 'Q1',
                  marks: 4,
                  negativeMarks: -1,
                ),
                Question(
                  questionId: 'q2',
                  questionNumber: 2,
                  questionText: 'Q2',
                  marks: 4,
                  negativeMarks: -1,
                ),
              ],
            ),
          ],
        ),
      );
      mockRepo.submitResult = const ApiSuccess(
        TestResults(
          testId: 'test_123',
          studentId: 'student_123',
          totalScore: 4,
          totalMarks: 8,
          percentage: 50.0,
          sectionScores: {},
          correctCount: 1,
          incorrectCount: 0,
          unattemptedCount: 1,
        ),
      );

      await controller.init('test_123');
      await controller.startTest();

      controller.selectAnswer(1, 'A');
      // Question 2 remains unattempted

      await controller.submitTest();

      expect(controller.state.status, TestSessionStatus.submitted);
      expect(mockRepo.submitCalls, 1);
      expect(mockRepo.lastSubmitRequest!.answers, {'1': 'A', '2': ''});
      expect(mockLocal.submitted, isTrue);
      expect(mockLocal.inProgressBlob, isNull);

      // Attempt second submit - must be ignored due to duplicate safe gate
      await controller.submitTest();
      expect(mockRepo.submitCalls, 1);
    });

    test('submitTest on 409 conflict marks submitted and recovers results', () async {
      final genDate = DateTime.now().subtract(const Duration(days: 2)).toIso8601String();
      mockRepo.metadataResult = ApiSuccess(
        TestMetadata(
          testId: 'test_dup',
          examType: 'JEE_MAIN',
          studentId: 'student_123',
          generationDate: genDate,
          status: 'scheduled',
        ),
      );
      mockRepo.testResult = const ApiSuccess(
        DiagnosticTest(
          testId: 'test_dup',
          instructions: 'Instructions',
          totalMarks: 4,
          durationMinutes: 60,
          sections: [],
        ),
      );
      mockRepo.submitResult = const ApiFailure(
        ApiError(
          code: 'ALREADY_SUBMITTED',
          message: 'Already submitted',
          httpStatus: 409,
          type: ApiErrorType.conflict,
        ),
      );
      mockRepo.resultsResult = const ApiSuccess(
        TestResults(
          testId: 'test_dup',
          studentId: 'student_123',
          totalScore: 4,
          totalMarks: 4,
          percentage: 100.0,
          sectionScores: {},
          correctCount: 1,
          incorrectCount: 0,
          unattemptedCount: 0,
        ),
      );

      await controller.init('test_dup');
      await controller.startTest();
      await controller.submitTest();

      expect(controller.state.status, TestSessionStatus.submitted);
      expect(mockLocal.submitted, isTrue);
      expect(controller.state.results, isNotNull);
      expect(controller.state.results!.totalScore, 4);
    });

    test('submitTest on failure transitions to submissionFailed and preserves answers locally', () async {
      final genDate = DateTime.now().subtract(const Duration(days: 2)).toIso8601String();
      mockRepo.metadataResult = ApiSuccess(
        TestMetadata(
          testId: 'test_fail',
          examType: 'JEE_MAIN',
          studentId: 'student_123',
          generationDate: genDate,
          status: 'scheduled',
        ),
      );
      mockRepo.testResult = const ApiSuccess(
        DiagnosticTest(
          testId: 'test_fail',
          instructions: 'Instructions',
          totalMarks: 4,
          durationMinutes: 60,
          sections: [
            TestSection(
              sectionName: 'P',
              subject: 'Physics',
              totalMarks: 4,
              durationMinutes: 60,
              questions: [
                Question(
                  questionId: 'q1',
                  questionNumber: 1,
                  questionText: 'Q1',
                  marks: 4,
                  negativeMarks: -1,
                ),
              ],
            ),
          ],
        ),
      );
      mockRepo.submitResult = const ApiFailure(
        ApiError(
          code: 'NETWORK_ERROR',
          message: 'Connection timed out',
          httpStatus: 0,
          type: ApiErrorType.network,
        ),
      );

      await controller.init('test_fail');
      await controller.startTest();
      controller.selectAnswer(1, 'C');

      await controller.submitTest();

      expect(controller.state.status, TestSessionStatus.submissionFailed);
      expect(controller.state.errorMessage, 'Connection timed out');
      expect(mockLocal.submitted, isFalse);
      expect(mockLocal.inProgressBlob, isNotNull); // Kept on device
    });
  });
}
