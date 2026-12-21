import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/design_system/components/empty_state.dart';
import '../../../../core/design_system/components/error_state.dart';
import '../../../../core/design_system/components/glass_button.dart';
import '../../../../core/design_system/components/glass_card.dart';
import '../../../../core/design_system/components/schedule_card.dart';
import '../../../../core/design_system/components/status_pill.dart';
import '../../../../core/design_system/glass_background.dart';
import '../../../../core/design_system/tokens/colors.dart';
import '../../../../core/design_system/tokens/shapes.dart';
import '../../../../core/design_system/tokens/spacing.dart';
import '../../../../core/design_system/tokens/typography.dart';
import '../../../../core/network/api_result.dart';
import '../../../../core/session/session_providers.dart';
import '../../../../router/routes.dart';
import '../../data/dto/schedule_dtos.dart';
import '../../domain/models/schedule_models.dart';
import '../providers/schedule_providers.dart';
import '../widgets/day_filter_bar.dart';
import '../widgets/schedule_progress_header.dart';
import '../widgets/week_strip_view.dart';

enum _ChildScheduleTab { schedule, dueRevision }

/// Child view of the active personalized study plan with 7-day week strip,
/// animated progress header, today/upcoming day cards, section error isolation
/// (`GAP-043`), and conditional `"Due Revision"` tab (`Task 8.3`).
class ChildSchedulePage extends ConsumerStatefulWidget {
  const ChildSchedulePage({
    super.key,
    this.scheduleId,
  });

  final String? scheduleId;

  @override
  ConsumerState<ChildSchedulePage> createState() => _ChildSchedulePageState();
}

class _ChildSchedulePageState extends ConsumerState<ChildSchedulePage> {
  DayFilterType _selectedFilter = DayFilterType.all;
  int _selectedDayNumber = 1;
  bool _hasUserSelectedDay = false;
  _ChildScheduleTab _activeTab = _ChildScheduleTab.schedule;
  final Set<String> _optimisticallyCompletedRevisions = <String>{};

  Future<void> _markRevisionComplete(String studentId, DueRevisionItem item) async {
    setState(() => _optimisticallyCompletedRevisions.add(item.topicId));
    final res = await ref.read(childScheduleRepositoryProvider).markRevisionComplete(
          studentId: studentId,
          topicId: item.topicId,
        );
    if (!mounted) return;
    if (res is ApiFailure<void>) {
      setState(() => _optimisticallyCompletedRevisions.remove(item.topicId));
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(res.error.message)),
      );
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Marked "${item.topicName}" revision complete')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final sessionManager = ref.watch(sessionManagerProvider);
    final studentId = sessionManager.currentSession?.actorId ?? '';

    final scheduleAsync = ref.watch(activeScheduleProvider(studentId));
    final dueAsync = ref.watch(dueRevisionsProvider(studentId));
    final dueItems = (dueAsync.asData?.value ?? const <DueRevisionItem>[])
        .where((i) => !_optimisticallyCompletedRevisions.contains(i.topicId))
        .toList(growable: false);

    return Scaffold(
      appBar: AppBar(
        title: const Text('My Study Schedule'),
        backgroundColor: Colors.transparent,
        elevation: 0,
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
                  onRetry: () => ref.invalidate(activeScheduleProvider(studentId)),
                ),
              ),
            ),
            data: (schedule) {
              if (schedule == null) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(EklavyaSpacing.space4),
                    child: dueItems.isEmpty
                        ? const EmptyState(
                            title: 'No Active Schedule',
                            message:
                                'No active schedule — your parent can generate one from your latest analysis.',
                          )
                        : Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const EmptyState(
                                title: 'No Active Schedule',
                                message:
                                    'No active schedule — your parent can generate one from your latest analysis.',
                              ),
                              const SizedBox(height: EklavyaSpacing.space4),
                              _DueRevisionList(
                                studentId: studentId,
                                items: dueItems,
                                onMarkComplete: (item) =>
                                    _markRevisionComplete(studentId, item),
                              ),
                            ],
                          ),
                  ),
                );
              }

              final summaryAsync =
                  ref.watch(progressSummaryProvider(schedule.scheduleId));
              final summary = summaryAsync.asData?.value;
              final summaryError = summaryAsync.hasError
                  ? summaryAsync.error.toString().replaceFirst('Exception: ', '')
                  : null;

              final todayEnrichmentAsync =
                  ref.watch(todayEnrichmentProvider(schedule.scheduleId));
              final todayEnrichedItems =
                  todayEnrichmentAsync.asData?.value ?? const <TodayTopicItem>[];

              return RefreshIndicator(
                onRefresh: () async {
                  ref.invalidate(activeScheduleProvider(studentId));
                  ref.invalidate(progressSummaryProvider(schedule.scheduleId));
                  ref.invalidate(todayEnrichmentProvider(schedule.scheduleId));
                  ref.invalidate(dueRevisionsProvider(studentId));
                },
                child: Column(
                  children: [
                    if (dueItems.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: EklavyaSpacing.space4,
                          vertical: EklavyaSpacing.space2,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: ChoiceChip(
                                key: const Key('tab_child_schedule'),
                                label: const Center(child: Text('Study Plan')),
                                selected: _activeTab == _ChildScheduleTab.schedule,
                                onSelected: (_) => setState(
                                  () => _activeTab = _ChildScheduleTab.schedule,
                                ),
                              ),
                            ),
                            const SizedBox(width: EklavyaSpacing.space2),
                            Expanded(
                              child: ChoiceChip(
                                key: const Key('tab_due_revision'),
                                label: Center(
                                  child: Text('Due revision (${dueItems.length})'),
                                ),
                                selected:
                                    _activeTab == _ChildScheduleTab.dueRevision,
                                onSelected: (_) => setState(
                                  () => _activeTab = _ChildScheduleTab.dueRevision,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    Expanded(
                      child: _activeTab == _ChildScheduleTab.dueRevision &&
                              dueItems.isNotEmpty
                          ? ListView(
                              physics: const AlwaysScrollableScrollPhysics(),
                              padding: const EdgeInsets.all(EklavyaSpacing.space4),
                              children: [
                                _DueRevisionList(
                                  studentId: studentId,
                                  items: dueItems,
                                  onMarkComplete: (item) =>
                                      _markRevisionComplete(studentId, item),
                                ),
                              ],
                            )
                          : _buildScheduleContent(
                              schedule,
                              summary,
                              summaryError,
                              () => ref.invalidate(
                                progressSummaryProvider(schedule.scheduleId),
                              ),
                              todayEnrichedItems,
                            ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildScheduleContent(
    Schedule schedule,
    ProgressSummary? summary,
    String? summaryError,
    VoidCallback onRetrySummary,
    List<TodayTopicItem> todayEnrichment,
  ) {
    final revisionDaysSet = schedule.revisionDays.toSet();
    final practiceDaysSet = schedule.practiceTestDays.toSet();
    final bufferDaysSet = schedule.bufferDays.toSet();

    final now = DateTime.now();
    final todayStr =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    final todayDay = schedule.days.cast<ScheduleDay?>().firstWhere(
          (d) => d?.scheduleDate == todayStr,
          orElse: () => null,
        );
    final upNextDay = schedule.days.cast<ScheduleDay?>().firstWhere(
          (d) => !(d?.completed ?? false) && (d?.completionPercentage ?? 0.0) < 100.0,
          orElse: () => null,
        );

    final highlightDayNumber = todayDay?.dayNumber ?? upNextDay?.dayNumber;
    final activeSelectedDayNumber = _hasUserSelectedDay
        ? _selectedDayNumber
        : (highlightDayNumber ??
            (schedule.days.isNotEmpty ? schedule.days.first.dayNumber : 1));

    var filteredDays = schedule.days.where((day) {
      return switch (_selectedFilter) {
        DayFilterType.all => true,
        DayFilterType.revision => revisionDaysSet.contains(day.dayNumber),
        DayFilterType.practice => practiceDaysSet.contains(day.dayNumber),
        DayFilterType.buffer => bufferDaysSet.contains(day.dayNumber),
      };
    }).toList();

    // When user taps a day in the WeekStripView under `All`, start list at
    // the selected day so week strip selection immediately updates the view.
    if (_hasUserSelectedDay && _selectedFilter == DayFilterType.all) {
      filteredDays = filteredDays
          .where((day) => day.dayNumber >= activeSelectedDayNumber)
          .toList();
    }

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(vertical: EklavyaSpacing.space3),
      children: [
        // 1. Progress Header (+ non-blocking section error isolation)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: EklavyaSpacing.space4),
          child: ScheduleProgressHeader(
            schedule: schedule,
            summary: summary,
          ),
        ),
        if (summaryError != null) ...[
          const SizedBox(height: EklavyaSpacing.space2),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: EklavyaSpacing.space4),
            child: GlassCard(
              borderColor: EklavyaColors.warning,
              child: Row(
                children: [
                  const Icon(Icons.warning_amber_rounded,
                      color: EklavyaColors.warning),
                  const SizedBox(width: EklavyaSpacing.space2),
                  Expanded(
                    child: Text(
                      summaryError,
                      style: EklavyaTypography.caption,
                    ),
                  ),
                  TextButton(
                    onPressed: onRetrySummary,
                    child: const Text('Retry'),
                  ),
                ],
              ),
            ),
          ),
        ],
        const SizedBox(height: EklavyaSpacing.space3),

        // 2. Optional Today Enrichment Banner if available
        if (todayEnrichment.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: EklavyaSpacing.space4),
            child: GlassCard(
              borderColor: EklavyaColors.secondary,
              child: Row(
                children: [
                  const Icon(Icons.wb_sunny_outlined, color: EklavyaColors.secondary),
                  const SizedBox(width: EklavyaSpacing.space3),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Today Priority Focus',
                          style: EklavyaTypography.body.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          '${todayEnrichment.length} focus topics scheduled for today',
                          style: EklavyaTypography.caption.copyWith(
                            color: EklavyaColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: EklavyaSpacing.space3),
        ],

        // 3. 7-Day Horizontal Week Strip
        WeekStripView(
          days: schedule.days,
          selectedDayNumber: activeSelectedDayNumber,
          onDaySelected: (dayNum) {
            setState(() {
              _selectedDayNumber = dayNum;
              _hasUserSelectedDay = true;
              _selectedFilter = DayFilterType.all;
            });
          },
        ),
        const SizedBox(height: EklavyaSpacing.space3),

        // 4. Day Filter Bar (All / Revision / Practice / Buffer)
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

        // 5. Filtered / Upcoming Schedule Days List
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
            final isHighlighted = day.dayNumber == highlightDayNumber ||
                (_hasUserSelectedDay && day.dayNumber == activeSelectedDayNumber);
            final isToday = day.dayNumber == todayDay?.dayNumber;
            final isUpNext = !isToday && day.dayNumber == upNextDay?.dayNumber;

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
                      'isParent': false,
                    },
                  );
                },
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    border: isHighlighted
                        ? Border.all(
                            color: isToday
                                ? EklavyaColors.primaryVariant
                                : EklavyaColors.secondary,
                            width: 2,
                          )
                        : null,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (isToday || isUpNext || dayTypeTag != null)
                        Padding(
                          padding: const EdgeInsets.only(
                            left: EklavyaSpacing.space3,
                            bottom: EklavyaSpacing.space1,
                          ),
                          child: Row(
                            children: [
                              if (isToday)
                                const StatusPill(
                                  status: EklavyaStatus.completed,
                                  label: 'TODAY',
                                )
                              else if (isUpNext)
                                const StatusPill(
                                  status: EklavyaStatus.inProgress,
                                  label: 'UP NEXT',
                                ),
                              if (dayTypeTag != null) ...[
                                const SizedBox(width: EklavyaSpacing.space1),
                                StatusPill(
                                  status: EklavyaStatus.info,
                                  label: dayTypeTag.toUpperCase(),
                                ),
                              ],
                            ],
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
              ),
            );
          }),
        const SizedBox(height: EklavyaSpacing.space6),
      ],
    );
  }
}

class _DueRevisionList extends StatelessWidget {
  const _DueRevisionList({
    required this.studentId,
    required this.items,
    required this.onMarkComplete,
  });

  final String studentId;
  final List<DueRevisionItem> items;
  final ValueChanged<DueRevisionItem> onMarkComplete;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final item in items) ...[
          GlassCard(
            key: Key('due_revision_card_${item.topicId}'),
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
                        color: EklavyaColors.primary.withAlpha(0x20),
                        borderRadius:
                            BorderRadius.circular(EklavyaShapes.radiusChip),
                      ),
                      child: Text(
                        item.subject,
                        style: EklavyaTypography.caption.copyWith(
                          color: EklavyaColors.primaryStrong,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const Spacer(),
                    StatusPill(
                      status: item.priority.toLowerCase() == 'high'
                          ? EklavyaStatus.failed
                          : EklavyaStatus.info,
                      label: item.priority.toUpperCase(),
                    ),
                  ],
                ),
                const SizedBox(height: EklavyaSpacing.space2),
                Text(item.topicName, style: EklavyaTypography.h2),
                const SizedBox(height: 4),
                Text(
                  'Due: ${item.dueDate} • Est. ${item.estimatedTimeHours.toStringAsFixed(1)} hrs',
                  style: EklavyaTypography.caption.copyWith(
                    color: EklavyaColors.textSecondary,
                  ),
                ),
                const SizedBox(height: EklavyaSpacing.space3),
                GlassButton(
                  key: Key('due_revision_complete_${item.topicId}'),
                  label: 'Mark Complete',
                  onPressed: () => onMarkComplete(item),
                ),
              ],
            ),
          ),
          const SizedBox(height: EklavyaSpacing.space3),
        ],
      ],
    );
  }
}
