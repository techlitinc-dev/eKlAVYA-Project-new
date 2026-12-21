import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import '../../../../core/design_system/components/empty_state.dart';
import '../../../../core/design_system/components/error_state.dart';
import '../../../../core/design_system/components/glass_bottom_sheet.dart';
import '../../../../core/design_system/components/glass_button.dart';
import '../../../../core/design_system/components/glass_card.dart';
import '../../../../core/design_system/components/glass_chip.dart';
import '../../../../core/design_system/components/latex_renderer.dart';
import '../../../../core/design_system/components/skeleton_loader.dart';
import '../../../../core/design_system/components/status_pill.dart';
import '../../../../core/design_system/tokens/colors.dart';
import '../../../../core/design_system/tokens/shapes.dart';
import '../../../../core/design_system/tokens/spacing.dart';
import '../../../../core/design_system/tokens/typography.dart';
import '../../../../router/routes.dart';
import '../../../child/data/dto/child_home_dtos.dart';
import '../../../child/data/dto/dashboard_habit_dtos.dart';
import '../../domain/models/heatmap_grid.dart';
import '../providers/dashboard_providers.dart';

/// 1. Greeting & Exam Countdown Card with lavender ring.
class DashboardHeaderCountdownCard extends StatelessWidget {
  const DashboardHeaderCountdownCard({
    super.key,
    required this.greetingName,
    required this.isLoading,
    this.today,
    this.errorMessage,
    this.onRetry,
  });

  final String greetingName;
  final bool isLoading;
  final HermesTodayDto? today;
  final String? errorMessage;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final days = today?.daysUntilExam ?? 0;
    final examText = today != null && today!.examScope.isNotEmpty
        ? today!.examScope.first.replaceAll('_', ' ')
        : 'Target Exam';

    return GlassCard(
      variant: GlassCardVariant.strong,
      padding: const EdgeInsets.all(EklavyaSpacing.s5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Hello, $greetingName!',
            style: EklavyaTypography.h1.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: EklavyaSpacing.s1),
          Text(
            'Stay consistent with daily targets, tests, and revision.',
            style: EklavyaTypography.bodySmall.copyWith(
              color: EklavyaColors.textSecondary,
            ),
          ),
          const SizedBox(height: EklavyaSpacing.s4),
          if (isLoading)
            const SkeletonLoader(width: double.infinity, height: 76)
          else if (errorMessage != null)
            ErrorState(
              title: 'Countdown Unavailable',
              message: errorMessage!,
              onRetry: onRetry,
            )
          else if (today == null)
            const EmptyState(
              icon: Icons.event_available_outlined,
              title: 'Exam Date Not Set',
              message: 'Select a target exam date to start your countdown.',
            )
          else
            Row(
              children: [
                // Lavender ring countdown badge
                Container(
                  width: 72,
                  height: 72,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: EklavyaColors.primary.withValues(alpha: 0.14),
                    border: Border.all(
                      color: EklavyaColors.primaryStrong,
                      width: 3,
                    ),
                  ),
                  child: Text(
                    '$days',
                    key: const Key('countdown_days_value'),
                    style: EklavyaTypography.h1.copyWith(
                      color: EklavyaColors.primaryStrong,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(width: EklavyaSpacing.s4),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        days <= 1 ? 'Exam Tomorrow!' : '$days Days Remaining',
                        style: EklavyaTypography.h3,
                      ),
                      const SizedBox(height: EklavyaSpacing.s1),
                      Text(
                        '$examText • ${today!.streakDays} day streak • ${today!.xp} XP',
                        style: EklavyaTypography.bodySmall.copyWith(
                          color: EklavyaColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

/// 2. Concept Wall amber glass banner when a foundational gap is locked.
class DashboardConceptWallBanner extends StatelessWidget {
  const DashboardConceptWallBanner({
    super.key,
    required this.topicName,
    required this.onResolve,
  });

  final String topicName;
  final VoidCallback onResolve;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      key: const Key('concept_wall_banner'),
      borderColor: EklavyaColors.warning.withValues(alpha: 0.55),
      padding: const EdgeInsets.all(EklavyaSpacing.s4),
      child: Container(
        padding: const EdgeInsets.all(EklavyaSpacing.s3),
        decoration: const BoxDecoration(
          color: EklavyaColors.amberBg,
          borderRadius: EklavyaShapes.borderRadiusS,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.warning_amber_rounded,
                  color: EklavyaColors.warning,
                ),
                const SizedBox(width: EklavyaSpacing.s2),
                Expanded(
                  child: Text(
                    'Concept Wall: $topicName',
                    style: EklavyaTypography.h3.copyWith(
                      color: EklavyaColors.amberText,
                    ),
                  ),
                ),
                const StatusPill(
                  label: 'Locked',
                  type: StatusPillType.warning,
                ),
              ],
            ),
            const SizedBox(height: EklavyaSpacing.s2),
            Text(
              'Complete a short Socratic remediation session with Hermes Mentor to unlock dependent topics.',
              style: EklavyaTypography.bodySmall.copyWith(
                color: EklavyaColors.textSecondary,
              ),
            ),
            const SizedBox(height: EklavyaSpacing.s3),
            GlassButton(
              key: const Key('concept_wall_mentor_cta'),
              text: 'Resolve with Hermes Mentor',
              variant: GlassButtonVariant.secondary,
              icon: Icons.psychology_alt_rounded,
              onPressed: onResolve,
            ),
          ],
        ),
      ),
    );
  }
}

/// 3. Assigned Diagnostic Tests Section (`Scheduled` / `In Progress` / `Submitted`).
class DashboardAssignedTestsSection extends StatelessWidget {
  const DashboardAssignedTestsSection({
    super.key,
    required this.isLoading,
    required this.tests,
    this.errorMessage,
    this.onRetry,
    required this.onTapTest,
  });

  final bool isLoading;
  final List<TestMetadata> tests;
  final String? errorMessage;
  final VoidCallback? onRetry;
  final ValueChanged<TestMetadata> onTapTest;

  static StatusPillType pillTypeForStatus(String raw) {
    return switch (raw.trim().toLowerCase()) {
      'scheduled' || 'pending' => StatusPillType.info,
      'in_progress' => StatusPillType.warning,
      'completed' || 'submitted' => StatusPillType.success,
      _ => StatusPillType.neutral,
    };
  }

  static String labelForStatus(String raw) {
    return switch (raw.trim().toLowerCase()) {
      'scheduled' || 'pending' => 'Scheduled',
      'in_progress' => 'In Progress',
      'completed' || 'submitted' => 'Submitted',
      _ => raw,
    };
  }

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      padding: const EdgeInsets.all(EklavyaSpacing.s4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Assigned Tests', style: EklavyaTypography.h2),
          const SizedBox(height: EklavyaSpacing.s3),
          if (isLoading)
            const Column(
              children: [
                SkeletonLoader(width: double.infinity, height: 64),
                SizedBox(height: EklavyaSpacing.s2),
                SkeletonLoader(width: double.infinity, height: 64),
              ],
            )
          else if (errorMessage != null)
            ErrorState(
              title: 'Could Not Load Tests',
              message: errorMessage!,
              onRetry: onRetry,
            )
          else if (tests.isEmpty)
            const EmptyState(
              icon: Icons.assignment_outlined,
              title: 'No Assigned Tests',
              message:
                  'No diagnostic tests have been assigned yet. Check back once your parent schedules one.',
            )
          else
            Column(
              children: tests.map((test) {
                final label = labelForStatus(test.status);
                final pillType = pillTypeForStatus(test.status);
                return Padding(
                  padding: const EdgeInsets.only(bottom: EklavyaSpacing.s2),
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      key: Key('assigned_test_card_${test.testId}'),
                      borderRadius: EklavyaShapes.borderRadiusM,
                      onTap: () => onTapTest(test),
                      child: Container(
                        padding: const EdgeInsets.all(EklavyaSpacing.s3),
                        decoration: BoxDecoration(
                          color: EklavyaColors.glassSurface,
                          borderRadius: EklavyaShapes.borderRadiusM,
                          border: Border.all(color: EklavyaColors.glassBorder),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    test.examType.replaceAll('_', ' '),
                                    style: EklavyaTypography.h3,
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Test ID: ${test.testId}',
                                    style: EklavyaTypography.caption.copyWith(
                                      color: EklavyaColors.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            StatusPill(label: label, type: pillType),
                            const SizedBox(width: EklavyaSpacing.s2),
                            const Icon(
                              Icons.chevron_right_rounded,
                              color: EklavyaColors.textSecondary,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
        ],
      ),
    );
  }
}

/// 4. Daily Dose 5-Question Sprint Card & Interactive Modal Sheet.
class DashboardDailyDoseSection extends StatelessWidget {
  const DashboardDailyDoseSection({
    super.key,
    required this.isLoading,
    this.dose,
    required this.answeredCount,
    this.doseResult,
    this.errorMessage,
    this.onRetry,
    required this.onOpenSprint,
  });

  final bool isLoading;
  final DailyDoseDto? dose;
  final int answeredCount;
  final DailyDoseResultDto? doseResult;
  final String? errorMessage;
  final VoidCallback? onRetry;
  final VoidCallback onOpenSprint;

  @override
  Widget build(BuildContext context) {
    final total = dose?.totalQuestions ?? 0;

    return GlassCard(
      padding: const EdgeInsets.all(EklavyaSpacing.s4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: EklavyaSpacing.s2,
            runSpacing: EklavyaSpacing.s2,
            children: [
              const Text('Daily Dose', style: EklavyaTypography.h2),
              if (dose != null)
                StatusPill(
                  label: doseResult != null
                      ? '+${doseResult!.pointsEarned} XP'
                      : '$answeredCount / $total answered',
                  type: doseResult != null
                      ? StatusPillType.success
                      : StatusPillType.info,
                ),
            ],
          ),
          const SizedBox(height: EklavyaSpacing.s3),
          if (isLoading)
            const SkeletonLoader(width: double.infinity, height: 84)
          else if (errorMessage != null)
            ErrorState(
              title: 'Daily Dose Unavailable',
              message: errorMessage!,
              onRetry: onRetry,
            )
          else if (dose == null || dose!.questions.isEmpty)
            const EmptyState(
              icon: Icons.bolt_outlined,
              title: 'No Daily Dose Today',
              message: 'Today’s 5-question sprint is not ready yet.',
            )
          else ...[
            Text(
              '5-question sprint • +${dose!.streakBonusPoints} streak bonus XP',
              style: EklavyaTypography.bodySmall.copyWith(
                color: EklavyaColors.textSecondary,
              ),
            ),
            const SizedBox(height: EklavyaSpacing.s3),
            GlassButton(
              key: const Key('daily_dose_cta_button'),
              text: doseResult != null
                  ? 'Review Daily Dose (${doseResult!.correct}/$total)'
                  : (answeredCount > 0
                      ? 'Continue Sprint ($answeredCount/$total)'
                      : 'Start Daily Dose'),
              variant: doseResult != null
                  ? GlassButtonVariant.secondary
                  : GlassButtonVariant.primary,
              icon: Icons.bolt_rounded,
              fullWidth: true,
              onPressed: onOpenSprint,
            ),
          ],
        ],
      ),
    );
  }
}

/// Interactive Daily Dose 5-question sprint modal sheet.
Future<void> showDashboardDailyDoseSheet(BuildContext context) {
  return showGlassBottomSheet<void>(
    context: context,
    title: 'Daily Dose Sprint',
    child: const _DailyDoseSheetBody(),
  );
}

class _DailyDoseSheetBody extends ConsumerStatefulWidget {
  const _DailyDoseSheetBody();

  @override
  ConsumerState<_DailyDoseSheetBody> createState() => _DailyDoseSheetBodyState();
}

class _DailyDoseSheetBodyState extends ConsumerState<_DailyDoseSheetBody> {
  final TextEditingController _natController = TextEditingController();

  @override
  void dispose() {
    _natController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(dashboardControllerProvider);
    final controller = ref.read(dashboardControllerProvider.notifier);
    final dose = state.dose;

    if (dose == null || dose.questions.isEmpty) {
      return const EmptyState(
        title: 'No Questions Available',
        message: 'Daily Dose questions could not be loaded.',
      );
    }

    if (state.doseResult != null) {
      final res = state.doseResult!;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          const StatusPill(label: 'Sprint Complete', type: StatusPillType.success),
          const SizedBox(height: EklavyaSpacing.s3),
          Text(
            '${res.correct} / ${dose.questions.length} Correct (+${res.pointsEarned} XP)',
            style: EklavyaTypography.h2,
          ),
          const SizedBox(height: EklavyaSpacing.s2),
          Text(
            'Weekly Points Total: ${res.weeklyPointsTotal} XP',
            style: EklavyaTypography.bodySmall.copyWith(
              color: EklavyaColors.textSecondary,
            ),
          ),
          const SizedBox(height: EklavyaSpacing.s4),
          GlassButton(
            text: 'Done',
            variant: GlassButtonVariant.primary,
            fullWidth: true,
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      );
    }

    final idx = state.doseQuestionIndex.clamp(0, dose.questions.length - 1);
    final q = dose.questions[idx];
    final selected = state.doseAnswers[q.id] ?? '';
    if (q.type.toUpperCase() != 'MCQ' && _natController.text != selected) {
      _natController.text = selected;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Question ${idx + 1} of ${dose.questions.length}',
              style: EklavyaTypography.h3,
            ),
            StatusPill(
              label: '${q.subject} • ${q.type}',
              type: StatusPillType.info,
            ),
          ],
        ),
        const SizedBox(height: EklavyaSpacing.s3),
        LatexRenderer(content: q.statementHtml),
        const SizedBox(height: EklavyaSpacing.s3),
        if (q.type.toUpperCase() == 'MCQ')
          ...q.options.map((opt) {
            final isSelected = selected == opt.key;
            return Padding(
              padding: const EdgeInsets.only(bottom: EklavyaSpacing.s2),
              child: InkWell(
                key: Key('dose_option_${q.id}_${opt.key}'),
                borderRadius: EklavyaShapes.borderRadiusS,
                onTap: () => controller.answerDoseQuestion(q.id, opt.key),
                child: Container(
                  padding: const EdgeInsets.all(EklavyaSpacing.s3),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? EklavyaColors.emeraldBg
                        : EklavyaColors.glassSurface,
                    borderRadius: EklavyaShapes.borderRadiusS,
                    border: Border.all(
                      color: isSelected
                          ? EklavyaColors.success
                          : EklavyaColors.glassBorder,
                    ),
                  ),
                  child: Row(
                    children: [
                      Text(
                        '${opt.key}. ',
                        style: EklavyaTypography.h3.copyWith(
                          color: isSelected
                              ? EklavyaColors.emeraldText
                              : EklavyaColors.primaryStrong,
                        ),
                      ),
                      Expanded(child: LatexRenderer(content: opt.html)),
                    ],
                  ),
                ),
              ),
            );
          })
        else
          TextField(
            key: Key('dose_nat_input_${q.id}'),
            controller: _natController,
            keyboardType: const TextInputType.numberWithOptions(
              decimal: true,
              signed: true,
            ),
            decoration: const InputDecoration(
              labelText: 'Numerical Answer',
              border: OutlineInputBorder(),
            ),
            onChanged: (v) => controller.answerDoseQuestion(q.id, v),
          ),
        if (state.doseSubmitError != null) ...[
          const SizedBox(height: EklavyaSpacing.s2),
          Text(
            state.doseSubmitError!,
            style: EklavyaTypography.caption.copyWith(
              color: EklavyaColors.dangerText,
            ),
          ),
        ],
        const SizedBox(height: EklavyaSpacing.s4),
        Row(
          children: [
            if (idx > 0) ...[
              Expanded(
                child: GlassButton(
                  text: 'Previous',
                  variant: GlassButtonVariant.ghost,
                  onPressed: () => controller.goToDoseQuestion(idx - 1),
                ),
              ),
              const SizedBox(width: EklavyaSpacing.s2),
            ],
            Expanded(
              child: idx < dose.questions.length - 1
                  ? GlassButton(
                      text: 'Next',
                      variant: GlassButtonVariant.primary,
                      onPressed: () => controller.goToDoseQuestion(idx + 1),
                    )
                  : GlassButton(
                      key: const Key('dose_submit_button'),
                      text: 'Submit Sprint',
                      variant: GlassButtonVariant.primary,
                      isLoading: state.isSubmittingDose,
                      onPressed: state.isSubmittingDose
                          ? null
                          : () => unawaited(controller.submitDoseSprint()),
                    ),
            ),
          ],
        ),
      ],
    );
  }
}

/// 5. GitHub-style 3-Month Consistency Heatmap with month pager.
class DashboardHeatmapSection extends StatelessWidget {
  const DashboardHeatmapSection({
    super.key,
    required this.isLoading,
    required this.months,
    required this.selectedMonthIndex,
    required this.onSelectMonth,
    this.errorMessage,
    this.onRetry,
  });

  final bool isLoading;
  final List<MonthlyHeatmapDto> months;
  final int selectedMonthIndex;
  final ValueChanged<int> onSelectMonth;
  final String? errorMessage;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final safeIdx =
        months.isEmpty ? 0 : selectedMonthIndex.clamp(0, months.length - 1);
    final active = months.isEmpty ? null : months[safeIdx];

    return GlassCard(
      padding: const EdgeInsets.all(EklavyaSpacing.s4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text('Consistency Heatmap', style: EklavyaTypography.h2),
              ),
              if (months.length > 1) ...[
                IconButton(
                  key: const Key('heatmap_prev_month'),
                  tooltip: 'Previous Month',
                  icon: const Icon(Icons.chevron_left_rounded),
                  onPressed:
                      safeIdx > 0 ? () => onSelectMonth(safeIdx - 1) : null,
                ),
                Text(
                  active?.month ?? '',
                  key: const Key('heatmap_active_month_label'),
                  style: EklavyaTypography.bodySmall.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                IconButton(
                  key: const Key('heatmap_next_month'),
                  tooltip: 'Next Month',
                  icon: const Icon(Icons.chevron_right_rounded),
                  onPressed: safeIdx < months.length - 1
                      ? () => onSelectMonth(safeIdx + 1)
                      : null,
                ),
              ] else if (active != null)
                Text(
                  active.month,
                  key: const Key('heatmap_active_month_label'),
                  style: EklavyaTypography.bodySmall.copyWith(
                    color: EklavyaColors.textSecondary,
                  ),
                ),
            ],
          ),
          const SizedBox(height: EklavyaSpacing.s3),
          if (isLoading)
            const SkeletonLoader(width: double.infinity, height: 140)
          else if (errorMessage != null)
            ErrorState(
              title: 'Heatmap Unavailable',
              message: errorMessage!,
              onRetry: onRetry,
            )
          else if (active == null || active.days.isEmpty)
            const EmptyState(
              icon: Icons.calendar_today_outlined,
              title: 'No Activity Logged Yet',
              message: 'Solve questions to light up your consistency heatmap.',
            )
          else ...[
            _buildMonthMatrix(active),
            const SizedBox(height: EklavyaSpacing.s3),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: EklavyaSpacing.s3,
              runSpacing: EklavyaSpacing.s2,
              children: [
                Text(
                  'Streak: ${active.currentStreak}d • Best: ${active.longestStreak}d',
                  style: EklavyaTypography.caption.copyWith(
                    color: EklavyaColors.textSecondary,
                  ),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Less ',
                      style: EklavyaTypography.caption.copyWith(
                        color: EklavyaColors.textSecondary,
                      ),
                    ),
                    ...kHeatmapEmeraldScale.map(
                      (c) => Container(
                        width: 10,
                        height: 10,
                        margin: const EdgeInsets.symmetric(horizontal: 1.5),
                        decoration: BoxDecoration(
                          color: c,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    Text(
                      ' More',
                      style: EklavyaTypography.caption.copyWith(
                        color: EklavyaColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildMonthMatrix(MonthlyHeatmapDto monthDto) {
    final parsedMonth =
        parseMonthKey(monthDto.month) ?? DateTime(DateTime.now().year, DateTime.now().month, 1);
    final totalCols = heatmapWeekColumns(parsedMonth.year, parsedMonth.month);
    final dayCount = daysInCalendarMonth(parsedMonth.year, parsedMonth.month);

    final byDate = <String, HeatmapDayDto>{
      for (final d in monthDto.days) d.date: d,
    };

    final grid = <String, HeatmapDayDto>{};
    for (var day = 1; day <= dayCount; day++) {
      final dt = DateTime(parsedMonth.year, parsedMonth.month, day);
      final iso =
          '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}';
      final pos = heatmapCellPosition(dt, parsedMonth);
      final entry = byDate[iso] ??
          HeatmapDayDto(date: iso, solvedCount: 0, targetMet: false);
      grid['${pos.column}:${pos.row}'] = entry;
    }

    const weekdays = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
    final target = monthDto.dailyTargetQuestions;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Column(
          children: weekdays
              .map(
                (label) => SizedBox(
                  height: 22,
                  width: 18,
                  child: Center(
                    child: Text(
                      label,
                      style: EklavyaTypography.caption.copyWith(
                        fontSize: 10,
                        color: EklavyaColors.textSecondary,
                      ),
                    ),
                  ),
                ),
              )
              .toList(),
        ),
        const SizedBox(width: EklavyaSpacing.s2),
        Expanded(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: List<Widget>.generate(totalCols, (col) {
                return Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: Column(
                    children: List<Widget>.generate(7, (row) {
                      final entry = grid['$col:$row'];
                      if (entry == null) {
                        return const SizedBox(width: 18, height: 22);
                      }
                      final level = entry.intensity(target).clamp(0, 4);
                      return Tooltip(
                        message:
                            '${entry.date}: ${entry.solvedCount} questions',
                        child: Container(
                          key: Key('heatmap_cell_${entry.date}'),
                          width: 18,
                          height: 18,
                          margin: const EdgeInsets.symmetric(vertical: 2),
                          decoration: BoxDecoration(
                            color: kHeatmapEmeraldScale[level],
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(color: EklavyaColors.glassBorder),
                          ),
                        ),
                      );
                    }),
                  ),
                );
              }),
            ),
          ),
        ),
      ],
    );
  }
}

/// 6. Weekly League Card with Top-3 Podium Row.
class DashboardLeagueSection extends StatelessWidget {
  const DashboardLeagueSection({
    super.key,
    required this.isLoading,
    this.league,
    this.errorMessage,
    this.onRetry,
  });

  final bool isLoading;
  final LeagueStandingsDto? league;
  final String? errorMessage;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      padding: const EdgeInsets.all(EklavyaSpacing.s4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text('Weekly League', style: EklavyaTypography.h2),
              ),
              if (league != null)
                StatusPill(
                  label: league!.currentLeague.toUpperCase(),
                  type: StatusPillType.info,
                ),
            ],
          ),
          const SizedBox(height: EklavyaSpacing.s3),
          if (isLoading)
            const SkeletonLoader(width: double.infinity, height: 112)
          else if (errorMessage != null)
            ErrorState(
              title: 'League Unavailable',
              message: errorMessage!,
              onRetry: onRetry,
            )
          else if (league == null)
            const EmptyState(
              icon: Icons.emoji_events_outlined,
              title: 'No League Standings Yet',
              message: 'Earn weekly points to enter the leaderboard.',
            )
          else ...[
            Row(
              children: [
                Expanded(child: _metric('Rank', '#${league!.userRank}')),
                Expanded(
                  child: _metric('Weekly XP', '${league!.weeklyPoints}'),
                ),
                Expanded(
                  child: _metric('Competitors', '${league!.totalCompetitors}'),
                ),
              ],
            ),
            if (league!.topRankers.isNotEmpty) ...[
              const SizedBox(height: EklavyaSpacing.s4),
              const Text('Top 3 Podium', style: EklavyaTypography.h3),
              const SizedBox(height: EklavyaSpacing.s2),
              Row(
                children: league!.topRankers.take(3).map((ranker) {
                  return Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      child: Container(
                        key: Key('podium_rank_${ranker.rank}'),
                        padding: const EdgeInsets.all(EklavyaSpacing.s2),
                        decoration: BoxDecoration(
                          color: ranker.rank == 1
                              ? EklavyaColors.amberBg
                              : EklavyaColors.glassSurface,
                          borderRadius: EklavyaShapes.borderRadiusS,
                          border: Border.all(color: EklavyaColors.glassBorder),
                        ),
                        child: Column(
                          children: [
                            Text(
                              '#${ranker.rank}',
                              style: EklavyaTypography.h3.copyWith(
                                color: EklavyaColors.primaryStrong,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              ranker.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: EklavyaTypography.caption.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              '${ranker.points} XP',
                              style: EklavyaTypography.caption.copyWith(
                                color: EklavyaColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _metric(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: EklavyaTypography.caption.copyWith(
            color: EklavyaColors.textSecondary,
          ),
        ),
        const SizedBox(height: 2),
        Text(value, style: EklavyaTypography.h2),
      ],
    );
  }
}

/// 7. Quick Links Grid (PYQ Practice, Custom Test, Revision, Exam Tools).
class DashboardQuickLinksSection extends StatelessWidget {
  const DashboardQuickLinksSection({
    super.key,
    required this.onNavigate,
  });

  final ValueChanged<String> onNavigate;

  static const List<({String label, String route, IconData icon})> _links = [
    (label: 'PYQ Practice', route: AppRoutes.childPyq, icon: Icons.menu_book_rounded),
    (label: 'Custom Test', route: AppRoutes.childCtgStep1, icon: Icons.tune_rounded),
    (label: 'Revision', route: AppRoutes.childRevision, icon: Icons.style_rounded),
    (label: 'Tools', route: AppRoutes.childTools, icon: Icons.insights_rounded),
  ];

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      padding: const EdgeInsets.all(EklavyaSpacing.s4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Quick Links', style: EklavyaTypography.h2),
          const SizedBox(height: EklavyaSpacing.s3),
          Wrap(
            spacing: EklavyaSpacing.s2,
            runSpacing: EklavyaSpacing.s2,
            children: _links.map((item) {
              return GlassChip(
                key: Key('quick_link_${item.route}'),
                label: item.label,
                leadingIcon: item.icon,
                onSelected: (_) => onNavigate(item.route),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }
}
