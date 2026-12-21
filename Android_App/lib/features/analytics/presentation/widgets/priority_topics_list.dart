import 'package:material_ui/material_ui.dart';

import '../../../../core/design_system/components/glass_card.dart';
import '../../../../core/design_system/tokens/colors.dart';
import '../../../../core/design_system/tokens/spacing.dart';
import '../../../../core/design_system/tokens/typography.dart';
import '../../data/dto/analytics_dtos.dart';

/// Renders HIGH-priority weak topics or priority topics list (§6.2.5).
class PriorityTopicsList extends StatelessWidget {
  const PriorityTopicsList({
    super.key,
    required this.weakTopics,
    this.fallbackPriorityTopics = const [],
  });

  /// Topics from GET /{id}/weak-topics (HIGH priority)
  final List<PriorityTopic> weakTopics;

  /// Fallback topics from report.priority_topics
  final List<PriorityTopic> fallbackPriorityTopics;

  @override
  Widget build(BuildContext context) {
    final effectiveTopics = weakTopics.isNotEmpty
        ? weakTopics
        : _sortTopics(fallbackPriorityTopics);

    if (effectiveTopics.isEmpty) {
      return const SizedBox.shrink();
    }

    final title = weakTopics.isNotEmpty
        ? 'High Priority Focus Areas'
        : 'Priority Topics';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Icon(
              Icons.warning_amber_rounded,
              size: 20,
              color: EklavyaColors.warning,
            ),
            const SizedBox(width: EklavyaSpacing.space2),
            Expanded(
              child: Text(
                title,
                style: EklavyaTypography.h2.copyWith(
                  color: EklavyaColors.textPrimary,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: EklavyaSpacing.space3),

        for (final topic in effectiveTopics) ...[
          _PriorityTopicCard(topic: topic),
          const SizedBox(height: EklavyaSpacing.space3),
        ],
      ],
    );
  }

  List<PriorityTopic> _sortTopics(List<PriorityTopic> list) {
    final copy = List<PriorityTopic>.from(list);
    copy.sort((a, b) {
      int score(String p) => switch (p.toUpperCase().trim()) {
            'HIGH' => 3,
            'MEDIUM' => 2,
            'LOW' => 1,
            _ => 0,
          };
      return score(b.priority).compareTo(score(a.priority));
    });
    return copy;
  }
}

class _PriorityTopicCard extends StatelessWidget {
  const _PriorityTopicCard({required this.topic});

  final PriorityTopic topic;

  @override
  Widget build(BuildContext context) {
    final normalized = topic.priority.toUpperCase().trim();
    final badgeColor = switch (normalized) {
      'HIGH' => EklavyaColors.error,
      'MEDIUM' => EklavyaColors.warning,
      _ => EklavyaColors.textSecondary,
    };

    final hoursText =
        '≈${topic.estimatedHours.toStringAsFixed(topic.estimatedHours.truncateToDouble() == topic.estimatedHours ? 0 : 1)} h';

    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header: Topic name, subject, and Priority chip
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      topic.topic,
                      style: EklavyaTypography.h2.copyWith(
                        fontSize: 16,
                        color: EklavyaColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      topic.subject,
                      style: EklavyaTypography.caption.copyWith(
                        color: EklavyaColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              Semantics(
                label: 'Priority ${normalized.toLowerCase()}',
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: badgeColor.withAlpha(0x1F),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: badgeColor.withAlpha(0x40)),
                  ),
                  child: Text(
                    normalized,
                    style: EklavyaTypography.caption.copyWith(
                      color: badgeColor,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: EklavyaSpacing.space3),

          // Accuracy target & Estimated Hours
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: EklavyaColors.glassSurfaceStrong,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: EklavyaColors.glassBorder),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '${topic.currentAccuracy.toStringAsFixed(0)}%',
                      style: EklavyaTypography.body.copyWith(
                        fontWeight: FontWeight.bold,
                        color: EklavyaColors.error,
                      ),
                    ),
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 4),
                      child: Icon(
                        Icons.arrow_forward_rounded,
                        size: 14,
                        color: EklavyaColors.textSecondary,
                      ),
                    ),
                    Text(
                      '${topic.targetAccuracy.toStringAsFixed(0)}% Target',
                      style: EklavyaTypography.body.copyWith(
                        fontWeight: FontWeight.bold,
                        color: EklavyaColors.success,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: EklavyaSpacing.space3),
              Text(
                hoursText,
                style: EklavyaTypography.caption.copyWith(
                  color: EklavyaColors.textSecondary,
                ),
              ),
            ],
          ),

          // Reason
          if (topic.reason.isNotEmpty) ...[
            const SizedBox(height: EklavyaSpacing.space3),
            Text(
              topic.reason,
              style: EklavyaTypography.body.copyWith(
                color: EklavyaColors.textPrimary,
                fontSize: 13,
              ),
            ),
          ],

          // Action Items checklist
          if (topic.actionItems.isNotEmpty) ...[
            const SizedBox(height: EklavyaSpacing.space3),
            Text(
              'Action Items',
              style: EklavyaTypography.caption.copyWith(
                color: EklavyaColors.textSecondary,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: EklavyaSpacing.space1),
            for (final action in topic.actionItems)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(top: 2),
                      child: Icon(
                        Icons.check_box_outlined,
                        size: 16,
                        color: EklavyaColors.primaryVariant,
                      ),
                    ),
                    const SizedBox(width: EklavyaSpacing.space2),
                    Expanded(
                      child: Text(
                        action,
                        style: EklavyaTypography.body.copyWith(
                          color: EklavyaColors.textPrimary,
                          fontSize: 13,
                        ),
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
