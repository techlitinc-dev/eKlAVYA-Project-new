import 'package:flutter_test/flutter_test.dart';
import 'package:eklavya_app/core/config/app_config.dart';
import 'package:eklavya_app/features/payment/data/datasources/razorpay_gateway.dart';

void main() {
  group('GAP-039: AppConfig release payment validation', () {
    test('release without Razorpay key fails deliberately', () {
      expect(
        () => AppConfig.fromEnvironment(
          rawBaseUrl: 'https://app.eklavya.in',
          rawRazorpayKeyId: '',
          isReleaseOverride: true,
        ),
        throwsA(isA<StateError>()),
      );
    });

    test('release with demo placeholder key fails deliberately', () {
      expect(
        () => AppConfig.fromEnvironment(
          rawBaseUrl: 'https://app.eklavya.in',
          rawRazorpayKeyId: 'rzp_test_demo',
          isReleaseOverride: true,
        ),
        throwsA(isA<StateError>()),
      );
    });

    test('staging backend rejects live keys; production rejects test keys', () {
      expect(
        () => AppConfig.fromEnvironment(
          rawBaseUrl: 'https://staging.eklavya.in',
          rawRazorpayKeyId: 'rzp_live_abc123',
          isReleaseOverride: true,
        ),
        throwsA(isA<StateError>()),
      );
      expect(
        () => AppConfig.fromEnvironment(
          rawBaseUrl: 'https://app.eklavya.in',
          rawRazorpayKeyId: 'rzp_test_abc123',
          isReleaseOverride: true,
        ),
        throwsA(isA<StateError>()),
      );
    });

    test('valid release configuration succeeds', () {
      final cfg = AppConfig.fromEnvironment(
        rawBaseUrl: 'https://app.eklavya.in',
        rawRazorpayKeyId: 'rzp_live_abc123',
        isReleaseOverride: true,
      );
      expect(cfg.razorpayKeyId, 'rzp_live_abc123');
      expect(cfg.isRelease, isTrue);
    });
  });

  group('GAP-039: RazorpayGatewayImpl key guard', () {
    test('missing or demo key fails without opening checkout', () async {
      final gateway = RazorpayGatewayImpl();
      final outcome = await gateway.checkout(
        orderId: 'order_x',
        amountPaise: 99900,
        currency: 'INR',
        name: 'eKlAVYA',
        description: 'Premium',
        keyId: 'rzp_test_demo',
      );
      expect(outcome, isA<RazorpayFailure>());
      expect((outcome as RazorpayFailure).message, contains('not configured'));
    });
  });
}
