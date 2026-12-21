import 'package:eklavya_app/core/design_system/design_system.dart';
import 'package:eklavya_app/core/design_system/design_system_catalog_page.dart';
import 'package:eklavya_app/router/routes.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  tearDown(() {
    GlassCapabilities.overrideBlurEnabled = null;
    GlassCapabilities.overrideReducedMotion = null;
    GlassCapabilities.debugBlurOverride = null;
  });

  group('DesignSystemCatalogPage', () {
    testWidgets('renders all catalog sections at 390x844 (mobile) without overflow', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        MaterialApp(
          theme: EklavyaTheme.lightTheme,
          home: const DesignSystemCatalogPage(),
        ),
      );

      expect(tester.takeException(), isNull);
      expect(find.text('Eklavya Design System Catalog'), findsOneWidget);
      expect(find.text('0. Light Lavender Token Swatches'), findsOneWidget);
      expect(find.text('1. Glass Surfaces'), findsOneWidget);
      expect(find.text('2. Glass Buttons'), findsOneWidget);
      expect(find.text('3. Status Pills (Icon + Text Mandatory)'), findsOneWidget);
      expect(find.text('8. Test Question Card'), findsOneWidget);
      expect(find.text('9. Result Card'), findsOneWidget);
      expect(find.text('10. Analysis Card'), findsOneWidget);
      expect(find.text('11. Schedule Card'), findsOneWidget);
      expect(find.text('12. States, DataTable & LaTeX'), findsOneWidget);
      expect(find.byType(GlassDataTable<Map<String, String>>), findsOneWidget);
      expect(find.byType(LatexRenderer), findsOneWidget);
    });

    testWidgets('renders all catalog sections at 1024x768 (tablet) without overflow', (tester) async {
      tester.view.physicalSize = const Size(1024, 768);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        MaterialApp(
          theme: EklavyaTheme.lightTheme,
          home: const DesignSystemCatalogPage(),
        ),
      );

      expect(tester.takeException(), isNull);
      expect(find.text('Eklavya Design System Catalog'), findsOneWidget);
      expect(find.byType(DesignSystemCatalogPage), findsOneWidget);
    });

    testWidgets('renders all catalog sections on opaque fallback configuration', (tester) async {
      GlassCapabilities.overrideBlurEnabled = false;

      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        MaterialApp(
          theme: EklavyaTheme.lightTheme,
          home: const DesignSystemCatalogPage(),
        ),
      );

      expect(tester.takeException(), isNull);
      expect(find.text('Eklavya Design System Catalog'), findsOneWidget);
      expect(find.byType(DesignSystemCatalogPage), findsOneWidget);
    });

    test('debug route constant matches /dev/design-system', () {
      expect(AppRoutes.devDesignSystem, equals('/dev/design-system'));
    });
  });
}
