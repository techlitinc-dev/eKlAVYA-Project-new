import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'package:eklavya_app/core/network/api_result.dart';
import 'package:eklavya_app/core/session/session.dart';
import 'package:eklavya_app/core/session/session_manager.dart';
import 'package:eklavya_app/core/session/session_providers.dart';
import 'package:eklavya_app/core/session/session_scope.dart';
import 'package:eklavya_app/features/auth/data/dto/auth_dtos.dart';
import 'package:eklavya_app/features/auth/domain/repositories/session_repository.dart';
import 'package:eklavya_app/features/auth/presentation/pages/child_login_page.dart';
import 'package:eklavya_app/features/auth/presentation/providers/auth_providers.dart';
import 'package:eklavya_app/features/child/presentation/pages/child_dashboard_page.dart';

class IntegrationChildSessionManager implements SessionManager {
  Session? _childSession = const Session(
    token: 'integration_child_token',
    refreshToken: 'integration_child_refresh',
    actorId: 'child_integration_123',
    displayName: 'Aarav Integration',
    isStudent: true,
    obtainedAtEpochMs: 100000,
    expiresInSeconds: 86400,
  );

  @override
  Stream<Session?> get activeSession => Stream.value(_childSession);

  @override
  Session? get currentSession => _childSession;

  @override
  Role? get currentScope => Role.child;

  @override
  Future<void> clear(Role role) async {
    _childSession = null;
  }

  @override
  Future<Session?> getSession(Role role) async => _childSession;

  @override
  Future<String> requireToken(Role role) async => 'integration_child_token';

  @override
  Future<void> saveChildSession(Session session) async {
    _childSession = session;
  }

  @override
  Future<void> saveParentSession(Session session) async {}

  @override
  Future<void> saveSession(Role role, Session session) async {
    _childSession = session;
  }

  @override
  Future<void> switchTo(Role role) async {}

  @override
  Future<void> updateTokens(Role role, String token, String refreshToken, {int? expiresInSeconds}) async {}
}

class IntegrationChildSessionRepository implements SessionRepository {
  @override
  Future<ApiResult<Session>> loginChild(String username, String password, {String? name}) async {
    return const ApiSuccess(
      Session(
        token: 'token',
        refreshToken: 'refresh',
        actorId: 'child_123',
        displayName: 'Aarav Integration',
        isStudent: true,
        obtainedAtEpochMs: 100000,
        expiresInSeconds: 86400,
      ),
    );
  }

  @override
  Future<ApiResult<LogoutResponse>> logout(Role role) async =>
      const ApiSuccess(LogoutResponse(message: 'Logged out'));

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
  Future<ApiResult<TokenResponse>> refresh(Role role) async =>
      throw UnimplementedError();

  @override
  Future<ApiResult> restoreProfile(Role role) async => throw UnimplementedError();
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Child login and dashboard rendering integration flow', (tester) async {
    final sessionManager = IntegrationChildSessionManager();
    final authRepo = IntegrationChildSessionRepository();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionManagerProvider.overrideWithValue(sessionManager),
          sessionRepositoryProvider.overrideWithValue(authRepo),
        ],
        child: const MaterialApp(
          home: ChildLoginPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Student Sign-In'), findsOneWidget);
    expect(find.byKey(const Key('child_login_username_field')), findsOneWidget);

    // Verify Child Dashboard widget rendering
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionManagerProvider.overrideWithValue(sessionManager),
          sessionRepositoryProvider.overrideWithValue(authRepo),
        ],
        child: const MaterialApp(
          home: ChildDashboardPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Student Dashboard'), findsOneWidget);
    expect(find.text('Hello, Aarav Integration!'), findsOneWidget);
  });
}
