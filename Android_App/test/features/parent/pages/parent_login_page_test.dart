import 'package:eklavya_app/core/design_system/eklavya_theme.dart';
import 'package:eklavya_app/core/network/api_error.dart';
import 'package:eklavya_app/core/network/api_result.dart';
import 'package:eklavya_app/core/session/secure_session_storage.dart';
import 'package:eklavya_app/core/session/session.dart';
import 'package:eklavya_app/core/session/session_manager.dart';
import 'package:eklavya_app/core/session/session_providers.dart';
import 'package:eklavya_app/core/session/session_scope.dart';
import 'package:eklavya_app/features/auth/data/datasources/auth_remote_data_source.dart';
import 'package:eklavya_app/features/auth/data/dto/auth_dtos.dart';
import 'package:eklavya_app/features/auth/data/repositories/session_repository_impl.dart';
import 'package:eklavya_app/features/auth/domain/repositories/session_repository.dart';
import 'package:eklavya_app/features/auth/presentation/providers/auth_providers.dart';
import 'package:eklavya_app/features/parent/presentation/pages/parent_login_page.dart';
import 'package:eklavya_app/router/routes.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../helpers/fake_secure_storage.dart';

class MockAuthRemoteDataSource extends Mock implements AuthRemoteDataSource {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late MockAuthRemoteDataSource remote;
  late SessionManager sessionManager;
  late SessionRepository sessionRepo;

  setUpAll(() {
    registerFallbackValue(const EmailLoginRequest(email: 'a@b.com', password: 'p'));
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
    sessionRepo = SessionRepositoryImpl(
      remoteDataSource: remote,
      sessionManager: sessionManager,
    );
  });

  Widget buildRouterApp({required SessionRepository overrideRepo}) {
    final router = GoRouter(
      initialLocation: AppRoutes.parentLogin,
      routes: [
        GoRoute(
          path: AppRoutes.parentLogin,
          builder: (context, state) => const ParentLoginPage(),
        ),
        GoRoute(
          path: AppRoutes.parentDashboard,
          builder: (context, state) =>
              const Scaffold(body: Text('ParentDashboard')),
        ),
        GoRoute(
          path: AppRoutes.parentForgotPassword,
          builder: (context, state) =>
              const Scaffold(body: Text('ForgotPasswordRoute')),
        ),
        GoRoute(
          path: AppRoutes.parentRegister,
          builder: (context, state) =>
              const Scaffold(body: Text('RegisterRoute')),
        ),
      ],
    );

    return ProviderScope(
      overrides: [
        sessionManagerProvider.overrideWithValue(sessionManager),
        sessionRepositoryProvider.overrideWithValue(overrideRepo),
      ],
      child: MaterialApp.router(
        theme: EklavyaTheme.lightTheme,
        routerConfig: router,
      ),
    );
  }

  group('ParentLoginPage Task 4.6', () {
    testWidgets(
      'success saves parent session readable from SessionManager and navigates to dashboard',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(600, 1200));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        when(() => remote.loginWithEmail(any())).thenAnswer(
          (_) async => const LoginResponse(
            token: 'jwt_parent_token',
            refreshToken: 'ref_parent_token',
            parentId: 'parent_777',
            email: 'rajesh@example.com',
            isStudent: false,
            expiresIn: 86400,
          ),
        );

        await tester.pumpWidget(buildRouterApp(overrideRepo: sessionRepo));
        await tester.enterText(
          find.byType(TextField).at(0),
          'rajesh@example.com',
        );
        await tester.enterText(find.byType(TextField).at(1), 'Password123');
        await tester.pump();

        // Toggle password visibility on and verify TextField updates
        expect(
          tester.widget<TextField>(find.byType(TextField).at(1)).obscureText,
          isTrue,
        );
        await tester.tap(find.byIcon(Icons.visibility_outlined));
        await tester.pump();
        expect(
          tester.widget<TextField>(find.byType(TextField).at(1)).obscureText,
          isFalse,
        );

        await tester.tap(find.text('Log In'));
        await tester.pumpAndSettle();

        expect(find.text('ParentDashboard'), findsOneWidget);
        final saved = await sessionManager.getSession(Role.parent);
        expect(saved, isNotNull);
        expect(saved!.actorId, 'parent_777');
        expect(saved.token, 'jwt_parent_token');
      },
    );

    testWidgets('401 shows generic Invalid credentials message',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(600, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final repoStub = _StubFailureRepo(
        const ApiFailure(
          ApiError(
            code: 'AUTHENTICATION_REQUIRED',
            message: 'User password mismatch',
            httpStatus: 401,
            type: ApiErrorType.authentication,
          ),
        ),
      );

      await tester.pumpWidget(buildRouterApp(overrideRepo: repoStub));
      await tester.enterText(find.byType(TextField).at(0), 'bad@example.com');
      await tester.enterText(find.byType(TextField).at(1), 'wrong');
      await tester.tap(find.text('Log In'));
      await tester.pumpAndSettle();

      expect(
        find.text('Invalid credentials. Please check your email and password.'),
        findsOneWidget,
      );
      expect(find.text('User password mismatch'), findsNothing);
    });

    testWidgets('429 shows cooldown message with Retry-After seconds',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(600, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final repoStub = _StubFailureRepo(
        const ApiFailure(
          ApiError(
            code: 'RATE_LIMITED',
            message: 'Rate limit exceeded',
            httpStatus: 429,
            type: ApiErrorType.rateLimit,
            retryAfterSeconds: 45,
          ),
        ),
      );

      await tester.pumpWidget(buildRouterApp(overrideRepo: repoStub));
      await tester.enterText(find.byType(TextField).at(0), 'a@example.com');
      await tester.enterText(find.byType(TextField).at(1), 'Password123');
      await tester.tap(find.text('Log In'));
      await tester.pump();
      await tester.pump();

      expect(
        find.text('Too many login attempts. Try again in 45s.'),
        findsOneWidget,
      );
      expect(find.text('Wait 45s'), findsOneWidget);
    });

    testWidgets('MAINTENANCE_MODE shows full-screen honest maintenance state',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(600, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final repoStub = _StubFailureRepo(
        const ApiFailure(
          ApiError(
            code: 'MAINTENANCE_MODE',
            message: 'Scheduled DB upgrade in progress.',
            httpStatus: 403,
            type: ApiErrorType.maintenanceMode,
          ),
        ),
      );

      await tester.pumpWidget(buildRouterApp(overrideRepo: repoStub));
      await tester.enterText(find.byType(TextField).at(0), 'a@example.com');
      await tester.enterText(find.byType(TextField).at(1), 'Password123');
      await tester.tap(find.text('Log In'));
      await tester.pumpAndSettle();

      expect(find.text('Scheduled Maintenance'), findsOneWidget);
      expect(find.text('Maintenance Mode'), findsOneWidget);
      expect(find.text('Scheduled DB upgrade in progress.'), findsOneWidget);
      expect(find.text('Try Again'), findsOneWidget);
    });

    testWidgets('Forgot password and Create account links navigate cleanly',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(600, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(buildRouterApp(overrideRepo: sessionRepo));
      await tester.tap(find.text('Forgot password?'));
      await tester.pumpAndSettle();
      expect(find.text('ForgotPasswordRoute'), findsOneWidget);

      await tester.pumpWidget(buildRouterApp(overrideRepo: sessionRepo));
      await tester.tap(find.text('Create account'));
      await tester.pumpAndSettle();
      expect(find.text('RegisterRoute'), findsOneWidget);
    });
  });
}

class _StubFailureRepo extends Mock implements SessionRepository {
  _StubFailureRepo(this.result);
  final ApiResult<Session> result;

  @override
  Future<ApiResult<Session>> loginWithEmail(String email, String password) async =>
      result;
}
