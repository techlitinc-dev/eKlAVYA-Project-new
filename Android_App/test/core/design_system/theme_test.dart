import 'package:eklavya_app/core/design_system/eklavya_theme.dart';
import 'package:eklavya_app/core/design_system/tokens/colors.dart';
import 'package:eklavya_app/core/design_system/tokens/shapes.dart';
import 'package:eklavya_app/core/design_system/tokens/spacing.dart';
import 'package:eklavya_app/core/design_system/tokens/typography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('EklavyaTheme (light-only) and EklavyaThemeExtension', () {
    test('lightTheme uses Material 3, light brightness, transparent scaffold, and tokens', () {
      final theme = EklavyaTheme.lightTheme;
      expect(theme.useMaterial3, isTrue);
      expect(theme.brightness, equals(Brightness.light));
      expect(theme.scaffoldBackgroundColor, equals(Colors.transparent));
      expect(theme.colorScheme.primary, equals(EklavyaColors.primaryMid));
      expect(theme.colorScheme.surface, equals(EklavyaColors.glassFallbackSolid));
      expect(theme.colorScheme.error, equals(EklavyaColors.error));
      expect(theme.splashColor, equals(EklavyaColors.pressedOverlay));
      expect(theme.highlightColor, equals(EklavyaColors.pressedOverlay));
      expect(theme.textTheme.displayLarge?.fontSize, equals(EklavyaTypography.display.fontSize));
      expect(theme.textTheme.displayLarge?.fontWeight, equals(EklavyaTypography.display.fontWeight));
      expect(theme.textTheme.displayLarge?.color, equals(EklavyaTypography.display.color));
      expect(theme.textTheme.displayLarge?.fontFamily, equals(EklavyaTypography.fontFamily));
      expect(theme.textTheme.bodyLarge?.fontSize, equals(EklavyaTypography.body.fontSize));
      expect(theme.textTheme.bodyLarge?.color, equals(EklavyaTypography.body.color));
      expect(theme.textTheme.labelLarge?.fontSize, equals(EklavyaTypography.button.fontSize));
      expect(theme.textTheme.labelLarge?.fontWeight, equals(EklavyaTypography.button.fontWeight));
    });

    testWidgets('ThemeExtension resolves from BuildContext.tokens', (tester) async {
      late EklavyaThemeExtension resolvedTokens;

      await tester.pumpWidget(
        MaterialApp(
          theme: EklavyaTheme.lightTheme,
          home: Builder(
            builder: (context) {
              resolvedTokens = context.tokens;
              return const SizedBox();
            },
          ),
        ),
      );

      expect(resolvedTokens.primary, equals(EklavyaColors.primary));
      expect(resolvedTokens.primaryMid, equals(EklavyaColors.primaryMid));
      expect(resolvedTokens.primaryStrong, equals(EklavyaColors.primaryStrong));
      expect(resolvedTokens.primaryVariant, equals(EklavyaColors.primaryVariant));
      expect(resolvedTokens.glassFallbackSolid, equals(EklavyaColors.glassFallbackSolid));
      expect(resolvedTokens.radiusM, equals(EklavyaShapes.m));
      expect(resolvedTokens.space4, equals(EklavyaSpacing.s4));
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
