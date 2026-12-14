import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:eklavya_app/core/network/api_error.dart';
import 'package:eklavya_app/core/network/api_result.dart';
import 'package:eklavya_app/core/session/session.dart';
import 'package:eklavya_app/core/session/session_scope.dart';
import 'package:eklavya_app/features/auth/data/dto/auth_dtos.dart';
import 'package:eklavya_app/features/auth/domain/repositories/session_repository.dart';
import 'package:eklavya_app/features/auth/presentation/pages/child_login_page.dart';
import 'package:eklavya_app/features/auth/presentation/providers/auth_providers.dart';

class MockSessionRepository implements SessionRepository {
  bool shouldSucceed = true;
  int failureHttpStatus = 401;

  @override
  Future<ApiResult<Session>> loginChild(String username, String password, {String? name}) async {
    if (!shouldSucceed) {
      return ApiFailure(
        ApiError(
          code: 'INVALID_CREDENTIALS',
          message: 'Invalid username or password',
          httpStatus: failureHttpStatus,
          type: ApiErrorType.authentication,
        ),
      );
    }
    return const ApiSuccess(
      Session(
        token: 'test_child_token',
        refreshToken: 'test_child_refresh',
        actorId: 'child_12345',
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
  late MockSessionRepository repository;

  setUp(() {
    repository = MockSessionRepository();
  });

  Widget buildTestableWidget(Widget child) {
    return ProviderScope(
      overrides: [
        sessionRepositoryProvider.overrideWithValue(repository),
      ],
      child: MaterialApp(
        home: child,
      ),
    );
  }

  group('ChildLoginPage Widget Tests', () {
    testWidgets('renders all login elements and validates input', (tester) async {
      await tester.pumpWidget(buildTestableWidget(const ChildLoginPage()));
      await tester.pumpAndSettle();

      expect(find.text('Student Sign-In'), findsOneWidget);
      expect(find.text('Welcome Back!'), findsOneWidget);
      expect(find.byKey(const Key('child_login_username_field')), findsOneWidget);
      expect(find.byKey(const Key('child_login_password_field')), findsOneWidget);
      expect(find.byKey(const Key('child_login_submit_button')), findsOneWidget);
      expect(find.text('Back to Role Selection'), findsOneWidget);

      // Attempt submit without filling fields
      await tester.ensureVisible(find.byKey(const Key('child_login_submit_button')));
      await tester.tap(find.byKey(const Key('child_login_submit_button')));
      await tester.pumpAndSettle();

      expect(find.text('Username or email is required'), findsOneWidget);
      expect(find.text('Password is required'), findsOneWidget);
    });

    testWidgets('displays single generic error message on 401 response', (tester) async {
      repository.shouldSucceed = false;

      await tester.pumpWidget(buildTestableWidget(const ChildLoginPage()));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('child_login_username_field')),
        'wrong_user',
      );
      await tester.enterText(
        find.byKey(const Key('child_login_password_field')),
        'WrongPass1',
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.byKey(const Key('child_login_submit_button')));
      await tester.tap(find.byKey(const Key('child_login_submit_button')));
      await tester.pumpAndSettle();

      expect(find.text('Sign-In Failed'), findsOneWidget);
      expect(find.text('Invalid username or password'), findsOneWidget);
    });
  });
}
