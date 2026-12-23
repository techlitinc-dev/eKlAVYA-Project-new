import 'package:material_ui/material_ui.dart';
import '../glass_surface.dart';
import '../tokens/colors.dart';
import '../tokens/shapes.dart';
import '../tokens/spacing.dart';
import '../tokens/typography.dart';
import 'glass_progress.dart';
import 'status_pill.dart';

/// Single topic entry within a schedule day.
class ScheduleTopic {
  const ScheduleTopic({
    required this.name,
    required this.allocatedHours,
    required this.isCompleted,
    this.priority,
  });

  final String name;
  final double allocatedHours;
  final bool isCompleted;
  final String? priority;
}

/// Study schedule card for a specific day.
///
/// Requires real endpoint values:
/// - [dayNumber]
/// - [date]
/// - [topics]
/// - [completedHours]
/// - [totalHours]
/// - [progress]
///
/// Contains NO default schedule topics or synthetic calendar events.
class ScheduleCard extends StatelessWidget {
  const ScheduleCard({
    super.key,
    required this.dayNumber,
    required this.date,
    required this.topics,
    required this.completedHours,
    required this.totalHours,
    required this.progress,
    this.status,
  });

  final int dayNumber;
  final String date;
  final List<ScheduleTopic> topics;
  final double completedHours;
  final double totalHours;
  final double progress;
  final String? status;

  EklavyaStatus _mapScheduleStatus(String? s) {
    switch (s?.toLowerCase()) {
      case 'completed':
        return EklavyaStatus.completed;
      case 'active':
        return EklavyaStatus.inProgress;
      case 'abandoned':
        return EklavyaStatus.failed;
      default:
        return EklavyaStatus.info;
    }
  }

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
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Day $dayNumber',
                      style: EklavyaTypography.h2.copyWith(
                        color: EklavyaColors.textPrimary,
                      ),
                    ),
                    Text(
                      date,
                      overflow: TextOverflow.ellipsis,
                      style: EklavyaTypography.caption.copyWith(
                        color: EklavyaColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              if (status != null) ...[
                const SizedBox(width: EklavyaSpacing.space2),
                StatusPill(
                  status: _mapScheduleStatus(status),
                  label: status!.toUpperCase(),
                ),
              ],
            ],
          ),
          const SizedBox(height: EklavyaSpacing.space3),
          GlassProgress(
            value: progress.clamp(0.0, 1.0),
            label: '${completedHours.toStringAsFixed(1)} of ${totalHours.toStringAsFixed(1)} hrs',
          ),
          const SizedBox(height: EklavyaSpacing.space4),
          for (var i = 0; i < topics.length; i++) ...[
            _TopicItem(topic: topics[i]),
            if (i < topics.length - 1)
              const SizedBox(height: EklavyaSpacing.space2),
          ],
        ],
      ),
    );
  }
}

class _TopicItem extends StatelessWidget {
  const _TopicItem({required this.topic});

  final ScheduleTopic topic;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 36),
      padding: const EdgeInsets.symmetric(
        horizontal: EklavyaSpacing.space2,
        vertical: EklavyaSpacing.space1,
      ),
      decoration: BoxDecoration(
        color: EklavyaColors.glassSurfaceStrong,
        borderRadius: BorderRadius.circular(EklavyaShapes.radiusS),
        border: Border.all(color: EklavyaColors.glassBorder),
      ),
      child: Row(
        children: [
          Icon(
            topic.isCompleted ? Icons.check_circle : Icons.radio_button_unchecked,
            size: 18,
            color: topic.isCompleted ? EklavyaColors.success : EklavyaColors.textSecondary,
          ),
          const SizedBox(width: EklavyaSpacing.space2),
          Expanded(
            child: Text(
              topic.name,
              style: EklavyaTypography.bodySmall.copyWith(
                color: topic.isCompleted ? EklavyaColors.textSecondary : EklavyaColors.textPrimary,
                decoration: topic.isCompleted ? TextDecoration.lineThrough : null,
              ),
            ),
          ),
          const SizedBox(width: EklavyaSpacing.space2),
          Text(
            '${topic.allocatedHours.toStringAsFixed(1)}h',
            style: EklavyaTypography.caption.copyWith(
              color: EklavyaColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

