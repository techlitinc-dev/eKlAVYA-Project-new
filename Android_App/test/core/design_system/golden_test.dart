import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eklavya_app/core/design_system/components/glass_button.dart';
import 'package:eklavya_app/core/design_system/components/result_card.dart';
import 'package:eklavya_app/core/design_system/components/status_pill.dart';
import 'package:eklavya_app/core/design_system/glass_background.dart';
import 'package:eklavya_app/core/design_system/glass_capabilities.dart';
import 'package:eklavya_app/core/design_system/glass_surface.dart';

void main() {
  tearDown(() {
    GlassCapabilities.overrideBlurEnabled = null;
    GlassCapabilities.overrideReducedMotion = null;
  });

  group('Design System Golden Tests', () {
    testWidgets('GlassSurface on gradient background golden', (tester) async {
      tester.view.physicalSize = const Size(600, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          home: Scaffold(
            body: GlassBackground(
              child: Center(
                child: GlassSurface(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const StatusPill(
                        status: EklavyaStatus.completed,
                        label: 'COMPLETED',
                      ),
                      const SizedBox(height: 16),
                      GlassButton(
                        label: 'Primary Action',
                        onPressed: () {},
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      await expectLater(
        find.byType(Scaffold),
        matchesGoldenFile('goldens/glass_surface_gradient.png'),
      );
    });

    testWidgets('ResultCard on opaque fallback golden', (tester) async {
      GlassCapabilities.overrideBlurEnabled = false;

      tester.view.physicalSize = const Size(600, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        const MaterialApp(
          debugShowCheckedModeBanner: false,
          home: Scaffold(
            backgroundColor: Color(0xFF0B1026),
            body: Center(
              child: SizedBox(
                width: 320,
                child: ResultCard(
                  percentage: 85.0,
                  score: 255.0,
                  totalMarks: 300.0,
                  examType: 'JEE_MAIN',
                ),
              ),
            ),
          ),
        ),
      );

      await expectLater(
        find.byType(Scaffold),
        matchesGoldenFile('goldens/result_card_fallback.png'),
      );
    });
  });
}
