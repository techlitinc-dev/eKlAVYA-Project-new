import 'package:dio/dio.dart';
import '../dto/child_home_dtos.dart';
import '../dto/dashboard_habit_dtos.dart';

/// Remote data source contract for child dashboard endpoints (C5, C6, C7 + Phase 10 habit loop).
abstract interface class ChildHomeRemoteDataSource {
  /// C5: GET `/api/diagnostic-test/student/{student_id}`
  Future<List<TestMetadata>> getStudentTests(
    String studentId, {
    String? status,
    int limit = 10,
    int offset = 0,
  });

  /// C6: GET `/api/analytics/student/{student_id}`
  Future<List<AnalyticsReportSummary>> getStudentAnalytics(
    String studentId, {
    int limit = 10,
    int offset = 0,
  });

  /// C7: GET `/api/schedule/student/{student_id}?status_filter=active`
  Future<ScheduleSummary?> getActiveSchedule(
    String studentId, {
    String statusFilter = 'active',
  });

  /// J2-1: GET `/api/hermes/today` — countdown, Concept Wall, chat cap.
  Future<HermesTodayDto> getHermesToday();

  /// J2-5: GET `/api/targets/daily-dose?examId=` — 5-question sprint payload.
  Future<DailyDoseDto> getDailyDose({String examId = 'jee_main'});

  /// J2-5: POST `/api/targets/daily-dose/submit` — server grades and awards points.
  Future<DailyDoseResultDto> submitDailyDose(List<DailyDoseResponseItem> responses);

  /// J2-6: GET `/api/targets/heatmap?month=YYYY-MM`
  Future<MonthlyHeatmapDto> getHeatmap(String month);

  /// J2-7: GET `/api/leaderboard/achievements`
  Future<LeagueStandingsDto> getLeagueStandings();
}

/// Concrete implementation of [ChildHomeRemoteDataSource] using [Dio].
class ChildHomeRemoteDataSourceImpl implements ChildHomeRemoteDataSource {
  const ChildHomeRemoteDataSourceImpl({required Dio dio}) : _dio = dio;

  final Dio _dio;

  @override
  Future<List<TestMetadata>> getStudentTests(
    String studentId, {
    String? status,
    int limit = 10,
    int offset = 0,
  }) async {
    final query = <String, dynamic>{
      'limit': limit,
      'offset': offset,
    };
    if (status != null && status.isNotEmpty) {
      query['status'] = status;
    }

    final response = await _dio.get<dynamic>(
      '/api/diagnostic-test/student/$studentId',
      queryParameters: query,
    );

    if (response.data is List) {
      final list = response.data as List;
      return list
          .whereType<Map<String, dynamic>>()
          .map((item) => TestMetadata.fromJson(item))
          .toList();
    }
    return const [];
  }

  @override
  Future<List<AnalyticsReportSummary>> getStudentAnalytics(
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

    if (response.data is List) {
      final list = response.data as List;
      return list
          .whereType<Map<String, dynamic>>()
          .map((item) => AnalyticsReportSummary.fromJson(item))
          .toList();
    }
    return const [];
  }

  @override
  Future<ScheduleSummary?> getActiveSchedule(
    String studentId, {
    String statusFilter = 'active',
  }) async {
    final response = await _dio.get<dynamic>(
      '/api/schedule/student/$studentId',
      queryParameters: {
        'status_filter': statusFilter,
      },
    );

    if (response.data == null) {
      return null;
    }
    if (response.data is Map<String, dynamic>) {
      return ScheduleSummary.fromJson(response.data as Map<String, dynamic>);
    }
    return null;
  }

  @override
  Future<HermesTodayDto> getHermesToday() async {
    final response = await _dio.get<Map<String, dynamic>>('/api/hermes/today');
    return HermesTodayDto.fromJson(response.data ?? const {});
  }

  @override
  Future<DailyDoseDto> getDailyDose({String examId = 'jee_main'}) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/api/targets/daily-dose',
      queryParameters: {'examId': examId},
    );
    return DailyDoseDto.fromJson(response.data ?? const {});
  }

  @override
  Future<DailyDoseResultDto> submitDailyDose(
    List<DailyDoseResponseItem> responses,
  ) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/api/targets/daily-dose/submit',
      data: {'responses': responses.map((r) => r.toJson()).toList()},
    );
    return DailyDoseResultDto.fromJson(response.data ?? const {});
  }

  @override
  Future<MonthlyHeatmapDto> getHeatmap(String month) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/api/targets/heatmap',
      queryParameters: {'month': month},
    );
    return MonthlyHeatmapDto.fromJson(response.data ?? const {});
  }

  @override
  Future<LeagueStandingsDto> getLeagueStandings() async {
    final response =
        await _dio.get<Map<String, dynamic>>('/api/leaderboard/achievements');
    return LeagueStandingsDto.fromJson(response.data ?? const {});
  }
}
