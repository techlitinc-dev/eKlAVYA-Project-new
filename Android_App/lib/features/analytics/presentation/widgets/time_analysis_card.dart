import 'package:material_ui/material_ui.dart';

import '../../../../core/design_system/components/glass_card.dart';
import '../../../../core/design_system/tokens/colors.dart';
import '../../../../core/design_system/tokens/shapes.dart';
import '../../../../core/design_system/tokens/spacing.dart';
import '../../../../core/design_system/tokens/typography.dart';
import '../../domain/models/normalized_report.dart';

/// Displays total time, average time per question, and the slowest-question callout
/// when real timing metrics are available (omitted when absent — GAP-020).
class TimeAnalysisCard extends StatelessWidget {
  const TimeAnalysisCard({
    super.key,
    required this.timeAnalysis,
  });

  final NormalizedTimeAnalysis timeAnalysis;

  String _formatDuration(int totalSeconds) {
    final safe = totalSeconds < 0 ? 0 : totalSeconds;
    final h = safe ~/ 3600;
    final m = (safe % 3600) ~/ 60;
    final s = safe % 60;
    if (h > 0) return '${h}h ${m}m';
    if (m > 0) return '${m}m ${s}s';
    return '${s}s';
  }

  @override
  Widget build(BuildContext context) {
    if (!timeAnalysis.hasAnyMetric) {
      return const SizedBox.shrink();
    }

    return GlassCard(
      key: const Key('analytics_time_analysis_card'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(
                Icons.timer_outlined,
                size: 20,
                color: EklavyaColors.primaryVariant,
              ),
              const SizedBox(width: EklavyaSpacing.space2),
              Expanded(
                child: Text(
                  'Time Analysis',
                  style: EklavyaTypography.h2.copyWith(
                    color: EklavyaColors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: EklavyaSpacing.space3),
          Row(
            children: [
              if (timeAnalysis.totalTimeSeconds != null)
                Expanded(
                  child: _TimeMetricTile(
                    label: 'Total Time',
                    value: _formatDuration(timeAnalysis.totalTimeSeconds!),
                    color: EklavyaColors.primaryVariant,
                  ),
                ),
              if (timeAnalysis.totalTimeSeconds != null &&
                  timeAnalysis.avgPerQuestionSeconds != null)
                const SizedBox(width: EklavyaSpacing.space3),
              if (timeAnalysis.avgPerQuestionSeconds != null)
                Expanded(
                  child: _TimeMetricTile(
                    label: 'Avg / Question',
                    value:
                        '${timeAnalysis.avgPerQuestionSeconds!.toStringAsFixed(1)}s',
                    color: EklavyaColors.secondary,
                  ),
                ),
            ],
          ),
          if (timeAnalysis.slowestQuestionLabel != null) ...[
            const SizedBox(height: EklavyaSpacing.space3),
            Container(
              key: const Key('analytics_slowest_question_callout'),
              padding: const EdgeInsets.all(EklavyaSpacing.space3),
              decoration: BoxDecoration(
                color: EklavyaColors.amberBg,
                borderRadius: BorderRadius.circular(EklavyaShapes.radiusS),
                border: Border.all(color: EklavyaColors.warning.withAlpha(0x55)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.hourglass_bottom_rounded,
                    size: 18,
                    color: EklavyaColors.warning,
                  ),
                  const SizedBox(width: EklavyaSpacing.space2),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Slowest Question Callout',
                          style: EklavyaTypography.caption.copyWith(
                            color: EklavyaColors.amberText,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          timeAnalysis.slowestQuestionSeconds != null
                              ? '${timeAnalysis.slowestQuestionLabel} • ${_formatDuration(timeAnalysis.slowestQuestionSeconds!)}'
                              : timeAnalysis.slowestQuestionLabel!,
                          style: EklavyaTypography.body.copyWith(
                            color: EklavyaColors.textPrimary,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _TimeMetricTile extends StatelessWidget {
  const _TimeMetricTile({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: EklavyaSpacing.space3,
        vertical: EklavyaSpacing.space2,
      ),
      decoration: BoxDecoration(
        color: color.withAlpha(0x1C),
        borderRadius: BorderRadius.circular(EklavyaShapes.radiusS),
        border: Border.all(color: color.withAlpha(0x45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: EklavyaTypography.caption.copyWith(
              color: EklavyaColors.textSecondary,
              fontSize: 11,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: EklavyaTypography.h2.copyWith(
              color: color,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
