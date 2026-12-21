import 'package:flutter_test/flutter_test.dart';
import 'package:eklavya_app/core/config/app_config.dart';

void main() {
  group('AppConfig', () {
    test('debug mode allows explicit custom base URL', () {
      final config = AppConfig.fromEnvironment(
        rawBaseUrl: 'http://192.168.1.50:8000',
        isReleaseOverride: false,
      );

      expect(config.baseUrl, 'http://192.168.1.50:8000');
      expect(config.isRelease, isFalse);
    });

    test('debug mode defaults to localhost when URL is empty', () {
      final config = AppConfig.fromEnvironment(
        rawBaseUrl: '',
        isReleaseOverride: false,
      );

      expect(config.baseUrl, anyOf('http://10.0.2.2:8000', 'http://localhost:8000'));
      expect(config.isRelease, isFalse);
    });

    test('release mode requires explicit HTTPS base URL', () {
      final config = AppConfig.fromEnvironment(
        rawBaseUrl: 'https://api.eklavya.ai',
        rawRazorpayKeyId: 'rzp_live_abc123',
        isReleaseOverride: true,
      );

      expect(config.baseUrl, 'https://api.eklavya.ai');
      expect(config.isRelease, isTrue);
    });

    test('release mode accepts https://api.example.com with live key', () {
      final config = AppConfig.fromEnvironment(
        rawBaseUrl: 'https://api.example.com',
        rawRazorpayKeyId: 'rzp_live_example123',
        isReleaseOverride: true,
      );

      expect(config.baseUrl, 'https://api.example.com');
      expect(config.razorpayKeyId, 'rzp_live_example123');
      expect(config.isRelease, isTrue);
    });

    test('release mode throws StateError when base URL is missing', () {
      expect(
        () => AppConfig.fromEnvironment(
          rawBaseUrl: '',
          isReleaseOverride: true,
        ),
        throwsStateError,
      );
    });

    test('release mode throws StateError when base URL is not HTTPS', () {
      expect(
        () => AppConfig.fromEnvironment(
          rawBaseUrl: 'http://api.eklavya.ai',
          isReleaseOverride: true,
        ),
        throwsStateError,
      );
    });
  });
}

