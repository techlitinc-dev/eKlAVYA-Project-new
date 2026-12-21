import 'package:eklavya_app/core/design_system/design_system.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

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
          theme: EklavyaTheme.lightTheme,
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
        MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: EklavyaTheme.lightTheme,
          home: const Scaffold(
            backgroundColor: EklavyaColors.glassFallbackSolid,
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

    testWidgets('GlassCard variants golden', (tester) async {
      tester.view.physicalSize = const Size(420, 620);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: EklavyaTheme.lightTheme,
          home: const Scaffold(
            body: GlassPageBackground(
              staticOrbs: true,
              child: Padding(
                padding: EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    GlassCard(variant: GlassCardVariant.standard, child: Text('Standard Card')),
                    SizedBox(height: 12),
                    GlassCard(variant: GlassCardVariant.strong, child: Text('Strong Card')),
                    SizedBox(height: 12),
                    GlassCard(variant: GlassCardVariant.well, child: Text('Well Card')),
                    SizedBox(height: 12),
                    GlassCard(variant: GlassCardVariant.soft3d, child: Text('Soft 3D Card')),
                  ],
                ),
              ),
            ),
          ),
        ),
      );

      await expectLater(
        find.byType(Scaffold),
        matchesGoldenFile('goldens/glass_card_variants.png'),
      );
    });

    testWidgets('GlassButton variants golden', (tester) async {
      tester.view.physicalSize = const Size(420, 460);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: EklavyaTheme.lightTheme,
          home: Scaffold(
            body: GlassPageBackground(
              staticOrbs: true,
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    GlassButton(label: 'Primary CTA', kind: GlassButtonKind.primary, onPressed: () {}),
                    const SizedBox(height: 12),
                    GlassButton(label: 'Secondary', kind: GlassButtonKind.secondary, onPressed: () {}),
                    const SizedBox(height: 12),
                    GlassButton(label: 'Ghost', kind: GlassButtonKind.ghost, onPressed: () {}),
                    const SizedBox(height: 12),
                    GlassButton(label: 'Danger', kind: GlassButtonKind.danger, onPressed: () {}),
                    const SizedBox(height: 12),
                    GlassButton(label: 'Disabled', enabled: false, onPressed: () {}),
                  ],
                ),
              ),
            ),
          ),
        ),
      );

      await expectLater(
        find.byType(Scaffold),
        matchesGoldenFile('goldens/glass_button_variants.png'),
      );
    });

    testWidgets('GlassChip and StatusPill variants golden', (tester) async {
      tester.view.physicalSize = const Size(480, 320);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: EklavyaTheme.lightTheme,
          home: Scaffold(
            body: GlassPageBackground(
              staticOrbs: true,
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        GlassChip(label: 'Selected', selected: true, onSelected: (_) {}),
                        GlassChip(label: 'Unselected', selected: false, onSelected: (_) {}),
                        GlassFilterChip(label: 'Filter', selected: true, onDeleted: () {}),
                      ],
                    ),
                    const SizedBox(height: 16),
                    const Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        StatusPill(type: StatusPillType.success, label: 'Success'),
                        StatusPill(type: StatusPillType.warning, label: 'Warning'),
                        StatusPill(type: StatusPillType.error, label: 'Error'),
                        StatusPill(type: StatusPillType.info, label: 'Info'),
                        StatusPill(type: StatusPillType.neutral, label: 'Neutral'),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );

      await expectLater(
        find.byType(Scaffold),
        matchesGoldenFile('goldens/glass_chip_pill_variants.png'),
      );
    });
  });
}
