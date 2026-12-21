import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/design_system/components/empty_state.dart';
import '../../../../core/design_system/components/error_state.dart';
import '../../../../core/design_system/components/glass_card.dart';
import '../../../../core/design_system/components/status_pill.dart';
import '../../../../core/design_system/glass_background.dart';
import '../../../../core/design_system/tokens/colors.dart';
import '../../../../core/design_system/tokens/spacing.dart';
import '../../../../core/design_system/tokens/typography.dart';
import '../../data/dto/schedule_dtos.dart';
import '../providers/schedule_providers.dart';
import '../widgets/parent_child_switcher.dart';
import '../widgets/schedule_progress_header.dart';

/// Screen displaying student's study plan history with multi-child switching,
/// date range, `gemini`/`fallback` source badge, status pill, and `Current`
/// marker (Task 8.4).
class ScheduleHistoryPage extends ConsumerStatefulWidget {
  const ScheduleHistoryPage({
    super.key,
    required this.childId,
  });

  final String childId;

  @override
  ConsumerState<ScheduleHistoryPage> createState() =>
      _ScheduleHistoryPageState();
}

class _ScheduleHistoryPageState extends ConsumerState<ScheduleHistoryPage> {
  late String _selectedChildId;

  @override
  void initState() {
    super.initState();
    _selectedChildId = widget.childId;
  }

  @override
  void didUpdateWidget(covariant ScheduleHistoryPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.childId != widget.childId && widget.childId.isNotEmpty) {
      _selectedChildId = widget.childId;
    }
  }

  EklavyaStatus _mapStatus(String status) {
    return switch (status.toLowerCase()) {
      'active' => EklavyaStatus.completed,
      'completed' => EklavyaStatus.completed,
      'abandoned' => EklavyaStatus.failed,
      _ => EklavyaStatus.info,
    };
  }

  @override
  Widget build(BuildContext context) {
    final historyAsync = ref.watch(scheduleHistoryProvider(_selectedChildId));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Schedule History'),
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      body: GlassBackground(
        child: SafeArea(
          child: historyAsync.when(
            loading: () => Center(
              child: Semantics(
                label: 'Loading schedule history',
                child: const CircularProgressIndicator(),
              ),
            ),
            error: (err, _) => Center(
              child: Padding(
                padding: const EdgeInsets.all(EklavyaSpacing.space4),
                child: ErrorState(
                  message: err.toString().replaceFirst('Exception: ', ''),
                  onRetry: () => ref.invalidate(scheduleHistoryProvider(_selectedChildId)),
                ),
              ),
            ),
            data: (historyList) {
              return RefreshIndicator(
                onRefresh: () async {
                  ref.invalidate(scheduleHistoryProvider(_selectedChildId));
                },
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(EklavyaSpacing.space4),
                  children: [
                    ParentChildSwitcher(
                      selectedChildId: _selectedChildId,
                      onSelectChild: (nextId) =>
                          setState(() => _selectedChildId = nextId),
                    ),
                    if (historyList.isEmpty)
                      const EmptyState(
                        title: 'No History',
                        message:
                            'No previous study schedules found for this student.',
                      )
                    else
                      for (final item in historyList) ...[
                        _buildHistoryItem(context, item),
                        const SizedBox(height: EklavyaSpacing.space3),
                      ],
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildHistoryItem(BuildContext context, Schedule schedule) {
    final completedDays = schedule.days
        .where((d) => d.completed || d.completionPercentage >= 100.0)
        .length;
    final totalDays =
        schedule.totalDays > 0 ? schedule.totalDays : schedule.days.length;
    final progressPct = totalDays > 0 ? (completedDays / totalDays) * 100.0 : 0.0;
    final isActive = schedule.status.toLowerCase() == 'active';
    final rawSource = (schedule.source ?? 'gemini').toLowerCase().trim();
    final sourceLabel = rawSource == 'fallback' ? 'Fallback' : 'Gemini AI';
    final startLabel = schedule.days.isNotEmpty
        ? _formatDate(schedule.days.first.scheduleDate)
        : _formatDate(schedule.generatedDate);

    return Semantics(
      button: true,
      label:
          'Schedule ${schedule.scheduleId}, ${schedule.examType}, status ${schedule.status}, $completedDays of $totalDays days completed',
      child: GestureDetector(
        onTap: () {
          showModalBottomSheet<void>(
            context: context,
            isScrollControlled: true,
            backgroundColor: Colors.transparent,
            builder: (ctx) => _buildDetailSheet(ctx, schedule),
          );
        },
        child: GlassCard(
          child: Row(
            children: [
              SizedBox(
                width: 48,
                height: 48,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    CircularProgressIndicator(
                      value: (progressPct / 100.0).clamp(0.0, 1.0),
                      strokeWidth: 4,
                      backgroundColor: EklavyaColors.glassSurface,
                      valueColor: const AlwaysStoppedAnimation<Color>(
                        EklavyaColors.primaryVariant,
                      ),
                    ),
                    Text(
                      '${progressPct.toStringAsFixed(0)}%',
                      style: EklavyaTypography.caption.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: EklavyaSpacing.space3),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          schedule.examType,
                          style: EklavyaTypography.body.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        StatusPill(
                          status: _mapStatus(schedule.status),
                          label: schedule.status.toUpperCase(),
                        ),
                        if (isActive)
                          const StatusPill(
                            status: EklavyaStatus.info,
                            label: 'Current',
                          ),
                        StatusPill(
                          status: rawSource == 'fallback'
                              ? EklavyaStatus.inProgress
                              : EklavyaStatus.info,
                          label: sourceLabel,
                        ),
                      ],
                    ),
                    const SizedBox(height: EklavyaSpacing.space1),
                    Text(
                      '$startLabel -> ${_formatDate(schedule.examDate)} • $totalDays Days',
                      style: EklavyaTypography.caption.copyWith(
                        color: EklavyaColors.textSecondary,
                      ),
                    ),
                    Text(
                      'Generated: ${_formatDate(schedule.generatedDate)}',
                      style: EklavyaTypography.caption.copyWith(
                        color: EklavyaColors.textDisabled,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.arrow_forward_ios,
                size: 16,
                color: EklavyaColors.textSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDetailSheet(BuildContext context, Schedule schedule) {
    return Container(
      height: MediaQuery.of(context).size.height * 0.75,
      decoration: const BoxDecoration(
        color: EklavyaColors.glassFallbackSolid,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: const EdgeInsets.all(EklavyaSpacing.space4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Historical Plan Details',
                style: EklavyaTypography.h2,
              ),
              IconButton(
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
          const SizedBox(height: EklavyaSpacing.space2),
          ScheduleProgressHeader(schedule: schedule),
          const SizedBox(height: EklavyaSpacing.space3),
          Expanded(
            child: ListView.separated(
              itemCount: schedule.days.length,
              separatorBuilder: (_, _) => const SizedBox(height: EklavyaSpacing.space2),
              itemBuilder: (context, index) {
                final day = schedule.days[index];
                return GlassCard(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Day ${day.dayNumber}',
                            style: EklavyaTypography.body.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(day.scheduleDate, style: EklavyaTypography.caption),
                        ],
                      ),
                      Text(
                        '${day.topics.length} topics • ${day.totalHours.toStringAsFixed(1)} hrs',
                        style: EklavyaTypography.caption.copyWith(
                          color: EklavyaColors.primaryVariant,
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  String _formatDate(String isoString) {
    try {
      final parsed = DateTime.parse(isoString);
      return '${parsed.year}-${parsed.month.toString().padLeft(2, '0')}-${parsed.day.toString().padLeft(2, '0')}';
    } catch (_) {
      return isoString;
    }
  }
}
