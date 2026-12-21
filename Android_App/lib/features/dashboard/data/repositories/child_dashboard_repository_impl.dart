import 'package:dio/dio.dart';
import '../../../../core/network/api_error.dart';
import '../../../../core/network/api_error_mapper.dart';
import '../../../../core/network/api_result.dart';
import '../../../child/data/dto/child_home_dtos.dart';
import '../../../child/data/dto/dashboard_habit_dtos.dart';
import '../../domain/repositories/child_dashboard_repository.dart';
import '../datasources/child_dashboard_remote_data_source.dart';

/// Concrete [ChildDashboardRepository] executing parallel `Future.wait` fetches
/// with per-section error isolation (`GAP-043`).
class ChildDashboardRepositoryImpl implements ChildDashboardRepository {
  const ChildDashboardRepositoryImpl({
    required ChildDashboardRemoteDataSource remoteDataSource,
  }) : _remote = remoteDataSource;

  final ChildDashboardRemoteDataSource _remote;

  Future<ApiResult<T>> _guard<T>(Future<T> Function() run) async {
    try {
      return ApiSuccess<T>(await run());
    } on DioException catch (e) {
      return ApiFailure<T>(ApiErrorMapper.mapDioException(e));
    } catch (e) {
      return ApiFailure<T>(
        ApiError(
          code: 'UNKNOWN_ERROR',
          message: e.toString(),
          type: ApiErrorType.unknown,
        ),
      );
    }
  }

  @override
  Future<ChildDashboardBundle> loadDashboard({
    required String studentId,
    required List<String> months,
    String examId = 'jee_main',
  }) async {
    final results = await Future.wait<dynamic>([
      getHermesToday(),
      getAssignedTests(studentId),
      getHeatmapMonths(months),
      getLeagueStandings(),
      getDailyDose(examId: examId),
    ]);

    return ChildDashboardBundle(
      today: results[0] as ApiResult<HermesTodayDto>,
      assignedTests: results[1] as ApiResult<List<TestMetadata>>,
      heatmapMonths: results[2] as ApiResult<List<MonthlyHeatmapDto>>,
      league: results[3] as ApiResult<LeagueStandingsDto>,
      dailyDose: results[4] as ApiResult<DailyDoseDto>,
    );
  }

  @override
  Future<ApiResult<HermesTodayDto>> getHermesToday() =>
      _guard(_remote.getHermesToday);

  @override
  Future<ApiResult<List<TestMetadata>>> getAssignedTests(String studentId) =>
      _guard(() => _remote.getAssignedTests(studentId));

  @override
  Future<ApiResult<List<MonthlyHeatmapDto>>> getHeatmapMonths(
    List<String> months,
  ) =>
      _guard(() => Future.wait(months.map(_remote.getHeatmapMonth)));

  @override
  Future<ApiResult<LeagueStandingsDto>> getLeagueStandings() =>
      _guard(_remote.getLeagueStandings);

  @override
  Future<ApiResult<DailyDoseDto>> getDailyDose({String examId = 'jee_main'}) =>
      _guard(() => _remote.getDailyDose(examId: examId));

  @override
  Future<ApiResult<DailyDoseResultDto>> submitDailyDose(
    List<DailyDoseResponseItem> responses,
  ) =>
      _guard(() => _remote.submitDailyDose(responses));
}
