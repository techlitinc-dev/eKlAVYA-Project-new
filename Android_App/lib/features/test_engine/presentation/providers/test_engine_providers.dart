import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import '../../../../core/session/session_providers.dart';
import '../../../child/presentation/providers/diagnostic_test_providers.dart';
import '../../data/datasources/cbt_local_store.dart';
import '../../domain/cbt_submission_gateway.dart';
import '../controllers/test_session_controller.dart';

/// Provider for the shared owner-scoped [CbtLocalStore].
final cbtLocalStoreProvider = Provider<CbtLocalStore>((ref) {
  final prefs = ref.watch(sharedPreferencesProvider);
  return CbtLocalStoreImpl(preferences: prefs);
});

/// Provider for diagnostic test [CbtSubmissionGateway].
final diagnosticCbtGatewayProvider = Provider<CbtSubmissionGateway>((ref) {
  final repo = ref.watch(diagnosticTestRepositoryProvider);
  return DiagnosticCbtSubmissionGateway(repository: repo);
});

/// Shared [TestSessionController] provider for diagnostic & practice CBT sessions.
///
/// Intentionally non-autoDispose so in-flight state, submission outcome, and
/// offline queue status survive navigation transitions from
/// Instructions -> Runner -> SubmissionStatus.
final cbtSessionControllerProvider =
    StateNotifierProvider<TestSessionController, TestSessionState>((ref) {
  final store = ref.watch(cbtLocalStoreProvider);
  final gateway = ref.watch(diagnosticCbtGatewayProvider);
  final sessionManager = ref.watch(sessionManagerProvider);
  return TestSessionController(
    localStore: store,
    gateway: gateway,
    studentIdReader: () =>
        sessionManager.currentSession?.childId ??
        sessionManager.currentSession?.actorId,
  );
});
