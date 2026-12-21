import 'package:eklavya_app/core/network/api_error.dart';
import 'package:eklavya_app/core/network/api_result.dart';
import 'package:eklavya_app/core/session/session.dart';
import 'package:eklavya_app/core/session/session_scope.dart';
import 'package:eklavya_app/features/auth/domain/models/auth_user.dart';
import 'package:eklavya_app/features/auth/domain/models/verification_result.dart';
import 'package:eklavya_app/features/auth/domain/repositories/auth_repository.dart';
import 'package:eklavya_app/features/auth/presentation/controllers/forgot_password_controller.dart';
import 'package:eklavya_app/features/auth/presentation/controllers/login_controller.dart';
import 'package:eklavya_app/features/auth/presentation/controllers/register_controller.dart';
import 'package:eklavya_app/features/auth/presentation/controllers/verification_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart' hide VerificationResult;

class MockAuthRepository extends Mock implements AuthRepository {}

void main() {
  late MockAuthRepository repo;

  setUp(() {
    repo = MockAuthRepository();
  });

  group('RegisterController', () {
    test('transitions idle -> loading -> success', () async {
      when(
        () => repo.registerParentSimple(
          name: any(named: 'name'),
          email: any(named: 'email'),
          password: any(named: 'password'),
          repeatPassword: any(named: 'repeatPassword'),
          mobileNumber: any(named: 'mobileNumber'),
        ),
      ).thenAnswer(
        (_) async => const ApiSuccess(
          AuthUser(
            id: 'p1',
            role: Role.parent,
            email: 'a@b.com',
            verificationRequired: true,
          ),
        ),
      );

      final controller = RegisterController(repository: repo);
      expect(controller.state.status, RegisterStatus.idle);

      final ok = await controller.register(
        name: 'Rajesh',
        email: 'a@b.com',
        password: 'Password123',
        repeatPassword: 'Password123',
        mobileNumber: '+919876543210',
      );

      expect(ok, isTrue);
      expect(controller.state.status, RegisterStatus.success);
      expect(controller.state.user?.id, 'p1');
      expect(controller.state.fieldErrors, isEmpty);
    });

    test('maps 422 validation details into fieldErrors', () async {
      when(
        () => repo.registerParentSimple(
          name: any(named: 'name'),
          email: any(named: 'email'),
          password: any(named: 'password'),
          repeatPassword: any(named: 'repeatPassword'),
          mobileNumber: any(named: 'mobileNumber'),
        ),
      ).thenAnswer(
        (_) async => const ApiFailure(
          ApiError(
            code: 'VALIDATION_ERROR',
            message: 'Validation failed',
            httpStatus: 422,
            type: ApiErrorType.validation,
            details: [
              {
                'loc': ['body', 'mobile_number'],
                'msg': 'Invalid Indian mobile number',
              },
            ],
          ),
        ),
      );

      final controller = RegisterController(repository: repo);
      final ok = await controller.register(
        name: 'Rajesh',
        email: 'a@b.com',
        password: 'Password123',
        repeatPassword: 'Password123',
        mobileNumber: '+9112345',
      );

      expect(ok, isFalse);
      expect(controller.state.status, RegisterStatus.failure);
      expect(
        controller.state.fieldErrors['mobile_number'],
        'Invalid Indian mobile number',
      );
    });
  });

  group('VerificationController', () {
    test('cooldown ticker decrements every tick and stops cleanly at 0', () async {
      when(() => repo.sendEmailVerification('a@b.com')).thenAnswer(
        (_) async => const ApiSuccess(
          VerificationResult(
            target: 'a@b.com',
            sent: true,
            devCode: '2LHYE4',
          ),
        ),
      );
      when(() => repo.confirmEmailVerification('a@b.com', '2LHYE4')).thenAnswer(
        (_) async => const ApiSuccess(
          VerificationResult(target: 'a@b.com', verified: true),
        ),
      );

      final controller = VerificationController(
        repository: repo,
        channel: VerificationChannel.email,
        target: 'a@b.com',
        cooldownSeconds: 3,
        tickInterval: const Duration(milliseconds: 20),
      );
      addTearDown(controller.dispose);

      final sent = await controller.sendCode();
      expect(sent, isTrue);
      expect(controller.state.status, VerificationStatus.awaitingCode);
      expect(controller.state.resendInSeconds, 3);
      expect(controller.state.canResend, isFalse);

      // Sending while cooldown > 0 returns false and skips repo call
      expect(await controller.sendCode(), isFalse);
      verify(() => repo.sendEmailVerification('a@b.com')).called(1);

      await Future<void>.delayed(const Duration(milliseconds: 110));
      expect(controller.state.resendInSeconds, 0);
      expect(controller.state.canResend, isTrue);

      final confirmed = await controller.confirmCode('2LHYE4');
      expect(confirmed, isTrue);
      expect(controller.state.status, VerificationStatus.verified);
    });

    test('failed phone verification enters failure state without advancing', () async {
      when(() => repo.confirmPhoneVerification('+919876543210', '000000'))
          .thenAnswer(
        (_) async => const ApiFailure(
          ApiError(
            code: 'INVALID_OTP',
            message: 'Invalid OTP',
            httpStatus: 400,
            type: ApiErrorType.validation,
          ),
        ),
      );

      final controller = VerificationController(
        repository: repo,
        channel: VerificationChannel.phone,
        target: '+919876543210',
      );
      addTearDown(controller.dispose);

      final ok = await controller.confirmCode('000000');
      expect(ok, isFalse);
      expect(controller.state.status, VerificationStatus.failure);
      expect(controller.state.error?.message, 'Invalid OTP');
    });
  });

  group('LoginController', () {
    test('stores session on success and exposes 429/MAINTENANCE_MODE failures', () async {
      const session = Session(
        token: 'jwt',
        refreshToken: 'ref',
        actorId: 'p1',
        isStudent: false,
        obtainedAtEpochMs: 1000,
        expiresInSeconds: 3600,
      );

      when(
        () => repo.loginParent(email: 'p@example.com', password: 'Password1'),
      ).thenAnswer((_) async => const ApiSuccess(session));

      when(
        () => repo.loginParent(email: 'maint@example.com', password: 'Password1'),
      ).thenAnswer(
        (_) async => const ApiFailure(
          ApiError(
            code: 'MAINTENANCE_MODE',
            message: 'System under maintenance',
            httpStatus: 403,
            type: ApiErrorType.maintenanceMode,
          ),
        ),
      );

      final controller = LoginController(repository: repo);
      final ok = await controller.login(
        email: 'p@example.com',
        password: 'Password1',
      );
      expect(ok, isTrue);
      expect(controller.state.status, LoginStatus.success);
      expect(controller.state.session?.actorId, 'p1');

      final blocked = await controller.login(
        email: 'maint@example.com',
        password: 'Password1',
      );
      expect(blocked, isFalse);
      expect(controller.state.isMaintenanceMode, isTrue);
    });
  });

  group('ForgotPasswordController', () {
    test('progresses enterEmail -> enterCodeAndPassword (with cooldown) -> done', () async {
      when(() => repo.forgotPassword('p@example.com')).thenAnswer(
        (_) async => const ApiSuccess(
          VerificationResult(
            target: 'p@example.com',
            sent: true,
            devCode: 'A1B2C3',
            message: 'Code sent',
          ),
        ),
      );
      when(
        () => repo.resetPassword(
          email: 'p@example.com',
          code: 'A1B2C3',
          newPassword: 'NewPassword123',
        ),
      ).thenAnswer((_) async => const ApiSuccess('Password reset successful'));

      final controller = ForgotPasswordController(
        repository: repo,
        cooldownSeconds: 2,
        tickInterval: const Duration(milliseconds: 20),
      );
      addTearDown(controller.dispose);

      expect(controller.state.step, ForgotPasswordStep.enterEmail);
      expect(await controller.requestResetCode('p@example.com'), isTrue);
      expect(controller.state.step, ForgotPasswordStep.enterCodeAndPassword);
      expect(controller.state.resendInSeconds, 2);

      await Future<void>.delayed(const Duration(milliseconds: 80));
      expect(controller.state.resendInSeconds, 0);

      expect(
        await controller.confirmReset(
          code: 'A1B2C3',
          newPassword: 'NewPassword123',
        ),
        isTrue,
      );
      expect(controller.state.step, ForgotPasswordStep.done);
      expect(controller.state.successMessage, 'Password reset successful');
    });
  });
}
