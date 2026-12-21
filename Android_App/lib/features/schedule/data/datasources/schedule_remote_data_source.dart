import 'package:dio/dio.dart';

import '../../domain/models/schedule_models.dart';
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

  /// Async status check (`GET /api/schedule/{schedule_id}` or `/api/schedule/status/{id}`).
  Future<ScheduleGenerationStatus> getGenerationStatus(
    String scheduleOrJobId, {
    String? authToken,
  });

  /// GET `/api/study-materials/resolve` -> `TopicMaterialBundle`.
  Future<TopicMaterialBundle> resolveStudyMaterials({
    required String examType,
    required String subject,
    required String topic,
    List<String> subtopics = const [],
    String? studentId,
    String? authToken,
  });

  /// POST `/api/study-materials/progress` -> track `view`, `complete`, `uncomplete`.
  Future<void> trackStudyMaterialProgress({
    required String studentId,
    required String materialId,
    required String action,
    int timeSpentMin = 0,
    String? authToken,
  });

  /// POST `/api/study-materials/practice/{set_id}/submit` -> `MaterialPracticeGrade`.
  Future<MaterialPracticeGrade> submitStudyMaterialPractice({
    required String setId,
    required Map<String, String> answers,
    String? authToken,
  });

  /// GET `/api/student/revision/due?student_id=` -> `List<DueRevisionItem>`.
  Future<List<DueRevisionItem>> getDueRevisions(
    String studentId, {
    String? authToken,
  });

  /// POST `/api/student/revision/mark-complete/{topic_id}?student_id=`.
  Future<void> markRevisionComplete({
    required String studentId,
    required String topicId,
    String? authToken,
  });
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

  @override
  Future<ScheduleGenerationStatus> getGenerationStatus(
    String scheduleOrJobId, {
    String? authToken,
  }) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/api/schedule/$scheduleOrJobId',
      options: _buildOptions(authToken: authToken),
    );
    final data = response.data;
    if (data == null) {
      return const ScheduleGenerationStatus(status: 'pending');
    }
    return ScheduleGenerationStatus.fromJson(Map<String, dynamic>.from(data));
  }

  @override
  Future<TopicMaterialBundle> resolveStudyMaterials({
    required String examType,
    required String subject,
    required String topic,
    List<String> subtopics = const [],
    String? studentId,
    String? authToken,
  }) async {
    final queryParams = <String, dynamic>{
      'exam_type': examType,
      'subject': subject,
      'topic': topic,
      if (subtopics.isNotEmpty) 'subtopics': subtopics,
      if (studentId != null && studentId.isNotEmpty) 'student_id': studentId,
    };
    final response = await _dio.get<Map<String, dynamic>>(
      '/api/study-materials/resolve',
      queryParameters: queryParams,
      options: _buildOptions(authToken: authToken),
    );
    final data = response.data;
    if (data == null) {
      throw const FormatException('Empty study materials payload from server.');
    }
    return TopicMaterialBundle.fromJson(Map<String, dynamic>.from(data));
  }

  @override
  Future<void> trackStudyMaterialProgress({
    required String studentId,
    required String materialId,
    required String action,
    int timeSpentMin = 0,
    String? authToken,
  }) async {
    await _dio.post<Map<String, dynamic>>(
      '/api/study-materials/progress',
      data: <String, dynamic>{
        'student_id': studentId,
        'material_id': materialId,
        'action': action,
        'time_spent_min': timeSpentMin,
      },
      options: _buildOptions(authToken: authToken),
    );
  }

  @override
  Future<MaterialPracticeGrade> submitStudyMaterialPractice({
    required String setId,
    required Map<String, String> answers,
    String? authToken,
  }) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/api/study-materials/practice/$setId/submit',
      data: <String, dynamic>{'answers': answers},
      options: _buildOptions(authToken: authToken),
    );
    final data = response.data;
    if (data == null) {
      throw const FormatException('Empty practice grade payload from server.');
    }
    return MaterialPracticeGrade.fromJson(Map<String, dynamic>.from(data));
  }

  @override
  Future<List<DueRevisionItem>> getDueRevisions(
    String studentId, {
    String? authToken,
  }) async {
    final response = await _dio.get<dynamic>(
      '/api/student/revision/due',
      queryParameters: <String, dynamic>{'student_id': studentId},
      options: _buildOptions(authToken: authToken),
    );
    final data = response.data;
    final list = data is List
        ? data
        : (data is Map && data['items'] is List ? data['items'] as List : const []);
    return list
        .whereType<Map>()
        .map((e) => DueRevisionItem.fromJson(Map<String, dynamic>.from(e)))
        .toList(growable: false);
  }

  @override
  Future<void> markRevisionComplete({
    required String studentId,
    required String topicId,
    String? authToken,
  }) async {
    await _dio.post<dynamic>(
      '/api/student/revision/mark-complete/$topicId',
      queryParameters: <String, dynamic>{'student_id': studentId},
      options: _buildOptions(authToken: authToken),
    );
  }
}
