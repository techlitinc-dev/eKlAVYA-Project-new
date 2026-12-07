import 'package:dio/dio.dart';

import '../dto/analytics_dtos.dart';

/// Contract for live analytics endpoints (Phase 10 text.md §1).
abstract interface class AnalyticsRemoteDataSource {
  /// Triggers analysis generation for a completed test attempt.
  Future<AnalyticsResponse> generateAnalytics(AnalyticsRequest request);

  /// Polls / retrieves a bare [AnalyticsReport] by [analyticsId].
  Future<AnalyticsReport> getReport(String analyticsId);

  /// Retrieves student's analytics history ordered by generated_at desc.
  Future<List<AnalyticsReport>> getStudentHistory(
    String studentId, {
    int limit = 10,
    int offset = 0,
  });

  /// Retrieves optional qualitative AI insights for [analyticsId].
  Future<AnalyticsInsights> getInsights(String analyticsId);

  /// Retrieves HIGH-priority weak topics for [analyticsId].
  Future<List<PriorityTopic>> getWeakTopics(String analyticsId);
}

/// Concrete Dio implementation for analytics endpoints.
class AnalyticsRemoteDataSourceImpl implements AnalyticsRemoteDataSource {
  const AnalyticsRemoteDataSourceImpl({required Dio dio}) : _dio = dio;

  final Dio _dio;

  @override
  Future<AnalyticsResponse> generateAnalytics(AnalyticsRequest request) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/api/analytics/generate',
      data: request.toJson(),
    );
    final data = response.data;
    if (data == null) {
      throw const FormatException('Empty generate response payload from server.');
    }
    return AnalyticsResponse.fromJson(Map<String, dynamic>.from(data));
  }

  @override
  Future<AnalyticsReport> getReport(String analyticsId) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/api/analytics/$analyticsId',
    );
    final data = response.data;
    if (data == null) {
      throw const FormatException('Empty report payload from server.');
    }
    return AnalyticsReport.fromJson(Map<String, dynamic>.from(data));
  }

  @override
  Future<List<AnalyticsReport>> getStudentHistory(
    String studentId, {
    int limit = 10,
    int offset = 0,
  }) async {
    final response = await _dio.get<dynamic>(
      '/api/analytics/student/$studentId',
      queryParameters: {
        'limit': limit,
        'offset': offset,
      },
    );
    final data = response.data;
    if (data is! List) return const [];
    return data
        .whereType<Map>()
        .map((e) => AnalyticsReport.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  @override
  Future<AnalyticsInsights> getInsights(String analyticsId) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/api/analytics/$analyticsId/insights',
    );
    final data = response.data;
    if (data == null) {
      throw const FormatException('Empty insights payload from server.');
    }
    return AnalyticsInsights.fromJson(Map<String, dynamic>.from(data));
  }

  @override
  Future<List<PriorityTopic>> getWeakTopics(String analyticsId) async {
    final response = await _dio.get<dynamic>(
      '/api/analytics/$analyticsId/weak-topics',
    );
    final data = response.data;
    if (data is! List) return const [];
    return data
        .whereType<Map>()
        .map((e) => PriorityTopic.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }
}
