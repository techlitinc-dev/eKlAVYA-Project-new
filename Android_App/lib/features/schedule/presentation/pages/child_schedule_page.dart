import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/design_system/components/empty_state.dart';
import '../../../../core/design_system/components/error_state.dart';
import '../../../../core/design_system/components/glass_card.dart';
import '../../../../core/design_system/components/schedule_card.dart';
import '../../../../core/design_system/components/status_pill.dart';
import '../../../../core/design_system/glass_background.dart';
import '../../../../core/design_system/tokens/colors.dart';
import '../../../../core/design_system/tokens/spacing.dart';
import '../../../../core/design_system/tokens/typography.dart';
import '../../../../core/session/session_providers.dart';
import '../../../../router/routes.dart';
import '../../data/dto/schedule_dtos.dart';
import '../providers/schedule_providers.dart';
import '../widgets/day_filter_bar.dart';
import '../widgets/schedule_progress_header.dart';
import '../widgets/week_strip_view.dart';

/// Child view of the active personalized study plan (Phase 11 text.md §5.2).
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

  @override
  Widget build(BuildContext context) {
    final sessionManager = ref.watch(sessionManagerProvider);
    final studentId = sessionManager.currentSession?.actorId ?? '';

    final scheduleAsync = ref.watch(activeScheduleProvider(studentId));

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
                  message: err.toString(),
                  onRetry: () => ref.refresh(activeScheduleProvider(studentId)),
                ),
              ),
            ),
            data: (schedule) {
              if (schedule == null) {
                return const Center(
                  child: Padding(
                    padding: EdgeInsets.all(EklavyaSpacing.space4),
                    child: EmptyState(
                      title: 'No Active Schedule',
                      message:
                          'No active schedule — your parent can generate one from your latest analysis.',
                    ),
                  ),
                );
              }

              final summaryAsync =
                  ref.watch(progressSummaryProvider(schedule.scheduleId));
              final summary = summaryAsync.asData?.value;

              final todayEnrichmentAsync =
                  ref.watch(todayEnrichmentProvider(schedule.scheduleId));
              final todayEnrichedItems = todayEnrichmentAsync.asData?.value ?? const [];

              return RefreshIndicator(
                onRefresh: () async {
                  ref.invalidate(activeScheduleProvider(studentId));
                  ref.invalidate(progressSummaryProvider(schedule.scheduleId));
                  ref.invalidate(todayEnrichmentProvider(schedule.scheduleId));
                },
                child: _buildScheduleContent(
                  schedule,
                  summary,
                  todayEnrichedItems,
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
    List<TodayTopicItem> todayEnrichment,
  ) {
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

    // Determine today / up-next day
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

    return ListView(
      padding: const EdgeInsets.symmetric(vertical: EklavyaSpacing.space3),
      children: [
        // 1. Progress Header
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: EklavyaSpacing.space4),
          child: ScheduleProgressHeader(
            schedule: schedule,
            summary: summary,
          ),
        ),
        const SizedBox(height: EklavyaSpacing.space3),

        // 2. Optional Today Enrichment Banner if available (Phase 11 text.md §2.10)
        if (todayEnrichment.isNotEmpty)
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
        if (todayEnrichment.isNotEmpty)
          const SizedBox(height: EklavyaSpacing.space3),

        // 3. 7-Day Horizontal Week Strip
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

        // 5. Filtered Schedule Days List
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
            final isHighlighted = day.dayNumber == highlightDayNumber;
            final isToday = day.dayNumber == todayDay?.dayNumber;
            final isUpNext = !isToday && day.dayNumber == upNextDay?.dayNumber;

            // Day type label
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
