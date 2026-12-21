import 'package:eklavya_app/core/design_system/eklavya_theme.dart';
import 'package:eklavya_app/core/network/api_error.dart';
import 'package:eklavya_app/core/network/api_result.dart';
import 'package:eklavya_app/features/auth/presentation/controllers/cooldown_ticker.dart';
import 'package:eklavya_app/features/child/domain/models/child_profile.dart';
import 'package:eklavya_app/features/child/domain/repositories/child_repository.dart';
import 'package:eklavya_app/features/child/presentation/controllers/child_profiles_controller.dart';
import 'package:eklavya_app/features/child/presentation/controllers/link_child_controller.dart';
import 'package:eklavya_app/features/child/presentation/pages/children_list_page.dart';
import 'package:eklavya_app/features/child/presentation/pages/link_child_page.dart';
import 'package:eklavya_app/features/child/presentation/providers/child_providers.dart';
import 'package:eklavya_app/router/routes.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

class _MockChildRepository extends Mock implements ChildRepository {}

void main() {
  late _MockChildRepository repository;
  late List<ChildProfile> serverChildren;

  const linkedChild = ChildProfile(
    childId: 'child_linked_1',
    parentId: 'parent_1',
    name: 'Aarav Sharma',
    age: 16,
    grade: 11,
    currentLevel: 'intermediate',
    exam: 'JEE',
    username: 'aarav_jee',
    email: 'aarav@example.com',
  );

  setUp(() {
    repository = _MockChildRepository();
    serverChildren = <ChildProfile>[];
    when(() => repository.listChildren(parentId: 'parent_1'))
        .thenAnswer((_) async => ApiSuccess(List.of(serverChildren)));
  });

  Widget buildRouterTestApp({
    String initialLocation = AppRoutes.parentChildren,
    int cooldownSeconds = 2,
  }) {
    final router = GoRouter(
      initialLocation: initialLocation,
      routes: [
        GoRoute(
          path: AppRoutes.parentChildren,
          builder: (context, state) => const ChildrenListPage(),
        ),
        GoRoute(
          path: AppRoutes.parentChildrenLink,
          builder: (context, state) => const LinkChildPage(),
        ),
      ],
    );

    return ProviderScope(
      overrides: [
        childRepositoryProvider.overrideWithValue(repository),
        childProfilesControllerProvider.overrideWith(
          (ref) => ChildProfilesController(
            repository: repository,
            parentIdReader: () => 'parent_1',
          ),
        ),
        linkChildControllerProvider.overrideWith(
          (ref) => LinkChildController(
            repository: repository,
            parentIdReader: () => 'parent_1',
            cooldownDurationSeconds: cooldownSeconds,
            ticker: CooldownTicker(
              tickInterval: const Duration(milliseconds: 50),
            ),
          ),
        ),
      ],
      child: MaterialApp.router(
        theme: EklavyaTheme.lightTheme,
        routerConfig: router,
      ),
    );
  }

  group('LinkChildPage Task 5.4 OTP flow & GAP-006 protection', () {
    testWidgets(
        'completes full link flow, enforces GAP-006 no-OTP display, and updates children list',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(430, 932));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      when(
        () => repository.requestLinkOtp(
          parentId: 'parent_1',
          studentEmail: 'aarav_jee',
        ),
      ).thenAnswer(
        (_) async => const ApiSuccess(
          LinkOtpChallenge(
            message: 'Verification OTP sent to aarav@example.com',
            studentEmail: 'aarav@example.com',
            expiresInMinutes: 10,
            deliveryStatus: 'pending_provider',
          ),
        ),
      );

      when(
        () => repository.verifyLinkOtp(
          parentId: 'parent_1',
          studentEmail: 'aarav@example.com',
          otp: '482910',
        ),
      ).thenAnswer((_) async {
        serverChildren = <ChildProfile>[linkedChild];
        return const ApiSuccess(
          LinkChildOutcome(
            message: 'Student account successfully linked!',
            childId: 'child_linked_1',
            name: 'Aarav Sharma',
            email: 'aarav@example.com',
          ),
        );
      });

      await tester.pumpWidget(buildRouterTestApp());
      await tester.pumpAndSettle();
      expect(find.text('No Children Linked Yet'), findsOneWidget);

      await tester.tap(find.text('Link Existing'));
      await tester.pumpAndSettle();
      expect(find.text('Send Verification Code'), findsOneWidget);

      // Invalid short username stays on Step 1 with validation error.
      await tester.enterText(
        find.descendant(
          of: find.byKey(const Key('link_student_identifier_field')),
          matching: find.byType(TextField),
        ),
        'ab',
      );
      await tester.tap(find.byKey(const Key('request_link_otp_button')));
      await tester.pumpAndSettle();
      expect(
        find.text('Please enter a valid student username or email address.'),
        findsOneWidget,
      );

      // Valid student username -> Step 2 (no OTP code ever rendered).
      await tester.enterText(
        find.descendant(
          of: find.byKey(const Key('link_student_identifier_field')),
          matching: find.byType(TextField),
        ),
        'aarav_jee',
      );
      await tester.tap(find.byKey(const Key('request_link_otp_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 20));

      expect(find.text('Enter Student OTP'), findsOneWidget);
      expect(find.text('DEV ONLY'), findsNothing);
      expect(find.textContaining('482910'), findsNothing);
      expect(
        find.text(
          'For student privacy, the verification code is never displayed in this app.',
        ),
        findsOneWidget,
      );
      expect(find.text('Resend Code (2s)'), findsOneWidget);

      // Cooldown completes so Resend Code re-enables.
      await tester.pump(const Duration(milliseconds: 150));
      expect(find.text('Resend Code'), findsOneWidget);

      // Enter 6-digit OTP -> auto-submit verifies & returns to populated list.
      await tester.enterText(
        find.descendant(
          of: find.byKey(const Key('link_otp_input')),
          matching: find.byType(TextField),
        ),
        '482910',
      );
      await tester.pumpAndSettle();

      expect(find.text('Aarav Sharma linked to your account'), findsOneWidget);
      expect(find.text('Aarav Sharma'), findsOneWidget);
      expect(find.text('Linked'), findsOneWidget);
    });

    testWidgets(
        'renders student-not-found, wrong-code attempts remaining, and expired-code states',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(430, 932));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      // 1) Student not found -> 404 ErrorState on Step 1
      when(
        () => repository.requestLinkOtp(
          parentId: 'parent_1',
          studentEmail: 'missing@example.com',
        ),
      ).thenAnswer(
        (_) async => const ApiFailure(
          ApiError(
            code: 'NOT_FOUND',
            message: 'No student account found with that email.',
            httpStatus: 404,
            type: ApiErrorType.notFound,
          ),
        ),
      );

      when(
        () => repository.requestLinkOtp(
          parentId: 'parent_1',
          studentEmail: 'aarav@example.com',
        ),
      ).thenAnswer(
        (_) async => const ApiSuccess(
          LinkOtpChallenge(
            message: 'Sent',
            studentEmail: 'aarav@example.com',
            expiresInMinutes: 10,
          ),
        ),
      );

      // 2) Wrong code with attempts_remaining detail
      when(
        () => repository.verifyLinkOtp(
          parentId: 'parent_1',
          studentEmail: 'aarav@example.com',
          otp: '111111',
        ),
      ).thenAnswer(
        (_) async => const ApiFailure(
          ApiError(
            code: 'INVALID_OTP',
            message: 'Invalid verification code.',
            httpStatus: 400,
            type: ApiErrorType.validation,
            details: {'attempts_remaining': 3},
          ),
        ),
      );

      // 3) Expired code
      when(
        () => repository.verifyLinkOtp(
          parentId: 'parent_1',
          studentEmail: 'aarav@example.com',
          otp: '222222',
        ),
      ).thenAnswer(
        (_) async => const ApiFailure(
          ApiError(
            code: 'OTP_EXPIRED',
            message: 'Verification code has expired.',
            httpStatus: 400,
            type: ApiErrorType.validation,
          ),
        ),
      );

      await tester.pumpWidget(
        buildRouterTestApp(initialLocation: AppRoutes.parentChildrenLink),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.descendant(
          of: find.byKey(const Key('link_student_identifier_field')),
          matching: find.byType(TextField),
        ),
        'missing@example.com',
      );
      await tester.tap(find.byKey(const Key('request_link_otp_button')));
      await tester.pumpAndSettle();

      expect(find.text('Student Not Found'), findsOneWidget);
      expect(
        find.text('No student account found with that email.'),
        findsOneWidget,
      );

      // Valid student -> advance to Step 2
      await tester.enterText(
        find.descendant(
          of: find.byKey(const Key('link_student_identifier_field')),
          matching: find.byType(TextField),
        ),
        'aarav@example.com',
      );
      await tester.tap(find.byKey(const Key('request_link_otp_button')));
      await tester.pumpAndSettle();
      expect(find.text('Enter Student OTP'), findsOneWidget);

      // Wrong OTP shows attempts remaining
      await tester.enterText(
        find.descendant(
          of: find.byKey(const Key('link_otp_input')),
          matching: find.byType(TextField),
        ),
        '111111',
      );
      await tester.pumpAndSettle();
      expect(find.text('Invalid Verification Code'), findsOneWidget);
      expect(
        find.textContaining('3 attempts remaining'),
        findsOneWidget,
      );

      // Expired OTP shows Code Expired prompt
      await tester.enterText(
        find.descendant(
          of: find.byKey(const Key('link_otp_input')),
          matching: find.byType(TextField),
        ),
        '222222',
      );
      await tester.pumpAndSettle();
      expect(find.text('Code Expired'), findsOneWidget);
      expect(
        find.textContaining('Request a new code below'),
        findsOneWidget,
      );
    });
  });
}
