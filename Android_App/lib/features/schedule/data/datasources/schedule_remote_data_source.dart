import 'package:dio/dio.dart';

import '../dto/schedule_dtos.dart';

/// Contract for real schedule network operations (Phase 11 text.md §2).
abstract interface class ScheduleRemoteDataSource {
  /// POST `/api/schedule/generate` -> 201 `Schedule` (synchronous pipeline, 60s timeout).
  Future<Schedule> generateSchedule(ScheduleRequest request, {String? authToken});

  /// GET `/api/schedule/{schedule_id}` -> 200 `Schedule`.
  Future<Schedule> getSchedule(String scheduleId, {String? authToken});

  /// GET `/api/schedule/student/{student_id}?status_filter=active` -> 200 `Schedule | null`.
  Future<Schedule?> getActiveSchedule(
    String studentId, {
    String statusFilter = 'active',
    String? authToken,
  });

  /// GET `/api/schedule/student/{student_id}/history?limit=10` -> 200 `List<Schedule>`.
  Future<List<Schedule>> getStudentHistory(
    String studentId, {
    int limit = 10,
    String? authToken,
  });

  /// POST `/api/schedule/{schedule_id}/regenerate` -> 200 `Schedule` (60s timeout).
  Future<Schedule> regenerateSchedule(
    String scheduleId,
    RegenerateRequest request, {
    String? authToken,
  });

  /// PUT `/api/schedule/{schedule_id}` -> 200 `Schedule`.
  Future<Schedule> updateSchedule(
    String scheduleId,
    UpdateScheduleRequest request, {
    String? authToken,
  });

  /// POST `/api/schedule/progress/update` -> 200 `ProgressUpdate`.
  Future<ProgressUpdate> updateProgress(ProgressUpdate request, {String? authToken});

  /// GET `/api/schedule/progress/{schedule_id}` -> 200 `ProgressSummary`.
  Future<ProgressSummary> getProgressSummary(String scheduleId, {String? authToken});

  /// GET `/api/schedule/progress/today?schedule_id=` -> 200 `List<TodayTopicItem>`.
  Future<List<TodayTopicItem>> getTodayEnrichment(String scheduleId, {String? authToken});
}

/// Concrete Dio implementation of [ScheduleRemoteDataSource].
class ScheduleRemoteDataSourceImpl implements ScheduleRemoteDataSource {
  const ScheduleRemoteDataSourceImpl({required Dio dio}) : _dio = dio;

  final Dio _dio;

  Options _buildOptions({String? authToken, Duration? timeout}) {
    final headers = <String, dynamic>{};
    if (authToken != null && authToken.isNotEmpty) {
      headers['Authorization'] = 'Bearer $authToken';
    }
    return Options(
      headers: headers.isNotEmpty ? headers : null,
      sendTimeout: timeout,
      receiveTimeout: timeout,
    );
  }

  @override
  Future<Schedule> generateSchedule(ScheduleRequest request, {String? authToken}) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/api/schedule/generate',
      data: request.toJson(),
      options: _buildOptions(
        authToken: authToken,
        timeout: const Duration(seconds: 60),
      ),
    );
    final data = response.data;
    if (data == null) {
      throw const FormatException('Empty generate response payload from server.');
    }
    return Schedule.fromJson(Map<String, dynamic>.from(data));
  }

  @override
  Future<Schedule> getSchedule(String scheduleId, {String? authToken}) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/api/schedule/$scheduleId',
      options: _buildOptions(authToken: authToken),
    );
    final data = response.data;
    if (data == null) {
      throw const FormatException('Empty schedule payload from server.');
    }
    return Schedule.fromJson(Map<String, dynamic>.from(data));
  }

  @override
  Future<Schedule?> getActiveSchedule(
    String studentId, {
    String statusFilter = 'active',
    String? authToken,
  }) async {
    final response = await _dio.get<dynamic>(
      '/api/schedule/student/$studentId',
      queryParameters: {'status_filter': statusFilter},
      options: _buildOptions(authToken: authToken),
    );
    final data = response.data;
    if (data == null) {
      return null;
    }
    if (data is Map<String, dynamic>) {
      return Schedule.fromJson(data);
    }
    if (data is Map) {
      return Schedule.fromJson(Map<String, dynamic>.from(data));
    }
    return null;
  }

  @override
  Future<List<Schedule>> getStudentHistory(
    String studentId, {
    int limit = 10,
    String? authToken,
  }) async {
    final response = await _dio.get<List<dynamic>>(
      '/api/schedule/student/$studentId/history',
      queryParameters: {'limit': limit},
      options: _buildOptions(authToken: authToken),
    );
    final list = response.data;
    if (list == null) return const [];
    return list
        .whereType<Map>()
        .map((e) => Schedule.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  @override
  Future<Schedule> regenerateSchedule(
    String scheduleId,
    RegenerateRequest request, {
    String? authToken,
  }) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/api/schedule/$scheduleId/regenerate',
      data: request.toJson(),
      options: _buildOptions(
        authToken: authToken,
        timeout: const Duration(seconds: 60),
      ),
    );
    final data = response.data;
    if (data == null) {
      throw const FormatException('Empty regenerate payload from server.');
    }
    return Schedule.fromJson(Map<String, dynamic>.from(data));
  }

  @override
  Future<Schedule> updateSchedule(
    String scheduleId,
    UpdateScheduleRequest request, {
    String? authToken,
  }) async {
    final response = await _dio.put<Map<String, dynamic>>(
      '/api/schedule/$scheduleId',
      data: request.toJson(),
      options: _buildOptions(authToken: authToken),
    );
    final data = response.data;
    if (data == null) {
      throw const FormatException('Empty update schedule payload from server.');
    }
    return Schedule.fromJson(Map<String, dynamic>.from(data));
  }

  @override
  Future<ProgressUpdate> updateProgress(ProgressUpdate request, {String? authToken}) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/api/schedule/progress/update',
      data: request.toJson(),
      options: _buildOptions(authToken: authToken),
    );
    final data = response.data;
    if (data == null) {
      throw const FormatException('Empty progress update payload from server.');
    }
    return ProgressUpdate.fromJson(Map<String, dynamic>.from(data));
  }

  @override
  Future<ProgressSummary> getProgressSummary(String scheduleId, {String? authToken}) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/api/schedule/progress/$scheduleId',
      options: _buildOptions(authToken: authToken),
    );
    final data = response.data;
    if (data == null) {
      throw const FormatException('Empty progress summary payload from server.');
    }
    return ProgressSummary.fromJson(Map<String, dynamic>.from(data));
  }

  @override
  Future<List<TodayTopicItem>> getTodayEnrichment(String scheduleId, {String? authToken}) async {
    final response = await _dio.get<List<dynamic>>(
      '/api/schedule/progress/today',
      queryParameters: {'schedule_id': scheduleId},
      options: _buildOptions(authToken: authToken),
    );
    final list = response.data;
    if (list == null) return const [];
    return list
        .whereType<Map>()
        .map((e) => TodayTopicItem.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }
}
