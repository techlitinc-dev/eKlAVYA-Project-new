import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eklavya_app/core/session/session_events.dart';
import 'package:eklavya_app/core/session/session_scope.dart';
import 'package:eklavya_app/features/auth/presentation/controllers/session_expiration_controller.dart';

void main() {
  group('SessionExpirationController', () {
    late ProviderContainer container;

    setUp(() {
      container = ProviderContainer();
    });

    tearDown(() {
      container.dispose();
    });

    test('initial state is unexpired', () {
      final parentState = container.read(sessionExpirationControllerProvider(Role.parent));
      final childState = container.read(sessionExpirationControllerProvider(Role.child));

      expect(parentState.isExpired, isFalse);
      expect(parentState.expiredRole, isNull);
      expect(childState.isExpired, isFalse);
      expect(childState.expiredRole, isNull);
    });

    test('reaches expired state on SessionExpired for target role', () async {
      // Initialize both controllers
      container.read(sessionExpirationControllerProvider(Role.parent));
      container.read(sessionExpirationControllerProvider(Role.child));

      SessionEventBus.emit(const SessionExpired(Role.parent));
      await Future<void>.delayed(const Duration(milliseconds: 10));

      final parentState = container.read(sessionExpirationControllerProvider(Role.parent));
      final childState = container.read(sessionExpirationControllerProvider(Role.child));

      expect(parentState.isExpired, isTrue);
      expect(parentState.expiredRole, Role.parent);

      // Child controller must remain unaffected
      expect(childState.isExpired, isFalse);
      expect(childState.expiredRole, isNull);
    });

    test('reaches expired state on LoggedOut for target role', () async {
      container.read(sessionExpirationControllerProvider(Role.parent));
      container.read(sessionExpirationControllerProvider(Role.child));

      SessionEventBus.emit(const LoggedOut(Role.child));
      await Future<void>.delayed(const Duration(milliseconds: 10));

      final parentState = container.read(sessionExpirationControllerProvider(Role.parent));
      final childState = container.read(sessionExpirationControllerProvider(Role.child));

      expect(childState.isExpired, isTrue);
      expect(childState.expiredRole, Role.child);

      // Parent controller must remain unaffected
      expect(parentState.isExpired, isFalse);
    });

    test('acknowledge resets state back to unexpired', () async {
      final notifier = container.read(sessionExpirationControllerProvider(Role.parent).notifier);

      SessionEventBus.emit(const SessionExpired(Role.parent));
      await Future<void>.delayed(const Duration(milliseconds: 10));

      expect(container.read(sessionExpirationControllerProvider(Role.parent)).isExpired, isTrue);

      notifier.acknowledge();

      final state = container.read(sessionExpirationControllerProvider(Role.parent));
      expect(state.isExpired, isFalse);
      expect(state.expiredRole, isNull);
    });
  });
}
