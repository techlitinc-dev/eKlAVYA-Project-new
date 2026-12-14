import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eklavya_app/core/design_system/eklavya_theme.dart';
import 'package:eklavya_app/core/design_system/tokens/colors.dart';
import 'package:eklavya_app/core/design_system/tokens/shapes.dart';
import 'package:eklavya_app/core/design_system/tokens/spacing.dart';

void main() {
  group('EklavyaTheme and EklavyaThemeExtension', () {
    test('darkTheme configured with useMaterial3 and dark brightness', () {
      final theme = EklavyaTheme.darkTheme;
      expect(theme.useMaterial3, isTrue);
      expect(theme.brightness, equals(Brightness.dark));
      expect(theme.scaffoldBackgroundColor, equals(EklavyaColors.glassBgGradientStart));
      expect(theme.colorScheme.primary, equals(EklavyaColors.primary));
      expect(theme.colorScheme.surface, equals(EklavyaColors.glassFallbackSolid));
      expect(theme.colorScheme.error, equals(EklavyaColors.error));
    });

    testWidgets('ThemeExtension resolves from BuildContext.tokens', (tester) async {
      late EklavyaThemeExtension resolvedTokens;

      await tester.pumpWidget(
        MaterialApp(
          theme: EklavyaTheme.darkTheme,
          home: Builder(
            builder: (context) {
              resolvedTokens = context.tokens;
              return const SizedBox();
            },
          ),
        ),
      );

      expect(resolvedTokens.primary, equals(EklavyaColors.primary));
      expect(resolvedTokens.primaryVariant, equals(EklavyaColors.primaryVariant));
      expect(resolvedTokens.glassFallbackSolid, equals(EklavyaColors.glassFallbackSolid));
      expect(resolvedTokens.radiusM, equals(EklavyaShapes.radiusM));
      expect(resolvedTokens.space4, equals(EklavyaSpacing.space4));
    });

    test('EklavyaThemeExtension copyWith and lerp', () {
      const ext = EklavyaThemeExtension();
      final modified = ext.copyWith(primary: Colors.red);
      expect(modified.primary, equals(Colors.red));
      expect(modified.secondary, equals(ext.secondary));

      final lerped = ext.lerp(modified, 0.5);
      expect(lerped.primary, isNot(equals(ext.primary)));
    });
  });
}

