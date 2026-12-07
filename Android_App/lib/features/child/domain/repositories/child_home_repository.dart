import '../../../../core/network/api_result.dart';
import '../../data/dto/child_home_dtos.dart';
import '../../data/dto/dashboard_habit_dtos.dart';

/// Domain repository contract for child dashboard endpoints (C5, C6, C7 + Phase 10 habit loop).
abstract interface class ChildHomeRepository {
  /// C5: Fetches diagnostic test list for the student.
  Future<ApiResult<List<TestMetadata>>> getStudentTests(
    String studentId, {
    String? status,
    int limit = 10,
    int offset = 0,
  });

  /// C6: Fetches student analytics reports list (used for report readiness).
  Future<ApiResult<List<AnalyticsReportSummary>>> getStudentAnalytics(
    String studentId, {
    int limit = 10,
    int offset = 0,
  });

  /// C7: Fetches active study schedule for the student (or null if none).
  Future<ApiResult<ScheduleSummary?>> getActiveSchedule(
    String studentId, {
    String statusFilter = 'active',
  });

  /// J2-1: Today summary — exam countdown, Concept Wall, chat cap, streak, XP.
  Future<ApiResult<HermesTodayDto>> getHermesToday();

  /// J2-5: Daily Dose 5-question sprint payload.
  Future<ApiResult<DailyDoseDto>> getDailyDose({String examId = 'jee_main'});

  /// J2-5: Submits the sprint; the server grades and returns points earned.
  Future<ApiResult<DailyDoseResultDto>> submitDailyDose(
    List<DailyDoseResponseItem> responses,
  );

  /// J2-6: Monthly activity heatmap.
  Future<ApiResult<MonthlyHeatmapDto>> getHeatmap(String month);

  /// J2-7: Weekly league standings.
  Future<ApiResult<LeagueStandingsDto>> getLeagueStandings();
}
