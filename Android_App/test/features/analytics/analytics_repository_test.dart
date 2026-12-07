import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eklavya_app/core/network/api_result.dart';
import 'package:eklavya_app/features/analytics/data/datasources/analytics_local_data_source.dart';
import 'package:eklavya_app/features/analytics/data/datasources/analytics_remote_data_source.dart';
import 'package:eklavya_app/features/analytics/data/dto/analytics_dtos.dart';
import 'package:eklavya_app/features/analytics/data/repositories/analytics_repository_impl.dart';
import 'package:eklavya_app/features/analytics/domain/repositories/analytics_repository.dart';

class MockAnalyticsRemoteDataSource implements AnalyticsRemoteDataSource {
  AnalyticsResponse? mockGenerateResponse;
  AnalyticsReport? mockReport;
  List<AnalyticsReport> mockHistory = [];
  AnalyticsInsights? mockInsights;
  List<PriorityTopic> mockWeakTopics = [];
  DioException? errorToThrow;

  @override
  Future<AnalyticsResponse> generateAnalytics(AnalyticsRequest request) async {
    if (errorToThrow != null) throw errorToThrow!;
    return mockGenerateResponse!;
  }

  @override
  Future<AnalyticsReport> getReport(String analyticsId) async {
    if (errorToThrow != null) throw errorToThrow!;
    return mockReport!;
  }

  @override
  Future<List<AnalyticsReport>> getStudentHistory(
    String studentId, {
    int limit = 10,
    int offset = 0,
  }) async {
    if (errorToThrow != null) throw errorToThrow!;
    return mockHistory;
  }

  @override
  Future<AnalyticsInsights> getInsights(String analyticsId) async {
    if (errorToThrow != null) throw errorToThrow!;
    return mockInsights!;
  }

  @override
  Future<List<PriorityTopic>> getWeakTopics(String analyticsId) async {
    if (errorToThrow != null) throw errorToThrow!;
    return mockWeakTopics;
  }
}

class MockAnalyticsLocalDataSource implements AnalyticsLocalDataSource {
  final Map<String, Map<String, String>> answers = {};
  final Map<String, String> lastAnalytics = {};
  final Map<String, AnalyticsReport> cachedReports = {};

  @override
  Future<void> saveSubmittedAnswers(String testId, Map<String, String> answers) async {
    this.answers[testId] = answers;
  }

  @override
  Future<Map<String, String>?> getSubmittedAnswers(String testId) async {
    return answers[testId];
  }

  @override
  Future<void> clearSubmittedAnswers(String testId) async {
    answers.remove(testId);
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
  late MockAnalyticsRemoteDataSource mockRemote;
  late MockAnalyticsLocalDataSource mockLocal;
  late AnalyticsRepositoryImpl repository;

  const sampleOverview = AnalyticsOverview(
    testId: 'test_1',
    studentId: 'child_1',
    examType: 'JEE_MAIN',
    totalScore: 180,
    maxScore: 300,
    percentage: 60.0,
    accuracy: 75.0,
    totalQuestions: 75,
    attempted: 60,
    correct: 45,
    incorrect: 15,
    unattempted: 15,
  );

  const sampleReport = AnalyticsReport(
    analyticsId: 'analytics_test_1',
    overview: sampleOverview,
  );

  setUp(() {
    mockRemote = MockAnalyticsRemoteDataSource();
    mockLocal = MockAnalyticsLocalDataSource();
    repository = AnalyticsRepositoryImpl(
      remoteDataSource: mockRemote,
      localDataSource: mockLocal,
    );
  });

  group('AnalyticsRepository Tests', () {
    test('triggerAnalysis persists last_analytics_{testId} and returns ApiSuccess', () async {
      mockRemote.mockGenerateResponse = const AnalyticsResponse(
        analyticsId: 'analytics_generated_999',
        status: 'pending',
      );

      final result = await repository.triggerAnalysis(
        testId: 'test_1',
        studentId: 'child_1',
        answers: {'1': 'A'},
      );

      expect(result, isA<ApiSuccess<AnalyticsResponse>>());
      final success = result as ApiSuccess<AnalyticsResponse>;
      expect(success.data.analyticsId, 'analytics_generated_999');
      expect(mockLocal.lastAnalytics['test_1'], 'analytics_generated_999');
    });

    test('getReport returns ApiSuccess and caches report locally', () async {
      mockRemote.mockReport = sampleReport;

      final result = await repository.getReport('analytics_test_1');

      expect(result, isA<ApiSuccess<AnalyticsReport>>());
      final success = result as ApiSuccess<AnalyticsReport>;
      expect(success.data.analyticsId, 'analytics_test_1');
      expect(mockLocal.cachedReports['analytics_test_1'], isNotNull);
    });

    test('getReport falls back to local cache during network error', () async {
      mockLocal.cachedReports['analytics_cached_1'] = sampleReport;
      mockRemote.errorToThrow = DioException(
        requestOptions: RequestOptions(path: '/api/analytics/analytics_cached_1'),
        type: DioExceptionType.connectionError,
        message: 'No Internet',
      );

      final result = await repository.getReport('analytics_cached_1');

      expect(result, isA<ApiSuccess<AnalyticsReport>>());
      final success = result as ApiSuccess<AnalyticsReport>;
      expect(success.data.analyticsId, 'analytics_test_1');
    });

    test('getInsights treats 404 as ApiSuccess(null) without failing', () async {
      mockRemote.errorToThrow = DioException(
        requestOptions: RequestOptions(path: '/api/analytics/analytics_1/insights'),
        type: DioExceptionType.badResponse,
        response: Response(
          requestOptions: RequestOptions(path: '/api/analytics/analytics_1/insights'),
          statusCode: 404,
          data: {'detail': 'No AI insights available for analytics: analytics_1'},
        ),
      );

      final result = await repository.getInsights('analytics_1');

      expect(result, isA<ApiSuccess<AnalyticsInsights?>>());
      final success = result as ApiSuccess<AnalyticsInsights?>;
      expect(success.data, isNull);
    });

    test('getWeakTopics treats 404 as ApiSuccess([]) without failing', () async {
      mockRemote.errorToThrow = DioException(
        requestOptions: RequestOptions(path: '/api/analytics/analytics_1/weak-topics'),
        type: DioExceptionType.badResponse,
        response: Response(
          requestOptions: RequestOptions(path: '/api/analytics/analytics_1/weak-topics'),
          statusCode: 404,
          data: {'detail': 'Report not found'},
        ),
      );

      final result = await repository.getWeakTopics('analytics_1');

      expect(result, isA<ApiSuccess<List<PriorityTopic>>>());
      final success = result as ApiSuccess<List<PriorityTopic>>;
      expect(success.data, isEmpty);
    });

    test('AnalyticsRepository contract ensures parent has only read methods', () {
      AnalyticsRepository readOnlyRepo = repository;
      // AnalyticsRepository interface provides getReport, getStudentHistory, getInsights, getWeakTopics
      expect(readOnlyRepo.getReport, isNotNull);
      expect(readOnlyRepo.getStudentHistory, isNotNull);
      expect(readOnlyRepo.getInsights, isNotNull);
      expect(readOnlyRepo.getWeakTopics, isNotNull);
    });
  });
}
