import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:eklavya_app/core/network/api_error.dart';
import 'package:eklavya_app/core/network/api_result.dart';
import 'package:eklavya_app/core/session/session.dart';
import 'package:eklavya_app/core/session/session_scope.dart';
import 'package:eklavya_app/features/auth/data/dto/auth_dtos.dart';
import 'package:eklavya_app/features/auth/domain/repositories/session_repository.dart';
import 'package:eklavya_app/features/auth/presentation/pages/child_login_page.dart';
import 'package:eklavya_app/features/auth/presentation/providers/auth_providers.dart';
import 'package:eklavya_app/router/routes.dart';

class MockSessionRepository implements SessionRepository {
  bool shouldSucceed = true;
  bool shouldReturnMaintenance = false;
  int failureHttpStatus = 401;
  String? lastUsername;
  Session? lastSavedSession;

  @override
  Future<ApiResult<Session>> loginChild(String username, String password, {String? name}) async {
    lastUsername = username;
    if (shouldReturnMaintenance) {
      return const ApiFailure(
        ApiError(
          code: 'MAINTENANCE_MODE',
          message: 'Scheduled backend upgrade underway.',
          httpStatus: 503,
          type: ApiErrorType.maintenanceMode,
        ),
      );
    }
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
    const session = Session(
      token: 'test_child_token',
      refreshToken: 'test_child_refresh',
      actorId: 'child_12345',
      displayName: 'Aarav Sharma',
      linkedParentId: 'parent_999',
      isStudent: true,
      obtainedAtEpochMs: 100000,
      expiresInSeconds: 86400,
    );
    lastSavedSession = session;
    return const ApiSuccess(session);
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

    testWidgets(
        'accepts legacy username without @ (F004), saves student session with parent linkage & navigates to /child/dashboard',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(430, 932));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final router = GoRouter(
        initialLocation: AppRoutes.loginChild,
        routes: [
          GoRoute(
            path: AppRoutes.loginChild,
            builder: (context, state) => const ChildLoginPage(),
          ),
          GoRoute(
            path: AppRoutes.childDashboard,
            builder: (context, state) =>
                const Scaffold(body: Text('ChildDashboardRoute')),
          ),
          GoRoute(
            path: AppRoutes.parentWelcome,
            builder: (context, state) =>
                const Scaffold(body: Text('WelcomeRoute')),
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sessionRepositoryProvider.overrideWithValue(repository),
          ],
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('A parent manages this account'), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('child_login_username_field')),
        'aarav_jee2026',
      );
      await tester.enterText(
        find.byKey(const Key('child_login_password_field')),
        'Passw0rd1',
      );
      await tester.pumpAndSettle();

      final submitBtn = find.byKey(const Key('child_login_submit_button'));
      await tester.drag(
        find.byType(SingleChildScrollView).first,
        const Offset(0, -300),
      );
      await tester.pumpAndSettle();
      await tester.tap(submitBtn);
      await tester.pumpAndSettle();

      expect(repository.lastUsername, 'aarav_jee2026');
      expect(repository.lastSavedSession?.isStudent, isTrue);
      expect(repository.lastSavedSession?.childId, 'child_12345');
      expect(repository.lastSavedSession?.linkedParentId, 'parent_999');
      expect(find.text('ChildDashboardRoute'), findsOneWidget);
    });

    testWidgets(
        'renders honest Maintenance Mode screen and parent-welcome hint navigates cleanly',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(430, 932));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      repository.shouldReturnMaintenance = true;
      final router = GoRouter(
        initialLocation: AppRoutes.loginChild,
        routes: [
          GoRoute(
            path: AppRoutes.loginChild,
            builder: (context, state) => const ChildLoginPage(),
          ),
          GoRoute(
            path: AppRoutes.parentWelcome,
            builder: (context, state) =>
                const Scaffold(body: Text('WelcomeRoute')),
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sessionRepositoryProvider.overrideWithValue(repository),
          ],
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('child_login_username_field')),
        'aarav+1@school-edu.in',
      );
      await tester.enterText(
        find.byKey(const Key('child_login_password_field')),
        'Passw0rd1',
      );
      await tester.drag(
        find.byType(SingleChildScrollView).first,
        const Offset(0, -300),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('child_login_submit_button')));
      await tester.pumpAndSettle();

      expect(find.text('Scheduled Maintenance'), findsOneWidget);
      expect(
        find.text('Scheduled backend upgrade underway.'),
        findsOneWidget,
      );

      await tester.tap(find.text('Try Again'));
      await tester.pumpAndSettle();

      final welcomeLink =
          find.byKey(const Key('child_login_parent_welcome_link'));
      await tester.drag(
        find.byType(SingleChildScrollView).first,
        const Offset(0, -350),
      );
      await tester.pumpAndSettle();
      await tester.tap(welcomeLink);
      await tester.pumpAndSettle();
      expect(find.text('WelcomeRoute'), findsOneWidget);
    });
  });
}
