import 'package:dio/dio.dart';
import '../dto/parent_dtos.dart';

/// Contract for parent remote data operations specified in Phase 05 text.md §3 & §10.
abstract interface class ParentRemoteDataSource {
  Future<AuthResponse> registerSimple(SimpleRegisterRequest request);
  Future<AuthResponse> registerWithEmail(EmailRegisterRequest request);
  Future<AuthResponse> registerWithPhone(PhoneRegisterRequest request);
  Future<AuthResponse> registerWithGoogle(GoogleRegisterRequest request);

  Future<EmailVerificationSendResponse> sendEmailCode(EmailVerificationSendRequest request);
  Future<VerificationResponse> confirmEmailCode(EmailVerificationConfirmRequest request);

  Future<PhoneOtpSendResponse> sendPhoneOtp(PhoneOtpSendRequest request);
  Future<VerificationResponse> confirmPhoneOtp(PhoneOtpConfirmRequest request);

  Future<ChildDashboard> getDashboard(String childId);
  Future<WeeklyReport> getWeeklyReport(String childId, {String? weekStart});

  Future<List<Goal>> getGoals(String childId);
  Future<Goal> createGoal(String childId, GoalRequest request);
  Future<Goal> updateGoal(String childId, String goalId, GoalUpdateRequest request);

  Future<NotificationSettings> getNotificationSettings(String parentId);
  Future<NotificationSettings> updateNotificationSettings(NotificationSettings settings);

  Future<List<Map<String, dynamic>>> getStudentAnalytics(String studentId);

  Future<List<Map<String, dynamic>>> getChildren(String parentId);
  Future<Map<String, dynamic>> createStudentAccount(
      String parentId, Map<String, dynamic> data);
  Future<Map<String, dynamic>> requestStudentLinkOtp(
      String parentId, String studentEmail);
  Future<Map<String, dynamic>> verifyStudentLinkOtp(
      String parentId, String studentEmail, String otp);
  Future<Map<String, dynamic>> unlinkChild(String parentId, String childId);
}

/// Concrete implementation of [ParentRemoteDataSource] using configured Dio client.
class ParentRemoteDataSourceImpl implements ParentRemoteDataSource {
  ParentRemoteDataSourceImpl({required Dio dio}) : _dio = dio;

  final Dio _dio;

  @override
  Future<AuthResponse> registerSimple(SimpleRegisterRequest request) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/api/auth/register/simple',
      data: request.toJson(),
    );
    return AuthResponse.fromJson(response.data!);
  }

  @override
  Future<AuthResponse> registerWithEmail(EmailRegisterRequest request) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/api/auth/register/parent/email',
      data: request.toJson(),
    );
    return AuthResponse.fromJson(response.data!);
  }

  @override
  Future<AuthResponse> registerWithPhone(PhoneRegisterRequest request) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/api/auth/register/parent/phone',
      data: request.toJson(),
    );
    return AuthResponse.fromJson(response.data!);
  }

  @override
  Future<AuthResponse> registerWithGoogle(GoogleRegisterRequest request) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/api/auth/register/parent/google',
      data: request.toJson(),
    );
    return AuthResponse.fromJson(response.data!);
  }

  @override
  Future<EmailVerificationSendResponse> sendEmailCode(
      EmailVerificationSendRequest request) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/verify/email/send',
      data: request.toJson(),
    );
    return EmailVerificationSendResponse.fromJson(response.data!);
  }

  @override
  Future<VerificationResponse> confirmEmailCode(
      EmailVerificationConfirmRequest request) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/verify/email/confirm',
      data: request.toJson(),
    );
    return VerificationResponse.fromJson(response.data!);
  }

  @override
  Future<PhoneOtpSendResponse> sendPhoneOtp(PhoneOtpSendRequest request) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/verify/phone/send',
      data: request.toJson(),
    );
    return PhoneOtpSendResponse.fromJson(response.data!);
  }

  @override
  Future<VerificationResponse> confirmPhoneOtp(
      PhoneOtpConfirmRequest request) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/verify/phone/confirm',
      data: request.toJson(),
    );
    return VerificationResponse.fromJson(response.data!);
  }

  @override
  Future<ChildDashboard> getDashboard(String childId) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/api/parent/dashboard/$childId',
    );
    return ChildDashboard.fromJson(response.data!);
  }

  @override
  Future<WeeklyReport> getWeeklyReport(String childId, {String? weekStart}) async {
    final queryParameters = <String, dynamic>{};
    if (weekStart != null && weekStart.isNotEmpty) {
      queryParameters['week_start'] = weekStart;
    }

    final response = await _dio.get<Map<String, dynamic>>(
      '/api/parent/reports/weekly/$childId',
      queryParameters: queryParameters,
    );
    return WeeklyReport.fromJson(response.data!);
  }

  @override
  Future<List<Goal>> getGoals(String childId) async {
    final response = await _dio.get<dynamic>(
      '/api/parent/goals/$childId',
    );
    final rawList = response.data as List<dynamic>? ?? [];
    return rawList
        .map((item) => Goal.fromJson(item as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<Goal> createGoal(String childId, GoalRequest request) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/api/parent/goals/$childId',
      data: request.toJson(),
    );
    return Goal.fromJson(response.data!);
  }

  @override
  Future<Goal> updateGoal(
      String childId, String goalId, GoalUpdateRequest request) async {
    final response = await _dio.put<Map<String, dynamic>>(
      '/api/parent/goals/$childId/$goalId',
      data: request.toJson(),
    );
    return Goal.fromJson(response.data!);
  }

  @override
  Future<NotificationSettings> getNotificationSettings(String parentId) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/api/parent/notifications/settings',
      queryParameters: {'parent_id': parentId},
    );
    return NotificationSettings.fromJson(response.data!);
  }

  @override
  Future<NotificationSettings> updateNotificationSettings(
      NotificationSettings settings) async {
    final response = await _dio.put<Map<String, dynamic>>(
      '/api/parent/notifications/settings',
      data: settings.toJson(),
    );
    return NotificationSettings.fromJson(response.data!);
  }

  @override
  Future<List<Map<String, dynamic>>> getStudentAnalytics(String studentId) async {
    final response = await _dio.get<dynamic>(
      '/api/analytics/student/$studentId',
    );
    if (response.data is List) {
      return (response.data as List)
          .map((item) => (item as Map).cast<String, dynamic>())
          .toList();
    }
    return [];
  }

  @override
  Future<List<Map<String, dynamic>>> getChildren(String parentId) async {
    final response = await _dio.get<dynamic>(
      '/api/parent/children',
      queryParameters: {'parent_id': parentId},
    );
    if (response.data is List) {
      return (response.data as List)
          .map((item) => (item as Map).cast<String, dynamic>())
          .toList();
    }
    return [];
  }

  @override
  Future<Map<String, dynamic>> createStudentAccount(
      String parentId, Map<String, dynamic> data) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/api/parent/children/create',
      queryParameters: {'parent_id': parentId},
      data: data,
    );
    return response.data ?? {};
  }

  @override
  Future<Map<String, dynamic>> requestStudentLinkOtp(
      String parentId, String studentEmail) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/api/parent/children/link/request-otp',
      queryParameters: {'parent_id': parentId},
      data: {'student_email': studentEmail},
    );
    return response.data ?? {};
  }

  @override
  Future<Map<String, dynamic>> verifyStudentLinkOtp(
      String parentId, String studentEmail, String otp) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/api/parent/children/link/verify-otp',
      queryParameters: {'parent_id': parentId},
      data: {'student_email': studentEmail, 'otp': otp},
    );
    return response.data ?? {};
  }

  @override
  Future<Map<String, dynamic>> unlinkChild(String parentId, String childId) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/api/parent/children/$childId/unlink',
      queryParameters: {'parent_id': parentId},
    );
    return response.data ?? {};
  }
}

