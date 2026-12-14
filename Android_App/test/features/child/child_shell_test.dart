import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:eklavya_app/features/child/presentation/pages/child_shell_page.dart';
import 'package:eklavya_app/router/app_router.dart';
import 'package:eklavya_app/router/routes.dart';

void main() {
  group('resolveChildTabIndex', () {
    test('maps primary tab paths', () {
      expect(resolveChildTabIndex('/child/dashboard'), 0);
      expect(resolveChildTabIndex('/child/mentor'), 1);
      expect(resolveChildTabIndex('/child/pyq'), 2);
      expect(resolveChildTabIndex('/child/tests'), 3);
    });

    test('maps test sub-routes to the Tests tab', () {
      expect(resolveChildTabIndex('/child/tests/custom/step1'), 3);
      expect(resolveChildTabIndex('/child/results/detail/a1'), 3);
      expect(resolveChildTabIndex('/child/analytics/processing/t1'), 3);
    });

    test('maps secondary destinations to More', () {
      expect(resolveChildTabIndex('/child/revision'), 4);
      expect(resolveChildTabIndex('/child/ai-hub'), 4);
      expect(resolveChildTabIndex('/child/tools'), 4);
      expect(resolveChildTabIndex('/child/homework/join'), 4);
    });
  });

  group('resolveChildRedirect (18.5 guards)', () {
    test('unauthenticated /child/* redirects to child login', () {
      expect(
        resolveChildRedirect(
            location: '/child/dashboard', childAuthenticated: false),
        AppRoutes.childLogin,
      );
      expect(
        resolveChildRedirect(location: '/child/pyq', childAuthenticated: false),
        AppRoutes.childLogin,
      );
    });

    test('authenticated child at login redirects to dashboard', () {
      expect(
        resolveChildRedirect(
            location: AppRoutes.childLogin, childAuthenticated: true),
        AppRoutes.childDashboard,
      );
    });

    test('authenticated child navigates freely; parent paths untouched', () {
      expect(
        resolveChildRedirect(
            location: '/child/mentor', childAuthenticated: true),
        isNull,
      );
      expect(
        resolveChildRedirect(
            location: '/parent/dashboard', childAuthenticated: false),
        isNull,
      );
      expect(
        resolveChildRedirect(
            location: '/welcome', childAuthenticated: false),
        isNull,
      );
    });
  });

  group('ChildShellPage', () {
    testWidgets('renders the 5 destinations and navigates between tabs',
        (tester) async {
      final router = GoRouter(
        initialLocation: AppRoutes.childDashboard,
        routes: [
          ShellRoute(
            builder: (context, state, child) => ChildShellPage(child: child),
            routes: [
              GoRoute(
                path: AppRoutes.childDashboard,
                builder: (context, state) => const Text('dashboard-body'),
              ),
              GoRoute(
                path: AppRoutes.childMentor,
                builder: (context, state) => const Text('mentor-body'),
              ),
              GoRoute(
                path: AppRoutes.childPyq,
                builder: (context, state) => const Text('pyq-body'),
              ),
              GoRoute(
                path: AppRoutes.childTestList,
                builder: (context, state) => const Text('tests-body'),
              ),
              GoRoute(
                path: AppRoutes.childRevision,
                builder: (context, state) => const Text('revision-body'),
              ),
            ],
          ),
        ],
      );

      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.pumpAndSettle();

      // All 5 destinations visible
      expect(find.text('Dashboard'), findsOneWidget);
      expect(find.text('Mentor'), findsOneWidget);
      expect(find.text('PYQ'), findsOneWidget);
      expect(find.text('Tests'), findsOneWidget);
      expect(find.text('More'), findsOneWidget);
      expect(find.text('dashboard-body'), findsOneWidget);

      // Navigate to Mentor tab
      await tester.tap(find.text('Mentor'));
      await tester.pumpAndSettle();
      expect(find.text('mentor-body'), findsOneWidget);

      // Navigate to PYQ tab
      await tester.tap(find.text('PYQ'));
      await tester.pumpAndSettle();
      expect(find.text('pyq-body'), findsOneWidget);
    });

    testWidgets('More opens the sheet with secondary destinations',
        (tester) async {
      final router = GoRouter(
        initialLocation: AppRoutes.childDashboard,
        routes: [
          ShellRoute(
            builder: (context, state, child) => ChildShellPage(child: child),
            routes: [
              GoRoute(
                path: AppRoutes.childDashboard,
                builder: (context, state) => const Text('dashboard-body'),
              ),
              GoRoute(
                path: AppRoutes.childMentor,
                builder: (context, state) => const Text('mentor-body'),
              ),
              GoRoute(
                path: AppRoutes.childPyq,
                builder: (context, state) => const Text('pyq-body'),
              ),
              GoRoute(
                path: AppRoutes.childTestList,
                builder: (context, state) => const Text('tests-body'),
              ),
              GoRoute(
                path: AppRoutes.childRevision,
                builder: (context, state) => const Text('revision-body'),
              ),
            ],
          ),
        ],
      );

      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.pumpAndSettle();

      await tester.tap(find.text('More'));
      await tester.pumpAndSettle();

      expect(find.text('Revision Hub'), findsOneWidget);
      expect(find.text('AI Hub'), findsOneWidget);
      expect(find.text('Exam Tools'), findsOneWidget);
      expect(find.text('Join Homework'), findsOneWidget);
      expect(find.text('Study Schedule'), findsOneWidget);

      // Tap through to Revision Hub
      await tester.tap(find.text('Revision Hub'));
      await tester.pumpAndSettle();
      expect(find.text('revision-body'), findsOneWidget);
    });
  });
}
