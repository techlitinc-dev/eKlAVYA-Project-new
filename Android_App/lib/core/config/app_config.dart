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
    this.razorpayKeyId = '',
    this.showDevBanner = false,
  });

  final String baseUrl;
  final bool isRelease;

  /// PUBLIC Razorpay key ID (never a secret). Validated in release mode so a
  /// release build can never silently run with a demo/mismatched key (GAP-039).
  final String razorpayKeyId;

  /// Debug-only QA banner visibility controlled by `--dart-define=SHOW_DEV_BANNER=true`.
  final bool showDevBanner;

  /// Factory that validates and returns the environment-configured [AppConfig].
  ///
  /// Throws [StateError] in release mode if the URL is missing/not HTTPS or
  /// the Razorpay public key is missing, demo-valued, or mismatched with the
  /// backend environment.
  factory AppConfig.fromEnvironment({
    String? rawBaseUrl,
    String? rawRazorpayKeyId,
    bool? isReleaseOverride,
    bool? showDevBannerOverride,
  }) {
    final bool release = isReleaseOverride ?? kReleaseMode;
    final String envUrl = (rawBaseUrl ?? const String.fromEnvironment('EKLAVYA_BASE_URL')).trim();
    final String rzpKey =
        (rawRazorpayKeyId ?? const String.fromEnvironment('RAZORPAY_KEY_ID')).trim();
    final bool devBanner = !release &&
        (showDevBannerOverride ??
            const bool.fromEnvironment('SHOW_DEV_BANNER', defaultValue: false));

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
      if (rzpKey.isEmpty || rzpKey == 'rzp_test_demo') {
        throw StateError(
          'Release build requires an explicit Razorpay public key via '
          '--dart-define=RAZORPAY_KEY_ID=rzp_test_... (never the demo placeholder).',
        );
      }
      // GAP-039: API/payment environment matching. Non-production backend
      // hosts must pair with test keys; production hosts must pair with live keys.
      final host = uri.host.toLowerCase();
      final isNonProdBackend = host.contains('staging') ||
          host.contains('dev') ||
          host == 'localhost' ||
          host == '127.0.0.1';
      if (isNonProdBackend && !rzpKey.startsWith('rzp_test_')) {
        throw StateError(
          'Non-production backend ($host) requires an rzp_test_ Razorpay key.',
        );
      }
      if (!isNonProdBackend && rzpKey.startsWith('rzp_test_')) {
        throw StateError(
          'Production backend ($host) requires a live rzp_live_ Razorpay key.',
        );
      }
      return AppConfig(baseUrl: envUrl, isRelease: true, razorpayKeyId: rzpKey);
    }

    // Debug / Profile mode fallback
    if (envUrl.isNotEmpty) {
      return AppConfig(
        baseUrl: envUrl,
        isRelease: false,
        razorpayKeyId: rzpKey,
        showDevBanner: devBanner,
      );
    }

    // Platform-appropriate local defaults for emulator/simulator development
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      return AppConfig(
        baseUrl: 'http://10.0.2.2:8000',
        isRelease: false,
        razorpayKeyId: rzpKey,
        showDevBanner: devBanner,
      );
    }

    return AppConfig(
      baseUrl: 'http://localhost:8000',
      isRelease: false,
      razorpayKeyId: rzpKey,
      showDevBanner: devBanner,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AppConfig &&
          runtimeType == other.runtimeType &&
          baseUrl == other.baseUrl &&
          isRelease == other.isRelease &&
          razorpayKeyId == other.razorpayKeyId &&
          showDevBanner == other.showDevBanner;

  @override
  int get hashCode =>
      Object.hash(baseUrl, isRelease, razorpayKeyId, showDevBanner);

  @override
  String toString() =>
      'AppConfig(baseUrl: $baseUrl, isRelease: $isRelease, showDevBanner: $showDevBanner)';
}

/// Riverpod provider for application configuration.
final appConfigProvider = Provider<AppConfig>((ref) {
  return AppConfig.fromEnvironment();
});

