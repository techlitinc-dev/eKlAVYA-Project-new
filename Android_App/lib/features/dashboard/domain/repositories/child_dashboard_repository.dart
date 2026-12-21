import '../../../../core/network/api_result.dart';
import '../../../child/data/dto/child_home_dtos.dart';
import '../../../child/data/dto/dashboard_habit_dtos.dart';

/// Aggregated initial payload for [ChildDashboardController], with independent
/// per-section [ApiResult]s so one endpoint failure never blanks other sections.
class ChildDashboardBundle {
  const ChildDashboardBundle({
    required this.today,
    required this.assignedTests,
    required this.heatmapMonths,
    required this.league,
    required this.dailyDose,
  });

  final ApiResult<HermesTodayDto> today;
  final ApiResult<List<TestMetadata>> assignedTests;
  final ApiResult<List<MonthlyHeatmapDto>> heatmapMonths;
  final ApiResult<LeagueStandingsDto> league;
  final ApiResult<DailyDoseDto> dailyDose;
}

/// Domain repository contract for Student Dashboard sections.
abstract interface class ChildDashboardRepository {
  Future<ChildDashboardBundle> loadDashboard({
    required String studentId,
    required List<String> months,
    String examId = 'jee_main',
  });

  Future<ApiResult<HermesTodayDto>> getHermesToday();

  Future<ApiResult<List<TestMetadata>>> getAssignedTests(String studentId);

  Future<ApiResult<List<MonthlyHeatmapDto>>> getHeatmapMonths(
    List<String> months,
  );

  Future<ApiResult<LeagueStandingsDto>> getLeagueStandings();

  Future<ApiResult<DailyDoseDto>> getDailyDose({String examId = 'jee_main'});

  Future<ApiResult<DailyDoseResultDto>> submitDailyDose(
    List<DailyDoseResponseItem> responses,
  );
}
