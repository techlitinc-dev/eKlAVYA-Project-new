import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/design_system/components/glass_button.dart';
import '../../../../core/design_system/components/glass_card.dart';
import '../../../../core/design_system/components/status_pill.dart';
import '../../../../core/design_system/glass_background.dart';
import '../../../../core/design_system/tokens/colors.dart';
import '../../../../core/design_system/tokens/spacing.dart';
import '../../../../core/design_system/tokens/typography.dart';
import '../../data/dto/schedule_dtos.dart';
import '../widgets/day_completion_sheet.dart';

/// Detailed view of a single study day with topics, subtopics, resources, goals,
/// milestones, and child completion actions (Phase 11 text.md §5.3).
class DayDetailPage extends ConsumerStatefulWidget {
  const DayDetailPage({
    super.key,
    required this.dayNumber,
    required this.day,
    required this.schedule,
    this.isParent = false,
  });

  final int dayNumber;
  final ScheduleDay day;
  final Schedule schedule;
  final bool isParent;

  @override
  ConsumerState<DayDetailPage> createState() => _DayDetailPageState();
}

class _DayDetailPageState extends ConsumerState<DayDetailPage> {
  late ScheduleDay _day;

  @override
  void initState() {
    super.initState();
    _day = widget.day;
  }

  EklavyaStatus _mapPriority(String priority) {
    return switch (priority.toLowerCase()) {
      'critical' => EklavyaStatus.failed,
      'high' => EklavyaStatus.inProgress,
      'medium' => EklavyaStatus.info,
      _ => EklavyaStatus.pending,
    };
  }

  void _openCompletionSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => DayCompletionSheet(
        scheduleId: widget.schedule.scheduleId,
        day: _day,
        onProgressUpdated: (update) {
          setState(() {
            _day = _day.copyWith(
              completed: update.status == 'completed',
              completionPercentage: update.completionPercentage,
            );
          });
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Study progress recorded successfully!'),
              backgroundColor: EklavyaColors.success,
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Determine day type
    final isRevision = widget.schedule.revisionDays.contains(_day.dayNumber);
    final isPractice = widget.schedule.practiceTestDays.contains(_day.dayNumber);
    final isBuffer = widget.schedule.bufferDays.contains(_day.dayNumber);

    String dayType = 'Study Day';
    if (isRevision) dayType = 'Revision Day';
    if (isPractice) dayType = 'Practice Test';
    if (isBuffer) dayType = 'Buffer Day';

    final isDone = _day.completed || _day.completionPercentage >= 100.0;

    return Scaffold(
      appBar: AppBar(
        title: Text('Day ${_day.dayNumber}'),
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      body: GlassBackground(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(EklavyaSpacing.space4),
            children: [
              // 1. Day Header Card
              GlassCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        StatusPill(
                          status: isRevision || isPractice
                              ? EklavyaStatus.info
                              : EklavyaStatus.completed,
                          label: dayType.toUpperCase(),
                        ),
                        if (isDone)
                          const StatusPill(
                            status: EklavyaStatus.completed,
                            label: 'COMPLETED',
                          )
                        else if (_day.completionPercentage > 0)
                          StatusPill(
                            status: EklavyaStatus.inProgress,
                            label: '${_day.completionPercentage.toStringAsFixed(0)}% DONE',
                          ),
                      ],
                    ),
                    const SizedBox(height: EklavyaSpacing.space2),
                    Text(
                      'Day ${_day.dayNumber} • ${_day.scheduleDate}',
                      style: EklavyaTypography.h1,
                    ),
                    const SizedBox(height: EklavyaSpacing.space1),
                    Text(
                      'Total Planned Study: ${_day.totalHours.toStringAsFixed(1)} hours • ${_day.topics.length} topics',
                      style: EklavyaTypography.caption.copyWith(
                        color: EklavyaColors.secondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: EklavyaSpacing.space4),

              // 2. Topics List
              Text(
                'Topics to Study (${_day.topics.length})',
                style: EklavyaTypography.h2,
              ),
              const SizedBox(height: EklavyaSpacing.space2),
              if (_day.topics.isEmpty)
                const GlassCard(
                  child: Text('No specific topics planned for this buffer or rest day.'),
                )
              else
                for (final topic in _day.topics) ...[
                  _buildTopicCard(topic),
                  const SizedBox(height: EklavyaSpacing.space3),
                ],

              // 3. Milestones Section
              if (_day.milestones.isNotEmpty) ...[
                const SizedBox(height: EklavyaSpacing.space2),
                const Text('Daily Milestones', style: EklavyaTypography.h2),
                const SizedBox(height: EklavyaSpacing.space2),
                GlassCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final milestone in _day.milestones) ...[
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(
                              Icons.flag_outlined,
                              size: 18,
                              color: EklavyaColors.primaryVariant,
                            ),
                            const SizedBox(width: EklavyaSpacing.space2),
                            Expanded(
                              child: Text(
                                milestone,
                                style: EklavyaTypography.body,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: EklavyaSpacing.space2),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: EklavyaSpacing.space4),
              ],

              // 4. Action Button or Read-Only Notice
              if (widget.isParent)
                const GlassCard(
                  child: Row(
                    children: [
                      Icon(Icons.info_outline, color: EklavyaColors.textSecondary),
                      SizedBox(width: EklavyaSpacing.space2),
                      Expanded(
                        child: Text(
                          'Study progress is marked by your child directly from their dashboard.',
                          style: TextStyle(color: EklavyaColors.textSecondary),
                        ),
                      ),
                    ],
                  ),
                )
              else ...[
                GlassButton(
                  label: isDone ? 'Update Day Progress' : 'Mark Day Complete',
                  onPressed: _openCompletionSheet,
                ),
              ],
              const SizedBox(height: EklavyaSpacing.space6),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTopicCard(DailyTopic topic) {
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  topic.topic,
                  style: EklavyaTypography.h2,
                ),
              ),
              StatusPill(
                status: _mapPriority(topic.priority),
                label: topic.priority.toUpperCase(),
              ),
            ],
          ),
          const SizedBox(height: EklavyaSpacing.space1),
          Text(
            'Subject: ${topic.subject} • Estimated Time: ${topic.estimatedHours.toStringAsFixed(1)} hrs',
            style: EklavyaTypography.caption.copyWith(
              color: EklavyaColors.textSecondary,
            ),
          ),
          const SizedBox(height: EklavyaSpacing.space3),

          // Subtopics
          if (topic.subtopics.isNotEmpty) ...[
            Text(
              'Subtopics',
              style: EklavyaTypography.body.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: EklavyaSpacing.space1),
            for (final sub in topic.subtopics) ...[
              Padding(
                padding: const EdgeInsets.only(left: EklavyaSpacing.space2, bottom: 4),
                child: Row(
                  children: [
                    const Icon(Icons.circle, size: 6, color: EklavyaColors.secondary),
                    const SizedBox(width: EklavyaSpacing.space2),
                    Expanded(child: Text(sub, style: EklavyaTypography.caption)),
                  ],
                ),
              ),
            ],
            const SizedBox(height: EklavyaSpacing.space2),
          ],

          // Resources
          if (topic.resources.isNotEmpty) ...[
            Text(
              'Recommended Resources',
              style: EklavyaTypography.body.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: EklavyaSpacing.space1),
            for (final res in topic.resources) ...[
              Padding(
                padding: const EdgeInsets.only(left: EklavyaSpacing.space2, bottom: 4),
                child: Row(
                  children: [
                    const Icon(Icons.menu_book, size: 14, color: EklavyaColors.primaryVariant),
                    const SizedBox(width: EklavyaSpacing.space2),
                    Expanded(child: Text(res, style: EklavyaTypography.caption)),
                  ],
                ),
              ),
            ],
            const SizedBox(height: EklavyaSpacing.space2),
          ],

          // Goals
          if (topic.goals.isNotEmpty) ...[
            Text(
              'Learning Goals',
              style: EklavyaTypography.body.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: EklavyaSpacing.space1),
            for (final goal in topic.goals) ...[
              Padding(
                padding: const EdgeInsets.only(left: EklavyaSpacing.space2, bottom: 4),
                child: Row(
                  children: [
                    const Icon(Icons.check_circle_outline, size: 14, color: EklavyaColors.success),
                    const SizedBox(width: EklavyaSpacing.space2),
                    Expanded(child: Text(goal, style: EklavyaTypography.caption)),
                  ],
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}
