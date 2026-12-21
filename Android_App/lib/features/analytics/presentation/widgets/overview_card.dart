import 'package:material_ui/material_ui.dart';

import '../../../../core/design_system/components/glass_card.dart';
import '../../../../core/design_system/components/result_card.dart';
import '../../../../core/design_system/tokens/colors.dart';
import '../../../../core/design_system/tokens/spacing.dart';
import '../../../../core/design_system/tokens/typography.dart';
import '../../data/dto/analytics_dtos.dart';

/// Overview card presenting high-level exam result statistics (§6.2.1).
class OverviewCard extends StatelessWidget {
  const OverviewCard({
    super.key,
    required this.overview,
    this.generatedAt,
    this.reportTypeLabel,
  });

  final AnalyticsOverview overview;
  final DateTime? generatedAt;
  final String? reportTypeLabel;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Animated count-up score ring hero wrapping ResultCard
        TweenAnimationBuilder<double>(
          tween: Tween<double>(begin: 0.0, end: 1.0),
          duration: const Duration(milliseconds: 550),
          curve: Curves.easeOutCubic,
          builder: (context, t, _) {
            return ResultCard(
              percentage: overview.percentage * t,
              score: overview.totalScore * t,
              totalMarks: overview.maxScore.toDouble(),
              examType: overview.examType,
            );
          },
        ),
        const SizedBox(height: EklavyaSpacing.space4),

        // Statistics GlassCard
        GlassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      'Performance Breakdown',
                      style: EklavyaTypography.h2.copyWith(
                        color: EklavyaColors.textPrimary,
                      ),
                    ),
                  ),
                  if (reportTypeLabel != null && reportTypeLabel!.isNotEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: EklavyaSpacing.space2,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: EklavyaColors.primary.withAlpha(0x24),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        reportTypeLabel!,
                        style: EklavyaTypography.caption.copyWith(
                          color: EklavyaColors.primaryStrong,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: EklavyaSpacing.space3),

              // Metrics Row: Accuracy & Optional Percentile
              Row(
                children: [
                  Expanded(
                    child: _MetricTile(
                      label: 'Accuracy',
                      value: '${overview.accuracy.toStringAsFixed(1)}%',
                      semanticsLabel:
                          'Overall accuracy ${overview.accuracy.toStringAsFixed(1)} percent',
                      color: EklavyaColors.primaryVariant,
                    ),
                  ),
                  if (overview.percentile != null) ...[
                    const SizedBox(width: EklavyaSpacing.space3),
                    Expanded(
                      child: _MetricTile(
                        label: 'Percentile',
                        value: '${overview.percentile!.toStringAsFixed(1)} %ile',
                        semanticsLabel:
                            'Percentile ${overview.percentile!.toStringAsFixed(1)}',
                        color: EklavyaColors.secondary,
                      ),
                    ),
                  ],
                  if (overview.timeTaken != null) ...[
                    const SizedBox(width: EklavyaSpacing.space3),
                    Expanded(
                      child: _MetricTile(
                        label: 'Time Taken',
                        value: _formatTime(overview.timeTaken!),
                        semanticsLabel:
                            'Time taken ${_formatTime(overview.timeTaken!)}',
                        color: EklavyaColors.textSecondary,
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: EklavyaSpacing.space3),

              // Question counters row
              Row(
                children: [
                  Expanded(
                    child: _CountBox(
                      label: 'Total',
                      count: overview.totalQuestions,
                      color: EklavyaColors.textPrimary,
                    ),
                  ),
                  const SizedBox(width: EklavyaSpacing.space2),
                  Expanded(
                    child: _CountBox(
                      label: 'Attempted',
                      count: overview.attempted,
                      color: EklavyaColors.primaryVariant,
                    ),
                  ),
                  const SizedBox(width: EklavyaSpacing.space2),
                  Expanded(
                    child: _CountBox(
                      label: 'Correct',
                      count: overview.correct,
                      color: EklavyaColors.success,
                    ),
                  ),
                  const SizedBox(width: EklavyaSpacing.space2),
                  Expanded(
                    child: _CountBox(
                      label: 'Incorrect',
                      count: overview.incorrect,
                      color: EklavyaColors.error,
                    ),
                  ),
                  const SizedBox(width: EklavyaSpacing.space2),
                  Expanded(
                    child: _CountBox(
                      label: 'Unattempted',
                      count: overview.unattempted,
                      color: EklavyaColors.textSecondary,
                    ),
                  ),
                ],
              ),

              if (generatedAt != null) ...[
                const SizedBox(height: EklavyaSpacing.space3),
                Align(
                  alignment: Alignment.centerRight,
                  child: Text(
                    'Generated: ${generatedAt!.toLocal().toString().split('.')[0]}',
                    style: EklavyaTypography.caption.copyWith(
                      color: EklavyaColors.textSecondary,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  String _formatTime(int seconds) {
    final m = seconds ~/ 60;
    final s = seconds % 60;
    if (m > 0) return '${m}m ${s}s';
    return '${s}s';
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({
    required this.label,
    required this.value,
    required this.semanticsLabel,
    required this.color,
  });

  final String label;
  final String value;
  final String semanticsLabel;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: semanticsLabel,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: EklavyaSpacing.space3,
          vertical: EklavyaSpacing.space2,
        ),
        decoration: BoxDecoration(
          color: color.withAlpha(0x1F),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: color.withAlpha(0x40)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: EklavyaTypography.caption.copyWith(
                color: EklavyaColors.textSecondary,
              ),
            ),
            const SizedBox(height: EklavyaSpacing.space1),
            Text(
              value,
              style: EklavyaTypography.h2.copyWith(
                color: color,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CountBox extends StatelessWidget {
  const _CountBox({
    required this.label,
    required this.count,
    required this.color,
  });

  final String label;
  final int count;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '$label: $count questions',
      child: Container(
        padding: const EdgeInsets.symmetric(
          vertical: EklavyaSpacing.space2,
          horizontal: EklavyaSpacing.space1,
        ),
        decoration: BoxDecoration(
          color: EklavyaColors.glassSurface,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: EklavyaColors.glassBorder),
        ),
        child: Column(
          children: [
            Text(
              '$count',
              style: EklavyaTypography.body.copyWith(
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: EklavyaTypography.caption.copyWith(
                color: EklavyaColors.textSecondary,
                fontSize: 10,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
