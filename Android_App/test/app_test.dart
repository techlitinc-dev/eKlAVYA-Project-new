import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:eklavya_app/app.dart';
import 'package:eklavya_app/core/config/app_config.dart';
import 'package:eklavya_app/core/design_system/eklavya_theme.dart';
import 'package:eklavya_app/core/design_system/glass_page_background.dart';
import 'package:eklavya_app/core/logging/app_logger.dart';
import 'package:eklavya_app/core/session/session_providers.dart';
import 'package:eklavya_app/features/parent/presentation/pages/welcome_page.dart';
import 'package:eklavya_app/main.dart' as entry;
import 'helpers/fake_secure_storage.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeSecureStorage fakeSecure;
  late SharedPreferences prefs;

  setUp(() async {
    fakeSecure = FakeSecureStorage();
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    AppLogger.debugPrinterOverride = null;
    AppLogger.isDebugOverride = null;
  });

  tearDown(() {
    AppLogger.debugPrinterOverride = null;
    AppLogger.isDebugOverride = null;
  });

  group('EklavyaApp initialization & wiring', () {
    testWidgets(
      'boots to /welcome with EklavyaTheme (#8B5CF6) and GlassPageBackground without errors',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(1080, 1920));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appConfigProvider.overrideWithValue(
                const AppConfig(
                  baseUrl: 'http://10.0.2.2:8000',
                  isRelease: false,
                ),
              ),
              secureStorageProvider.overrideWithValue(fakeSecure),
              sharedPreferencesProvider.overrideWithValue(prefs),
            ],
            child: const EklavyaApp(staticBackgroundOrbs: true),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        expect(tester.takeException(), isNull);
        expect(find.byType(GlassPageBackground), findsWidgets);
        expect(find.byType(WelcomePage), findsOneWidget);
        expect(find.text('eKlAVYA'), findsOneWidget);
        expect(find.text('Parent Log In'), findsOneWidget);
        expect(find.text('Child / Student Sign-in'), findsOneWidget);

        final welcomeContext = tester.element(find.byType(WelcomePage));
        final theme = Theme.of(welcomeContext);
        expect(theme.brightness, Brightness.light);
        expect(theme.colorScheme.primary, const Color(0xFF8B5CF6));
        expect(theme.extension<EklavyaThemeExtension>(), isNotNull);
      },
    );

    testWidgets('navigates from /welcome to /parent/login cleanly', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1080, 1920));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appConfigProvider.overrideWithValue(
              const AppConfig(
                baseUrl: 'http://10.0.2.2:8000',
                isRelease: false,
              ),
            ),
            secureStorageProvider.overrideWithValue(fakeSecure),
            sharedPreferencesProvider.overrideWithValue(prefs),
          ],
          child: const EklavyaApp(staticBackgroundOrbs: true),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      await tester.tap(find.text('Parent Log In'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(tester.takeException(), isNull);
      expect(find.text('Parent Login'), findsOneWidget);
    });
  });

  group('AppLogger & global error handler', () {
    test('redacts tokens, secrets, API keys, and emails in debug mode', () {
      final emitted = <String>[];
      AppLogger.isDebugOverride = true;
      AppLogger.debugPrinterOverride = emitted.add;

      AppLogger.debug(
        'Login payload token=abc12345 password=mysecretpass '
        'Bearer jwt_secret_token email user@example.com '
        'key rzp_live_supersecret99 AIzaSyDummySecretKey123',
        tag: 'auth',
      );
      AppLogger.info('Ready', tag: 'startup');
      AppLogger.warning('Slow network', tag: 'net');
      AppLogger.error(
        'Failure',
        tag: 'net',
        error: StateError('token=secret_val'),
        stackTrace: StackTrace.current,
      );

      expect(emitted, hasLength(4));
      final combined = emitted.join('\n');
      expect(combined, contains('[eklavya/auth][DEBUG]'));
      expect(combined, contains('[eklavya/startup][INFO]'));
      expect(combined, contains('[eklavya/net][WARNING]'));
      expect(combined, contains('[eklavya/net][ERROR]'));
      expect(combined, isNot(contains('abc12345')));
      expect(combined, isNot(contains('mysecretpass')));
      expect(combined, isNot(contains('jwt_secret_token')));
      expect(combined, isNot(contains('user@example.com')));
      expect(combined, isNot(contains('supersecret99')));
      expect(combined, isNot(contains('DummySecretKey123')));
      expect(combined, isNot(contains('secret_val')));
      expect(combined, contains('[REDACTED]'));
    });

    test('is a no-op when debug logging is disabled (release mode)', () {
      final emitted = <String>[];
      AppLogger.isDebugOverride = false;
      AppLogger.debugPrinterOverride = emitted.add;

      AppLogger.debug('debug msg');
      AppLogger.info('info msg');
      AppLogger.warning('warn msg');
      AppLogger.error('error msg', error: StateError('boom'));

      expect(emitted, isEmpty);
    });

    test('configureGlobalErrorHandlers wires FlutterError.onError to AppLogger', () {
      final prevHandler = FlutterError.onError;
      addTearDown(() => FlutterError.onError = prevHandler);

      final emitted = <String>[];
      AppLogger.isDebugOverride = true;
      AppLogger.debugPrinterOverride = emitted.add;

      entry.configureGlobalErrorHandlers();
      FlutterError.onError!(
        FlutterErrorDetails(
          exception: StateError('Framework error with Bearer secret_tok'),
          stack: StackTrace.current,
        ),
      );

      expect(emitted, isNotEmpty);
      expect(emitted.first, contains('[eklavya/flutter][ERROR]'));
      expect(emitted.first, isNot(contains('secret_tok')));
    });
  });
}
