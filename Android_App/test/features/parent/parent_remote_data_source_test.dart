import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eklavya_app/features/parent/data/datasources/onboarding_remote_data_source.dart';
import 'package:eklavya_app/features/parent/data/datasources/parent_remote_data_source.dart';
import 'package:eklavya_app/features/parent/data/dto/parent_dtos.dart';

void main() {
  group('ParentRemoteDataSource & OnboardingRemoteDataSource Contracts', () {
    late Dio dio;
    late ParentRemoteDataSource parentDataSource;
    late OnboardingRemoteDataSource onboardingDataSource;

    RequestOptions? capturedOptions;
    dynamic capturedData;
    Map<String, dynamic>? capturedQuery;

    setUp(() {
      dio = Dio(BaseOptions(baseUrl: 'http://10.0.2.2:8000'));
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            capturedOptions = options;
            capturedData = options.data;
            capturedQuery = options.queryParameters;

            // Route dummy response per endpoint path
            final path = options.path;
            dynamic dummyData = <String, dynamic>{};

            if (path.contains('/api/auth/register')) {
              dummyData = {
                'parent_id': 'p_123',
                'email': 'parent@example.com',
                'phone': '+919876543210',
                'verification_required': false,
                'message': 'Registered',
              };
            } else if (path.contains('/verify/email/send')) {
              dummyData = {'message': 'Sent', 'code': 'A1B2C3'};
            } else if (path.contains('/verify/phone/send')) {
              dummyData = {'message': 'Sent', 'otp': '123456'};
            } else if (path.contains('/verify')) {
              dummyData = {'verified': true, 'message': 'Verified'};
            } else if (path.contains('/api/parent/dashboard')) {
              dummyData = {'child_id': 'child_001', 'child_name': 'Aarav'};
            } else if (path.contains('/api/parent/reports/weekly')) {
              dummyData = {
                'child_id': 'child_001',
                'week_start': '2026-10-26',
                'week_end': '2026-11-01',
              };
            } else if (path.contains('/api/parent/goals')) {
              if (options.method == 'GET') {
                dummyData = [
                  {
                    'goal_id': 'g_1',
                    'child_id': 'child_001',
                    'goal_type': 'daily_hours',
                    'target_value': 3.0,
                    'current_value': 1.0,
                    'status': 'active',
                  }
                ];
              } else {
                dummyData = {
                  'goal_id': 'g_1',
                  'child_id': 'child_001',
                  'goal_type': 'daily_hours',
                  'target_value': 3.0,
                  'current_value': 0.0,
                  'status': 'active',
                };
              }
            } else if (path.contains('/api/parent/notifications/settings')) {
              dummyData = {
                'parent_id': 'p_123',
                'missed_days_alert': true,
                'daily_summary': false,
                'test_completion': true,
                'schedule_milestones': true,
                'weekly_report': true,
                'low_performance_alert': true,
                'achievement_notifications': true,
                'email_notifications': true,
                'push_notifications': false,
              };
            } else if (path.contains('/api/onboarding/status')) {
              dummyData = {
                'preferences_completed': true,
                'child_profile_completed': true,
                'exam_selected': true,
                'onboarding_complete': true,
              };
            } else if (path.contains('/api/onboarding/child')) {
              dummyData = {
                'child_id': 'child_001',
                'student_id': 'child_001',
                'parent_id': 'p_123',
                'name': 'Aarav Sharma',
              };
            } else if (path.contains('/api/analytics/student')) {
              dummyData = [
                {'test_id': 't_1', 'score': 85.0}
              ];
            }

            handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 200,
                data: dummyData,
              ),
            );
          },
        ),
      );

      parentDataSource = ParentRemoteDataSourceImpl(dio: dio);
      onboardingDataSource = OnboardingRemoteDataSourceImpl(dio: dio);
    });

    test('registerSimple calls POST /api/auth/register/simple with exact body', () async {
      const req = SimpleRegisterRequest(
        name: 'Rajesh',
        emailAddress: 'rajesh@example.com',
        password: 'Password123',
        repeatPassword: 'Password123',
        mobileNumber: '+919876543210',
      );
      final res = await parentDataSource.registerSimple(req);

      expect(capturedOptions?.method, 'POST');
      expect(capturedOptions?.path, '/api/auth/register/simple');
      expect(capturedData, req.toJson());
      expect(res.parentId, 'p_123');
    });

    test('verification endpoints call /verify/* with expected payloads', () async {
      await parentDataSource.sendEmailCode(const EmailVerificationSendRequest(email: 'test@example.com'));
      expect(capturedOptions?.method, 'POST');
      expect(capturedOptions?.path, '/verify/email/send');

      await parentDataSource.confirmEmailCode(
        const EmailVerificationConfirmRequest(email: 'test@example.com', code: 'A1B2C3'),
      );
      expect(capturedOptions?.path, '/verify/email/confirm');

      await parentDataSource.sendPhoneOtp(const PhoneOtpSendRequest(phone: '+919876543210'));
      expect(capturedOptions?.path, '/verify/phone/send');

      await parentDataSource.confirmPhoneOtp(
        const PhoneOtpConfirmRequest(phone: '+919876543210', otp: '123456'),
      );
      expect(capturedOptions?.path, '/verify/phone/confirm');
    });

    test('getDashboard calls GET /api/parent/dashboard/{child_id}', () async {
      final res = await parentDataSource.getDashboard('child_001');

      expect(capturedOptions?.method, 'GET');
      expect(capturedOptions?.path, '/api/parent/dashboard/child_001');
      expect(res.childId, 'child_001');
    });

    test('getWeeklyReport calls GET /api/parent/reports/weekly/{child_id} with query', () async {
      final res = await parentDataSource.getWeeklyReport('child_001', weekStart: '2026-10-26');

      expect(capturedOptions?.method, 'GET');
      expect(capturedOptions?.path, '/api/parent/reports/weekly/child_001');
      expect(capturedQuery?['week_start'], '2026-10-26');
      expect(res.childId, 'child_001');
    });

    test('goals CRUD endpoints call correct paths and methods', () async {
      // List
      final list = await parentDataSource.getGoals('child_001');
      expect(capturedOptions?.method, 'GET');
      expect(capturedOptions?.path, '/api/parent/goals/child_001');
      expect(list.length, 1);

      // Create
      const createReq = GoalRequest(
        childId: 'child_001',
        goalType: 'daily_hours',
        targetValue: 3.0,
      );
      await parentDataSource.createGoal('child_001', createReq);
      expect(capturedOptions?.method, 'POST');
      expect(capturedOptions?.path, '/api/parent/goals/child_001');

      // Update
      const updateReq = GoalUpdateRequest(targetValue: 4.0, status: 'completed');
      await parentDataSource.updateGoal('child_001', 'g_1', updateReq);
      expect(capturedOptions?.method, 'PUT');
      expect(capturedOptions?.path, '/api/parent/goals/child_001/g_1');
    });

    test('notification settings GET & PUT contracts', () async {
      final getRes = await parentDataSource.getNotificationSettings('p_123');
      expect(capturedOptions?.method, 'GET');
      expect(capturedOptions?.path, '/api/parent/notifications/settings');
      expect(capturedQuery?['parent_id'], 'p_123');
      expect(getRes.parentId, 'p_123');

      final putRes = await parentDataSource.updateNotificationSettings(getRes.copyWith(dailySummary: true));
      expect(capturedOptions?.method, 'PUT');
      expect(capturedOptions?.path, '/api/parent/notifications/settings');
      expect(capturedData['daily_summary'], isTrue);
      expect(putRes.parentId, 'p_123');
    });

    test('onboarding status and child profile resolution call documented paths', () async {
      final status = await onboardingDataSource.getOnboardingStatus('p_123');
      expect(capturedOptions?.method, 'GET');
      expect(capturedOptions?.path, '/api/onboarding/status');
      expect(capturedQuery?['parent_id'], 'p_123');
      expect(status.onboardingComplete, isTrue);

      final child = await onboardingDataSource.getChildProfile('p_123');
      expect(capturedOptions?.method, 'GET');
      expect(capturedOptions?.path, '/api/onboarding/child');
      expect(capturedQuery?['parent_id'], 'p_123');
      expect(child.studentId, 'child_001');
    });
  });
}
