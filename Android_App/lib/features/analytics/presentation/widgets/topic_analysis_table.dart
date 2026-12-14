import 'package:material_ui/material_ui.dart';

import '../../../../core/design_system/components/glass_card.dart';
import '../../../../core/design_system/components/status_pill.dart';
import '../../../../core/design_system/tokens/colors.dart';
import '../../../../core/design_system/tokens/spacing.dart';
import '../../../../core/design_system/tokens/typography.dart';
import '../../data/dto/analytics_dtos.dart';

/// Table / list displaying granular topic performance analysis with expandable recommendations (§6.2.3).
class TopicAnalysisTable extends StatefulWidget {
  const TopicAnalysisTable({
    super.key,
    required this.topics,
  });

  final List<TopicAnalysis> topics;

  @override
  State<TopicAnalysisTable> createState() => _TopicAnalysisTableState();
}

class _TopicAnalysisTableState extends State<TopicAnalysisTable> {
  final Set<int> _expandedIndices = {};

  @override
  Widget build(BuildContext context) {
    if (widget.topics.isEmpty) {
      return GlassCard(
        child: Padding(
          padding: const EdgeInsets.all(EklavyaSpacing.space4),
          child: Text(
            'No topic analysis available.',
            style: EklavyaTypography.body.copyWith(
              color: EklavyaColors.textSecondary,
            ),
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(
                Icons.list_alt_rounded,
                size: 20,
                color: EklavyaColors.primaryVariant,
              ),
              const SizedBox(width: EklavyaSpacing.space2),
              Text(
                'Topic Analysis',
                style: EklavyaTypography.h2.copyWith(
                  color: EklavyaColors.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: EklavyaSpacing.space3),

          for (var i = 0; i < widget.topics.length; i++) ...[
            _buildTopicRow(widget.topics[i], i),
            if (i < widget.topics.length - 1)
              const Divider(
                color: EklavyaColors.glassBorder,
                height: 1,
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildTopicRow(TopicAnalysis topic, int index) {
    final isExpanded = _expandedIndices.contains(index);
    final hoursText =
        '≈${topic.estimatedHours.toStringAsFixed(topic.estimatedHours.truncateToDouble() == topic.estimatedHours ? 0 : 1)} h';

    return InkWell(
      onTap: topic.recommendation.isNotEmpty
          ? () {
              setState(() {
                if (isExpanded) {
                  _expandedIndices.remove(index);
                } else {
                  _expandedIndices.add(index);
                }
              });
            }
          : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: EklavyaSpacing.space3),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Topic name & Subject
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        topic.topic,
                        style: EklavyaTypography.body.copyWith(
                          fontWeight: FontWeight.w600,
                          color: EklavyaColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          Text(
                            topic.subject,
                            style: EklavyaTypography.caption.copyWith(
                              color: EklavyaColors.textSecondary,
                            ),
                          ),
                          if (topic.performanceLevel != null &&
                              topic.performanceLevel!.isNotEmpty) ...[
                            const SizedBox(width: 6),
                            _buildPerformanceLevelChip(topic.performanceLevel!),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),

                // Accuracy & Hours
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '${topic.accuracy.toStringAsFixed(1)}%',
                      style: EklavyaTypography.body.copyWith(
                        fontWeight: FontWeight.bold,
                        color: _getAccuracyColor(topic.accuracy),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      hoursText,
                      style: EklavyaTypography.caption.copyWith(
                        color: EklavyaColors.textSecondary,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
                const SizedBox(width: EklavyaSpacing.space2),

                // Priority Chip with required semantics (§6.4)
                _buildPriorityChip(topic.priority),

                if (topic.recommendation.isNotEmpty) ...[
                  const SizedBox(width: 4),
                  Icon(
                    isExpanded
                        ? Icons.keyboard_arrow_up
                        : Icons.keyboard_arrow_down,
                    size: 18,
                    color: EklavyaColors.textSecondary,
                  ),
                ],
              ],
            ),

            // Expandable recommendation
            if (isExpanded && topic.recommendation.isNotEmpty) ...[
              const SizedBox(height: EklavyaSpacing.space2),
              Container(
                padding: const EdgeInsets.all(EklavyaSpacing.space2),
                decoration: BoxDecoration(
                  color: EklavyaColors.glassSurfaceStrong,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: EklavyaColors.glassBorder),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.lightbulb_outline,
                      size: 16,
                      color: EklavyaColors.secondary,
                    ),
                    const SizedBox(width: EklavyaSpacing.space2),
                    Expanded(
                      child: Text(
                        topic.recommendation,
                        style: EklavyaTypography.caption.copyWith(
                          color: EklavyaColors.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildPriorityChip(String priority) {
    final normalized = priority.toUpperCase().trim();
    final (color, status) = switch (normalized) {
      'HIGH' => (EklavyaColors.error, EklavyaStatus.failed),
      'MEDIUM' => (EklavyaColors.warning, EklavyaStatus.pending),
      _ => (EklavyaColors.textSecondary, EklavyaStatus.info),
    };

    return Semantics(
      label: 'Priority ${normalized.toLowerCase()}',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        decoration: BoxDecoration(
          color: color.withAlpha(0x1F),
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: color.withAlpha(0x40)),
        ),
        child: Text(
          normalized,
          style: EklavyaTypography.caption.copyWith(
            color: color,
            fontWeight: FontWeight.bold,
            fontSize: 10,
          ),
        ),
      ),
    );
  }

  Widget _buildPerformanceLevelChip(String level) {
    final normalized = level.toLowerCase();
    final color = switch (normalized) {
      'strong' => EklavyaColors.success,
      'moderate' => EklavyaColors.warning,
      _ => EklavyaColors.error,
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(
        color: color.withAlpha(0x1F),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        level,
        style: EklavyaTypography.caption.copyWith(
          color: color,
          fontSize: 9,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }

  Color _getAccuracyColor(double accuracy) {
    if (accuracy >= 75) return EklavyaColors.success;
    if (accuracy >= 50) return EklavyaColors.warning;
    return EklavyaColors.error;
  }
}
