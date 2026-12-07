import '../../../../core/network/api_result.dart';
import '../../data/dto/parent_dtos.dart';

/// Domain contract for parent management, registration, verification, dashboard, reports, goals, and settings.
abstract interface class ParentRepository {
  Future<ApiResult<AuthResponse>> registerSimple(SimpleRegisterRequest request);
  Future<ApiResult<AuthResponse>> registerWithEmail(EmailRegisterRequest request);
  Future<ApiResult<AuthResponse>> registerWithPhone(PhoneRegisterRequest request);
  Future<ApiResult<AuthResponse>> registerWithGoogle(GoogleRegisterRequest request);

  Future<ApiResult<EmailVerificationSendResponse>> sendEmailCode(String email);
  Future<ApiResult<VerificationResponse>> confirmEmailCode(String email, String code);

  Future<ApiResult<PhoneOtpSendResponse>> sendPhoneOtp(String phone);
  Future<ApiResult<VerificationResponse>> confirmPhoneOtp(String phone, String otp);

  Future<ApiResult<ChildDashboard>> getDashboard(String childId);
  Future<ApiResult<WeeklyReport>> getWeeklyReport(String childId, {String? weekStart});

  Future<ApiResult<List<Goal>>> getGoals(String childId);
  Future<ApiResult<Goal>> createGoal(String childId, GoalRequest request);
  Future<ApiResult<Goal>> updateGoal(String childId, String goalId, GoalUpdateRequest request);

  Future<ApiResult<NotificationSettings>> getNotificationSettings(String parentId);
  Future<ApiResult<NotificationSettings>> updateNotificationSettings(NotificationSettings settings);

  Future<ApiResult<List<Map<String, dynamic>>>> getStudentAnalytics(String studentId);

  Future<ApiResult<List<Map<String, dynamic>>>> getChildren(String parentId);
  Future<ApiResult<Map<String, dynamic>>> createStudentAccount(
      String parentId, Map<String, dynamic> data);
  Future<ApiResult<Map<String, dynamic>>> requestStudentLinkOtp(
      String parentId, String studentEmail);
  Future<ApiResult<Map<String, dynamic>>> verifyStudentLinkOtp(
      String parentId, String studentEmail, String otp);
  Future<ApiResult<Map<String, dynamic>>> unlinkChild(
      String parentId, String childId);
}

