import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eklavya_app/core/network/api_error.dart';
import 'package:eklavya_app/core/network/api_result.dart';
import 'package:eklavya_app/features/auth/data/dto/auth_dtos.dart';
import 'package:eklavya_app/features/parent/data/datasources/onboarding_remote_data_source.dart';
import 'package:eklavya_app/features/parent/data/datasources/parent_remote_data_source.dart';
import 'package:eklavya_app/features/parent/data/dto/onboarding_dtos.dart';
import 'package:eklavya_app/features/parent/data/dto/parent_dtos.dart';
import 'package:eklavya_app/features/parent/data/repositories/onboarding_repository_impl.dart';
import 'package:eklavya_app/features/parent/data/repositories/parent_repository_impl.dart';
import 'package:eklavya_app/features/parent/domain/repositories/onboarding_repository.dart';
import 'package:eklavya_app/features/parent/domain/repositories/parent_repository.dart';

class FakeParentRemoteDataSource implements ParentRemoteDataSource {
  AuthResponse? nextAuthResponse;
  EmailVerificationSendResponse? nextEmailSendResponse;
  VerificationResponse? nextVerificationResponse;
  PhoneOtpSendResponse? nextPhoneSendResponse;
  ChildDashboard? nextDashboard;
  WeeklyReport? nextWeeklyReport;
  List<Goal>? nextGoals;
  Goal? nextGoal;
  NotificationSettings? nextSettings;
  List<Map<String, dynamic>>? nextAnalytics;

  Exception? errorToThrow;

  @override
  Future<AuthResponse> registerSimple(SimpleRegisterRequest request) async {
    if (errorToThrow != null) throw errorToThrow!;
    return nextAuthResponse!;
  }

  @override
  Future<AuthResponse> registerWithEmail(EmailRegisterRequest request) async {
    if (errorToThrow != null) throw errorToThrow!;
    return nextAuthResponse!;
  }

  @override
  Future<AuthResponse> registerWithPhone(PhoneRegisterRequest request) async {
    if (errorToThrow != null) throw errorToThrow!;
    return nextAuthResponse!;
  }

  @override
  Future<AuthResponse> registerWithGoogle(GoogleRegisterRequest request) async {
    if (errorToThrow != null) throw errorToThrow!;
    return nextAuthResponse!;
  }

  @override
  Future<EmailVerificationSendResponse> sendEmailCode(EmailVerificationSendRequest request) async {
    if (errorToThrow != null) throw errorToThrow!;
    return nextEmailSendResponse!;
  }

  @override
  Future<VerificationResponse> confirmEmailCode(EmailVerificationConfirmRequest request) async {
    if (errorToThrow != null) throw errorToThrow!;
    return nextVerificationResponse!;
  }

  @override
  Future<PhoneOtpSendResponse> sendPhoneOtp(PhoneOtpSendRequest request) async {
    if (errorToThrow != null) throw errorToThrow!;
    return nextPhoneSendResponse!;
  }

  @override
  Future<VerificationResponse> confirmPhoneOtp(PhoneOtpConfirmRequest request) async {
    if (errorToThrow != null) throw errorToThrow!;
    return nextVerificationResponse!;
  }

  @override
  Future<ChildDashboard> getDashboard(String childId) async {
    if (errorToThrow != null) throw errorToThrow!;
    return nextDashboard!;
  }

  @override
  Future<WeeklyReport> getWeeklyReport(String childId, {String? weekStart}) async {
    if (errorToThrow != null) throw errorToThrow!;
    return nextWeeklyReport!;
  }

  @override
  Future<List<Goal>> getGoals(String childId) async {
    if (errorToThrow != null) throw errorToThrow!;
    return nextGoals!;
  }

  @override
  Future<Goal> createGoal(String childId, GoalRequest request) async {
    if (errorToThrow != null) throw errorToThrow!;
    return nextGoal!;
  }

  @override
  Future<Goal> updateGoal(String childId, String goalId, GoalUpdateRequest request) async {
    if (errorToThrow != null) throw errorToThrow!;
    return nextGoal!;
  }

  @override
  Future<NotificationSettings> getNotificationSettings(String parentId) async {
    if (errorToThrow != null) throw errorToThrow!;
    return nextSettings!;
  }

  @override
  Future<NotificationSettings> updateNotificationSettings(NotificationSettings settings) async {
    if (errorToThrow != null) throw errorToThrow!;
    return nextSettings!;
  }

  @override
  Future<List<Map<String, dynamic>>> getStudentAnalytics(String studentId) async {
    if (errorToThrow != null) throw errorToThrow!;
    return nextAnalytics ?? [];
  }

  @override
  Future<List<Map<String, dynamic>>> getChildren(String parentId) async {
    if (errorToThrow != null) throw errorToThrow!;
    return const [];
  }

  @override
  Future<Map<String, dynamic>> createStudentAccount(
    String parentId,
    Map<String, dynamic> data,
  ) async {
    if (errorToThrow != null) throw errorToThrow!;
    return const {};
  }

  @override
  Future<Map<String, dynamic>> requestStudentLinkOtp(
    String parentId,
    String studentEmail,
  ) async {
    if (errorToThrow != null) throw errorToThrow!;
    return const {};
  }

  @override
  Future<Map<String, dynamic>> verifyStudentLinkOtp(
    String parentId,
    String studentEmail,
    String otp,
  ) async {
    if (errorToThrow != null) throw errorToThrow!;
    return const {};
  }

  @override
  Future<Map<String, dynamic>> unlinkChild(String parentId, String childId) async {
    if (errorToThrow != null) throw errorToThrow!;
    return const {};
  }
}

class FakeOnboardingRemoteDataSource implements OnboardingRemoteDataSource {
  OnboardingStatusResponse? nextStatus;
  ChildProfileResponse? nextChildProfile;
  Exception? errorToThrow;

  @override
  Future<OnboardingStatusResponse> getOnboardingStatus(String parentId) async {
    if (errorToThrow != null) throw errorToThrow!;
    return nextStatus!;
  }

  @override
  Future<ChildProfileResponse> getChildProfile(String parentId) async {
    if (errorToThrow != null) throw errorToThrow!;
    return nextChildProfile!;
  }
}

void main() {
  group('ParentRepository & OnboardingRepository Implementations', () {
    late FakeParentRemoteDataSource fakeParentRemote;
    late FakeOnboardingRemoteDataSource fakeOnboardingRemote;
    late ParentRepository parentRepo;
    late OnboardingRepository onboardingRepo;

    setUp(() {
      fakeParentRemote = FakeParentRemoteDataSource();
      fakeOnboardingRemote = FakeOnboardingRemoteDataSource();
      parentRepo = ParentRepositoryImpl(remoteDataSource: fakeParentRemote);
      onboardingRepo = OnboardingRepositoryImpl(remoteDataSource: fakeOnboardingRemote);
    });

    test('registerSimple returns ApiSuccess with real AuthResponse on success', () async {
      fakeParentRemote.nextAuthResponse = const AuthResponse(
        parentId: 'p_123',
        email: 'rajesh@example.com',
        verificationRequired: false,
        message: 'Registration successful',
      );

      const req = SimpleRegisterRequest(
        name: 'Rajesh',
        emailAddress: 'rajesh@example.com',
        password: 'Passw0rd123',
        repeatPassword: 'Passw0rd123',
      );
      final res = await parentRepo.registerSimple(req);

      expect(res, isA<ApiSuccess<AuthResponse>>());
      final data = (res as ApiSuccess<AuthResponse>).data;
      expect(data.parentId, 'p_123');
      expect(data.verificationRequired, isFalse);
    });

    test('registerSimple maps 400 duplicate email error into ApiFailure', () async {
      fakeParentRemote.errorToThrow = DioException.badResponse(
        statusCode: 400,
        requestOptions: RequestOptions(path: '/api/auth/register/simple'),
        response: Response(
          requestOptions: RequestOptions(path: '/api/auth/register/simple'),
          statusCode: 400,
          data: {'detail': 'An account with email rajesh@example.com already exists.'},
        ),
      );

      const req = SimpleRegisterRequest(
        name: 'Rajesh',
        emailAddress: 'rajesh@example.com',
        password: 'Passw0rd123',
        repeatPassword: 'Passw0rd123',
      );
      final res = await parentRepo.registerSimple(req);

      expect(res, isA<ApiFailure<AuthResponse>>());
      final error = (res as ApiFailure<AuthResponse>).error;
      expect(error.httpStatus, 400);
      expect(error.message, contains('already exists'));
    });

    test('getDashboard returns ApiSuccess with ChildDashboard', () async {
      fakeParentRemote.nextDashboard = const ChildDashboard(
        childId: 'child_001',
        childName: 'Aarav Sharma',
        overallProgress: 75.0,
        currentStreak: 7,
      );

      final res = await parentRepo.getDashboard('child_001');

      expect(res, isA<ApiSuccess<ChildDashboard>>());
      final data = (res as ApiSuccess<ChildDashboard>).data;
      expect(data.childName, 'Aarav Sharma');
      expect(data.overallProgress, 75.0);
    });

    test('getDashboard maps 404 child not found to ApiFailure', () async {
      fakeParentRemote.errorToThrow = DioException.badResponse(
        statusCode: 404,
        requestOptions: RequestOptions(path: '/api/parent/dashboard/child_999'),
        response: Response(
          requestOptions: RequestOptions(path: '/api/parent/dashboard/child_999'),
          statusCode: 404,
          data: {'detail': 'Child not found: child_999'},
        ),
      );

      final res = await parentRepo.getDashboard('child_999');

      expect(res, isA<ApiFailure<ChildDashboard>>());
      final error = (res as ApiFailure<ChildDashboard>).error;
      expect(error.httpStatus, 404);
      expect(error.type, ApiErrorType.notFound);
    });

    test('onboardingRepository getStatus and getChild return ApiSuccess or ApiFailure', () async {
      fakeOnboardingRemote.nextStatus = const OnboardingStatusResponse(
        preferencesCompleted: true,
        childProfileCompleted: true,
        examSelected: false,
        onboardingComplete: false,
      );

      final statusRes = await onboardingRepo.getStatus('p_123');
      expect(statusRes, isA<ApiSuccess<OnboardingStatusResponse>>());
      expect((statusRes as ApiSuccess<OnboardingStatusResponse>).data.onboardingComplete, isFalse);

      fakeOnboardingRemote.nextChildProfile = const ChildProfileResponse(
        studentId: 'child_001',
        name: 'Aarav Sharma',
      );

      final childRes = await onboardingRepo.getChild('p_123');
      expect(childRes, isA<ApiSuccess<ChildProfileResponse>>());
      expect((childRes as ApiSuccess<ChildProfileResponse>).data.studentId, 'child_001');
    });
  });
}

