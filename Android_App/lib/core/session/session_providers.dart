import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'secure_session_storage.dart';
import 'session.dart';
import 'session_events.dart';
import 'session_manager.dart';

/// Provider for the encrypted secure storage instance.
final secureStorageProvider = Provider<FlutterSecureStorage>((ref) {
  return const FlutterSecureStorage(
    aOptions: AndroidOptions(resetOnError: true),
    iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock),
  );
});

/// Provider for non-sensitive shared preferences. Overridden in main.dart.
final sharedPreferencesProvider = Provider<SharedPreferences>((ref) {
  throw UnimplementedError('sharedPreferencesProvider must be initialized in main()');
});

/// Provider for role-isolated secure session storage.
final sessionStorageProvider = Provider<SecureSessionStorage>((ref) {
  final secure = ref.watch(secureStorageProvider);
  final prefs = ref.watch(sharedPreferencesProvider);
  return SecureSessionStorage(secureStorage: secure, preferences: prefs);
});

/// Singleton provider for the session manager.
final sessionManagerProvider = Provider<SessionManager>((ref) {
  final storage = ref.watch(sessionStorageProvider);
  return SessionManagerImpl(storage);
});

/// Stream provider for the currently active session.
final activeSessionStreamProvider = StreamProvider<Session?>((ref) {
  final manager = ref.watch(sessionManagerProvider);
  return manager.activeSession;
});

/// Stream provider for broadcast session lifecycle events.
final sessionEventStreamProvider = StreamProvider<SessionEvent>((ref) {
  return SessionEventBus.events;
});
