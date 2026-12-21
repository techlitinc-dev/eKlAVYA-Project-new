import 'package:eklavya_app/core/design_system/components/floating_orbs.dart';
import 'package:eklavya_app/core/motion/celebration_burst.dart';
import 'package:eklavya_app/core/motion/count_up_text.dart';
import 'package:eklavya_app/core/motion/page_transitions.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

void main() {
  group('Task 14.1 Signature Motion System', () {
    testWidgets('EklavyaPageTransitions fadeRisePage & sharedAxisTabPage route cleanly',
        (tester) async {
      final router = GoRouter(
        initialLocation: '/a',
        routes: [
          GoRoute(
            path: '/a',
            pageBuilder: (context, state) => EklavyaPageTransitions.fadeRisePage(
              key: state.pageKey,
              child: Builder(
                builder: (ctx) => Scaffold(
                  body: ElevatedButton(
                    onPressed: () => ctx.go('/b'),
                    child: const Text('Go B'),
                  ),
                ),
              ),
            ),
          ),
          GoRoute(
            path: '/b',
            pageBuilder: (context, state) =>
                EklavyaPageTransitions.sharedAxisTabPage(
              key: state.pageKey,
              child: const Scaffold(body: Text('Screen B')),
            ),
          ),
        ],
      );

      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.pumpAndSettle();
      expect(find.text('Go B'), findsOneWidget);

      await tester.tap(find.text('Go B'));
      await tester.pumpAndSettle();
      expect(find.text('Screen B'), findsOneWidget);
    });

    testWidgets('CountUpText animates and lands on exact target value',
        (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: CountUpText(
              value: 285,
              prefix: 'Score: ',
              suffix: '/300',
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();
      expect(find.text('Score: 285/300'), findsOneWidget);
    });

    testWidgets(
        'reduced-motion flag snaps CountUpText and disables FloatingOrbs/CelebrationBurst',
        (tester) async {
      await tester.pumpWidget(
        const MediaQuery(
          data: MediaQueryData(disableAnimations: true),
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: Stack(
              children: [
                FloatingOrbs(),
                CelebrationBurst(trigger: true),
                CountUpText(value: 99, suffix: '%'),
              ],
            ),
          ),
        ),
      );

      // Immediately at final value without needing pumpAndSettle.
      await tester.pump();
      expect(find.text('99%'), findsOneWidget);
      expect(find.byKey(const Key('celebration_burst_paint')), findsNothing);
    });
  });
}
