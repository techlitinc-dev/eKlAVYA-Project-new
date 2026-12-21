import 'package:eklavya_app/core/config/app_config.dart';
import 'package:eklavya_app/core/design_system/eklavya_theme.dart';
import 'package:eklavya_app/core/network/api_result.dart';
import 'package:eklavya_app/core/session/secure_session_storage.dart';
import 'package:eklavya_app/core/session/session.dart';
import 'package:eklavya_app/core/session/session_events.dart';
import 'package:eklavya_app/core/session/session_manager.dart';
import 'package:eklavya_app/core/session/session_providers.dart';
import 'package:eklavya_app/core/session/session_scope.dart';
import 'package:eklavya_app/features/auth/data/dto/auth_dtos.dart';
import 'package:eklavya_app/features/auth/domain/repositories/session_repository.dart';
import 'package:eklavya_app/features/auth/presentation/providers/auth_providers.dart';
import 'package:eklavya_app/features/child/presentation/pages/child_shell_page.dart';
import 'package:eklavya_app/features/parent/data/dto/parent_dtos.dart';
import 'package:eklavya_app/features/parent/domain/repositories/onboarding_repository.dart';
import 'package:eklavya_app/features/parent/domain/repositories/parent_repository.dart';
import 'package:eklavya_app/features/parent/presentation/pages/parent_settings_page.dart';
import 'package:eklavya_app/features/parent/presentation/providers/parent_providers.dart';
import 'package:eklavya_app/router/routes.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/fake_secure_storage.dart';

class _MockParentRepository extends Mock implements ParentRepository {}

class _MockOnboardingRepository extends Mock implements OnboardingRepository {}

class _RealClearingSessionRepo implements SessionRepository {
  _RealClearingSessionRepo(this.manager);

  final SessionManager manager;
  final List<Role> loggedOutRoles = <Role>[];

  @override
  Future<ApiResult<LogoutResponse>> logout(Role role) async {
    loggedOutRoles.add(role);
    await manager.clear(role);
    SessionEventBus.emit(LoggedOut(role));
    return const ApiSuccess(LogoutResponse(message: 'Logged out'));
  }

  @override
  Future<ApiResult<dynamic>> restoreProfile(Role role) async {
    if (role == Role.parent) {
      return const ApiSuccess(
        ParentProfileResponse(
          parentId: 'parent_1',
          name: 'Priya Verma',
          email: 'priya@example.com',
          phone: '+919876543210',
        ),
      );
    }
    return const ApiSuccess(
      ChildProfileResponse(
        childId: 'child_42',
        parentId: 'parent_1',
        name: 'Aarav Student',
        username: 'aarav_jee',
      ),
    );
  }

  @override
  Future<void> clearLocalSession(Role role) => manager.clear(role);

  @override
  Future<ApiResult<Session>> loginChild(String username, String password,
          {String? name}) =>
      throw UnimplementedError();

  @override
  Future<ApiResult<Session>> loginWithEmail(String email, String password) =>
      throw UnimplementedError();

  @override
  Future<ApiResult<Session>> loginWithGoogle(String idToken) =>
      throw UnimplementedError();

  @override
  Future<ApiResult<Session>> loginWithPhone(String phone, String otp) =>
      throw UnimplementedError();

  @override
  Future<ApiResult<TokenResponse>> refresh(Role role) =>
      throw UnimplementedError();
}

void main() {
  late SessionManager sessionManager;
  late _RealClearingSessionRepo sessionRepo;
  late _MockParentRepository parentRepo;
  late _MockOnboardingRepository onboardingRepo;

  const parentSession = Session(
    token: 'parent_jwt',
    refreshToken: 'parent_refresh',
    actorId: 'parent_1',
    displayName: 'Priya Verma',
    email: 'priya@example.com',
    isStudent: false,
    obtainedAtEpochMs: 100000,
    expiresInSeconds: 86400,
  );

  const childSession = Session(
    token: 'child_jwt',
    refreshToken: 'child_refresh',
    actorId: 'child_42',
    displayName: 'Aarav Student',
    linkedParentId: 'parent_1',
    isStudent: true,
    obtainedAtEpochMs: 100000,
    expiresInSeconds: 86400,
  );

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final secureStorage = SecureSessionStorage(
      secureStorage: FakeSecureStorage(),
      preferences: prefs,
    );
    sessionManager = SessionManagerImpl(secureStorage);
    await sessionManager.saveParentSession(parentSession);
    await sessionManager.saveChildSession(childSession);

    sessionRepo = _RealClearingSessionRepo(sessionManager);
    parentRepo = _MockParentRepository();
    onboardingRepo = _MockOnboardingRepository();

    when(() => onboardingRepo.getChild('parent_1')).thenAnswer(
      (_) async => const ApiSuccess(
        ChildProfileResponse(
          childId: 'child_42',
          studentId: 'child_42',
          name: 'Aarav Student',
        ),
      ),
    );
    when(() => parentRepo.getNotificationSettings('parent_1')).thenAnswer(
      (_) async => const ApiSuccess(
        NotificationSettings(parentId: 'parent_1'),
      ),
    );
  });

  Widget buildApp({required String initialLocation}) {
    final router = GoRouter(
      initialLocation: initialLocation,
      routes: [
        GoRoute(
          path: AppRoutes.parentSettings,
          builder: (context, state) => const ParentSettingsPage(),
        ),
        GoRoute(
          path: AppRoutes.parentLogin,
          builder: (context, state) =>
              const Scaffold(body: Text('ParentLoginScreen')),
        ),
        GoRoute(
          path: AppRoutes.loginChild,
          builder: (context, state) =>
              const Scaffold(body: Text('ChildLoginScreen')),
        ),
        ShellRoute(
          builder: (context, state, child) => ChildShellPage(child: child),
          routes: [
            GoRoute(
              path: AppRoutes.childDashboard,
              builder: (context, state) =>
                  const Center(child: Text('ChildDashboardBody')),
            ),
            GoRoute(
              path: AppRoutes.childSettings,
              builder: (context, state) =>
                  const ParentSettingsPage(role: Role.child),
            ),
          ],
        ),
      ],
    );

    return ProviderScope(
      overrides: [
        appConfigProvider.overrideWithValue(
          const AppConfig(
            baseUrl: 'http://10.0.2.2:8000',
            isRelease: false,
          ),
        ),
        sessionManagerProvider.overrideWithValue(sessionManager),
        sessionRepositoryProvider.overrideWithValue(sessionRepo),
        parentRepositoryProvider.overrideWithValue(parentRepo),
        onboardingRepositoryProvider.overrideWithValue(onboardingRepo),
      ],
      child: MaterialApp.router(
        theme: EklavyaTheme.lightTheme,
        routerConfig: router,
      ),
    );
  }

  group('Settings & Role-Scoped Logout (Task 5.6)', () {
    testWidgets(
        'Parent sign out confirmation clears ONLY parent session and redirects to /parent/login',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(430, 932));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await sessionManager.setActiveRole(Role.parent);

      await tester.pumpWidget(buildApp(initialLocation: AppRoutes.parentSettings));
      await tester.pumpAndSettle();

      expect(find.text('Parent Settings'), findsOneWidget);
      expect(find.text('Priya Verma'), findsOneWidget);

      final signOutBtn = find.byKey(const Key('settings_sign_out_button'));
      await tester.drag(find.byType(ListView).first, const Offset(0, -850));
      await tester.pumpAndSettle();

      expect(find.text('eKlAVYA Android v1.0.0+1'), findsOneWidget);
      expect(
        find.text('Mode: debug • API: http://10.0.2.2:8000'),
        findsOneWidget,
      );

      // Dismiss confirm dialog -> neither session cleared.
      await tester.tap(signOutBtn);
      await tester.pumpAndSettle();
      expect(find.text('Are you sure you want to sign out of your parent account?'),
          findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(await sessionManager.getSession(Role.parent), isNotNull);

      // Confirm sign out -> ONLY parent session cleared, child stays intact.
      await tester.tap(signOutBtn);
      await tester.pumpAndSettle();
      await tester.tap(
        find
            .descendant(
              of: find.byType(Dialog),
              matching: find.text('Sign Out'),
            )
            .last,
      );
      await tester.pumpAndSettle();

      expect(sessionRepo.loggedOutRoles, [Role.parent]);
      expect(await sessionManager.getSession(Role.parent), isNull);
      expect(
        (await sessionManager.getSession(Role.child))?.childId,
        'child_42',
      );
      expect(find.text('ParentLoginScreen'), findsOneWidget);
    });

    testWidgets(
        'Student More -> Settings (/child/settings) clears ONLY student session and redirects to /auth/login-child',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(430, 932));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await sessionManager.setActiveRole(Role.child);

      await tester.pumpWidget(buildApp(initialLocation: AppRoutes.childDashboard));
      await tester.pumpAndSettle();

      // Open More sheet -> navigate to /child/settings
      await tester.tap(find.text('More'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();

      expect(find.text('Student Settings'), findsOneWidget);
      expect(find.text('Aarav Student'), findsOneWidget);
      expect(find.text('Device Sessions'), findsOneWidget);
      expect(find.text('eKlAVYA Android v1.0.0+1'), findsOneWidget);

      final signOutBtn = find.byKey(const Key('settings_sign_out_button'));
      await tester.drag(find.byType(ListView).first, const Offset(0, -350));
      await tester.pumpAndSettle();
      await tester.tap(signOutBtn);
      await tester.pumpAndSettle();

      expect(
        find.text('Are you sure you want to sign out of your student account?'),
        findsOneWidget,
      );
      await tester.tap(
        find
            .descendant(
              of: find.byType(Dialog),
              matching: find.text('Sign Out'),
            )
            .last,
      );
      await tester.pumpAndSettle();

      expect(sessionRepo.loggedOutRoles, [Role.child]);
      expect(await sessionManager.getSession(Role.child), isNull);
      expect(
        (await sessionManager.getSession(Role.parent))?.parentId,
        'parent_1',
      );
      expect(find.text('ChildLoginScreen'), findsOneWidget);
    });
  });
}
