import 'package:dio/dio.dart';
import 'package:eklavya_app/core/network/api_error.dart';
import 'package:eklavya_app/core/network/api_result.dart';
import 'package:eklavya_app/core/session/secure_session_storage.dart';
import 'package:eklavya_app/core/session/session.dart';
import 'package:eklavya_app/core/session/session_manager.dart';
import 'package:eklavya_app/core/session/session_scope.dart';
import 'package:eklavya_app/features/auth/data/datasources/auth_remote_data_source.dart';
import 'package:eklavya_app/features/auth/data/dto/auth_dtos.dart';
import 'package:eklavya_app/features/auth/data/repositories/auth_repository_impl.dart';
import 'package:eklavya_app/features/auth/domain/models/auth_user.dart';
import 'package:eklavya_app/features/auth/domain/models/verification_result.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart' hide VerificationResult;
import 'package:shared_preferences/shared_preferences.dart';
import '../../helpers/fake_secure_storage.dart';

class MockAuthRemoteDataSource extends Mock implements AuthRemoteDataSource {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late MockAuthRemoteDataSource remote;
  late SessionManager sessionManager;
  late AuthRepositoryImpl repository;

  setUpAll(() {
    registerFallbackValue(
      const SimpleRegisterRequest(
        name: 'A',
        emailAddress: 'a@b.com',
        password: 'Password1',
        repeatPassword: 'Password1',
        mobileNumber: '+919876543210',
      ),
    );
    registerFallbackValue(const EmailVerificationSendRequest(email: 'a@b.com'));
    registerFallbackValue(
      const EmailVerificationConfirmRequest(email: 'a@b.com', code: '123456'),
    );
    registerFallbackValue(const PhoneOtpSendRequest(phone: '+919876543210'));
    registerFallbackValue(
      const PhoneOtpConfirmRequest(phone: '+919876543210', otp: '123456'),
    );
    registerFallbackValue(const EmailLoginRequest(email: 'a@b.com', password: 'p'));
    registerFallbackValue(const ForgotPasswordRequest(email: 'a@b.com'));
    registerFallbackValue(
      const ResetPasswordRequest(
        email: 'a@b.com',
        code: '123456',
        newPassword: 'Password1',
      ),
    );
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final storage = SecureSessionStorage(
      secureStorage: FakeSecureStorage(),
      preferences: prefs,
    );
    sessionManager = SessionManagerImpl(storage);
    remote = MockAuthRemoteDataSource();
    repository = AuthRepositoryImpl(
      remoteDataSource: remote,
      sessionManager: sessionManager,
    );
  });

  group('AuthRepositoryImpl', () {
    test('registerParentSimple maps response to AuthUser domain model', () async {
      when(() => remote.registerSimple(any())).thenAnswer(
        (_) async => const AuthResponse(
          parentId: 'parent_1',
          email: 'parent@example.com',
          phone: '+919876543210',
          verificationRequired: true,
        ),
      );

      final result = await repository.registerParentSimple(
        name: 'Anita Rao',
        email: 'PARENT@Example.com',
        password: 'Password123',
        repeatPassword: 'Password123',
        mobileNumber: '+919876543210',
      );

      expect(result, isA<ApiSuccess<AuthUser>>());
      final user = result.dataOrNull!;
      expect(user.id, equals('parent_1'));
      expect(user.role, equals(Role.parent));
      expect(user.verificationRequired, isTrue);
      expect(user.email, equals('parent@example.com'));
    });

    test('verification send & confirm return VerificationResult', () async {
      when(() => remote.sendEmailVerification(any())).thenAnswer(
        (_) async => const EmailVerificationSendResponse(
          message: 'Code sent',
          code: '6X9A21',
        ),
      );
      when(() => remote.confirmEmailVerification(any())).thenAnswer(
        (_) async => const VerificationResponse(verified: true, message: 'OK'),
      );

      final sent = await repository.sendEmailVerification('parent@example.com');
      expect(sent.dataOrNull?.sent, isTrue);
      expect(sent.dataOrNull?.devCode, equals('6X9A21'));

      final confirmed =
          await repository.confirmEmailVerification('parent@example.com', '6X9A21');
      expect(confirmed, isA<ApiSuccess<VerificationResult>>());
      expect(confirmed.dataOrNull?.verified, isTrue);
    });

    test('loginParent persists parent session into SessionManager', () async {
      when(() => remote.loginWithEmail(any())).thenAnswer(
        (_) async => const LoginResponse(
          token: 'jwt_parent',
          refreshToken: 'refresh_parent',
          parentId: 'parent_42',
          email: 'parent@example.com',
          name: 'Anita',
          isStudent: false,
          expiresIn: 3600,
        ),
      );

      final result = await repository.loginParent(
        email: 'parent@example.com',
        password: 'Password123',
      );

      expect(result, isA<ApiSuccess<Session>>());
      final stored = await sessionManager.getSession(Role.parent);
      expect(stored?.actorId, equals('parent_42'));
      expect(sessionManager.currentScope, equals(Role.parent));
    });

    test('maps DioException 422 validation envelope cleanly to ApiFailure', () async {
      final req = RequestOptions(path: '/api/auth/register/simple');
      when(() => remote.registerSimple(any())).thenThrow(
        DioException(
          requestOptions: req,
          type: DioExceptionType.badResponse,
          response: Response(
            requestOptions: req,
            statusCode: 422,
            data: {
              'detail': [
                {
                  'loc': ['body', 'email_address'],
                  'msg': 'Email already exists',
                },
              ],
            },
          ),
        ),
      );

      final result = await repository.registerParentSimple(
        name: 'Anita',
        email: 'dup@example.com',
        password: 'Password123',
        repeatPassword: 'Password123',
        mobileNumber: '+919876543210',
      );

      expect(result, isA<ApiFailure<AuthUser>>());
      expect(result.errorOrNull?.type, equals(ApiErrorType.validation));
      expect(result.errorOrNull?.message, contains('Email already exists'));
    });

    test('forgotPassword & resetPassword wrap endpoints cleanly', () async {
      when(() => remote.forgotPassword(any())).thenAnswer(
        (_) async => const ForgotPasswordResponse(
          message: 'Reset code dispatched',
          code: 'R12345',
        ),
      );
      when(() => remote.resetPassword(any())).thenAnswer(
        (_) async => const ResetPasswordResponse(message: 'Password updated'),
      );

      final forgot = await repository.forgotPassword('parent@example.com');
      expect(forgot.dataOrNull?.sent, isTrue);
      expect(forgot.dataOrNull?.devCode, equals('R12345'));

      final reset = await repository.resetPassword(
        email: 'parent@example.com',
        code: 'R12345',
        newPassword: 'NewPassword123',
      );
      expect(reset.dataOrNull, equals('Password updated'));
    });
  });
}
