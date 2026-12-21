import 'dart:math' as math;

import 'package:eklavya_app/core/design_system/components/empty_state.dart';
import 'package:eklavya_app/core/design_system/components/error_state.dart';
import 'package:eklavya_app/core/design_system/components/glass_button.dart';
import 'package:eklavya_app/core/design_system/components/glass_chip.dart';
import 'package:eklavya_app/core/design_system/components/glass_text_field.dart';
import 'package:eklavya_app/core/design_system/glass_capabilities.dart';
import 'package:eklavya_app/core/design_system/tokens/colors.dart';
import 'package:eklavya_app/core/design_system/tokens/motion.dart';
import 'package:eklavya_app/features/analytics/data/dto/analytics_dtos.dart';
import 'package:eklavya_app/features/analytics/presentation/widgets/overview_card.dart';
import 'package:eklavya_app/features/mentor/presentation/widgets/mentor_chat_bubbles.dart';
import 'package:eklavya_app/features/parent/presentation/pages/welcome_page.dart';
import 'package:eklavya_app/features/payment/presentation/widgets/student_upgrade_sheet.dart';
import 'package:eklavya_app/features/test_engine/data/models/cbt_models.dart';
import 'package:eklavya_app/features/test_engine/presentation/widgets/cbt_palette_grid.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

double _linearize(double channel) {
  return channel <= 0.03928
      ? channel / 12.92
      : math.pow((channel + 0.055) / 1.055, 2.4).toDouble();
}

double _relativeLuminance(Color c) {
  final r = _linearize(c.r);
  final g = _linearize(c.g);
  final b = _linearize(c.b);
  return 0.2126 * r + 0.7152 * g + 0.0722 * b;
}

double _contrastRatio(Color fg, Color bg) {
  final l1 = _relativeLuminance(fg);
  final l2 = _relativeLuminance(bg);
  final lighter = math.max(l1, l2);
  final darker = math.min(l1, l2);
  return (lighter + 0.05) / (darker + 0.05);
}

void main() {
  group('Task 14.4 Accessibility & Inclusion', () {
    test('table-driven WCAG contrast checks pass on Light Lavender tokens', () {
      const cases = <({String name, Color fg, Color bg, double minRatio})>[
        (
          name: 'textPrimary on pearl',
          fg: EklavyaColors.textPrimary,
          bg: EklavyaColors.pearl,
          minRatio: 12.0,
        ),
        (
          name: 'textPrimary on glassFallbackSolid',
          fg: EklavyaColors.textPrimary,
          bg: EklavyaColors.glassFallbackSolid,
          minRatio: 12.0,
        ),
        (
          name: 'textSecondary on pearl',
          fg: EklavyaColors.textSecondary,
          bg: EklavyaColors.pearl,
          minRatio: 4.5,
        ),
        (
          name: 'textSecondary on glassFallbackSolid',
          fg: EklavyaColors.textSecondary,
          bg: EklavyaColors.glassFallbackSolid,
          minRatio: 4.5,
        ),
        (
          name: 'primaryStrong on pearl',
          fg: EklavyaColors.primaryStrong,
          bg: EklavyaColors.pearl,
          minRatio: 4.5,
        ),
        (
          name: 'pearl on primaryStrong',
          fg: EklavyaColors.pearl,
          bg: EklavyaColors.primaryStrong,
          minRatio: 4.5,
        ),
        (
          name: 'dangerText on roseBg',
          fg: EklavyaColors.dangerText,
          bg: EklavyaColors.roseBg,
          minRatio: 4.5,
        ),
        (
          name: 'emeraldText on emeraldBg',
          fg: EklavyaColors.emeraldText,
          bg: EklavyaColors.emeraldBg,
          minRatio: 4.5,
        ),
        (
          name: 'amberText on amberBg',
          fg: EklavyaColors.amberText,
          bg: EklavyaColors.amberBg,
          minRatio: 4.5,
        ),
      ];

      for (final c in cases) {
        final ratio = _contrastRatio(c.fg, c.bg);
        expect(
          ratio,
          greaterThanOrEqualTo(c.minRatio),
          reason: '${c.name} contrast $ratio < ${c.minRatio}',
        );
      }
    });

    testWidgets('touch targets >= 44x44 and semantics labels present',
        (tester) async {
      final handle = tester.ensureSemantics();

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                GlassButton(text: 'Start', onPressed: () {}),
                GlassIconButton(
                  icon: Icons.help_outline,
                  tooltip: 'Help',
                  onPressed: () {},
                ),
                GlassChip(
                  label: 'Physics',
                  isSelected: true,
                  onSelected: (_) {},
                ),
                CbtPaletteGrid(
                  questions: const [
                    CbtQuestion(
                      id: 'q1',
                      questionNumber: 1,
                      type: CbtQuestionType.mcq,
                      statementHtml: 'Q1',
                    ),
                  ],
                  palette: const [PaletteEntry(status: PaletteStatus.answered)],
                  currentIndex: 0,
                  counts: const PaletteSummaryCounts(answered: 1),
                  onSelectQuestion: (_) {},
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.getSize(find.byType(GlassButton)).height,
          greaterThanOrEqualTo(44.0));
      expect(tester.getSize(find.byType(GlassIconButton)).width,
          greaterThanOrEqualTo(44.0));
      expect(tester.getSize(find.byType(GlassIconButton)).height,
          greaterThanOrEqualTo(44.0));

      final paletteNode = tester.getSemantics(
        find.byKey(const ValueKey<String>('palette_tile_1')),
      );
      expect(paletteNode.label, contains('Question 1, answered'));
      expect(
        paletteNode.getSemanticsData().hasAction(SemanticsAction.tap),
        isTrue,
      );
      handle.dispose();
    });

    testWidgets('1.3x text-scale overflow sweep passes cleanly', (tester) async {
      const overview = AnalyticsOverview(
        testId: 't1',
        studentId: 's1',
        examType: 'JEE Main',
        totalScore: 220,
        maxScore: 300,
        percentage: 73.3,
        accuracy: 82.0,
        totalQuestions: 75,
        attempted: 68,
        correct: 58,
        incorrect: 10,
        unattempted: 7,
      );

      final surfaces = <Widget>[
        const WelcomePage(),
        Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                const GlassTextField(
                  label: 'Email Address',
                  errorText: 'Enter a valid email address',
                ),
                const SizedBox(height: 12),
                GlassButton(text: 'Continue', onPressed: () {}),
                const SizedBox(height: 12),
                const EmptyState(title: 'Empty', message: 'No items yet'),
                const ErrorState(title: 'Error', message: 'Try again'),
              ],
            ),
          ),
        ),
        const Scaffold(
          body: SingleChildScrollView(
            padding: EdgeInsets.all(16),
            child: OverviewCard(overview: overview),
          ),
        ),
        const Scaffold(
          body: SingleChildScrollView(
            padding: EdgeInsets.all(16),
            child: StudentUpgradeSheet(
              featureName: 'Hermes Mentor Turns',
              usedCount: 5,
              limitCount: 5,
              resetLabel: 'resets daily',
            ),
          ),
        ),
        const Scaffold(
          body: Padding(
            padding: EdgeInsets.all(16),
            child: MentorChatBubble(
              isUser: false,
              text: 'Step-by-step derivation for torque.',
            ),
          ),
        ),
      ];

      for (final widget in surfaces) {
        await tester.binding.setSurfaceSize(const Size(360, 780));
        await tester.pumpWidget(
          ProviderScope(
            child: MediaQuery(
              data: const MediaQueryData(
                textScaler: TextScaler.linear(1.3),
              ),
              child: MaterialApp(home: widget),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
      await tester.binding.setSurfaceSize(null);
    });

    testWidgets('reduced-motion flag zeroes transition durations',
        (tester) async {
      Duration? resolved;
      bool? reduced;
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: Builder(
            builder: (context) {
              reduced = GlassCapabilities.isReducedMotion(context);
              resolved = GlassCapabilities.getDuration(
                context,
                EklavyaMotion.base,
              );
              return const SizedBox.shrink();
            },
          ),
        ),
      );
      expect(reduced, isTrue);
      expect(resolved, Duration.zero);
    });
  });
}
