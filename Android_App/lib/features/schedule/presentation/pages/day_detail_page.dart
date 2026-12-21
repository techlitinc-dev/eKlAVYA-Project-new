import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/design_system/components/empty_state.dart';
import '../../../../core/design_system/components/error_state.dart';
import '../../../../core/design_system/components/glass_button.dart';
import '../../../../core/design_system/components/glass_card.dart';
import '../../../../core/design_system/components/status_pill.dart';
import '../../../../core/design_system/glass_background.dart';
import '../../../../core/design_system/tokens/colors.dart';
import '../../../../core/design_system/tokens/shapes.dart';
import '../../../../core/design_system/tokens/spacing.dart';
import '../../../../core/design_system/tokens/typography.dart';
import '../../data/dto/schedule_dtos.dart';
import '../providers/schedule_providers.dart';
import '../widgets/day_completion_sheet.dart';
import '../widgets/study_materials_panel.dart';

/// Detailed view of a single study day with topics, subtopics, resources, goals,
/// milestones, and child completion actions (Phase 11 text.md §5.3).
///
/// GAP-033: [day]/[schedule] may be null on a deep link or refresh — the page
/// then loads the schedule by [scheduleId] from the backend and shows honest
/// loading / not-found states instead of fabricated empty objects.
class DayDetailPage extends ConsumerStatefulWidget {
  const DayDetailPage({
    super.key,
    required this.scheduleId,
    required this.dayNumber,
    this.day,
    this.schedule,
    this.isParent = false,
  });

  final String scheduleId;
  final int dayNumber;
  final ScheduleDay? day;
  final Schedule? schedule;
  final bool isParent;

  @override
  ConsumerState<DayDetailPage> createState() => _DayDetailPageState();
}

class _DayDetailPageState extends ConsumerState<DayDetailPage> {
  ScheduleDay? _day;
  Schedule? _schedule;
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _day = widget.day;
    _schedule = widget.schedule;
    if (_day == null || _schedule == null) {
      _loadFromBackend();
    }
  }

  Future<void> _loadFromBackend() async {
    if (widget.scheduleId.isEmpty) {
      setState(() => _error = 'No schedule id was provided for this day.');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    final result =
        await ref.read(scheduleRepositoryProvider).getSchedule(widget.scheduleId);
    if (!mounted) return;
    result.when(
      success: (schedule) {
        ScheduleDay? found;
        for (final d in schedule.days) {
          if (d.dayNumber == widget.dayNumber) {
            found = d;
            break;
          }
        }
        setState(() {
          _schedule = schedule;
          _day = found;
          _loading = false;
          _error = found == null
              ? 'Day ${widget.dayNumber} was not found in this schedule.'
              : null;
        });
      },
      failure: (error) => setState(() {
        _loading = false;
        _error = error.message;
      }),
    );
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
    final schedule = _schedule;
    final day = _day;
    if (schedule == null || day == null) return;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => DayCompletionSheet(
        scheduleId: schedule.scheduleId,
        day: day,
        onProgressUpdated: (update) {
          setState(() {
            _day = day.copyWith(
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

  void _openTaskSheet(DailyTopic topic, ScheduleDay day, Schedule schedule) {
    final durationMinutes = (topic.estimatedHours * 60).round();
    final subjectStyle = _subjectTint(topic.subject);

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.78,
        minChildSize: 0.5,
        maxChildSize: 0.95,
        builder: (sheetCtx, scrollController) => SafeArea(
          key: const Key('day_task_detail_sheet'),
          child: ListView(
            controller: scrollController,
            padding: const EdgeInsets.all(EklavyaSpacing.space4),
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: EklavyaSpacing.space2,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: subjectStyle.bg,
                      borderRadius:
                          BorderRadius.circular(EklavyaShapes.radiusChip),
                    ),
                    child: Text(
                      topic.subject,
                      style: EklavyaTypography.caption.copyWith(
                        color: subjectStyle.fg,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: EklavyaSpacing.space2),
                  Text(
                    '$durationMinutes min',
                    style: EklavyaTypography.caption.copyWith(
                      color: EklavyaColors.textSecondary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: EklavyaSpacing.space2),
              Text(topic.topic, style: EklavyaTypography.h1),
              if (topic.goals.isNotEmpty) ...[
                const SizedBox(height: EklavyaSpacing.space2),
                Text(
                  topic.goals.join(' • '),
                  style: EklavyaTypography.body.copyWith(
                    color: EklavyaColors.textSecondary,
                  ),
                ),
              ],
              const SizedBox(height: EklavyaSpacing.space4),
              StudyMaterialsPanel(
                examType: schedule.examType,
                subject: topic.subject,
                topic: topic.topic,
                studentId: schedule.studentId,
                isParent: widget.isParent,
              ),
              if (!widget.isParent) ...[
                const SizedBox(height: EklavyaSpacing.space3),
                GlassButton(
                  label: 'Mark Day Complete',
                  onPressed: () {
                    Navigator.of(ctx).pop();
                    _openCompletionSheet();
                  },
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  ({Color bg, Color fg}) _subjectTint(String subject) {
    final s = subject.toLowerCase();
    if (s.contains('phys')) {
      return (
        bg: EklavyaColors.primary.withAlpha(0x24),
        fg: EklavyaColors.primaryStrong,
      );
    }
    if (s.contains('chem')) {
      return (
        bg: EklavyaColors.emeraldBg,
        fg: EklavyaColors.emeraldText,
      );
    }
    if (s.contains('math')) {
      return (
        bg: EklavyaColors.amberBg,
        fg: EklavyaColors.amberText,
      );
    }
    if (s.contains('bio')) {
      return (
        bg: EklavyaColors.softPink,
        fg: EklavyaColors.error,
      );
    }
    return (
      bg: EklavyaColors.glassSurfaceStrong,
      fg: EklavyaColors.textPrimary,
    );
  }

  @override
  Widget build(BuildContext context) {
    final day = _day;
    final schedule = _schedule;

    if (_loading || (day == null && _error == null)) {
      return Scaffold(
        appBar: AppBar(title: Text('Day ${widget.dayNumber}'), elevation: 0),
        body: const GlassBackground(
          child: Center(child: CircularProgressIndicator()),
        ),
      );
    }

    if (day == null || schedule == null) {
      return Scaffold(
        appBar: AppBar(title: Text('Day ${widget.dayNumber}'), elevation: 0),
        body: GlassBackground(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(EklavyaSpacing.space4),
              child: _error != null
                  ? ErrorState(
                      title: 'Day details unavailable',
                      message: _error!,
                      onRetry: _loadFromBackend,
                    )
                  : EmptyState(
                      title: 'No schedule day found',
                      message: 'Day ${widget.dayNumber} is not available yet.',
                    ),
            ),
          ),
        ),
      );
    }

    // Determine day type
    final isRevision = schedule.revisionDays.contains(day.dayNumber);
    final isPractice = schedule.practiceTestDays.contains(day.dayNumber);
    final isBuffer = schedule.bufferDays.contains(day.dayNumber);

    String dayType = 'Study Day';
    if (isRevision) dayType = 'Revision Day';
    if (isPractice) dayType = 'Practice Test';
    if (isBuffer) dayType = 'Buffer Day';

    final isDone = day.completed || day.completionPercentage >= 100.0;

    return Scaffold(
      appBar: AppBar(
        title: Text('Day ${day.dayNumber}'),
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
                        else if (day.completionPercentage > 0)
                          StatusPill(
                            status: EklavyaStatus.inProgress,
                            label: '${day.completionPercentage.toStringAsFixed(0)}% DONE',
                          ),
                      ],
                    ),
                    const SizedBox(height: EklavyaSpacing.space2),
                    Text(
                      'Day ${day.dayNumber} • ${day.scheduleDate}',
                      style: EklavyaTypography.h1,
                    ),
                    const SizedBox(height: EklavyaSpacing.space1),
                    Text(
                      'Total Planned Study: ${day.totalHours.toStringAsFixed(1)} hours • ${day.topics.length} topics',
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
                'Topics to Study (${day.topics.length})',
                style: EklavyaTypography.h2,
              ),
              const SizedBox(height: EklavyaSpacing.space2),
              if (day.topics.isEmpty)
                const GlassCard(
                  child: Text('No specific topics planned for this buffer or rest day.'),
                )
              else
                for (final topic in day.topics) ...[
                  _buildTopicCard(topic, day, schedule),
                  const SizedBox(height: EklavyaSpacing.space3),
                ],

              // 3. Milestones Section
              if (day.milestones.isNotEmpty) ...[
                const SizedBox(height: EklavyaSpacing.space2),
                const Text('Daily Milestones', style: EklavyaTypography.h2),
                const SizedBox(height: EklavyaSpacing.space2),
                GlassCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final milestone in day.milestones) ...[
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

  Widget _buildTopicCard(DailyTopic topic, ScheduleDay day, Schedule schedule) {
    final subjectStyle = _subjectTint(topic.subject);
    final durationMinutes = (topic.estimatedHours * 60).round();
    final isDayDone = day.completed || day.completionPercentage >= 100.0;

    return InkWell(
      key: Key('day_task_card_${topic.topic}'),
      onTap: () => _openTaskSheet(topic, day, schedule),
      borderRadius: BorderRadius.circular(EklavyaShapes.radiusL),
      child: GlassCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: EklavyaSpacing.space2,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: subjectStyle.bg,
                    borderRadius:
                        BorderRadius.circular(EklavyaShapes.radiusChip),
                  ),
                  child: Text(
                    topic.subject,
                    style: EklavyaTypography.caption.copyWith(
                      color: subjectStyle.fg,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: EklavyaSpacing.space2),
                Text(
                  '$durationMinutes min',
                  style: EklavyaTypography.caption.copyWith(
                    color: EklavyaColors.textSecondary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const Spacer(),
                if (isDayDone) ...[
                  const Icon(
                    Icons.check_circle_rounded,
                    size: 16,
                    color: EklavyaColors.success,
                  ),
                  const SizedBox(width: 6),
                ],
                StatusPill(
                  status: isDayDone
                      ? EklavyaStatus.completed
                      : _mapPriority(topic.priority),
                  label: topic.priority.toUpperCase(),
                ),
              ],
            ),
            const SizedBox(height: EklavyaSpacing.space1),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    topic.topic,
                    style: EklavyaTypography.h2,
                  ),
                ),
                const Icon(
                  Icons.menu_book_outlined,
                  size: 18,
                  color: EklavyaColors.primaryStrong,
                ),
              ],
            ),
            const SizedBox(height: EklavyaSpacing.space2),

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
      ),
    );
  }
}
