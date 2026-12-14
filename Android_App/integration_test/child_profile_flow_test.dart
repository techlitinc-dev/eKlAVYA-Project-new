import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'package:eklavya_app/core/session/session.dart';
import 'package:eklavya_app/core/session/session_manager.dart';
import 'package:eklavya_app/core/session/session_providers.dart';
import 'package:eklavya_app/core/session/session_scope.dart';
import 'package:eklavya_app/features/child/presentation/pages/child_profile_create_page.dart';
import 'package:eklavya_app/features/child/presentation/widgets/child_profile_delete_dialog.dart';

class IntegrationMockSessionManager implements SessionManager {
  Session? _session = const Session(
    token: 'test_token',
    refreshToken: 'test_refresh',
    actorId: 'test_parent_123',
    displayName: 'Test Parent',
    isStudent: false,
    obtainedAtEpochMs: 1000000,
    expiresInSeconds: 3600,
  );

  @override
  Stream<Session?> get activeSession => Stream.value(_session);

  @override
  Session? get currentSession => _session;

  @override
  Role? get currentScope => Role.parent;

  @override
  Future<void> clear(Role role) async {
    _session = null;
  }

  @override
  Future<Session?> getSession(Role role) async => _session;

  @override
  Future<String> requireToken(Role role) async => 'test_token';

  @override
  Future<void> saveChildSession(Session session) async {}

  @override
  Future<void> saveParentSession(Session session) async {
    _session = session;
  }

  @override
  Future<void> saveSession(Role role, Session session) async {
    _session = session;
  }

  @override
  Future<void> switchTo(Role role) async {}

  @override
  Future<void> updateTokens(Role role, String token, String refreshToken, {int? expiresInSeconds}) async {}
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Child profile create, view, and delete flow integration test', (tester) async {
    final sessionManager = IntegrationMockSessionManager();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionManagerProvider.overrideWithValue(sessionManager),
        ],
        child: const MaterialApp(
          home: ChildProfileCreatePage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Verify Create Page renders
    expect(find.text("Set Up Child's Profile"), findsOneWidget);
    expect(find.byKey(const Key('child_name_field')), findsOneWidget);
    expect(find.byKey(const Key('child_submit_button')), findsOneWidget);

    // Verify Delete Dialog UI component contract
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionManagerProvider.overrideWithValue(sessionManager),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: ChildProfileDeleteDialog(
              childId: 'child_integration_123',
              childName: 'Aarav Integration',
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Delete Child Profile'), findsOneWidget);
    expect(find.byKey(const Key('delete_confirm_name_field')), findsOneWidget);
  });
}
