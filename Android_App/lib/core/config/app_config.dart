import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Application configuration derived from environment declarations.
///
/// Base URL resolution:
/// - In release mode: Requires an explicit HTTPS URL passed via `--dart-define=EKLAVYA_BASE_URL=https://...`.
/// - In debug mode: If omitted, defaults to `http://10.0.2.2:8000` for Android emulator and `http://localhost:8000` for iOS/Desktop.
@immutable
class AppConfig {
  const AppConfig({
    required this.baseUrl,
    required this.isRelease,
  });

  final String baseUrl;
  final bool isRelease;

  /// Factory that validates and returns the environment-configured [AppConfig].
  ///
  /// Throws [StateError] in release mode if the URL is missing or not HTTPS.
  factory AppConfig.fromEnvironment({
    String? rawBaseUrl,
    bool? isReleaseOverride,
  }) {
    final bool release = isReleaseOverride ?? kReleaseMode;
    final String envUrl = (rawBaseUrl ?? const String.fromEnvironment('EKLAVYA_BASE_URL')).trim();

    if (release) {
      if (envUrl.isEmpty) {
        throw StateError(
          'Release build requires an explicit base URL configured via '
          '--dart-define=EKLAVYA_BASE_URL=https://...',
        );
      }
      final uri = Uri.tryParse(envUrl);
      if (uri == null || uri.scheme.toLowerCase() != 'https' || uri.host.isEmpty) {
        throw StateError(
          'Release build requires a valid HTTPS base URL, got: $envUrl',
        );
      }
      return AppConfig(baseUrl: envUrl, isRelease: true);
    }

    // Debug / Profile mode fallback
    if (envUrl.isNotEmpty) {
      return AppConfig(baseUrl: envUrl, isRelease: false);
    }

    // Platform-appropriate local defaults for emulator/simulator development
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      return const AppConfig(
        baseUrl: 'http://10.0.2.2:8000',
        isRelease: false,
      );
    }

    return const AppConfig(
      baseUrl: 'http://localhost:8000',
      isRelease: false,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AppConfig &&
          runtimeType == other.runtimeType &&
          baseUrl == other.baseUrl &&
          isRelease == other.isRelease;

  @override
  int get hashCode => Object.hash(baseUrl, isRelease);

  @override
  String toString() => 'AppConfig(baseUrl: $baseUrl, isRelease: $isRelease)';
}

/// Riverpod provider for application configuration.
final appConfigProvider = Provider<AppConfig>((ref) {
  return AppConfig.fromEnvironment();
});

