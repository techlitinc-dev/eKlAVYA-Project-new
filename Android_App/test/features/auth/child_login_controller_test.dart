import 'package:flutter_test/flutter_test.dart';

import 'package:eklavya_app/core/network/api_error.dart';
import 'package:eklavya_app/core/network/api_result.dart';
import 'package:eklavya_app/core/session/session.dart';
import 'package:eklavya_app/core/session/session_scope.dart';
import 'package:eklavya_app/features/auth/data/dto/auth_dtos.dart';
import 'package:eklavya_app/features/auth/domain/repositories/session_repository.dart';
import 'package:eklavya_app/features/auth/presentation/controllers/child_login_controller.dart';

class FakeSessionRepository implements SessionRepository {
  bool shouldSucceed = true;
  int failureHttpStatus = 401;
  String failureMessage = 'Invalid username or password';

  String? capturedUsername;
  String? capturedPassword;

  @override
  Future<ApiResult<Session>> loginChild(String username, String password, {String? name}) async {
    capturedUsername = username;
    capturedPassword = password;

    if (!shouldSucceed) {
      return ApiFailure(
        ApiError(
          code: failureHttpStatus == 401 ? 'INVALID_CREDENTIALS' : 'SERVER_ERROR',
          message: failureMessage,
          httpStatus: failureHttpStatus,
          type: failureHttpStatus == 401
              ? ApiErrorType.authentication
              : ApiErrorType.server,
        ),
      );
    }

    return const ApiSuccess(
      Session(
        token: 'mock_child_jwt',
        refreshToken: 'mock_child_refresh',
        actorId: 'child_123',
        displayName: 'Aarav Sharma',
        isStudent: true,
        obtainedAtEpochMs: 100000,
        expiresInSeconds: 86400,
      ),
    );
  }

  @override
  Future<void> clearLocalSession(Role role) async {}

  @override
  Future<ApiResult<Session>> loginWithEmail(String email, String password) async =>
      throw UnimplementedError();

  @override
  Future<ApiResult<Session>> loginWithGoogle(String idToken) async =>
      throw UnimplementedError();

  @override
  Future<ApiResult<Session>> loginWithPhone(String phone, String otp) async =>
      throw UnimplementedError();

  @override
  Future<ApiResult<LogoutResponse>> logout(Role role) async =>
      const ApiSuccess(LogoutResponse(message: 'Logged out'));

  @override
  Future<ApiResult<TokenResponse>> refresh(Role role) async =>
      throw UnimplementedError();

  @override
  Future<ApiResult> restoreProfile(Role role) async => throw UnimplementedError();
}

void main() {
  late FakeSessionRepository repository;
  late ChildLoginController controller;

  setUp(() {
    repository = FakeSessionRepository();
    controller = ChildLoginController(sessionRepository: repository);
  });

  group('ChildLoginValidators', () {
    test('validates username format and bounds per text.md §2.1', () {
      expect(ChildLoginValidators.validateUsername(null), isNotNull);
      expect(ChildLoginValidators.validateUsername(''), isNotNull);
      expect(ChildLoginValidators.validateUsername('ab'), isNotNull); // < 3
      expect(ChildLoginValidators.validateUsername('aarav'), isNull);
      expect(ChildLoginValidators.validateUsername('aarav_jee.26@local'), isNull);
      expect(ChildLoginValidators.validateUsername('invalid space'), isNotNull);
    });

    test('validates password length and complexity per text.md §2.1', () {
      expect(ChildLoginValidators.validatePassword(null), isNotNull);
      expect(ChildLoginValidators.validatePassword(''), isNotNull);
      expect(ChildLoginValidators.validatePassword('short1'), isNotNull); // < 8
      expect(ChildLoginValidators.validatePassword('allletterspassword'), isNotNull); // no digit
      expect(ChildLoginValidators.validatePassword('123456789'), isNotNull); // no letter
      expect(ChildLoginValidators.validatePassword('Passw0rd1'), isNull);
    });
  });

  group('ChildLoginController Flow', () {
    test('submits valid credentials and updates authenticated state', () async {
      controller.onUsernameChanged('aarav_jee26');
      controller.onPasswordChanged('Passw0rd1');

      final success = await controller.submit();

      expect(success, isTrue);
      expect(controller.state.isSuccess, isTrue);
      expect(controller.state.isStudent, isTrue);
      expect(controller.state.password, isEmpty); // Password immediately wiped from state
      expect(repository.capturedUsername, 'aarav_jee26');
      expect(repository.capturedPassword, 'Passw0rd1');
    });

    test('401 returns single generic message "Invalid username or password"', () async {
      repository.shouldSucceed = false;
      repository.failureHttpStatus = 401;

      controller.onUsernameChanged('unknown_user');
      controller.onPasswordChanged('WrongPass1');

      final success = await controller.submit();

      expect(success, isFalse);
      expect(controller.state.isSuccess, isFalse);
      expect(controller.state.errorMessage, 'Invalid username or password');
    });

    test('network error surfaces connection failure message', () async {
      repository.shouldSucceed = false;
      repository.failureHttpStatus = 0;
      repository.failureMessage = 'Connection failed';

      controller.onUsernameChanged('aarav_jee26');
      controller.onPasswordChanged('Passw0rd1');

      final success = await controller.submit();

      expect(success, isFalse);
      expect(
        controller.state.errorMessage,
        'Unable to connect to server. Please check your network and retry.',
      );
    });
  });
}
