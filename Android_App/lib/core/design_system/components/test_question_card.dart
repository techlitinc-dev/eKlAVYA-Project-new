import 'package:material_ui/material_ui.dart';
import '../glass_surface.dart';
import '../tokens/colors.dart';
import '../tokens/shapes.dart';
import '../tokens/spacing.dart';
import '../tokens/typography.dart';

/// Question card for test taking.
///
/// Requires real endpoint values:
/// - [questionNumber]
/// - [stem]
/// - [options]
/// - [selectedOptionIndex]
/// - [onSelectOption]
///
/// Contains NO fake/mock/default records or sample questions.
class TestQuestionCard extends StatelessWidget {
  const TestQuestionCard({
    super.key,
    required this.questionNumber,
    required this.stem,
    required this.options,
    required this.selectedOptionIndex,
    required this.onSelectOption,
  });

  final int questionNumber;
  final String stem;
  final List<String> options;
  final int? selectedOptionIndex;
  final ValueChanged<int> onSelectOption;

  static const List<String> _optionLetters = ['A', 'B', 'C', 'D', 'E', 'F'];

  @override
  Widget build(BuildContext context) {
    return GlassSurface(
      blur: EklavyaShapes.blurMedium,
      radius: EklavyaShapes.radiusM,
      elevation: EklavyaShapes.elevationMedium,
      padding: const EdgeInsets.all(EklavyaSpacing.space4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: EklavyaSpacing.space2,
                  vertical: EklavyaSpacing.space1,
                ),
                decoration: BoxDecoration(
                  color: EklavyaColors.primary.withAlpha(0x3D), // 24%
                  borderRadius: BorderRadius.circular(EklavyaShapes.radiusS),
                  border: Border.all(color: EklavyaColors.primaryVariant),
                ),
                child: Text(
                  'Q$questionNumber',
                  style: EklavyaTypography.caption.copyWith(
                    color: EklavyaColors.primaryVariant,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(width: EklavyaSpacing.space2),
              Text(
                'Question $questionNumber',
                style: EklavyaTypography.h2.copyWith(
                  color: EklavyaColors.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: EklavyaSpacing.space3),
          Text(
            stem,
            style: EklavyaTypography.body.copyWith(
              color: EklavyaColors.textPrimary,
            ),
          ),
          const SizedBox(height: EklavyaSpacing.space4),
          for (var i = 0; i < options.length; i++) ...[
            _OptionRow(
              letter: i < _optionLetters.length ? _optionLetters[i] : '${i + 1}',
              text: options[i],
              isSelected: selectedOptionIndex == i,
              onTap: () => onSelectOption(i),
            ),
            if (i < options.length - 1)
              const SizedBox(height: EklavyaSpacing.space2),
          ],
        ],
      ),
    );
  }
}

class _OptionRow extends StatelessWidget {
  const _OptionRow({
    required this.letter,
    required this.text,
    required this.isSelected,
    required this.onTap,
  });

  final String letter;
  final String text;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final borderCol = isSelected ? EklavyaColors.primaryVariant : EklavyaColors.glassBorder;
    final bgCol = isSelected
        ? EklavyaColors.primary.withAlpha(0x3D) // 24%
        : EklavyaColors.glassSurfaceStrong;

    return Semantics(
      button: true,
      selected: isSelected,
      label: 'Option $letter: $text',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(EklavyaShapes.radiusS),
          child: Container(
            constraints: const BoxConstraints(minHeight: EklavyaSpacing.minTouchTarget),
            padding: const EdgeInsets.symmetric(
              horizontal: EklavyaSpacing.space3,
              vertical: EklavyaSpacing.space2,
            ),
            decoration: BoxDecoration(
              color: bgCol,
              borderRadius: BorderRadius.circular(EklavyaShapes.radiusS),
              border: Border.all(color: borderCol, width: isSelected ? 1.5 : 1.0),
            ),
            child: Row(
              children: [
                Icon(
                  isSelected ? Icons.check_circle : Icons.radio_button_unchecked,
                  size: 20,
                  color: isSelected ? EklavyaColors.primaryVariant : EklavyaColors.textSecondary,
                ),
                const SizedBox(width: EklavyaSpacing.space2),
                Text(
                  '$letter.',
                  style: EklavyaTypography.body.copyWith(
                    fontWeight: FontWeight.w600,
                    color: isSelected ? EklavyaColors.textPrimary : EklavyaColors.textSecondary,
                  ),
                ),
                const SizedBox(width: EklavyaSpacing.space2),
                Expanded(
                  child: Text(
                    text,
                    style: EklavyaTypography.body.copyWith(
                      color: EklavyaColors.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

