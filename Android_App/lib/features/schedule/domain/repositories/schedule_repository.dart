import '../../../../core/network/api_result.dart';
import '../../data/dto/schedule_dtos.dart';
import '../models/schedule_models.dart';

/// Base contract for schedule retrieval and caching (Phase 11 text.md §2).
abstract interface class ScheduleRepository {
  /// Fetches a schedule by [scheduleId].
  Future<ApiResult<Schedule>> getSchedule(String scheduleId);

  /// Fetches the active schedule for [studentId], or null if none exists.
  Future<ApiResult<Schedule?>> getActiveSchedule(String studentId);

  /// Fetches schedule history for [studentId].
  Future<ApiResult<List<Schedule>>> getStudentHistory(String studentId, {int limit = 10});

  /// Fetches progress summary metrics for [scheduleId].
  Future<ApiResult<ProgressSummary>> getProgressSummary(String scheduleId);

  /// Fetches optional today enrichment for [scheduleId].
  Future<ApiResult<List<TodayTopicItem>>> getTodayEnrichment(String scheduleId);

  /// Fetches async generation status or schedule snapshot by [scheduleOrJobId].
  Future<ApiResult<ScheduleGenerationStatus>> getGenerationStatus(
    String scheduleOrJobId,
  );

  /// Resolves curated study materials and practice sets for a scheduled topic.
  Future<ApiResult<TopicMaterialBundle>> resolveStudyMaterials({
    required String examType,
    required String subject,
    required String topic,
    List<String> subtopics = const [],
    String? studentId,
  });

  /// Fetches spaced-repetition due revision items for [studentId].
  Future<ApiResult<List<DueRevisionItem>>> getDueRevisions(String studentId);

  /// Retrieves locally cached schedule for [studentId].
  Future<Schedule?> getCachedSchedule(String studentId);

  /// Caches [schedule] locally for offline resilience.
  Future<void> cacheSchedule(String studentId, Schedule schedule);

  /// Clears cached schedule.
  Future<void> clearCachedSchedule(String studentId);
}

/// Parent-scoped schedule repository with generation, regeneration, and update capabilities.
abstract interface class ParentScheduleRepository implements ScheduleRepository {
  /// Generates a personalized study plan using parent credentials.
  Future<ApiResult<Schedule>> generateSchedule(ScheduleRequest request);

  /// Regenerates schedule from [currentDay] onward using parent credentials.
  Future<ApiResult<Schedule>> regenerateSchedule(
    String scheduleId,
    int currentDay, {
    String? reason,
  });

  /// Updates mutable schedule fields (`status`, `daily_study_hours`) using parent credentials.
  Future<ApiResult<Schedule>> updateSchedule(String scheduleId, Map<String, dynamic> updates);
}

/// Child-scoped schedule repository with day progress update capabilities.
abstract interface class ChildScheduleRepository implements ScheduleRepository {
  /// Submits daily study progress using child credentials.
  Future<ApiResult<ProgressUpdate>> updateProgress(ProgressUpdate update);

  /// Records view/completion progress for a study material item.
  Future<ApiResult<void>> trackStudyMaterialProgress({
    required String studentId,
    required String materialId,
    required String action,
    int timeSpentMin = 0,
  });

  /// Submits answers for an inline study-material practice set.
  Future<ApiResult<MaterialPracticeGrade>> submitStudyMaterialPractice({
    required String setId,
    required Map<String, String> answers,
  });

  /// Marks a spaced-repetition due topic complete for [studentId].
  Future<ApiResult<void>> markRevisionComplete({
    required String studentId,
    required String topicId,
  });
}
