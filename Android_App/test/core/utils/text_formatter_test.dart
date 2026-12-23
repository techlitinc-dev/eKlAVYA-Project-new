import 'package:eklavya_app/core/design_system/components/latex_renderer.dart';
import 'package:eklavya_app/core/utils/text_formatter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('EklavyaTextFormatter', () {
    test('formats exam identifiers into canonical display names', () {
      expect(EklavyaTextFormatter.formatExam('jee_main'), 'JEE Main');
      expect(EklavyaTextFormatter.formatExam('jee_advanced'), 'JEE Advanced');
      expect(EklavyaTextFormatter.formatExam('neet'), 'NEET-UG');
      expect(EklavyaTextFormatter.formatExam('mht_cet'), 'MHT-CET');
      expect(EklavyaTextFormatter.formatExam(''), '—');
    });

    test('formats status and snake_case labels cleanly', () {
      expect(EklavyaTextFormatter.formatStatus('not_started'), 'Not Started');
      expect(EklavyaTextFormatter.formatStatus('in_progress'), 'In Progress');
      expect(
        EklavyaTextFormatter.formatLabel('motion_in_1d'),
        'Motion in 1D',
      );
      expect(
        EklavyaTextFormatter.formatLabel('conceptual_error'),
        'Conceptual Error',
      );
    });

    test('formats ISO dates cleanly', () {
      expect(
        EklavyaTextFormatter.formatDate('2026-12-22'),
        '22 Dec 2026',
      );
      expect(
        EklavyaTextFormatter.formatDate('invalid-date'),
        'invalid-date',
      );
      expect(EklavyaTextFormatter.formatDate(null), '—');
    });
  });

  group('LatexRenderer rich text formatting', () {
    test('preserves paragraph breaks and bullets in normalizeRichText', () {
      const html =
          '<p>First paragraph &amp; intro.</p><ul><li>Point one</li><li>Point two</li></ul>';
      final normalized = normalizeRichText(html);
      expect(normalized, contains('First paragraph & intro.'));
      expect(normalized, contains('• Point one'));
      expect(normalized, contains('• Point two'));
      expect(normalized, contains('\n'));
    });

    testWidgets('renders markdown bold and inline math cleanly', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: LatexRenderer(
              content: '### Key Rule\nThe **force** is \$F = ma\$ here.',
            ),
          ),
        ),
      );
      expect(find.byType(RichText), findsWidgets);
    });
  });
}
