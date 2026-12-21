import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/session/session_events.dart';
import '../../../../core/session/session_scope.dart';

/// State representing session expiration status for a role.
class SessionExpirationState {
  const SessionExpirationState({
    required this.isExpired,
    this.expiredRole,
  });

  final bool isExpired;
  final Role? expiredRole;

  static const unexpired = SessionExpirationState(isExpired: false);
}

/// Controller that listens to broadcast session events and manages role-specific expiration state.
class SessionExpirationController extends Notifier<SessionExpirationState> {
  SessionExpirationController(this.targetRole);

  final Role targetRole;
  StreamSubscription<SessionEvent>? _subscription;

  @override
  SessionExpirationState build() {
    _subscription?.cancel();
    _subscription = SessionEventBus.eventsForRole(targetRole).listen((event) {
      if (event is SessionExpired ||
          event is LoggedOut ||
          event is SessionStorageError) {
        state = SessionExpirationState(isExpired: true, expiredRole: event.role);
      }
    });

    ref.onDispose(() {
      _subscription?.cancel();
    });

    return SessionExpirationState.unexpired;
  }

  /// Resets expiration state upon navigating to login or re-authenticating.
  void acknowledge() {
    state = SessionExpirationState.unexpired;
  }
}

/// Provider family for role-scoped session expiration controller.
final sessionExpirationControllerProvider =
    NotifierProvider.family<SessionExpirationController, SessionExpirationState, Role>(
  (role) => SessionExpirationController(role),
);
