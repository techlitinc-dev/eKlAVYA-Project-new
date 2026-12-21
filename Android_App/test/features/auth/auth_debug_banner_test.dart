import 'package:eklavya_app/core/config/app_config.dart';
import 'package:eklavya_app/core/design_system/eklavya_theme.dart';
import 'package:eklavya_app/core/network/api_result.dart';
import 'package:eklavya_app/features/auth/domain/repositories/auth_repository.dart';
import 'package:eklavya_app/features/auth/domain/repositories/session_repository.dart';
import 'package:eklavya_app/features/auth/presentation/pages/child_login_page.dart';
import 'package:eklavya_app/features/auth/presentation/providers/auth_providers.dart';
import 'package:eklavya_app/features/auth/presentation/widgets/auth_debug_banner.dart';
import 'package:eklavya_app/features/parent/data/dto/parent_dtos.dart';
import 'package:eklavya_app/features/parent/domain/repositories/parent_repository.dart';
import 'package:eklavya_app/features/parent/presentation/pages/parent_forgot_password_page.dart';
import 'package:eklavya_app/features/parent/presentation/pages/parent_login_page.dart';
import 'package:eklavya_app/features/parent/presentation/pages/parent_register_page.dart';
import 'package:eklavya_app/features/parent/presentation/pages/verify_email_page.dart';
import 'package:eklavya_app/features/parent/presentation/pages/verify_phone_page.dart';
import 'package:eklavya_app/features/parent/presentation/pages/welcome_page.dart';
import 'package:eklavya_app/features/parent/presentation/providers/parent_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart' hide VerificationResult;

class _MockParentRepository extends Mock implements ParentRepository {}

class _MockSessionRepository extends Mock implements SessionRepository {}

class _MockAuthRepository extends Mock implements AuthRepository {}

void main() {
  late _MockParentRepository parentRepo;
  late _MockSessionRepository sessionRepo;
  late _MockAuthRepository authRepo;

  setUp(() {
    parentRepo = _MockParentRepository();
    sessionRepo = _MockSessionRepository();
    authRepo = _MockAuthRepository();

    when(() => parentRepo.sendEmailCode(any())).thenAnswer(
      (_) async => const ApiSuccess(
        EmailVerificationSendResponse(message: 'Sent', code: 'ABC123'),
      ),
    );
    when(() => parentRepo.sendPhoneOtp(any())).thenAnswer(
      (_) async => const ApiSuccess(
        PhoneOtpSendResponse(message: 'Sent', otp: '123456'),
      ),
    );
  });

  Widget wrapWithScope(Widget child, AppConfig config) {
    return ProviderScope(
      overrides: [
        appConfigProvider.overrideWithValue(config),
        parentRepositoryProvider.overrideWithValue(parentRepo),
        sessionRepositoryProvider.overrideWithValue(sessionRepo),
        authRepositoryProvider.overrideWithValue(authRepo),
      ],
      child: MaterialApp(
        theme: EklavyaTheme.lightTheme,
        home: child,
      ),
    );
  }

  group('AppConfig.showDevBanner & AuthDebugBanner', () {
    test('AppConfig.fromEnvironment honours showDevBannerOverride only outside release',
        () {
      final debugOn = AppConfig.fromEnvironment(
        isReleaseOverride: false,
        showDevBannerOverride: true,
        rawBaseUrl: 'http://10.0.2.2:8000',
      );
      expect(debugOn.showDevBanner, isTrue);

      final debugOff = AppConfig.fromEnvironment(
        isReleaseOverride: false,
        showDevBannerOverride: false,
        rawBaseUrl: 'http://10.0.2.2:8000',
      );
      expect(debugOff.showDevBanner, isFalse);

      final releaseSuppressed = AppConfig.fromEnvironment(
        isReleaseOverride: true,
        showDevBannerOverride: true,
        rawBaseUrl: 'https://api.eklavya.example.com',
        rawRazorpayKeyId: 'rzp_live_123456',
      );
      expect(releaseSuppressed.showDevBanner, isFalse);
    });

    testWidgets('hides banner when SHOW_DEV_BANNER is off or isRelease is true',
        (tester) async {
      await tester.pumpWidget(
        wrapWithScope(
          const Scaffold(body: AuthDebugBanner()),
          const AppConfig(
            baseUrl: 'http://10.0.2.2:8000',
            isRelease: false,
            showDevBanner: false,
          ),
        ),
      );
      expect(find.byKey(const Key('auth_debug_banner')), findsNothing);
      expect(find.textContaining('10.0.2.2'), findsNothing);

      await tester.pumpWidget(
        wrapWithScope(
          const Scaffold(body: AuthDebugBanner()),
          const AppConfig(
            baseUrl: 'https://api.eklavya.example.com',
            isRelease: true,
            showDevBanner: true,
          ),
        ),
      );
      expect(find.byKey(const Key('auth_debug_banner')), findsNothing);
      expect(find.textContaining('api.eklavya.example.com'), findsNothing);
    });

    testWidgets('shows base URL and debug mode when SHOW_DEV_BANNER is on',
        (tester) async {
      await tester.pumpWidget(
        wrapWithScope(
          const Scaffold(body: AuthDebugBanner()),
          const AppConfig(
            baseUrl: 'http://192.168.1.42:8000',
            isRelease: false,
            showDevBanner: true,
          ),
        ),
      );

      expect(find.byKey(const Key('auth_debug_banner')), findsOneWidget);
      expect(find.text('DEV QA'), findsOneWidget);
      expect(
        find.text('Mode: debug • http://192.168.1.42:8000'),
        findsOneWidget,
      );
    });
  });

  group('Auth pages dev banner flag on/off visibility', () {
    final authPages = <(String, Widget Function())>[
      ('WelcomePage', () => const WelcomePage()),
      ('ParentLoginPage', () => const ParentLoginPage()),
      ('ParentRegisterPage', () => const ParentRegisterPage()),
      (
        'VerifyEmailPage',
        () => const VerifyEmailPage(
              email: 'qa@example.com',
              phone: '9876543210',
            ),
      ),
      ('VerifyPhonePage', () => const VerifyPhonePage(phone: '9876543210')),
      ('ParentForgotPasswordPage', () => const ParentForgotPasswordPage()),
      ('ChildLoginPage', () => const ChildLoginPage()),
    ];

    for (final (name, builder) in authPages) {
      testWidgets('$name toggles banner cleanly with flag on/off',
          (tester) async {
        await tester.binding.setSurfaceSize(const Size(1080, 1920));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(
          wrapWithScope(
            builder(),
            const AppConfig(
              baseUrl: 'http://qa-farm.local:8000',
              isRelease: false,
              showDevBanner: false,
            ),
          ),
        );
        await tester.pump();
        expect(find.byKey(const Key('auth_debug_banner')), findsNothing);
        expect(find.textContaining('qa-farm.local:8000'), findsNothing);

        await tester.pumpWidget(
          wrapWithScope(
            builder(),
            const AppConfig(
              baseUrl: 'http://qa-farm.local:8000',
              isRelease: false,
              showDevBanner: true,
            ),
          ),
        );
        await tester.pump();
        expect(find.byKey(const Key('auth_debug_banner')), findsOneWidget);
        expect(
          find.text('Mode: debug • http://qa-farm.local:8000'),
          findsOneWidget,
        );
      });
    }
  });
}
