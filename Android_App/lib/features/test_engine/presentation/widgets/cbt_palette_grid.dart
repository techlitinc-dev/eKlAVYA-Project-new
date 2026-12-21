import 'package:material_ui/material_ui.dart';

import '../../../../core/design_system/tokens/colors.dart';
import '../../../../core/design_system/tokens/shapes.dart';
import '../../../../core/design_system/tokens/spacing.dart';
import '../../../../core/design_system/tokens/typography.dart';
import '../../data/models/cbt_models.dart';

/// Fill color for a 5-state NTA palette tile.
Color cbtPaletteFillColor(PaletteStatus status) => switch (status) {
      PaletteStatus.notVisited => EklavyaColors.glassSurface,
      PaletteStatus.notAnswered => EklavyaColors.error.withAlpha(0x18),
      PaletteStatus.answered => EklavyaColors.success,
      PaletteStatus.markedForReview => EklavyaColors.secondary,
      PaletteStatus.answeredAndMarked => EklavyaColors.secondary,
    };

/// Border color for a 5-state NTA palette tile.
Color cbtPaletteBorderColor(PaletteStatus status) => switch (status) {
      PaletteStatus.notVisited => EklavyaColors.glassBorder,
      PaletteStatus.notAnswered => EklavyaColors.error,
      PaletteStatus.answered => EklavyaColors.success,
      PaletteStatus.markedForReview => EklavyaColors.secondary,
      PaletteStatus.answeredAndMarked => EklavyaColors.secondary,
    };

/// Foreground number color for a 5-state NTA palette tile.
Color cbtPaletteTextColor(PaletteStatus status) => switch (status) {
      PaletteStatus.notVisited => EklavyaColors.textPrimary,
      PaletteStatus.notAnswered => EklavyaColors.dangerText,
      PaletteStatus.answered => Colors.white,
      PaletteStatus.markedForReview => Colors.white,
      PaletteStatus.answeredAndMarked => Colors.white,
    };

/// Reusable 5-state NTA question palette grid, legend row, and summary counts
/// shared between portrait bottom sheets and landscape right rails.
class CbtPaletteGrid extends StatelessWidget {
  const CbtPaletteGrid({
    super.key,
    required this.questions,
    required this.palette,
    required this.currentIndex,
    required this.counts,
    required this.onSelectQuestion,
    this.crossAxisCount = 5,
    this.shrinkWrap = true,
    this.visibleIndices,
  });

  final List<CbtQuestion> questions;
  final List<PaletteEntry> palette;
  final int currentIndex;
  final PaletteSummaryCounts counts;
  final ValueChanged<int> onSelectQuestion;
  final int crossAxisCount;
  final bool shrinkWrap;
  final List<int>? visibleIndices;

  @override
  Widget build(BuildContext context) {
    final markedTotal = counts.markedForReview + counts.answeredAndMarked;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Counts summary row matching Task 6.5 contract
        Wrap(
          spacing: EklavyaSpacing.space2,
          runSpacing: EklavyaSpacing.space2,
          children: [
            _CountBadge(
              label: 'Answered ${counts.answered}',
              color: EklavyaColors.success,
            ),
            _CountBadge(
              label: 'Not Answered ${counts.notAnswered}',
              color: EklavyaColors.error,
            ),
            _CountBadge(
              label: 'Marked $markedTotal',
              color: EklavyaColors.secondary,
            ),
            _CountBadge(
              label: 'Not Visited ${counts.notVisited}',
              color: EklavyaColors.textSecondary,
            ),
          ],
        ),
        const SizedBox(height: EklavyaSpacing.space3),

        // 5-state color legend
        const Wrap(
          spacing: EklavyaSpacing.space3,
          runSpacing: EklavyaSpacing.space1,
          children: [
            _LegendSwatch(
              status: PaletteStatus.answered,
              label: 'Answered',
            ),
            _LegendSwatch(
              status: PaletteStatus.notAnswered,
              label: 'Not Answered',
            ),
            _LegendSwatch(
              status: PaletteStatus.markedForReview,
              label: 'Marked',
            ),
            _LegendSwatch(
              status: PaletteStatus.answeredAndMarked,
              label: 'Answered & Marked',
            ),
            _LegendSwatch(
              status: PaletteStatus.notVisited,
              label: 'Not Visited',
            ),
          ],
        ),
        const SizedBox(height: EklavyaSpacing.space4),

        // Numbered question grid
        Builder(
          builder: (context) {
            final displayIndices = visibleIndices ??
                List<int>.generate(questions.length, (i) => i);
            return GridView.builder(
              shrinkWrap: shrinkWrap,
              physics: shrinkWrap
                  ? const NeverScrollableScrollPhysics()
                  : const AlwaysScrollableScrollPhysics(),
              itemCount: displayIndices.length,
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: crossAxisCount,
                mainAxisSpacing: EklavyaSpacing.space2,
                crossAxisSpacing: EklavyaSpacing.space2,
                childAspectRatio: 1.05,
              ),
              itemBuilder: (context, gridIdx) {
                final idx = displayIndices[gridIdx];
                final q = questions[idx];
                final entry = idx < palette.length
                    ? palette[idx]
                    : const PaletteEntry();
                final status = entry.status;
                final isCurrent = idx == currentIndex;

            return Semantics(
              button: true,
              label: 'Question ${q.questionNumber}, ${status.name}',
              child: InkWell(
                key: ValueKey<String>('palette_tile_${q.questionNumber}'),
                borderRadius: BorderRadius.circular(EklavyaShapes.radiusS),
                onTap: () => onSelectQuestion(idx),
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Container(
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: cbtPaletteFillColor(status),
                        borderRadius:
                            BorderRadius.circular(EklavyaShapes.radiusS),
                        border: Border.all(
                          color: isCurrent
                              ? EklavyaColors.primaryDeep
                              : cbtPaletteBorderColor(status),
                          width: isCurrent ? 2.5 : 1.5,
                        ),
                      ),
                      child: Text(
                        '${q.questionNumber}',
                        style: EklavyaTypography.body.copyWith(
                          color: cbtPaletteTextColor(status),
                          fontWeight:
                              isCurrent ? FontWeight.w800 : FontWeight.w600,
                        ),
                      ),
                    ),
                    if (status == PaletteStatus.answeredAndMarked)
                      Positioned(
                        top: -3,
                        right: -3,
                        child: Container(
                          key: ValueKey<String>(
                            'palette_dot_${q.questionNumber}',
                          ),
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(
                            color: EklavyaColors.success,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 1.5),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            );
              },
            );
          },
        ),
      ],
    );
  }
}

class _CountBadge extends StatelessWidget {
  const _CountBadge({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: EklavyaSpacing.space2,
        vertical: EklavyaSpacing.space1,
      ),
      decoration: BoxDecoration(
        color: color.withAlpha(0x1E),
        borderRadius: BorderRadius.circular(EklavyaShapes.radiusS),
        border: Border.all(color: color.withAlpha(0x66)),
      ),
      child: Text(
        label,
        style: EklavyaTypography.caption.copyWith(
          color: EklavyaColors.textPrimary,
          fontWeight: FontWeight.w700,
          fontSize: 11,
        ),
      ),
    );
  }
}

class _LegendSwatch extends StatelessWidget {
  const _LegendSwatch({required this.status, required this.label});

  final PaletteStatus status;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Stack(
          clipBehavior: Clip.none,
          children: [
            Container(
              width: 14,
              height: 14,
              decoration: BoxDecoration(
                color: cbtPaletteFillColor(status),
                borderRadius: BorderRadius.circular(4),
                border: Border.all(
                  color: cbtPaletteBorderColor(status),
                  width: 1.2,
                ),
              ),
            ),
            if (status == PaletteStatus.answeredAndMarked)
              Positioned(
                top: -2,
                right: -2,
                child: Container(
                  width: 6,
                  height: 6,
                  decoration: const BoxDecoration(
                    color: EklavyaColors.success,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(width: EklavyaSpacing.space1),
        Text(
          label,
          style: EklavyaTypography.caption.copyWith(
            color: EklavyaColors.textSecondary,
            fontSize: 11,
          ),
        ),
      ],
    );
  }
}
