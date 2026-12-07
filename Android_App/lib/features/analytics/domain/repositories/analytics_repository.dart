import '../../../../core/network/api_result.dart';
import '../../data/dto/analytics_dtos.dart';

/// Read-only repository interface for analytics reports, insights, and history (Phase 10 §2).
/// Both Child and Parent viewers consume this interface.
abstract interface class AnalyticsRepository {
  /// Fetches a bare [AnalyticsReport] by [analyticsId].
  Future<ApiResult<AnalyticsReport>> getReport(String analyticsId);

  /// Retrieves a student's analytics history ordered by generated_at desc.
  Future<ApiResult<List<AnalyticsReport>>> getStudentHistory(
    String studentId, {
    int limit = 10,
    int offset = 0,
  });

  /// Retrieves optional AI insights for [analyticsId].
  /// 404 is treated as absent insights (returns `ApiSuccess(null)`) per text.md §1.5.
  Future<ApiResult<AnalyticsInsights?>> getInsights(String analyticsId);

  /// Retrieves HIGH-priority weak topics for [analyticsId].
  Future<ApiResult<List<PriorityTopic>>> getWeakTopics(String analyticsId);
}

/// Child-specific repository extending [AnalyticsRepository] with analysis generation trigger (§2).
/// Parents NEVER have access to trigger analysis.
abstract interface class ChildAnalyticsRepository implements AnalyticsRepository {
  /// Triggers AI analytics generation for a submitted test attempt using real Phase 09 answers.
  Future<ApiResult<AnalyticsResponse>> triggerAnalysis({
    required String testId,
    required String studentId,
    required Map<String, String> answers,
    bool includeAiInsights = true,
    bool useCache = true,
  });
}
