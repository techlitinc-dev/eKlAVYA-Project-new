import 'package:flutter_test/flutter_test.dart';
import 'package:eklavya_app/core/network/api_error.dart';
import 'package:eklavya_app/core/network/api_result.dart';
import 'package:eklavya_app/features/analytics/data/dto/analytics_dtos.dart';
import 'package:eklavya_app/features/analytics/domain/repositories/analytics_repository.dart';
import 'package:eklavya_app/features/schedule/data/dto/schedule_dtos.dart';
import 'package:eklavya_app/features/schedule/domain/models/schedule_models.dart';
import 'package:eklavya_app/features/schedule/domain/repositories/schedule_repository.dart';
import 'package:eklavya_app/features/schedule/presentation/controllers/schedule_generate_controller.dart';

class FakeAnalyticsRepository implements AnalyticsRepository {
  List<AnalyticsReport> history = [];
  ApiError? historyError;

  @override
  Future<ApiResult<AnalyticsReport>> getReport(String analyticsId) async {
    throw UnimplementedError();
  }

  @override
  Future<ApiResult<List<AnalyticsReport>>> getStudentHistory(String studentId, {int limit = 10, int offset = 0}) async {
    if (historyError != null) return ApiFailure(historyError!);
    return ApiSuccess(history);
  }

  @override
  Future<ApiResult<AnalyticsInsights>> getInsights(String analyticsId) async {
    throw UnimplementedError();
  }

  @override
  Future<ApiResult<List<PriorityTopic>>> getWeakTopics(String analyticsId) async {
    throw UnimplementedError();
  }
}

class FakeParentScheduleRepository implements ParentScheduleRepository {
  Schedule? activeSchedule;
  Schedule? generateResult;
  ApiError? generateError;
  int generateCallCount = 0;
  ScheduleRequest? lastGenerateRequest;

  @override
  Future<ApiResult<Schedule>> generateSchedule(ScheduleRequest request) async {
    generateCallCount++;
    lastGenerateRequest = request;
    if (generateError != null) return ApiFailure(generateError!);
    return ApiSuccess(generateResult ?? const Schedule(
      scheduleId: 'sched_gen_1',
      studentId: 'child_1',
      analyticsId: 'analytics_1',
      examType: 'JEE_MAIN',
      examDate: '2027-04-15',
      generatedDate: '2026-11-17T12:00:00Z',
      totalDays: 100,
      dailyStudyHours: 4.0,
    ));
  }

  @override
  Future<ApiResult<Schedule?>> getActiveSchedule(String studentId) async {
    return ApiSuccess(activeSchedule);
  }

  @override
  Future<ApiResult<Schedule>> regenerateSchedule(
    String scheduleId,
    int currentDay, {
    String? reason,
  }) async {
    throw UnimplementedError();
  }

  @override
  Future<ApiResult<Schedule>> updateSchedule(String scheduleId, Map<String, dynamic> updates) async {
    throw UnimplementedError();
  }

  @override
  Future<ApiResult<Schedule>> getSchedule(String scheduleId) async {
    throw UnimplementedError();
  }

  @override
  Future<ApiResult<List<Schedule>>> getStudentHistory(String studentId, {int limit = 10}) async {
    throw UnimplementedError();
  }

  @override
  Future<ApiResult<ProgressSummary>> getProgressSummary(String scheduleId) async {
    throw UnimplementedError();
  }

  @override
  Future<ApiResult<List<TodayTopicItem>>> getTodayEnrichment(String scheduleId) async {
    throw UnimplementedError();
  }

  @override
  Future<ApiResult<ScheduleGenerationStatus>> getGenerationStatus(
    String scheduleOrJobId,
  ) async {
    throw UnimplementedError();
  }

  @override
  Future<ApiResult<TopicMaterialBundle>> resolveStudyMaterials({
    required String examType,
    required String subject,
    required String topic,
    List<String> subtopics = const [],
    String? studentId,
  }) async {
    throw UnimplementedError();
  }

  @override
  Future<ApiResult<List<DueRevisionItem>>> getDueRevisions(String studentId) async {
    return const ApiSuccess<List<DueRevisionItem>>(<DueRevisionItem>[]);
  }

  @override
  Future<Schedule?> getCachedSchedule(String studentId) async => null;

  @override
  Future<void> cacheSchedule(String studentId, Schedule schedule) async {}

  @override
  Future<void> clearCachedSchedule(String studentId) async {}
}

void main() {
  late FakeParentScheduleRepository fakeParentRepo;
  late FakeAnalyticsRepository fakeAnalyticsRepo;
  late ScheduleGenerateController controller;

  const sampleReport = AnalyticsReport(
    analyticsId: 'analytics_123',
    overview: AnalyticsOverview(
      testId: 'test_123',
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
    ),
  );

  setUp(() {
    fakeParentRepo = FakeParentScheduleRepository();
    fakeAnalyticsRepo = FakeAnalyticsRepository();
    fakeAnalyticsRepo.history = [sampleReport];
    controller = ScheduleGenerateController(
      parentScheduleRepository: fakeParentRepo,
      analyticsRepository: fakeAnalyticsRepo,
      childId: 'child_1',
    );
  });

  group('ScheduleGenerateController Tests', () {
    test('initial state loads prefetch data and sets selectedAnalytics', () async {
      await Future<void>.delayed(Duration.zero); // await async constructor call

      expect(controller.state.isLoadingPrefetch, isFalse);
      expect(controller.state.analyticsList.length, 1);
      expect(controller.state.selectedAnalytics?.analyticsId, 'analytics_123');
      expect(controller.state.dailyStudyHours, 4.0);
      expect(controller.state.isDerivationNoted, isFalse);
    });

    test('JEE_COMBO derives note for exam_type mapping to JEE_MAIN', () async {
      const comboReport = AnalyticsReport(
        analyticsId: 'analytics_combo',
        overview: AnalyticsOverview(
          testId: 'test_combo',
          studentId: 'child_1',
          examType: 'JEE_COMBO',
          totalScore: 200,
          maxScore: 300,
          percentage: 66.0,
          accuracy: 80.0,
          totalQuestions: 75,
          attempted: 60,
          correct: 48,
          incorrect: 12,
          unattempted: 15,
        ),
      );

      controller.selectAnalytics(comboReport);
      expect(controller.state.selectedAnalytics?.analyticsId, 'analytics_combo');
      expect(controller.state.isDerivationNoted, isTrue);
    });

    test('daily study hours stepper increments and decrements within 2.0-8.0 bounds', () {
      expect(controller.state.dailyStudyHours, 4.0);

      controller.incrementHours();
      expect(controller.state.dailyStudyHours, 4.5);

      for (int i = 0; i < 15; i++) {
        controller.incrementHours();
      }
      expect(controller.state.dailyStudyHours, 8.0); // max bound

      for (int i = 0; i < 20; i++) {
        controller.decrementHours();
      }
      expect(controller.state.dailyStudyHours, 2.0); // min bound
    });

    test('submitForm validates future exam date and non-null analytics', () async {
      await Future<void>.delayed(Duration.zero);
      controller.setExamDate(DateTime.now().subtract(const Duration(days: 1))); // past date

      await controller.submitForm();
      expect(controller.state.fieldErrors.containsKey('exam_date'), isTrue);
      expect(controller.state.fieldErrors['exam_date'], 'Exam date must be in the future');
      expect(fakeParentRepo.generateCallCount, 0);
    });

    test('duplicate pre-check halts and prompts dialog when active plan exists', () async {
      await Future<void>.delayed(Duration.zero);
      fakeParentRepo.activeSchedule = const Schedule(
        scheduleId: 'existing_active_sched',
        studentId: 'child_1',
        analyticsId: 'analytics_123',
        examType: 'JEE_MAIN',
        examDate: '2027-04-15',
        generatedDate: '2026-11-17T12:00:00Z',
        totalDays: 90,
        dailyStudyHours: 4.0,
      );

      controller.setExamDate(DateTime.now().add(const Duration(days: 90)));
      await controller.submitForm();

      expect(controller.state.showExistingScheduleDialog, isTrue);
      expect(controller.state.existingSchedule?.scheduleId, 'existing_active_sched');
      expect(fakeParentRepo.generateCallCount, 0); // No second schedule generated

      // Bypass check triggers generation
      await controller.submitForm(bypassExistingCheck: true);
      expect(fakeParentRepo.generateCallCount, 1);
      expect(controller.state.generatedSchedule, isNotNull);
    });

    test('gap #6 404 response sets isBackendUnavailable without local plan', () async {
      await Future<void>.delayed(Duration.zero);
      fakeParentRepo.generateError = const ApiError(
        code: 'NOT_FOUND',
        message: 'Analytics not found: analytics_123',
        httpStatus: 404,
        type: ApiErrorType.server,
      );

      controller.setExamDate(DateTime.now().add(const Duration(days: 60)));
      await controller.submitForm();

      expect(controller.state.isGenerating, isFalse);
      expect(controller.state.isBackendUnavailable, isTrue);
      expect(controller.state.generationError, contains('Analytics not found'));
      expect(controller.state.generatedSchedule, isNull);
    });

    test('422 validation response sets fieldErrors', () async {
      await Future<void>.delayed(Duration.zero);
      fakeParentRepo.generateError = const ApiError(
        code: 'VALIDATION_ERROR',
        message: 'Invalid daily study hours',
        httpStatus: 422,
        type: ApiErrorType.validation,
        details: {'daily_study_hours': 'Value must be <= 8.0'},
      );

      controller.setExamDate(DateTime.now().add(const Duration(days: 60)));
      await controller.submitForm();

      expect(controller.state.isGenerating, isFalse);
      expect(controller.state.fieldErrors['daily_study_hours'], 'Value must be <= 8.0');
    });

    test('single in-flight request guard prevents concurrent generation', () async {
      await Future<void>.delayed(Duration.zero);
      controller.setExamDate(DateTime.now().add(const Duration(days: 60)));

      // Call submitForm twice concurrently
      final f1 = controller.submitForm();
      final f2 = controller.submitForm();
      await Future.wait([f1, f2]);

      expect(fakeParentRepo.generateCallCount, 1);
    });
  });
}
