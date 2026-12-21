import 'package:eklavya_app/core/design_system/eklavya_theme.dart';
import 'package:eklavya_app/features/parent/presentation/pages/welcome_page.dart';
import 'package:eklavya_app/router/routes.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  Widget buildRouterTestApp({required List<String> visitedRoutes}) {
    final router = GoRouter(
      initialLocation: AppRoutes.parentWelcome,
      routes: [
        GoRoute(
          path: AppRoutes.parentWelcome,
          builder: (context, state) => const WelcomePage(),
        ),
        GoRoute(
          path: AppRoutes.parentRegister,
          builder: (context, state) {
            visitedRoutes.add(AppRoutes.parentRegister);
            return const Scaffold(body: Text('RegisterRoute'));
          },
        ),
        GoRoute(
          path: AppRoutes.parentLogin,
          builder: (context, state) {
            visitedRoutes.add(AppRoutes.parentLogin);
            return const Scaffold(body: Text('ParentLoginRoute'));
          },
        ),
        GoRoute(
          path: AppRoutes.loginChild,
          builder: (context, state) {
            visitedRoutes.add(AppRoutes.loginChild);
            return const Scaffold(body: Text('ChildLoginRoute'));
          },
        ),
      ],
    );

    return MaterialApp.router(
      theme: EklavyaTheme.lightTheme,
      routerConfig: router,
    );
  }

  group('WelcomePage navigation & Light Lavender hero', () {
    testWidgets('renders branding, highlight cards, and navigates on CTA taps',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(412, 915));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final visited = <String>[];
      await tester.pumpWidget(buildRouterTestApp(visitedRoutes: visited));
      await tester.pumpAndSettle();

      expect(find.text('eKlAVYA'), findsOneWidget);
      expect(find.text('AI Mentor for JEE & NEET Preparation'), findsOneWidget);
      expect(find.text('Parent Portal'), findsOneWidget);
      expect(find.text('Student Prep'), findsOneWidget);

      await tester.tap(find.text("I'm a Parent (Sign up)"));
      await tester.pumpAndSettle();
      expect(visited, contains(AppRoutes.parentRegister));
      expect(find.text('RegisterRoute'), findsOneWidget);
    });

    testWidgets('Parent Log In navigates to /parent/login', (tester) async {
      await tester.binding.setSurfaceSize(const Size(412, 915));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final visited = <String>[];
      await tester.pumpWidget(buildRouterTestApp(visitedRoutes: visited));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Parent Log In'));
      await tester.pumpAndSettle();
      expect(visited, contains(AppRoutes.parentLogin));
      expect(find.text('ParentLoginRoute'), findsOneWidget);
    });

    testWidgets('Child / Student Sign-in navigates to /auth/login-child',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(412, 915));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final visited = <String>[];
      await tester.pumpWidget(buildRouterTestApp(visitedRoutes: visited));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Child / Student Sign-in'));
      await tester.pumpAndSettle();
      expect(visited, contains(AppRoutes.loginChild));
      expect(find.text('ChildLoginRoute'), findsOneWidget);
    });
  });
}
