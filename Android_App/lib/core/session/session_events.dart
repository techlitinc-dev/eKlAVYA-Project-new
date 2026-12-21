import 'dart:async';
import 'session_scope.dart';

/// Base class for role-scoped session lifecycle events specified in Phase 04 text.md §8.
sealed class SessionEvent {
  const SessionEvent(this.role);
  final Role role;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SessionEvent &&
          runtimeType == other.runtimeType &&
          role == other.role;

  @override
  int get hashCode => Object.hash(runtimeType, role);
}

/// Emitted when a session expires or refresh fails for [role].
final class SessionExpired extends SessionEvent {
  const SessionExpired(super.role);

  @override
  String toString() => 'SessionExpired(role: $role)';
}

/// Emitted when user explicitly logs out of [role].
final class LoggedOut extends SessionEvent {
  const LoggedOut(super.role);

  @override
  String toString() => 'LoggedOut(role: $role)';
}

/// Emitted when encrypted session storage throws or fails integrity checks.
final class SessionStorageError extends SessionEvent {
  const SessionStorageError(
    super.role, {
    this.message = 'Secure session storage failure; sessions cleared.',
  });

  final String message;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      super == other &&
          other is SessionStorageError &&
          message == other.message;

  @override
  int get hashCode => Object.hash(super.hashCode, message);

  @override
  String toString() => 'SessionStorageError(role: $role, message: $message)';
}

/// Singleton broadcast event bus for session lifecycle notifications.
abstract final class SessionEventBus {
  static final StreamController<SessionEvent> _controller =
      StreamController<SessionEvent>.broadcast();

  /// Stream of all session events.
  static Stream<SessionEvent> get events => _controller.stream;

  /// Emits a new [SessionEvent] to all active listeners.
  static void emit(SessionEvent event) {
    if (!_controller.isClosed) {
      _controller.add(event);
    }
  }

  /// Helper to filter events by a specific [Role].
  static Stream<SessionEvent> eventsForRole(Role role) {
    return _controller.stream.where((event) => event.role == role);
  }
}

