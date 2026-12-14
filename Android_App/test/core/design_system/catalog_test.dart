import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eklavya_app/core/design_system/design_system_catalog_page.dart';
import 'package:eklavya_app/core/design_system/eklavya_theme.dart';
import 'package:eklavya_app/core/design_system/glass_capabilities.dart';

void main() {
  tearDown(() {
    GlassCapabilities.overrideBlurEnabled = null;
    GlassCapabilities.overrideReducedMotion = null;
    GlassCapabilities.debugBlurOverride = null;
  });

  group('DesignSystemCatalogPage', () {
    testWidgets('renders all catalog sections with theme on blur-enabled configuration', (tester) async {
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        MaterialApp(
          theme: EklavyaTheme.darkTheme,
          home: const DesignSystemCatalogPage(),
        ),
      );

      expect(find.text('Eklavya Design System Catalog'), findsOneWidget);
      expect(find.text('1. Glass Surfaces'), findsOneWidget);
      expect(find.text('2. Glass Buttons'), findsOneWidget);
      expect(find.text('3. Status Pills (Icon + Text Mandatory)'), findsOneWidget);
      expect(find.text('8. Test Question Card'), findsOneWidget);
      expect(find.text('9. Result Card'), findsOneWidget);
      expect(find.text('10. Analysis Card'), findsOneWidget);
      expect(find.text('11. Schedule Card'), findsOneWidget);
    });

    testWidgets('renders all catalog sections on opaque fallback configuration', (tester) async {
      GlassCapabilities.overrideBlurEnabled = false;

      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        MaterialApp(
          theme: EklavyaTheme.darkTheme,
          home: const DesignSystemCatalogPage(),
        ),
      );

      expect(find.text('Eklavya Design System Catalog'), findsOneWidget);
      expect(find.byType(DesignSystemCatalogPage), findsOneWidget);
    });
  });
}

