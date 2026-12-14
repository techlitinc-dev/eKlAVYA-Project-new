import 'package:flutter/semantics.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eklavya_app/core/design_system/components/glass_button.dart';

void main() {
  group('GAP-050: accessibility semantics & touch targets', () {
    testWidgets('GlassButton exposes button semantics and >=48px touch target',
        (tester) async {
      final handle = tester.ensureSemantics();
      var taps = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: GlassButton(
                text: 'Continue',
                onPressed: () => taps++,
              ),
            ),
          ),
        ),
      );

      final size = tester.getSize(find.byType(GlassButton));
      expect(size.height, greaterThanOrEqualTo(48.0));
      expect(size.width, greaterThanOrEqualTo(48.0));

      final node = tester.getSemantics(find.byType(GlassButton));
      expect(node.label, 'Continue');
      expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);

      await tester.tap(find.byType(GlassButton));
      expect(taps, 1);
      handle.dispose();
    });

    testWidgets('disabled GlassButton is not tappable and remains >=48px',
        (tester) async {
      final handle = tester.ensureSemantics();
      var taps = 0;
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Center(
              child: GlassButton(
                text: 'Submit',
                onPressed: null,
              ),
            ),
          ),
        ),
      );

      expect(tester.getSize(find.byType(GlassButton)).height,
          greaterThanOrEqualTo(48.0));
      await tester.tap(find.byType(GlassButton));
      expect(taps, 0);
      final node = tester.getSemantics(find.byType(GlassButton));
      expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isFalse);
      handle.dispose();
    });

    testWidgets('portrait to landscape orientation switch renders without overflow',
        (tester) async {
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: Column(
                children: [
                  GlassButton(text: 'Save & Next', onPressed: () {}),
                  const SizedBox(height: 16),
                  GlassButton(text: 'Mark for Review', onPressed: () {}),
                ],
              ),
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);

      // Rotate to landscape (812 x 375).
      tester.view.physicalSize = const Size(812, 375);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Save & Next'), findsOneWidget);
    });
  });
}
