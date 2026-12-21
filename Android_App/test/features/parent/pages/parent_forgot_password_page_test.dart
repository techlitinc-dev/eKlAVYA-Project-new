import 'package:eklavya_app/core/design_system/eklavya_theme.dart';
import 'package:eklavya_app/core/network/api_error.dart';
import 'package:eklavya_app/core/network/api_result.dart';
import 'package:eklavya_app/features/auth/domain/models/verification_result.dart';
import 'package:eklavya_app/features/auth/domain/repositories/auth_repository.dart';
import 'package:eklavya_app/features/auth/presentation/controllers/forgot_password_controller.dart';
import 'package:eklavya_app/features/auth/presentation/providers/auth_providers.dart';
import 'package:eklavya_app/features/parent/presentation/pages/parent_forgot_password_page.dart';
import 'package:eklavya_app/router/routes.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart' hide VerificationResult;

class MockAuthRepository extends Mock implements AuthRepository {}

void main() {
  late MockAuthRepository authRepo;

  setUp(() {
    authRepo = MockAuthRepository();
  });

  Widget buildApp({int cooldownSeconds = 3}) {
    final router = GoRouter(
      initialLocation: AppRoutes.parentForgotPassword,
      routes: [
        GoRoute(
          path: AppRoutes.parentForgotPassword,
          builder: (context, state) => const ParentForgotPasswordPage(),
        ),
        GoRoute(
          path: AppRoutes.parentLogin,
          builder: (context, state) =>
              const Scaffold(body: Text('ParentLoginRoute')),
        ),
      ],
    );

    return ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWithValue(authRepo),
        forgotPasswordControllerProvider.overrideWith(
          (ref) => ForgotPasswordController(
            repository: authRepo,
            cooldownSeconds: cooldownSeconds,
            tickInterval: const Duration(milliseconds: 25),
          ),
        ),
      ],
      child: MaterialApp.router(
        theme: EklavyaTheme.lightTheme,
        routerConfig: router,
      ),
    );
  }

  group('ParentForgotPasswordPage Task 4.7', () {
    testWidgets(
      'completes 2-step reset flow, handles wrong code error, and navigates to /parent/login',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(600, 1200));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        when(() => authRepo.forgotPassword('parent@example.com')).thenAnswer(
          (_) async => const ApiSuccess(
            VerificationResult(
              target: 'parent@example.com',
              sent: true,
              devCode: '9ABC12',
              message: 'Password reset code sent to your email',
            ),
          ),
        );
        when(
          () => authRepo.resetPassword(
            email: 'parent@example.com',
            code: 'WRONG1',
            newPassword: 'Password123',
          ),
        ).thenAnswer(
          (_) async => const ApiFailure(
            ApiError(
              code: 'BAD_REQUEST',
              message: 'Invalid reset code.',
              httpStatus: 400,
              type: ApiErrorType.validation,
            ),
          ),
        );
        when(
          () => authRepo.resetPassword(
            email: 'parent@example.com',
            code: '9ABC12',
            newPassword: 'Password123',
          ),
        ).thenAnswer(
          (_) async => const ApiSuccess('Password reset successfully.'),
        );

        await tester.pumpWidget(buildApp());

        // Step 1: invalid email inline validation
        await tester.enterText(find.byType(TextField), 'bad');
        await tester.pump();
        expect(find.text('Please enter a valid email address.'), findsOneWidget);

        // Step 1: valid email -> requests reset code
        await tester.enterText(find.byType(TextField), 'parent@example.com');
        await tester.tap(find.text('Send Reset Code'));
        await tester.pumpAndSettle();

        expect(find.text('Enter Reset Code'), findsOneWidget);
        expect(find.text('Code: 9ABC12'), findsOneWidget);

        // Cooldown expires after tickInterval * 3
        await tester.pump(const Duration(milliseconds: 120));
        expect(find.text('Resend Code'), findsOneWidget);

        // Step 2: wrong code shows honest error
        await tester.enterText(find.byType(TextField).at(0), 'WRONG1');
        await tester.enterText(find.byType(TextField).at(1), 'Password123');
        await tester.enterText(find.byType(TextField).at(2), 'Password123');
        await tester.tap(find.text('Confirm Reset'));
        await tester.pumpAndSettle();

        expect(find.text('Invalid reset code.'), findsOneWidget);

        // Step 2: valid code completes reset -> Step 3 Done -> /parent/login
        await tester.enterText(find.byType(TextField).at(0), '9ABC12');
        await tester.tap(find.text('Confirm Reset'));
        await tester.pumpAndSettle();

        expect(find.text('Password Reset Complete'), findsOneWidget);
        expect(find.text('Password reset successfully.'), findsOneWidget);

        await tester.tap(find.text('Back to Login'));
        await tester.pumpAndSettle();
        expect(find.text('ParentLoginRoute'), findsOneWidget);
      },
    );
  });
}
