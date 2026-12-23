import 'package:dio/dio.dart';
import '../../../child/data/dto/child_home_dtos.dart';
import '../../../child/data/dto/dashboard_habit_dtos.dart';

/// Remote data source contract for the Phase 06 Student Dashboard (`features/dashboard`).
abstract interface class ChildDashboardRemoteDataSource {
  /// `GET /api/hermes/today`
  Future<HermesTodayDto> getHermesToday();

  /// `GET /api/diagnostic-test/assigned?student_id=<id>` (with 404 fallback
  /// to `/api/diagnostic-test/student/<id>`).
  Future<List<TestMetadata>> getAssignedTests(String studentId);

  /// `GET /api/targets/heatmap?month=YYYY-MM`
  Future<MonthlyHeatmapDto> getHeatmapMonth(String month);

  /// `GET /api/leaderboard/achievements`
  Future<LeagueStandingsDto> getLeagueStandings();

  /// `GET /api/targets/daily-dose?examId=<id>`
  Future<DailyDoseDto> getDailyDose({String examId = 'jee_main'});

  /// `POST /api/targets/daily-dose/submit`
  Future<DailyDoseResultDto> submitDailyDose(
    List<DailyDoseResponseItem> responses,
  );
}

/// Concrete [Dio]-backed data source for Student Dashboard parallel fetches.
class ChildDashboardRemoteDataSourceImpl
    implements ChildDashboardRemoteDataSource {
  const ChildDashboardRemoteDataSourceImpl({required Dio dio}) : _dio = dio;

  final Dio _dio;

  @override
  Future<HermesTodayDto> getHermesToday() async {
    final response =
        await _dio.get<Map<String, dynamic>>('/api/hermes/today');
    return HermesTodayDto.fromJson(response.data ?? const <String, dynamic>{});
  }

  @override
  Future<List<TestMetadata>> getAssignedTests(String studentId) async {
    try {
      final response = await _dio.get<dynamic>(
        '/api/diagnostic-test/assigned',
        queryParameters: {'student_id': studentId},
      );
      return _decodeTestList(response.data, fallbackStudentId: studentId);
    } on DioException catch (e) {
      if (e.response?.statusCode == 404 || e.response?.statusCode == 501) {
        final fallback = await _dio.get<dynamic>(
          '/api/diagnostic-test/student/$studentId',
        );
        return _decodeTestList(fallback.data, fallbackStudentId: studentId);
      }
      rethrow;
    }
  }

  List<TestMetadata> _decodeTestList(
    dynamic data, {
    required String fallbackStudentId,
  }) {
    List<TestMetadata> parseList(List<dynamic> items) => items
        .whereType<Map<String, dynamic>>()
        .map(
          (item) => TestMetadata.fromJson({
            'student_id': fallbackStudentId,
            ...item,
          }),
        )
        .toList();

    if (data is List) {
      return parseList(data);
    }
    if (data is Map<String, dynamic>) {
      final raw = data['tests'] ?? data['assigned'] ?? data['data'];
      if (raw is List) {
        return parseList(raw);
      }
    }
    return const <TestMetadata>[];
  }

  @override
  Future<MonthlyHeatmapDto> getHeatmapMonth(String month) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/api/targets/heatmap',
      queryParameters: {'month': month},
    );
    return MonthlyHeatmapDto.fromJson(
      response.data ?? <String, dynamic>{'month': month},
    );
  }

  @override
  Future<LeagueStandingsDto> getLeagueStandings() async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/api/leaderboard/achievements',
    );
    return LeagueStandingsDto.fromJson(
      response.data ?? const <String, dynamic>{},
    );
  }

  @override
  Future<DailyDoseDto> getDailyDose({String examId = 'jee_main'}) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/api/targets/daily-dose',
      queryParameters: {'examId': examId},
    );
    return DailyDoseDto.fromJson(response.data ?? const <String, dynamic>{});
  }

  @override
  Future<DailyDoseResultDto> submitDailyDose(
    List<DailyDoseResponseItem> responses,
  ) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/api/targets/daily-dose/submit',
      data: {
        'responses': responses.map((r) => r.toJson()).toList(),
      },
    );
    return DailyDoseResultDto.fromJson(
      response.data ?? const <String, dynamic>{},
    );
  }
}
