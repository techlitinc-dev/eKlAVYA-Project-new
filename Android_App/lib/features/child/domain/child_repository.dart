import '../../../core/network/api_result.dart';

/// Domain contract for child dashboard, tests, and schedule.
/// Concrete implementation in Phases 07-11 calls documented backend endpoints.
abstract interface class ChildRepository {
  Future<ApiResult<void>> getDashboard();
  Future<ApiResult<void>> getDiagnosticTests();
  Future<ApiResult<void>> getSchedule();
}

