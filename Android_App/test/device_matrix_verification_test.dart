import 'dart:math' as math;

import 'package:dio/dio.dart';
import 'package:eklavya_app/app.dart';
import 'package:eklavya_app/core/design_system/glass_page_background.dart';
import 'package:eklavya_app/core/design_system/tokens/colors.dart';
import 'package:eklavya_app/core/network/dio_provider.dart';
import 'package:eklavya_app/core/session/secure_session_storage.dart';
import 'package:eklavya_app/core/session/session_manager.dart';
import 'package:eklavya_app/core/session/session_providers.dart';
import 'package:eklavya_app/features/test_engine/data/models/cbt_models.dart';
import 'package:eklavya_app/features/test_engine/presentation/widgets/cbt_palette_grid.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/fake_secure_storage.dart';

double _relativeLuminance(Color c) {
  double linearize(int channel) {
    final v = channel / 255.0;
    return v <= 0.03928
        ? v / 12.92
        : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  }

  final r = linearize((c.toARGB32() >> 16) & 0xFF);
  final g = linearize((c.toARGB32() >> 8) & 0xFF);
  final b = linearize(c.toARGB32() & 0xFF);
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
  group('Task 15.3 device matrix verification', () {
    final profiles = <({String label, Size portrait, Size landscape})>[
      (
        label: '5.0in compact (360x640)',
        portrait: const Size(360, 640),
        landscape: const Size(640, 360),
      ),
      (
        label: '6.1in standard (393x852)',
        portrait: const Size(393, 852),
        landscape: const Size(852, 393),
      ),
      (
        label: '6.8in large (412x915)',
        portrait: const Size(412, 915),
        landscape: const Size(915, 412),
      ),
    ];

    for (final profile in profiles) {
      testWidgets('Cold start & CBT palette orientation on ${profile.label}',
          (tester) async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final sessionManager = SessionManagerImpl(
          SecureSessionStorage(
            secureStorage: FakeSecureStorage(),
            preferences: prefs,
          ),
        );
        final dio = Dio(BaseOptions(baseUrl: 'http://localhost:8000'));

        await tester.binding.setSurfaceSize(profile.portrait);
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final sw = Stopwatch()..start();
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              sharedPreferencesProvider.overrideWithValue(prefs),
              dioProvider.overrideWithValue(dio),
              sessionManagerProvider.overrideWithValue(sessionManager),
            ],
            child: const EklavyaApp(),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        sw.stop();

        expect(find.text('eKlAVYA'), findsOneWidget);
        expect(sw.elapsedMilliseconds, lessThan(3000));
        expect(tester.takeException(), isNull);

        final questions = List<CbtQuestion>.generate(
          10,
          (i) => CbtQuestion(
            id: 'q_$i',
            questionNumber: i + 1,
            type: CbtQuestionType.mcq,
            subject: 'Physics',
            statementHtml: '<p>Q${i + 1}</p>',
          ),
        );
        final palette = List<PaletteEntry>.generate(
          10,
          (i) => PaletteEntry(
            status: i == 0 ? PaletteStatus.answered : PaletteStatus.notVisited,
          ),
        );
        const counts = PaletteSummaryCounts(
          answered: 1,
          notAnswered: 0,
          markedForReview: 0,
          answeredAndMarked: 0,
          notVisited: 9,
        );

        await tester.pumpWidget(
          MaterialApp(
            home: GlassPageBackground(
              child: Scaffold(
                backgroundColor: Colors.transparent,
                body: SingleChildScrollView(
                  child: CbtPaletteGrid(
                    questions: questions,
                    palette: palette,
                    currentIndex: 0,
                    counts: counts,
                    onSelectQuestion: (_) {},
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        expect(tester.takeException(), isNull);

        // Rotate to landscape
        await tester.binding.setSurfaceSize(profile.landscape);
        await tester.pump();
        expect(tester.takeException(), isNull);
      });
    }

    test('Dark-room legibility: Light Lavender tokens meet WCAG AA (>= 4.5:1)',
        () {
      expect(
        _contrastRatio(
            EklavyaColors.textPrimary, EklavyaColors.glassFallbackSolid),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrastRatio(EklavyaColors.textSecondary, EklavyaColors.pearl),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrastRatio(EklavyaColors.dangerText, EklavyaColors.roseBg),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrastRatio(EklavyaColors.emeraldText, EklavyaColors.emeraldBg),
        greaterThanOrEqualTo(4.5),
      );
    });
  });
}
