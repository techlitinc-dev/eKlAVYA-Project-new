import 'package:eklavya_app/app.dart';
import 'package:eklavya_app/core/config/app_config.dart';
import 'package:eklavya_app/core/session/secure_session_storage.dart';
import 'package:eklavya_app/core/session/session_manager.dart';
import 'package:eklavya_app/core/session/session_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/fake_secure_storage.dart';

void main() {
  group('Task 15.4 release boot guard widget tests', () {
    Future<void> pumpWithReleaseConfig(
      WidgetTester tester, {
      required String rawBaseUrl,
      required String rawRazorpayKeyId,
    }) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final sessionManager = SessionManagerImpl(
        SecureSessionStorage(
          secureStorage: FakeSecureStorage(),
          preferences: prefs,
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            sessionManagerProvider.overrideWithValue(sessionManager),
            appConfigProvider.overrideWith(
              (ref) => AppConfig.fromEnvironment(
                rawBaseUrl: rawBaseUrl,
                rawRazorpayKeyId: rawRazorpayKeyId,
                isReleaseOverride: true,
              ),
            ),
          ],
          child: const EklavyaApp(),
        ),
      );
      await tester.pump();
    }

    testWidgets('refuses to boot in release mode with http:// base URL',
        (tester) async {
      await pumpWithReleaseConfig(
        tester,
        rawBaseUrl: 'http://app.eklavya.in',
        rawRazorpayKeyId: 'rzp_live_abc123',
      );
      expect(tester.takeException(), isNotNull);
    });

    testWidgets('refuses to boot in release mode with demo Razorpay key',
        (tester) async {
      await pumpWithReleaseConfig(
        tester,
        rawBaseUrl: 'https://app.eklavya.in',
        rawRazorpayKeyId: 'rzp_test_demo',
      );
      expect(tester.takeException(), isNotNull);
    });

    testWidgets(
        'boots cleanly in release mode with https:// base URL and live key',
        (tester) async {
      await pumpWithReleaseConfig(
        tester,
        rawBaseUrl: 'https://app.eklavya.in',
        rawRazorpayKeyId: 'rzp_live_abc123',
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.takeException(), isNull);
      expect(find.text('eKlAVYA'), findsOneWidget);
    });
  });
}
