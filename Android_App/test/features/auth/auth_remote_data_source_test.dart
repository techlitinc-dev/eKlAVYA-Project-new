import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eklavya_app/features/auth/data/datasources/auth_remote_data_source.dart';
import 'package:eklavya_app/features/auth/data/dto/auth_dtos.dart';

void main() {
  group('AuthRemoteDataSourceImpl protocol and path contracts', () {
    late Dio dio;
    late Dio refreshDio;
    late AuthRemoteDataSource dataSource;
    RequestOptions? capturedOptions;
    dynamic capturedData;

    setUp(() {
      dio = Dio(BaseOptions(baseUrl: 'http://10.0.2.2:8000'));
      refreshDio = Dio(BaseOptions(baseUrl: 'http://10.0.2.2:8000'));

      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            capturedOptions = options;
            capturedData = options.data;
            // Return dummy successful response matching contract to avoid actual network call
            handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 200,
                data: _mockResponseForPath(options.path),
              ),
            );
          },
        ),
      );

      refreshDio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            capturedOptions = options;
            capturedData = options.data;
            handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 200,
                data: {
                  'token': 'mock_new_access_token',
                  'refresh_token': 'mock_new_refresh_token',
                  'expires_in': 86400,
                },
              ),
            );
          },
        ),
      );

      dataSource = AuthRemoteDataSourceImpl(dio: dio, refreshDio: refreshDio);
    });

    test('loginWithEmail calls POST /api/auth/login/email with exact body', () async {
      const req = EmailLoginRequest(email: 'rajesh@example.com', password: 'Passw0rd123');
      final res = await dataSource.loginWithEmail(req);

      expect(capturedOptions?.method, equals('POST'));
      expect(capturedOptions?.path, equals('/api/auth/login/email'));
      expect(capturedData, equals(req.toJson()));
      expect(res.token, equals('mock_jwt_access'));
    });

    test('loginWithPhone calls POST /api/auth/login/phone with exact body', () async {
      const req = PhoneLoginRequest(phone: '+919876543210', otp: '654321');
      await dataSource.loginWithPhone(req);

      expect(capturedOptions?.method, equals('POST'));
      expect(capturedOptions?.path, equals('/api/auth/login/phone'));
      expect(capturedData, equals(req.toJson()));
    });

    test('loginWithGoogle calls POST /api/auth/login/google with exact body', () async {
      const req = GoogleLoginRequest(idToken: 'google_token_xyz_1234567890');
      await dataSource.loginWithGoogle(req);

      expect(capturedOptions?.method, equals('POST'));
      expect(capturedOptions?.path, equals('/api/auth/login/google'));
      expect(capturedData, equals(req.toJson()));
    });

    test('refreshToken calls POST /api/auth/token/refresh using bare refreshDio', () async {
      const req = TokenRefreshRequest(refreshToken: 'refresh_jwt_token_123');
      final res = await dataSource.refreshToken(req);

      expect(capturedOptions?.method, equals('POST'));
      expect(capturedOptions?.path, equals('/api/auth/token/refresh'));
      expect(capturedData, equals(req.toJson()));
      expect(res.token, equals('mock_new_access_token'));
    });

    test('logout calls POST /api/auth/logout with optional explicit token', () async {
      final res = await dataSource.logout(explicitToken: 'test_parent_token');

      expect(capturedOptions?.method, equals('POST'));
      expect(capturedOptions?.path, equals('/api/auth/logout'));
      expect(capturedOptions?.headers['Authorization'], equals('Bearer test_parent_token'));
      expect(res.message, equals('Logout successful'));
    });

    test('getParentProfile calls GET /api/auth/me', () async {
      final res = await dataSource.getParentProfile(explicitToken: 'test_token');

      expect(capturedOptions?.method, equals('GET'));
      expect(capturedOptions?.path, equals('/api/auth/me'));
      expect(capturedOptions?.headers['Authorization'], equals('Bearer test_token'));
      expect(res.parentId, equals('p_mock_123'));
    });

    test('loginChild calls POST /api/auth/login/child with exact body', () async {
      const req = ChildLoginRequest(username: 'aarav_child', password: 'Passw0rd123');
      final res = await dataSource.loginChild(req);

      expect(capturedOptions?.method, equals('POST'));
      expect(capturedOptions?.path, equals('/api/auth/login/child'));
      expect(capturedData, equals(req.toJson()));
      expect(res.isStudent, isTrue);
    });

    test('refreshChildToken calls POST /api/auth/token/refresh/child using bare refreshDio', () async {
      const req = TokenRefreshRequest(refreshToken: 'child_refresh_jwt_123');
      final res = await dataSource.refreshChildToken(req);

      expect(capturedOptions?.method, equals('POST'));
      expect(capturedOptions?.path, equals('/api/auth/token/refresh/child'));
      expect(capturedData, equals(req.toJson()));
      expect(res.token, equals('mock_new_access_token'));
    });

    test('logoutChild calls POST /api/auth/logout/child', () async {
      final res = await dataSource.logoutChild(explicitToken: 'test_child_token');

      expect(capturedOptions?.method, equals('POST'));
      expect(capturedOptions?.path, equals('/api/auth/logout/child'));
      expect(capturedOptions?.headers['Authorization'], equals('Bearer test_child_token'));
      expect(res.message, equals('Child logout successful'));
    });

    test('getChildProfile calls GET /api/auth/me/child', () async {
      final res = await dataSource.getChildProfile(explicitToken: 'test_token');

      expect(capturedOptions?.method, equals('GET'));
      expect(capturedOptions?.path, equals('/api/auth/me/child'));
      expect(capturedOptions?.headers['Authorization'], equals('Bearer test_token'));
      expect(res.effectiveChildId, equals('ch_mock_123'));
    });

    test('registerSimple calls POST /api/auth/register/simple with exact body', () async {
      const req = SimpleRegisterRequest(
        name: 'Rajesh Sharma',
        emailAddress: 'rajesh@example.com',
        password: 'Password123!',
        repeatPassword: 'Password123!',
        mobileNumber: '+919876543210',
      );
      final res = await dataSource.registerSimple(req);

      expect(capturedOptions?.method, equals('POST'));
      expect(capturedOptions?.path, equals('/api/auth/register/simple'));
      expect(capturedData, equals(req.toJson()));
      expect(res.parentId, equals('parent_new_1'));
    });

    test('email & phone verification endpoints hit /api/verify/* paths', () async {
      await dataSource.sendEmailVerification(
        const EmailVerificationSendRequest(email: 'rajesh@example.com'),
      );
      expect(capturedOptions?.path, equals('/api/verify/email/send'));

      final emailConfirm = await dataSource.confirmEmailVerification(
        const EmailVerificationConfirmRequest(
          email: 'rajesh@example.com',
          code: '2LHYE4',
        ),
      );
      expect(capturedOptions?.path, equals('/api/verify/email/confirm'));
      expect(emailConfirm.verified, isTrue);

      await dataSource.sendPhoneOtp(
        const PhoneOtpSendRequest(phone: '+919876543210'),
      );
      expect(capturedOptions?.path, equals('/api/verify/phone/send'));

      final phoneConfirm = await dataSource.confirmPhoneOtp(
        const PhoneOtpConfirmRequest(phone: '+919876543210', otp: '654321'),
      );
      expect(capturedOptions?.path, equals('/api/verify/phone/confirm'));
      expect(phoneConfirm.verified, isTrue);
    });

    test('forgotPassword & resetPassword hit /api/auth/password/* endpoints', () async {
      final forgot = await dataSource.forgotPassword(
        const ForgotPasswordRequest(email: 'rajesh@example.com'),
      );
      expect(capturedOptions?.method, equals('POST'));
      expect(capturedOptions?.path, equals('/api/auth/password/forgot'));
      expect(forgot.code, equals('9ABC12'));

      final reset = await dataSource.resetPassword(
        const ResetPasswordRequest(
          email: 'rajesh@example.com',
          code: '9ABC12',
          newPassword: 'NewPassword123',
        ),
      );
      expect(capturedOptions?.method, equals('POST'));
      expect(capturedOptions?.path, equals('/api/auth/password/reset'));
      expect(reset.message, equals('Password reset successful'));
    });
  });
}

Map<String, dynamic> _mockResponseForPath(String path) {
  if (path.contains('/api/auth/register/simple')) {
    return {
      'parent_id': 'parent_new_1',
      'email': 'rajesh@example.com',
      'phone': '+919876543210',
      'verification_required': true,
    };
  }
  if (path.contains('/api/verify/email/send')) {
    return {'message': 'Sent', 'code': '2LHYE4'};
  }
  if (path.contains('/api/verify/phone/send')) {
    return {'message': 'Sent', 'otp': '654321'};
  }
  if (path.contains('/api/verify/email/confirm') ||
      path.contains('/api/verify/phone/confirm')) {
    return {'verified': true, 'message': 'Verified'};
  }
  if (path.contains('/api/auth/password/forgot')) {
    return {'message': 'Reset code sent', 'code': '9ABC12'};
  }
  if (path.contains('/api/auth/password/reset')) {
    return {'message': 'Password reset successful'};
  }
  if (path.contains('/api/auth/login/child')) {
    return {
      'token': 'mock_child_access',
      'refresh_token': 'mock_child_refresh',
      'child_id': 'ch_mock_123',
      'student_id': 'ch_mock_123',
      'is_student': true,
      'expires_in': 86400,
    };
  }
  if (path.contains('/api/auth/login')) {
    return {
      'token': 'mock_jwt_access',
      'refresh_token': 'mock_jwt_refresh',
      'parent_id': 'p_mock_123',
      'is_student': false,
      'expires_in': 86400,
    };
  }
  if (path.contains('/api/auth/logout/child')) {
    return {'message': 'Child logout successful'};
  }
  if (path.contains('/api/auth/logout')) {
    return {'message': 'Logout successful'};
  }
  if (path.contains('/api/auth/me/child')) {
    return {
      'child_id': 'ch_mock_123',
      'student_id': 'ch_mock_123',
      'name': 'Aarav',
      'is_student': true,
    };
  }
  if (path.contains('/api/auth/me')) {
    return {
      'parent_id': 'p_mock_123',
      'name': 'Rajesh Sharma',
      'email': 'rajesh@example.com',
      'role': 'parent',
    };
  }
  return {};
}
