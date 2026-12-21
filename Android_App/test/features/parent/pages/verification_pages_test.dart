import 'package:eklavya_app/core/design_system/eklavya_theme.dart';
import 'package:eklavya_app/core/network/api_error.dart';
import 'package:eklavya_app/core/network/api_result.dart';
import 'package:eklavya_app/features/parent/data/dto/parent_dtos.dart';
import 'package:eklavya_app/features/parent/domain/repositories/parent_repository.dart';
import 'package:eklavya_app/features/parent/presentation/pages/verify_email_page.dart';
import 'package:eklavya_app/features/parent/presentation/pages/verify_phone_page.dart';
import 'package:eklavya_app/features/parent/presentation/providers/parent_providers.dart';
import 'package:eklavya_app/router/routes.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

class MockParentRepository extends Mock implements ParentRepository {}

void main() {
  late MockParentRepository repo;

  setUp(() {
    repo = MockParentRepository();
  });

  Widget buildRouterApp({required String initialLocation}) {
    final router = GoRouter(
      initialLocation: initialLocation,
      routes: [
        GoRoute(
          path: AppRoutes.parentVerifyEmail,
          builder: (context, state) => VerifyEmailPage(
            email: state.uri.queryParameters['email'] ?? '',
            phone: state.uri.queryParameters['phone'] ?? '',
          ),
        ),
        GoRoute(
          path: AppRoutes.parentVerifyPhone,
          builder: (context, state) => VerifyPhonePage(
            phone: state.uri.queryParameters['phone'] ?? '',
          ),
        ),
        GoRoute(
          path: AppRoutes.parentLogin,
          builder: (context, state) => const Scaffold(body: Text('ParentLogin')),
        ),
        GoRoute(
          path: AppRoutes.parentRegister,
          builder: (context, state) =>
              const Scaffold(body: Text('ParentRegister')),
        ),
      ],
    );

    return ProviderScope(
      overrides: [
        parentRepositoryProvider.overrideWithValue(repo),
      ],
      child: MaterialApp.router(
        theme: EklavyaTheme.lightTheme,
        routerConfig: router,
      ),
    );
  }

  group('VerifyEmailPage Task 4.5', () {
    testWidgets(
      'auto-submits on 6th character, disables resend during cooldown, and advances to VerifyPhonePage',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(600, 1200));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        when(() => repo.sendEmailCode('parent@example.com')).thenAnswer(
          (_) async => const ApiSuccess(
            EmailVerificationSendResponse(message: 'Sent', code: 'A1B2C3'),
          ),
        );
        when(() => repo.confirmEmailCode('parent@example.com', 'A1B2C3'))
            .thenAnswer(
          (_) async => const ApiSuccess(
            VerificationResponse(verified: true, message: 'Verified'),
          ),
        );
        when(() => repo.sendPhoneOtp('+919876543210')).thenAnswer(
          (_) async => const ApiSuccess(
            PhoneOtpSendResponse(message: 'OTP sent', otp: '654321'),
          ),
        );

        await tester.pumpWidget(
          buildRouterApp(
            initialLocation:
                '${AppRoutes.parentVerifyEmail}?email=parent%40example.com&phone=%2B919876543210',
          ),
        );
        await tester.pump();
        await tester.pump();

        expect(find.text('Resend Code (60s)'), findsOneWidget);
        expect(find.text('Change email'), findsOneWidget);

        await tester.enterText(find.byType(TextField), 'a1b2c3');
        await tester.pumpAndSettle();

        verify(() => repo.confirmEmailCode('parent@example.com', 'A1B2C3'))
            .called(1);
        expect(find.text('Enter 6-Digit OTP'), findsOneWidget);
      },
    );

    testWidgets('shows error when email code is rejected and stays on page',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(600, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      when(() => repo.sendEmailCode('parent@example.com')).thenAnswer(
        (_) async => const ApiSuccess(
          EmailVerificationSendResponse(message: 'Sent'),
        ),
      );
      when(() => repo.confirmEmailCode('parent@example.com', 'WRONG1'))
          .thenAnswer(
        (_) async => const ApiFailure(
          ApiError(
            code: 'INVALID_CODE',
            message: 'Invalid or expired verification code.',
            httpStatus: 400,
            type: ApiErrorType.validation,
          ),
        ),
      );

      await tester.pumpWidget(
        buildRouterApp(
          initialLocation:
              '${AppRoutes.parentVerifyEmail}?email=parent%40example.com',
        ),
      );
      await tester.pump();

      await tester.enterText(find.byType(TextField), 'WRONG1');
      await tester.pumpAndSettle();

      expect(
        find.text('Invalid or expired verification code.'),
        findsOneWidget,
      );
      expect(find.text('Check Your Email'), findsOneWidget);
    });
  });

  group('VerifyPhonePage Task 4.5', () {
    testWidgets(
      'auto-submits 6-digit OTP and navigates to /parent/login with snackbar',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(600, 1200));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        when(() => repo.sendPhoneOtp('+919876543210')).thenAnswer(
          (_) async => const ApiSuccess(
            PhoneOtpSendResponse(message: 'OTP sent', otp: '654321'),
          ),
        );
        when(() => repo.confirmPhoneOtp('+919876543210', '654321')).thenAnswer(
          (_) async => const ApiSuccess(
            VerificationResponse(verified: true, message: 'Phone verified'),
          ),
        );

        await tester.pumpWidget(
          buildRouterApp(
            initialLocation:
                '${AppRoutes.parentVerifyPhone}?phone=%2B919876543210',
          ),
        );
        await tester.pump();
        await tester.pump();

        expect(find.text('Resend OTP (60s)'), findsOneWidget);

        await tester.enterText(find.byType(TextField), '654321');
        await tester.pumpAndSettle();

        verify(() => repo.confirmPhoneOtp('+919876543210', '654321')).called(1);
        expect(find.text('ParentLogin'), findsOneWidget);
        expect(find.text('Account verified — log in'), findsOneWidget);
      },
    );

    testWidgets('Change phone number link routes back to /parent/register',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(600, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      when(() => repo.sendPhoneOtp('+919876543210')).thenAnswer(
        (_) async => const ApiSuccess(
          PhoneOtpSendResponse(message: 'OTP sent'),
        ),
      );

      await tester.pumpWidget(
        buildRouterApp(
          initialLocation:
              '${AppRoutes.parentVerifyPhone}?phone=%2B919876543210',
        ),
      );
      await tester.pump();

      await tester.tap(find.text('Change phone number'));
      await tester.pumpAndSettle();

      expect(find.text('ParentRegister'), findsOneWidget);
    });
  });
}
