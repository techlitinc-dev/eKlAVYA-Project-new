import 'package:eklavya_app/core/design_system/components/error_state.dart';
import 'package:eklavya_app/core/design_system/eklavya_theme.dart';
import 'package:eklavya_app/core/network/api_error.dart';
import 'package:eklavya_app/core/network/api_result.dart';
import 'package:eklavya_app/core/session/session.dart';
import 'package:eklavya_app/features/auth/data/dto/auth_dtos.dart';
import 'package:eklavya_app/features/auth/domain/repositories/session_repository.dart';
import 'package:eklavya_app/features/auth/presentation/providers/auth_providers.dart';
import 'package:eklavya_app/features/parent/data/dto/parent_dtos.dart';
import 'package:eklavya_app/features/parent/domain/repositories/parent_repository.dart';
import 'package:eklavya_app/features/parent/presentation/pages/parent_register_page.dart';
import 'package:eklavya_app/features/parent/presentation/providers/parent_providers.dart';
import 'package:eklavya_app/router/routes.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

class MockParentRepository extends Mock implements ParentRepository {}

class MockSessionRepository extends Mock implements SessionRepository {}

void main() {
  late MockParentRepository parentRepo;
  late MockSessionRepository sessionRepo;

  setUpAll(() {
    registerFallbackValue(
      const SimpleRegisterRequest(
        name: 'Fallback',
        emailAddress: 'fallback@example.com',
        password: 'Password123',
        repeatPassword: 'Password123',
        mobileNumber: '+919876543210',
      ),
    );
  });

  setUp(() {
    parentRepo = MockParentRepository();
    sessionRepo = MockSessionRepository();
  });

  Widget buildApp({String? onVerifyReachedEmail}) {
    final router = GoRouter(
      initialLocation: AppRoutes.parentRegister,
      routes: [
        GoRoute(
          path: AppRoutes.parentRegister,
          builder: (context, state) => const ParentRegisterPage(),
        ),
        GoRoute(
          path: AppRoutes.parentVerifyEmail,
          builder: (context, state) {
            final email = state.uri.queryParameters['email'] ?? '';
            return Scaffold(body: Text('VerifyEmail:$email'));
          },
        ),
        GoRoute(
          path: AppRoutes.parentLogin,
          builder: (context, state) => const Scaffold(body: Text('LoginPage')),
        ),
      ],
    );

    return ProviderScope(
      overrides: [
        parentRepositoryProvider.overrideWithValue(parentRepo),
        sessionRepositoryProvider.overrideWithValue(sessionRepo),
      ],
      child: MaterialApp.router(
        theme: EklavyaTheme.lightTheme,
        routerConfig: router,
      ),
    );
  }

  Future<void> fillValidForm(WidgetTester tester) async {
    await tester.enterText(find.byType(TextField).at(0), 'Rajesh Sharma');
    await tester.enterText(find.byType(TextField).at(1), 'rajesh@example.com');
    await tester.enterText(find.byType(TextField).at(2), '9876543210');
    await tester.enterText(find.byType(TextField).at(3), 'Password123');
    await tester.enterText(find.byType(TextField).at(4), 'Password123');
    await tester.pump();
  }

  group('ParentRegisterPage Task 4.4 parity', () {
    testWidgets('shows inline validation messages for invalid inputs', (tester) async {
      await tester.binding.setSurfaceSize(const Size(600, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(buildApp());
      await tester.pump();

      await tester.enterText(find.byType(TextField).at(0), 'A');
      await tester.enterText(find.byType(TextField).at(1), 'bad-email');
      await tester.enterText(find.byType(TextField).at(2), '12345');
      await tester.enterText(find.byType(TextField).at(3), 'short');
      await tester.enterText(find.byType(TextField).at(4), 'different');
      await tester.pump();

      expect(find.text('Full name must be between 2 and 100 characters.'), findsOneWidget);
      expect(find.text('Please enter a valid email address.'), findsOneWidget);
      expect(
        find.text(
          'Enter a valid 10-digit Indian mobile number (starts with 6, 7, 8 or 9).',
        ),
        findsOneWidget,
      );
      expect(find.text('Password must be at least 8 characters long.'), findsOneWidget);
      expect(find.text('Passwords do not match.'), findsOneWidget);
    });

    testWidgets('submits normalized +91 mobile and navigates to /parent/verify-email',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(600, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      when(() => parentRepo.registerSimple(any())).thenAnswer(
        (_) async => const ApiSuccess(
          AuthResponse(
            parentId: 'parent_1',
            email: 'rajesh@example.com',
            phone: '+919876543210',
            verificationRequired: true,
          ),
        ),
      );
      when(() => sessionRepo.loginWithEmail(any(), any())).thenAnswer(
        (_) async => const ApiSuccess(
          Session(
            token: 'jwt',
            refreshToken: 'ref',
            actorId: 'parent_1',
            isStudent: false,
            obtainedAtEpochMs: 1000,
            expiresInSeconds: 3600,
          ),
        ),
      );

      await tester.pumpWidget(buildApp());
      await fillValidForm(tester);

      await tester.ensureVisible(find.text('Create Account'));
      await tester.tap(find.text('Create Account'));
      await tester.pumpAndSettle();

      final captured = verify(() => parentRepo.registerSimple(captureAny()))
          .captured
          .single as SimpleRegisterRequest;
      expect(captured.mobileNumber, '+919876543210');
      expect(find.text('VerifyEmail:rajesh@example.com'), findsOneWidget);
    });

    testWidgets('maps 422 server field errors under the matching fields',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(600, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      when(() => parentRepo.registerSimple(any())).thenAnswer(
        (_) async => const ApiFailure(
          ApiError(
            code: 'VALIDATION_ERROR',
            message: 'Please fix the highlighted fields.',
            httpStatus: 422,
            type: ApiErrorType.validation,
            details: [
              {
                'loc': ['body', 'email_address'],
                'msg': 'This email is already registered.',
              },
              {
                'loc': ['body', 'mobile_number'],
                'msg': 'Mobile number already in use.',
              },
            ],
          ),
        ),
      );

      await tester.pumpWidget(buildApp());
      await fillValidForm(tester);

      await tester.ensureVisible(find.text('Create Account'));
      await tester.tap(find.text('Create Account'));
      await tester.pumpAndSettle();

      expect(find.text('This email is already registered.'), findsOneWidget);
      expect(find.text('Mobile number already in use.'), findsOneWidget);
    });

    testWidgets('renders ErrorState inline banner with Retry on network failure',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(600, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      when(() => parentRepo.registerSimple(any())).thenAnswer(
        (_) async => const ApiFailure(
          ApiError(
            code: 'NETWORK_UNAVAILABLE',
            message: 'Unable to connect to the server.',
            httpStatus: 0,
            type: ApiErrorType.network,
          ),
        ),
      );

      await tester.pumpWidget(buildApp());
      await fillValidForm(tester);

      await tester.ensureVisible(find.text('Create Account'));
      await tester.tap(find.text('Create Account'));
      await tester.pumpAndSettle();

      expect(find.byType(ErrorState), findsOneWidget);
      expect(find.text('Unable to connect to the server.'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
    });
  });
}
