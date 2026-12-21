import '../../../../core/network/api_result.dart';
import '../models/child_profile.dart';

/// Domain contract for parent-side child management & student OTP linking.
abstract interface class ChildRepository {
  Future<ApiResult<List<ChildProfile>>> listChildren({
    required String parentId,
  });

  Future<ApiResult<CreateChildResult>> createChild({
    required String parentId,
    required String name,
    required int age,
    required ChildGradeOption grade,
    required ChildLevelOption level,
    required ChildExamOption exam,
    required String email,
    required String password,
  });

  Future<ApiResult<ChildProfile>> updateChild({
    required String parentId,
    required String childId,
    String? name,
    int? age,
    ChildGradeOption? grade,
    ChildLevelOption? level,
    String? username,
    String? password,
  });

  Future<ApiResult<String>> deleteChild({
    required String parentId,
    required String childId,
  });

  Future<ApiResult<String>> unlinkChild({
    required String parentId,
    required String childId,
  });

  Future<ApiResult<LinkOtpChallenge>> requestLinkOtp({
    required String parentId,
    required String studentEmail,
  });

  Future<ApiResult<LinkChildOutcome>> verifyLinkOtp({
    required String parentId,
    required String studentEmail,
    required String otp,
  });

  /// Parent-initiated credential reset (`blocked-by-backend` per GAP/F009 when
  /// the backend endpoint returns 404/405/501).
  Future<ApiResult<void>> resetCredentials({
    required String parentId,
    required String childId,
  });
}
