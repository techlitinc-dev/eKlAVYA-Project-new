import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:eklavya_app/core/network/api_error.dart';
import 'package:eklavya_app/core/network/api_result.dart';
import 'package:eklavya_app/core/session/secure_session_storage.dart';
import 'package:eklavya_app/core/session/session.dart';
import 'package:eklavya_app/core/session/session_events.dart';
import 'package:eklavya_app/core/session/session_manager.dart';
import 'package:eklavya_app/core/session/session_scope.dart';
import 'package:eklavya_app/features/auth/data/datasources/auth_remote_data_source.dart';
import 'package:eklavya_app/features/auth/data/dto/auth_dtos.dart';
import 'package:eklavya_app/features/auth/data/repositories/session_repository_impl.dart';
import 'package:eklavya_app/features/auth/domain/repositories/session_repository.dart';
import '../../helpers/fake_secure_storage.dart';

class FakeAuthRemoteDataSource implements AuthRemoteDataSource {
  LoginResponse? nextParentLoginResponse;
  LoginResponse? nextChildLoginResponse;
  TokenResponse? nextTokenResponse;
  LogoutResponse? nextLogoutResponse;
  ParentProfileResponse? nextParentProfile;
  ChildProfileResponse? nextChildProfile;

  Exception? errorToThrow;

  int refreshTokenCalls = 0;
  int refreshChildTokenCalls = 0;
  int logoutCalls = 0;
  int logoutChildCalls = 0;

  @override
  Future<LoginResponse> loginWithEmail(EmailLoginRequest request) async {
    if (errorToThrow != null) throw errorToThrow!;
    return nextParentLoginResponse!;
  }

  @override
  Future<LoginResponse> loginWithPhone(PhoneLoginRequest request) async {
    if (errorToThrow != null) throw errorToThrow!;
    return nextParentLoginResponse!;
  }

  @override
  Future<LoginResponse> loginWithGoogle(GoogleLoginRequest request) async {
    if (errorToThrow != null) throw errorToThrow!;
    return nextParentLoginResponse!;
  }

  @override
  Future<TokenResponse> refreshToken(TokenRefreshRequest request) async {
    refreshTokenCalls++;
    if (errorToThrow != null) throw errorToThrow!;
    return nextTokenResponse!;
  }

  @override
  Future<LogoutResponse> logout({String? explicitToken}) async {
    logoutCalls++;
    if (errorToThrow != null) throw errorToThrow!;
    return nextLogoutResponse ?? const LogoutResponse(message: 'Successfully logged out');
  }

  @override
  Future<ParentProfileResponse> getParentProfile({String? explicitToken}) async {
    if (errorToThrow != null) throw errorToThrow!;
    return nextParentProfile!;
  }

  @override
  Future<LoginResponse> loginChild(ChildLoginRequest request) async {
    if (errorToThrow != null) throw errorToThrow!;
    return nextChildLoginResponse!;
  }

  @override
  Future<TokenResponse> refreshChildToken(TokenRefreshRequest request) async {
    refreshChildTokenCalls++;
    if (errorToThrow != null) throw errorToThrow!;
    return nextTokenResponse!;
  }

  @override
  Future<LogoutResponse> logoutChild({String? explicitToken}) async {
    logoutChildCalls++;
    if (errorToThrow != null) throw errorToThrow!;
    return nextLogoutResponse ?? const LogoutResponse(message: 'Child logged out');
  }

  @override
  Future<ChildProfileResponse> getChildProfile({String? explicitToken}) async {
    if (errorToThrow != null) throw errorToThrow!;
    return nextChildProfile!;
  }

  @override
  Future<AuthResponse> registerSimple(SimpleRegisterRequest request) async {
    throw UnimplementedError();
  }

  @override
  Future<EmailVerificationSendResponse> sendEmailVerification(
    EmailVerificationSendRequest request,
  ) async {
    throw UnimplementedError();
  }

  @override
  Future<VerificationResponse> confirmEmailVerification(
    EmailVerificationConfirmRequest request,
  ) async {
    throw UnimplementedError();
  }

  @override
  Future<PhoneOtpSendResponse> sendPhoneOtp(PhoneOtpSendRequest request) async {
    throw UnimplementedError();
  }

  @override
  Future<VerificationResponse> confirmPhoneOtp(
    PhoneOtpConfirmRequest request,
  ) async {
    throw UnimplementedError();
  }

  @override
  Future<ForgotPasswordResponse> forgotPassword(
    ForgotPasswordRequest request,
  ) async {
    throw UnimplementedError();
  }

  @override
  Future<ForgotPasswordResponse> forgotChildPassword(String username) async {
    throw UnimplementedError();
  }

  @override
  Future<ResetPasswordResponse> resetChildPassword({
    required String username,
    required String code,
    required String newPassword,
  }) async {
    throw UnimplementedError();
  }

  @override
  Future<ResetPasswordResponse> resetPassword(
    ResetPasswordRequest request,
  ) async {
    throw UnimplementedError();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeSecureStorage fakeSecure;
  late SharedPreferences prefs;
  late SecureSessionStorage sessionStorage;
  late SessionManager sessionManager;
  late FakeAuthRemoteDataSource fakeRemote;
  late SessionRepository repository;

  const canonicalParentLoginResponse = LoginResponse(
    token: 'parent_jwt_valid',
    refreshToken: 'parent_refresh_valid',
    parentId: 'parent_uid_001',
    email: 'rajesh@example.com',
    expiresIn: 86400,
    isStudent: false,
  );

  const canonicalChildLoginResponse = LoginResponse(
    token: 'child_jwt_valid',
    refreshToken: 'child_refresh_valid',
    studentId: 'child_uid_002',
    childId: 'child_uid_002',
    name: 'Aarav Sharma',
    isStudent: true,
    expiresIn: 86400,
  );

  setUp(() async {
    fakeSecure = FakeSecureStorage();
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    sessionStorage = SecureSessionStorage(
      secureStorage: fakeSecure,
      preferences: prefs,
    );
    sessionManager = SessionManagerImpl(sessionStorage);
    fakeRemote = FakeAuthRemoteDataSource();
    repository = SessionRepositoryImpl(
      remoteDataSource: fakeRemote,
      sessionManager: sessionManager,
    );
  });

  group('SessionRepository Logins & Validation', () {
    test('loginWithEmail saves parent session on valid response', () async {
      fakeRemote.nextParentLoginResponse = canonicalParentLoginResponse;

      final result = await repository.loginWithEmail('rajesh@example.com', 'Passw0rd123');

      expect(result, isA<ApiSuccess<Session>>());
      final session = (result as ApiSuccess<Session>).data;
      expect(session.token, 'parent_jwt_valid');
      expect(session.actorId, 'parent_uid_001');
      expect(session.isStudent, isFalse);

      final saved = await sessionStorage.readSession(Role.parent);
      expect(saved?.token, 'parent_jwt_valid');
      expect(sessionManager.currentScope, Role.parent);
    });

    test('loginWithPhone saves parent session on valid response', () async {
      fakeRemote.nextParentLoginResponse = canonicalParentLoginResponse;

      final result = await repository.loginWithPhone('+919876543210', '123456');

      expect(result, isA<ApiSuccess<Session>>());
      final session = (result as ApiSuccess<Session>).data;
      expect(session.actorId, 'parent_uid_001');

      final saved = await sessionStorage.readSession(Role.parent);
      expect(saved?.refreshToken, 'parent_refresh_valid');
    });

    test('loginWithGoogle saves parent session on valid response', () async {
      fakeRemote.nextParentLoginResponse = canonicalParentLoginResponse;

      final result = await repository.loginWithGoogle('google_id_token_xyz');

      expect(result, isA<ApiSuccess<Session>>());
      final saved = await sessionStorage.readSession(Role.parent);
      expect(saved?.token, 'parent_jwt_valid');
    });

    test('loginChild saves child session on valid response with is_student: true', () async {
      fakeRemote.nextChildLoginResponse = canonicalChildLoginResponse;

      final result = await repository.loginChild('aarav', 'pin1234');

      expect(result, isA<ApiSuccess<Session>>());
      final session = (result as ApiSuccess<Session>).data;
      expect(session.token, 'child_jwt_valid');
      expect(session.actorId, 'child_uid_002');
      expect(session.isStudent, isTrue);

      final saved = await sessionStorage.readSession(Role.child);
      expect(saved?.token, 'child_jwt_valid');
      expect(sessionManager.currentScope, Role.child);
    });

    test('rejects login with empty tokens and does not save session', () async {
      fakeRemote.nextParentLoginResponse = const LoginResponse(
        token: '',
        refreshToken: '',
        parentId: 'parent_uid_001',
        email: 'rajesh@example.com',
      );

      final result = await repository.loginWithEmail('rajesh@example.com', 'Passw0rd123');

      expect(result, isA<ApiFailure<Session>>());
      final error = (result as ApiFailure<Session>).error;
      expect(error.code, 'VALIDATION_ERROR');

      final saved = await sessionStorage.readSession(Role.parent);
      expect(saved, isNull);
    });

    test('rejects parent login missing parent_id and does not save session', () async {
      fakeRemote.nextParentLoginResponse = const LoginResponse(
        token: 'token123',
        refreshToken: 'refresh123',
        parentId: null,
      );

      final result = await repository.loginWithEmail('rajesh@example.com', 'Passw0rd123');

      expect(result, isA<ApiFailure<Session>>());
      final error = (result as ApiFailure<Session>).error;
      expect(error.message, contains('missing required parent_id'));

      final saved = await sessionStorage.readSession(Role.parent);
      expect(saved, isNull);
    });

    test('rejects parent login if response flagged is_student: true', () async {
      fakeRemote.nextParentLoginResponse = const LoginResponse(
        token: 'token123',
        refreshToken: 'refresh123',
        parentId: 'parent_001',
        isStudent: true,
      );

      final result = await repository.loginWithEmail('rajesh@example.com', 'Passw0rd123');

      expect(result, isA<ApiFailure<Session>>());
      final saved = await sessionStorage.readSession(Role.parent);
      expect(saved, isNull);
    });

    test('rejects child login missing student_id / child_id', () async {
      fakeRemote.nextChildLoginResponse = const LoginResponse(
        token: 'token123',
        refreshToken: 'refresh123',
        isStudent: true,
      );

      final result = await repository.loginChild('aarav', 'pin1234');

      expect(result, isA<ApiFailure<Session>>());
      final saved = await sessionStorage.readSession(Role.child);
      expect(saved, isNull);
    });

    test('rejects child login if response isStudent is not true', () async {
      fakeRemote.nextChildLoginResponse = const LoginResponse(
        token: 'token123',
        refreshToken: 'refresh123',
        childId: 'child_001',
        isStudent: false,
      );

      final result = await repository.loginChild('aarav', 'pin1234');

      expect(result, isA<ApiFailure<Session>>());
      final saved = await sessionStorage.readSession(Role.child);
      expect(saved, isNull);
    });
  });

  group('SessionRepository Error Mapping', () {
    test('maps 401 DioException to ApiErrorType.authentication', () async {
      fakeRemote.errorToThrow = DioException.badResponse(
        statusCode: 401,
        requestOptions: RequestOptions(path: '/api/auth/login/email'),
        response: Response(
          requestOptions: RequestOptions(path: '/api/auth/login/email'),
          statusCode: 401,
          data: {'detail': 'Invalid email or password'},
        ),
      );

      final result = await repository.loginWithEmail('bad@example.com', 'wrongpassword');

      expect(result, isA<ApiFailure<Session>>());
      final error = (result as ApiFailure<Session>).error;
      expect(error.httpStatus, 401);
      expect(error.type, ApiErrorType.authentication);
      expect(error.message, 'Invalid email or password');
    });

    test('maps 500 DioException to ApiErrorType.server', () async {
      fakeRemote.errorToThrow = DioException.badResponse(
        statusCode: 500,
        requestOptions: RequestOptions(path: '/api/auth/login/email'),
        response: Response(
          requestOptions: RequestOptions(path: '/api/auth/login/email'),
          statusCode: 500,
          data: {'detail': 'Internal server error'},
        ),
      );

      final result = await repository.loginWithEmail('rajesh@example.com', 'Passw0rd123');

      expect(result, isA<ApiFailure<Session>>());
      final error = (result as ApiFailure<Session>).error;
      expect(error.httpStatus, 500);
      expect(error.type, ApiErrorType.server);
    });
  });

  group('SessionRepository Refresh', () {
    test('refresh rotates parent tokens atomically in storage', () async {
      fakeRemote.nextParentLoginResponse = canonicalParentLoginResponse;
      await repository.loginWithEmail('rajesh@example.com', 'Passw0rd123');

      fakeRemote.nextTokenResponse = const TokenResponse(
        token: 'new_parent_token_rotated',
        refreshToken: 'new_parent_refresh_rotated',
        expiresIn: 7200,
      );

      final result = await repository.refresh(Role.parent);

      expect(result, isA<ApiSuccess<TokenResponse>>());
      expect(fakeRemote.refreshTokenCalls, 1);

      final updated = await sessionStorage.readSession(Role.parent);
      expect(updated?.token, 'new_parent_token_rotated');
      expect(updated?.refreshToken, 'new_parent_refresh_rotated');
      expect(updated?.expiresInSeconds, 7200);
    });

    test('refresh rotates child tokens atomically in storage', () async {
      fakeRemote.nextChildLoginResponse = canonicalChildLoginResponse;
      await repository.loginChild('aarav', 'pin1234');

      fakeRemote.nextTokenResponse = const TokenResponse(
        token: 'new_child_token_rotated',
        refreshToken: 'new_child_refresh_rotated',
        expiresIn: 7200,
      );

      final result = await repository.refresh(Role.child);

      expect(result, isA<ApiSuccess<TokenResponse>>());
      expect(fakeRemote.refreshChildTokenCalls, 1);

      final updated = await sessionStorage.readSession(Role.child);
      expect(updated?.token, 'new_child_token_rotated');
      expect(updated?.refreshToken, 'new_child_refresh_rotated');
    });

    test('refresh fails with AUTHENTICATION_REQUIRED if no session exists', () async {
      final result = await repository.refresh(Role.parent);

      expect(result, isA<ApiFailure<TokenResponse>>());
      final error = (result as ApiFailure<TokenResponse>).error;
      expect(error.code, 'AUTHENTICATION_REQUIRED');
      expect(fakeRemote.refreshTokenCalls, 0);
    });
  });

  group('SessionRepository Profile Restore', () {
    test('restoreProfile returns parent profile for parent role', () async {
      fakeRemote.nextParentProfile = const ParentProfileResponse(
        parentId: 'parent_uid_001',
        email: 'rajesh@example.com',
        name: 'Rajesh Sharma',
      );

      final result = await repository.restoreProfile(Role.parent);

      expect(result, isA<ApiSuccess<dynamic>>());
      final profile = (result as ApiSuccess<dynamic>).data as ParentProfileResponse;
      expect(profile.email, 'rajesh@example.com');
    });

    test('restoreProfile returns child profile for child role', () async {
      fakeRemote.nextChildProfile = const ChildProfileResponse(
        studentId: 'child_uid_002',
        name: 'Aarav Sharma',
      );

      final result = await repository.restoreProfile(Role.child);

      expect(result, isA<ApiSuccess<dynamic>>());
      final profile = (result as ApiSuccess<dynamic>).data as ChildProfileResponse;
      expect(profile.studentId, 'child_uid_002');
      expect(profile.name, 'Aarav Sharma');
    });
  });

  group('SessionRepository Logout & Local Clear', () {
    test('logout clears local role state and emits LoggedOut event on success', () async {
      fakeRemote.nextParentLoginResponse = canonicalParentLoginResponse;
      await repository.loginWithEmail('rajesh@example.com', 'Passw0rd123');

      final events = <SessionEvent>[];
      final sub = SessionEventBus.events.listen(events.add);

      final result = await repository.logout(Role.parent);

      expect(result, isA<ApiSuccess<LogoutResponse>>());
      expect(fakeRemote.logoutCalls, 1);

      final saved = await sessionStorage.readSession(Role.parent);
      expect(saved, isNull);

      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(events.length, 1);
      expect(events.first, isA<LoggedOut>());
      expect((events.first as LoggedOut).role, Role.parent);

      await sub.cancel();
    });

    test('logout clears local role state even if server call fails', () async {
      fakeRemote.nextParentLoginResponse = canonicalParentLoginResponse;
      await repository.loginWithEmail('rajesh@example.com', 'Passw0rd123');

      fakeRemote.errorToThrow = DioException(
        requestOptions: RequestOptions(path: '/api/auth/logout'),
        response: Response(
          requestOptions: RequestOptions(path: '/api/auth/logout'),
          statusCode: 500,
          data: {'detail': 'Server error during logout'},
        ),
      );

      final events = <SessionEvent>[];
      final sub = SessionEventBus.events.listen(events.add);

      final result = await repository.logout(Role.parent);

      // Reports server failure honestly
      expect(result, isA<ApiFailure<LogoutResponse>>());

      // But local state is still guaranteed to be cleared per text.md §7 & §9
      final saved = await sessionStorage.readSession(Role.parent);
      expect(saved, isNull);

      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(events.length, 1);
      expect(events.first, isA<LoggedOut>());

      await sub.cancel();
    });

    test('clearLocalSession clears role and emits LoggedOut event', () async {
      fakeRemote.nextChildLoginResponse = canonicalChildLoginResponse;
      await repository.loginChild('aarav', 'pin1234');

      final events = <SessionEvent>[];
      final sub = SessionEventBus.events.listen(events.add);

      await repository.clearLocalSession(Role.child);

      final saved = await sessionStorage.readSession(Role.child);
      expect(saved, isNull);

      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(events.length, 1);
      expect((events.first as LoggedOut).role, Role.child);

      await sub.cancel();
    });
  });
}
