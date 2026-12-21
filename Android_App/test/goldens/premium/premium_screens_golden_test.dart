import 'package:eklavya_app/core/design_system/glass_background.dart';
import 'package:eklavya_app/core/design_system/glass_capabilities.dart';
import 'package:eklavya_app/core/motion/count_up_text.dart';
import 'package:eklavya_app/features/analytics/data/dto/analytics_dtos.dart';
import 'package:eklavya_app/features/analytics/presentation/widgets/overview_card.dart';
import 'package:eklavya_app/features/mentor/presentation/widgets/mentor_chat_bubbles.dart';
import 'package:eklavya_app/features/parent/presentation/pages/welcome_page.dart';
import 'package:eklavya_app/features/test_engine/data/models/cbt_models.dart';
import 'package:eklavya_app/features/test_engine/presentation/widgets/cbt_palette_grid.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  setUp(() {
    GlassCapabilities.overrideBlurEnabled = false;
    GlassCapabilities.overrideReducedMotion = true;
  });

  tearDown(() {
    GlassCapabilities.overrideBlurEnabled = null;
    GlassCapabilities.overrideReducedMotion = null;
  });

  Future<void> pumpSignatureFrame(
    WidgetTester tester,
    Widget child,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          home: child,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  group('Task 14.3 Signature Screens & Goldens', () {
    testWidgets('1. Welcome screen settled state & golden', (tester) async {
      await pumpSignatureFrame(tester, const WelcomePage());
      expect(find.text('eKlAVYA'), findsOneWidget);
      await expectLater(
        find.byType(WelcomePage),
        matchesGoldenFile('welcome_signature.png'),
      );
    });

    testWidgets('2. Child dashboard KPI count-up settled state & golden',
        (tester) async {
      await pumpSignatureFrame(
        tester,
        const Scaffold(
          body: GlassBackground(
            child: SafeArea(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Good morning, Aarav'),
                    SizedBox(height: 12),
                    CountUpText(value: 14, suffix: ' day streak'),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      expect(find.text('14 day streak'), findsOneWidget);
      await expectLater(
        find.byType(Scaffold),
        matchesGoldenFile('dashboard_signature.png'),
      );
    });

    testWidgets('3. CBT runner palette settled state & golden', (tester) async {
      const questions = [
        CbtQuestion(
          id: 'q1',
          questionNumber: 1,
          type: CbtQuestionType.mcq,
          statementHtml: 'Sample',
        ),
        CbtQuestion(
          id: 'q2',
          questionNumber: 2,
          type: CbtQuestionType.nat,
          statementHtml: 'Sample 2',
        ),
      ];
      const palette = [
        PaletteEntry(
          status: PaletteStatus.answered,
          selectedOption: 'A',
        ),
        PaletteEntry(
          status: PaletteStatus.markedForReview,
        ),
      ];

      await pumpSignatureFrame(
        tester,
        Scaffold(
          body: GlassBackground(
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: CbtPaletteGrid(
                  questions: questions,
                  palette: palette,
                  currentIndex: 0,
                  counts: const PaletteSummaryCounts(
                    answered: 1,
                    markedForReview: 1,
                  ),
                  onSelectQuestion: (_) {},
                ),
              ),
            ),
          ),
        ),
      );
      expect(find.text('Answered 1'), findsOneWidget);
      await expectLater(
        find.byType(Scaffold),
        matchesGoldenFile('cbt_runner_signature.png'),
      );
    });

    testWidgets('4. Mentor chat bubble settled state & golden', (tester) async {
      final today = DateTime(2026, 12, 21);
      await pumpSignatureFrame(
        tester,
        Scaffold(
          body: GlassBackground(
            child: SafeArea(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  MentorDateDivider(date: today, now: today),
                  const MentorChatBubble(
                    isUser: true,
                    text: 'Explain torque in rolling motion.',
                  ),
                  const MentorChatBubble(
                    isUser: false,
                    text: r'Apply $$\tau = I\alpha$$ about the contact point.',
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      expect(find.text('Today'), findsOneWidget);
      await expectLater(
        find.byType(Scaffold),
        matchesGoldenFile('mentor_chat_signature.png'),
      );
    });

    testWidgets('5. Results overview score ring settled state & golden',
        (tester) async {
      const overview = AnalyticsOverview(
        testId: 't_1',
        studentId: 's_1',
        examType: 'JEE Main',
        totalScore: 240,
        maxScore: 300,
        percentage: 80.0,
        accuracy: 88.5,
        totalQuestions: 75,
        attempted: 70,
        correct: 62,
        incorrect: 8,
        unattempted: 5,
      );
      await pumpSignatureFrame(
        tester,
        const Scaffold(
          body: GlassBackground(
            child: SafeArea(
              child: SingleChildScrollView(
                padding: EdgeInsets.all(16),
                child: OverviewCard(
                  overview: overview,
                  reportTypeLabel: 'Diagnostic',
                ),
              ),
            ),
          ),
        ),
      );
      expect(find.text('Performance Breakdown'), findsOneWidget);
      await expectLater(
        find.byType(Scaffold),
        matchesGoldenFile('results_signature.png'),
      );
    });
  });
}
