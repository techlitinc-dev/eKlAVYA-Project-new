import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eklavya_app/core/design_system/glass_capabilities.dart';
import 'package:eklavya_app/core/design_system/glass_surface.dart';
import 'package:eklavya_app/core/design_system/tokens/colors.dart';

void main() {
  tearDown(() {
    GlassCapabilities.overrideBlurEnabled = null;
    GlassCapabilities.overrideReducedMotion = null;
  });

  group('GlassSurface blur and opaque fallback', () {
    testWidgets('renders BackdropFilter when blur is enabled', (tester) async {
      GlassCapabilities.overrideBlurEnabled = true;

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: GlassSurface(
              child: Text('Crisp Text Content'),
            ),
          ),
        ),
      );

      expect(find.byType(BackdropFilter), findsOneWidget);
      expect(find.text('Crisp Text Content'), findsOneWidget);

      // Verify child text is NOT inside BackdropFilter child hierarchy
      expect(
        find.descendant(
          of: find.byType(BackdropFilter),
          matching: find.text('Crisp Text Content'),
        ),
        findsNothing,
      );
    });

    testWidgets('renders opaque fallback without BackdropFilter when blur is disabled', (tester) async {
      GlassCapabilities.overrideBlurEnabled = false;

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: GlassSurface(
              child: Text('Fallback Content'),
            ),
          ),
        ),
      );

      // No BackdropFilter when blur is disabled
      expect(find.byType(BackdropFilter), findsNothing);
      expect(find.text('Fallback Content'), findsOneWidget);

      // Verify background container color is glassFallbackSolid (#1B2547)
      final containers = tester.widgetList<Container>(find.byType(Container));
      final hasFallbackColor = containers.any((c) {
        final dec = c.decoration;
        return dec is BoxDecoration && dec.color == EklavyaColors.glassFallbackSolid;
      });
      expect(hasFallbackColor, isTrue);
    });
  });
}
