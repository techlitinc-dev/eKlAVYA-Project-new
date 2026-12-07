import '../../../core/network/api_result.dart';

/// Domain contract for parent dashboard and child management.
/// Concrete implementation in Phase 05 calls documented backend endpoints.
abstract interface class ParentRepository {
  Future<ApiResult<void>> getDashboard({required String childId});
  Future<ApiResult<void>> getChildProfile({required String childId});
}

