import 'package:flutter_test/flutter_test.dart';
import 'package:eklavya_app/core/network/api_error.dart';
import 'package:eklavya_app/core/network/api_result.dart';
import 'package:eklavya_app/features/analytics/data/datasources/analytics_local_data_source.dart';
import 'package:eklavya_app/features/analytics/data/dto/analytics_dtos.dart';
import 'package:eklavya_app/features/analytics/domain/repositories/analytics_repository.dart';
import 'package:eklavya_app/features/analytics/presentation/controllers/ai_processing_controller.dart';

class FakeChildAnalyticsRepository implements ChildAnalyticsRepository {
  ApiResult<AnalyticsResponse>? triggerResponse;
  final List<ApiResult<AnalyticsReport>> reportQueue = [];
  int triggerCallCount = 0;
  int getReportCallCount = 0;

  @override
  Future<ApiResult<AnalyticsResponse>> triggerAnalysis({
    required String testId,
    required String studentId,
    required Map<String, String> answers,
    bool includeAiInsights = true,
    bool useCache = true,
  }) async {
    triggerCallCount++;
    return triggerResponse!;
  }

  @override
  Future<ApiResult<AnalyticsReport>> getReport(String analyticsId) async {
    getReportCallCount++;
    if (reportQueue.isNotEmpty) {
      return reportQueue.removeAt(0);
    }
    return const ApiFailure(
      ApiError(
        code: 'NOT_FOUND',
        message: 'Report not ready',
        httpStatus: 404,
        type: ApiErrorType.notFound,
      ),
    );
  }

  @override
  Future<ApiResult<List<AnalyticsReport>>> getStudentHistory(
    String studentId, {
    int limit = 10,
    int offset = 0,
  }) async =>
      const ApiSuccess([]);

  @override
  Future<ApiResult<AnalyticsInsights?>> getInsights(String analyticsId) async =>
      const ApiSuccess(null);

  @override
  Future<ApiResult<List<PriorityTopic>>> getWeakTopics(String analyticsId) async =>
      const ApiSuccess([]);
}

class FakeLocalDataSource implements AnalyticsLocalDataSource {
  final Map<String, Map<String, String>> submittedAnswers = {};
  final Map<String, String> lastAnalytics = {};
  final Map<String, AnalyticsReport> cachedReports = {};

  @override
  Future<void> saveSubmittedAnswers(String testId, Map<String, String> answers) async {
    submittedAnswers[testId] = answers;
  }

  @override
  Future<Map<String, String>?> getSubmittedAnswers(String testId) async {
    return submittedAnswers[testId];
  }

  @override
  Future<void> clearSubmittedAnswers(String testId) async {
    submittedAnswers.remove(testId);
  }

  @override
  Future<void> saveLastAnalyticsId(String testId, String analyticsId) async {
    lastAnalytics[testId] = analyticsId;
  }

  @override
  Future<String?> getLastAnalyticsId(String testId) async {
    return lastAnalytics[testId];
  }

  @override
  Future<void> cacheReport(AnalyticsReport report) async {
    if (report.analyticsId != null) {
      cachedReports[report.analyticsId!] = report;
    }
  }

  @override
  Future<AnalyticsReport?> getCachedReport(String analyticsId) async {
    return cachedReports[analyticsId];
  }

  Future<void> clearCache() async {
    cachedReports.clear();
  }
}

void main() {
  late FakeChildAnalyticsRepository fakeRepo;
  late FakeLocalDataSource fakeLocal;
  late AiProcessingController controller;

  const sampleReport = AnalyticsReport(
    analyticsId: 'analytics_test_101',
    overview: AnalyticsOverview(
      testId: 'test_101',
      studentId: 'child_101',
      examType: 'JEE_MAIN',
      totalScore: 160,
      maxScore: 300,
      percentage: 53.3,
      accuracy: 68.0,
      totalQuestions: 75,
      attempted: 55,
      correct: 40,
      incorrect: 15,
      unattempted: 20,
    ),
  );

  setUp(() {
    fakeRepo = FakeChildAnalyticsRepository();
    fakeLocal = FakeLocalDataSource();
  });

  group('AiProcessingController State Machine Tests', () {
    test('Synchronous-first-poll success: TRIGGERING -> POLLING -> COMPLETED', () async {
      fakeRepo.triggerResponse = const ApiSuccess(
        AnalyticsResponse(
          analyticsId: 'analytics_test_101',
          status: 'pending',
        ),
      );
      fakeRepo.reportQueue.add(const ApiSuccess(sampleReport));
      fakeLocal.submittedAnswers['test_101'] = {'1': 'A', '2': 'B'};

      controller = AiProcessingController(
        childRepository: fakeRepo,
        localDataSource: fakeLocal,
        delayFn: (_) async {}, // instant delay for test
      );

      final states = <AiProcessingStatus>[];
      controller.addListener((state) => states.add(state.status));

      await controller.startProcessing(testId: 'test_101', studentId: 'child_101');

      expect(states, contains(AiProcessingStatus.triggering));
      expect(states, contains(AiProcessingStatus.polling));
      expect(controller.state.status, AiProcessingStatus.completed);
      expect(controller.state.report?.analyticsId, 'analytics_test_101');
      // Submitted answers cleared upon terminal success per §5
      expect(fakeLocal.submittedAnswers.containsKey('test_101'), isFalse);
    });

    test('Delayed 404-then-200 polling: treats 404 as pending and continues polling', () async {
      fakeRepo.triggerResponse = const ApiSuccess(
        AnalyticsResponse(
          analyticsId: 'analytics_test_101',
          status: 'pending',
        ),
      );
      // First 2 attempts return 404, 3rd returns 200
      fakeRepo.reportQueue.add(
        const ApiFailure(
          ApiError(code: 'NOT_FOUND', message: 'Pending', httpStatus: 404, type: ApiErrorType.notFound),
        ),
      );
      fakeRepo.reportQueue.add(
        const ApiFailure(
          ApiError(code: 'NOT_FOUND', message: 'Pending', httpStatus: 404, type: ApiErrorType.notFound),
        ),
      );
      fakeRepo.reportQueue.add(const ApiSuccess(sampleReport));

      controller = AiProcessingController(
        childRepository: fakeRepo,
        localDataSource: fakeLocal,
        delayFn: (_) async {},
      );

      await controller.startProcessing(testId: 'test_101', studentId: 'child_101');

      expect(controller.state.status, AiProcessingStatus.completed);
      expect(fakeRepo.getReportCallCount, 3);
      expect(controller.state.pollAttempt, 3);
    });

    test('Unrecoverable 400/403 error transitions directly to FAILED', () async {
      fakeRepo.triggerResponse = const ApiSuccess(
        AnalyticsResponse(
          analyticsId: 'analytics_test_101',
          status: 'pending',
        ),
      );
      fakeRepo.reportQueue.add(
        const ApiFailure(
          ApiError(code: 'FORBIDDEN', message: 'Not authorized for this test', httpStatus: 403, type: ApiErrorType.authorization),
        ),
      );

      controller = AiProcessingController(
        childRepository: fakeRepo,
        localDataSource: fakeLocal,
        delayFn: (_) async {},
      );

      await controller.startProcessing(testId: 'test_101', studentId: 'child_101');

      expect(controller.state.status, AiProcessingStatus.failed);
      expect(controller.state.errorMessage, 'Not authorized for this test');
    });

    test('Overall timeout transitions to FAILED_RETRYABLE', () async {
      fakeRepo.triggerResponse = const ApiSuccess(
        AnalyticsResponse(
          analyticsId: 'analytics_test_101',
          status: 'pending',
        ),
      );

      controller = AiProcessingController(
        childRepository: fakeRepo,
        localDataSource: fakeLocal,
        overallTimeout: const Duration(milliseconds: 1), // immediate timeout
        delayFn: (_) async {
          // simulate time passing
          await Future<void>.delayed(const Duration(milliseconds: 2));
        },
      );

      await controller.startProcessing(testId: 'test_101', studentId: 'child_101');

      expect(controller.state.status, AiProcessingStatus.failedRetryable);
      expect(controller.state.errorMessage, contains('Analysis is taking too long'));
    });

    test('Retry resumes polling when analyticsId is present', () async {
      fakeRepo.triggerResponse = const ApiSuccess(
        AnalyticsResponse(
          analyticsId: 'analytics_test_101',
          status: 'pending',
        ),
      );
      // First attempt times out or fails
      fakeRepo.reportQueue.add(
        const ApiFailure(
          ApiError(code: 'SERVER_ERROR', message: '500 Server', httpStatus: 500, type: ApiErrorType.server),
        ),
      );
      fakeRepo.reportQueue.add(const ApiSuccess(sampleReport));

      controller = AiProcessingController(
        childRepository: fakeRepo,
        localDataSource: fakeLocal,
        delayFn: (_) async {},
      );

      await controller.startProcessing(testId: 'test_101', studentId: 'child_101');
      expect(controller.state.status, AiProcessingStatus.completed);
    });

    test('Cancellation stops loop client-side without blocking navigation', () async {
      fakeRepo.triggerResponse = const ApiSuccess(
        AnalyticsResponse(
          analyticsId: 'analytics_test_101',
          status: 'pending',
        ),
      );

      controller = AiProcessingController(
        childRepository: fakeRepo,
        localDataSource: fakeLocal,
        delayFn: (_) async {
          controller.cancel(); // cancel during delay
        },
      );

      await controller.startProcessing(testId: 'test_101', studentId: 'child_101');

      // Loop exited cleanly without error
      expect(controller.state.status, AiProcessingStatus.polling);
    });

    test('Renders cached report immediately if already completed', () async {
      fakeLocal.lastAnalytics['test_101'] = 'analytics_test_101';
      fakeLocal.cachedReports['analytics_test_101'] = sampleReport;

      controller = AiProcessingController(
        childRepository: fakeRepo,
        localDataSource: fakeLocal,
        delayFn: (_) async {},
      );

      await controller.startProcessing(testId: 'test_101', studentId: 'child_101');

      expect(controller.state.status, AiProcessingStatus.completed);
      expect(controller.state.report, sampleReport);
      expect(fakeRepo.triggerCallCount, 0); // No network calls made
      expect(fakeRepo.getReportCallCount, 0);
    });

    test('uses exponential backoff (2s -> 4s -> 8s -> 16s -> 30s cap) and progresses steps', () async {
      fakeRepo.triggerResponse = const ApiSuccess(
        AnalyticsResponse(
          analyticsId: 'analytics_test_101',
          status: 'pending',
        ),
      );
      for (var i = 0; i < 5; i++) {
        fakeRepo.reportQueue.add(
          const ApiFailure(
            ApiError(
              code: 'NOT_FOUND',
              message: 'Pending',
              httpStatus: 404,
              type: ApiErrorType.notFound,
            ),
          ),
        );
      }
      fakeRepo.reportQueue.add(const ApiSuccess(sampleReport));

      final recordedDelays = <int>[];
      final recordedSteps = <AiProcessingStep>[];

      controller = AiProcessingController(
        childRepository: fakeRepo,
        localDataSource: fakeLocal,
        delayFn: (d) async => recordedDelays.add(d.inSeconds),
      );
      controller.addListener((s) => recordedSteps.add(s.step));

      await controller.startProcessing(testId: 'test_101', studentId: 'child_101');

      expect(recordedDelays, <int>[2, 4, 8, 16, 30, 30]);
      expect(recordedSteps, contains(AiProcessingStep.scoring));
      expect(recordedSteps, contains(AiProcessingStep.topicAnalysis));
      expect(recordedSteps, contains(AiProcessingStep.strategyGeneration));
      expect(controller.state.status, AiProcessingStatus.completed);
    });

    test('5-minute overall timeout sets isTimedOut with simulated clock', () async {
      fakeRepo.triggerResponse = const ApiSuccess(
        AnalyticsResponse(
          analyticsId: 'analytics_test_101',
          status: 'pending',
        ),
      );
      var clockNow = DateTime.utc(2026, 12, 18, 10, 0, 0);
      controller = AiProcessingController(
        childRepository: fakeRepo,
        localDataSource: fakeLocal,
        overallTimeout: const Duration(minutes: 5),
        clock: () => clockNow,
        delayFn: (d) async {
          clockNow = clockNow.add(d);
        },
      );

      await controller.startProcessing(testId: 'test_101', studentId: 'child_101');

      expect(controller.state.status, AiProcessingStatus.failedRetryable);
      expect(controller.state.isTimedOut, isTrue);
    });

    test('dispose cancels active timer without throwing', () async {
      fakeRepo.triggerResponse = const ApiSuccess(
        AnalyticsResponse(
          analyticsId: 'analytics_test_101',
          status: 'pending',
        ),
      );
      controller = AiProcessingController(
        childRepository: fakeRepo,
        localDataSource: fakeLocal,
      );

      // Kick off real-timer polling then dispose immediately.
      // ignore: unawaited_futures
      controller.startProcessing(testId: 'test_101', studentId: 'child_101');
      await Future<void>.delayed(const Duration(milliseconds: 10));
      controller.dispose();

      expect(controller.mounted, isFalse);
    });
  });
}
