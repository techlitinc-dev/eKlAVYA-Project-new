import '../../../core/network/api_result.dart';

/// Domain contract for authentication operations.
/// Concrete implementation in Phase 04 calls documented backend endpoints.
abstract interface class AuthRepository {
  Future<ApiResult<void>> loginParent({required String email, required String password});
  Future<ApiResult<void>> loginChild({required String username, required String password});
  Future<ApiResult<void>> registerParent({required String email, required String password, required String fullName});
  Future<ApiResult<void>> logout();
}

