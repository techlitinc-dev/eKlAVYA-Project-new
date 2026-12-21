import 'package:eklavya_app/core/design_system/components/floating_orbs.dart';
import 'package:eklavya_app/core/design_system/eklavya_theme.dart';
import 'package:eklavya_app/core/design_system/glass_page_background.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('GlassPageBackground + FloatingOrbs', () {
    testWidgets('renders Light Lavender canvas and static orbs without overflow and matches golden', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: EklavyaTheme.lightTheme,
          home: const Scaffold(
            body: GlassPageBackground(
              staticOrbs: true,
              child: SafeArea(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('eKlAVYA Light Lavender'),
                      SizedBox(height: 8),
                      Text('Dot lattice + radial glows + static floating orbs'),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      expect(tester.takeException(), isNull);
      expect(find.byType(GlassPageBackground), findsOneWidget);
      expect(find.byType(FloatingOrbs), findsOneWidget);

      await expectLater(
        find.byType(Scaffold),
        matchesGoldenFile('goldens/glass_page_background.png'),
      );
    });

    testWidgets('animating FloatingOrbs runs sine loops cleanly without exceptions', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: EklavyaTheme.lightTheme,
          home: const Scaffold(
            body: GlassPageBackground(
              staticOrbs: false,
              child: SizedBox.expand(),
            ),
          ),
        ),
      );

      await tester.pump(const Duration(seconds: 2));
      expect(tester.takeException(), isNull);
    });
  });
}
