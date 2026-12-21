import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/design_system/components/empty_state.dart';
import '../../../../core/design_system/components/error_state.dart';
import '../../../../core/design_system/components/glass_button.dart';
import '../../../../core/design_system/components/glass_card.dart';
import '../../../../core/design_system/components/schedule_card.dart';
import '../../../../core/design_system/components/status_pill.dart';
import '../../../../core/design_system/glass_background.dart';
import '../../../../core/design_system/tokens/colors.dart';
import '../../../../core/design_system/tokens/spacing.dart';
import '../../../../core/design_system/tokens/typography.dart';
import '../../../../router/routes.dart';
import '../../data/dto/schedule_dtos.dart';
import '../providers/schedule_providers.dart';
import '../widgets/day_filter_bar.dart';
import '../widgets/parent_child_switcher.dart';
import '../widgets/regenerate_dialog.dart';
import '../widgets/schedule_progress_header.dart';
import '../widgets/week_strip_view.dart';

/// Parent viewer for student's active schedule with history and regeneration options
/// (Phase 11 text.md §5.2).
class ParentScheduleViewerPage extends ConsumerStatefulWidget {
  const ParentScheduleViewerPage({
    super.key,
    required this.childId,
  });

  final String childId;

  @override
  ConsumerState<ParentScheduleViewerPage> createState() =>
      _ParentScheduleViewerPageState();
}

class _ParentScheduleViewerPageState
    extends ConsumerState<ParentScheduleViewerPage> {
  late String _selectedChildId;
  DayFilterType _selectedFilter = DayFilterType.all;
  int _selectedDayNumber = 1;
  Schedule? _overriddenSchedule;

  @override
  void initState() {
    super.initState();
    _selectedChildId = widget.childId;
  }

  @override
  void didUpdateWidget(covariant ParentScheduleViewerPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.childId != widget.childId && widget.childId.isNotEmpty) {
      _selectedChildId = widget.childId;
      _overriddenSchedule = null;
    }
  }

  void _openRegenerateDialog(Schedule current) {
    showDialog<void>(
      context: context,
      builder: (ctx) => RegenerateDialog(
        schedule: current,
        onRegenerated: (newSchedule) {
          setState(() {
            _overriddenSchedule = newSchedule;
          });
          ref.invalidate(activeScheduleProvider(_selectedChildId));
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheduleAsync = ref.watch(activeScheduleProvider(_selectedChildId));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Study Plan'),
        backgroundColor: Colors.transparent,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.history),
            tooltip: 'Schedule History',
            onPressed: () {
              context.push(AppRoutes.scheduleHistoryPath(_selectedChildId));
            },
          ),
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert),
            onSelected: (val) {
              if (val == 'regenerate') {
                final current = _overriddenSchedule ?? scheduleAsync.asData?.value;
                if (current != null) {
                  _openRegenerateDialog(current);
                }
              }
            },
            itemBuilder: (context) => [
              const PopupMenuItem(
                value: 'regenerate',
                child: Row(
                  children: [
                    Icon(Icons.auto_mode, size: 20),
                    SizedBox(width: 8),
                    Text('Regenerate Plan'),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
      body: GlassBackground(
        child: SafeArea(
          child: scheduleAsync.when(
            loading: () => Center(
              child: Semantics(
                label: 'Loading study plan',
                child: const CircularProgressIndicator(),
              ),
            ),
            error: (err, _) => Center(
              child: Padding(
                padding: const EdgeInsets.all(EklavyaSpacing.space4),
                child: ErrorState(
                  message: err.toString().replaceFirst('Exception: ', ''),
                  onRetry: () => ref.invalidate(activeScheduleProvider(_selectedChildId)),
                ),
              ),
            ),
            data: (fetchedSchedule) {
              final schedule = _overriddenSchedule ?? fetchedSchedule;

              if (schedule == null) {
                return ListView(
                  padding: const EdgeInsets.all(EklavyaSpacing.space4),
                  children: [
                    ParentChildSwitcher(
                      selectedChildId: _selectedChildId,
                      onSelectChild: (nextId) => setState(() {
                        _selectedChildId = nextId;
                        _overriddenSchedule = null;
                      }),
                    ),
                    const EmptyState(
                      title: 'No Active Plan',
                      message:
                          'No active study plan found for this student. Generate a personalized plan tailored to their diagnostic test results.',
                    ),
                    const SizedBox(height: EklavyaSpacing.space4),
                    GlassButton(
                      label: 'Generate Study Plan',
                      onPressed: () {
                        context.push(
                          AppRoutes.scheduleGeneratePath(_selectedChildId),
                        );
                      },
                    ),
                  ],
                );
              }

              final summaryAsync =
                  ref.watch(progressSummaryProvider(schedule.scheduleId));
              final summary = summaryAsync.asData?.value;

              return RefreshIndicator(
                onRefresh: () async {
                  setState(() {
                    _overriddenSchedule = null;
                  });
                  ref.invalidate(activeScheduleProvider(_selectedChildId));
                  ref.invalidate(progressSummaryProvider(schedule.scheduleId));
                  ref.invalidate(todayEnrichmentProvider(schedule.scheduleId));
                },
                child: _buildContent(schedule, summary),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildAdherenceCard(Schedule schedule, ProgressSummary? summary) {
    final plannedMinutes = schedule.days.fold<int>(
      0,
      (sum, d) => sum + (d.totalHours * 60).round(),
    );
    final completedFromDays = schedule.days.fold<int>(
      0,
      (sum, d) =>
          sum + ((d.totalHours * 60) * (d.completionPercentage / 100.0)).round(),
    );
    final completedMinutes = (summary != null && summary.totalHoursStudied > 0)
        ? (summary.totalHoursStudied * 60).round()
        : completedFromDays;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: EklavyaSpacing.space4),
      child: GlassCard(
        key: const Key('parent_adherence_summary_card'),
        child: Row(
          children: [
            const Icon(Icons.track_changes_rounded, color: EklavyaColors.primaryStrong),
            const SizedBox(width: EklavyaSpacing.space3),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Adherence Summary',
                    style: EklavyaTypography.caption.copyWith(
                      color: EklavyaColors.textSecondary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    '$completedMinutes / $plannedMinutes min completed',
                    style: EklavyaTypography.body.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
            TextButton.icon(
              key: const Key('parent_regenerate_inline_button'),
              onPressed: () => _openRegenerateDialog(schedule),
              icon: const Icon(Icons.auto_mode, size: 18),
              label: const Text('Regenerate'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildContent(Schedule schedule, ProgressSummary? summary) {
    final revisionDaysSet = schedule.revisionDays.toSet();
    final practiceDaysSet = schedule.practiceTestDays.toSet();
    final bufferDaysSet = schedule.bufferDays.toSet();

    final filteredDays = schedule.days.where((day) {
      return switch (_selectedFilter) {
        DayFilterType.all => true,
        DayFilterType.revision => revisionDaysSet.contains(day.dayNumber),
        DayFilterType.practice => practiceDaysSet.contains(day.dayNumber),
        DayFilterType.buffer => bufferDaysSet.contains(day.dayNumber),
      };
    }).toList();

    return ListView(
      padding: const EdgeInsets.symmetric(vertical: EklavyaSpacing.space3),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: EklavyaSpacing.space4),
          child: ParentChildSwitcher(
            selectedChildId: _selectedChildId,
            onSelectChild: (nextId) => setState(() {
              _selectedChildId = nextId;
              _overriddenSchedule = null;
            }),
          ),
        ),
        // 1. Progress Header
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: EklavyaSpacing.space4),
          child: ScheduleProgressHeader(
            schedule: schedule,
            summary: summary,
          ),
        ),
        const SizedBox(height: EklavyaSpacing.space3),
        _buildAdherenceCard(schedule, summary),
        const SizedBox(height: EklavyaSpacing.space3),

        // 2. 7-Day Horizontal Week Strip
        WeekStripView(
          days: schedule.days,
          selectedDayNumber: _selectedDayNumber,
          onDaySelected: (dayNum) {
            setState(() {
              _selectedDayNumber = dayNum;
            });
          },
        ),
        const SizedBox(height: EklavyaSpacing.space3),

        // 3. Day Filter Bar (All / Revision / Practice / Buffer)
        DayFilterBar(
          selectedFilter: _selectedFilter,
          revisionCount: schedule.revisionDays.length,
          practiceCount: schedule.practiceTestDays.length,
          bufferCount: schedule.bufferDays.length,
          onFilterSelected: (filter) {
            setState(() {
              _selectedFilter = filter;
            });
          },
        ),
        const SizedBox(height: EklavyaSpacing.space3),

        // 4. Days List
        if (filteredDays.isEmpty)
          const Padding(
            padding: EdgeInsets.all(EklavyaSpacing.space6),
            child: EmptyState(
              title: 'No Days',
              message: 'No study days match the selected filter.',
            ),
          )
        else
          ...filteredDays.map((day) {
            String? dayTypeTag;
            if (revisionDaysSet.contains(day.dayNumber)) {
              dayTypeTag = 'Revision';
            } else if (practiceDaysSet.contains(day.dayNumber)) {
              dayTypeTag = 'Practice';
            } else if (bufferDaysSet.contains(day.dayNumber)) {
              dayTypeTag = 'Buffer';
            }

            return Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: EklavyaSpacing.space4,
                vertical: EklavyaSpacing.space2,
              ),
              child: GestureDetector(
                onTap: () {
                  context.push(
                    AppRoutes.dayDetailPath(schedule.scheduleId, day.dayNumber),
                    extra: {
                      'day': day,
                      'schedule': schedule,
                      'isParent': true,
                    },
                  );
                },
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (dayTypeTag != null)
                      Padding(
                        padding: const EdgeInsets.only(
                          left: EklavyaSpacing.space3,
                          bottom: EklavyaSpacing.space1,
                        ),
                        child: StatusPill(
                          status: EklavyaStatus.info,
                          label: dayTypeTag.toUpperCase(),
                        ),
                      ),
                    ScheduleCard(
                      dayNumber: day.dayNumber,
                      date: day.scheduleDate,
                      topics: day.topics
                          .map(
                            (t) => ScheduleTopic(
                              name: t.topic,
                              allocatedHours: t.estimatedHours,
                              isCompleted: day.completed ||
                                  day.completionPercentage >= 100.0,
                              priority: t.priority,
                            ),
                          )
                          .toList(),
                      completedHours:
                          (day.totalHours * day.completionPercentage / 100.0),
                      totalHours: day.totalHours,
                      progress: day.completionPercentage / 100.0,
                      status: day.completed
                          ? 'completed'
                          : (day.completionPercentage > 0 ? 'active' : 'pending'),
                    ),
                  ],
                ),
              ),
            );
          }),
        const SizedBox(height: EklavyaSpacing.space6),
      ],
    );
  }
}
