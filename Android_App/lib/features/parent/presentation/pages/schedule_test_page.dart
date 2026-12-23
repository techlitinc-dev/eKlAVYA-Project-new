import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/design_system/components/empty_state.dart';
import '../../../../core/design_system/components/error_state.dart';
import '../../../../core/design_system/components/glass_button.dart';
import '../../../../core/design_system/components/glass_card.dart';
import '../../../../core/design_system/components/status_pill.dart';
import '../../../../core/design_system/glass_background.dart';
import '../../../../core/design_system/tokens/colors.dart';
import '../../../../core/design_system/tokens/spacing.dart';
import '../../../../core/design_system/tokens/typography.dart';
import '../../../../router/routes.dart';
import '../../../schedule/presentation/widgets/parent_child_switcher.dart';
import '../controllers/parent_dashboard_controller.dart';
import '../controllers/schedule_test_controller.dart';

/// Screen for selecting competitive exam and configuring subject preferences (Phase 08 text.md §9.1).
class ScheduleTestPage extends ConsumerStatefulWidget {
  const ScheduleTestPage({
    super.key,
    this.childId,
  });

  final String? childId;

  @override
  ConsumerState<ScheduleTestPage> createState() => _ScheduleTestPageState();
}

class _ScheduleTestPageState extends ConsumerState<ScheduleTestPage> {
  String? _overrideChildId;

  String _formatDate(DateTime date) {
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
    ];
    return '${date.day} ${months[date.month - 1]} ${date.year}';
  }

  int _calcDaysUntil(DateTime date) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime(date.year, date.month, date.day);
    return target.difference(today).inDays;
  }

  @override
  Widget build(BuildContext context) {
    // Resolve child ID from switcher override, route param, or parent dashboard state.
    final fallbackChildId = widget.childId != null && widget.childId!.isNotEmpty
        ? widget.childId
        : ref.watch(parentDashboardControllerProvider).childId;
    final effectiveChildId = _overrideChildId ?? fallbackChildId;

    final state = ref.watch(scheduleTestControllerProvider(effectiveChildId));
    final controller = ref.read(scheduleTestControllerProvider(effectiveChildId).notifier);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          state.isEditMode ? 'Subject Preferences' : 'Schedule Diagnostic Test',
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      body: GlassBackground(
        child: SafeArea(
          child: state.isLoading
              ? const Center(
                  child: CircularProgressIndicator(
                    color: EklavyaColors.secondary,
                  ),
                )
              : state.errorMessage != null && state.availableExams.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(EklavyaSpacing.space4),
                        child: ErrorState(
                          message: state.errorMessage!,
                          onRetry: controller.init,
                        ),
                      ),
                    )
                  : state.availableExams.isEmpty
                      ? const Center(
                          child: EmptyState(
                            title: 'No Exams Available',
                            message: 'No competitive exam options are currently available in the catalog.',
                            icon: Icons.event_busy_rounded,
                          ),
                        )
                      : SingleChildScrollView(
                          padding: const EdgeInsets.all(EklavyaSpacing.space4),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              ParentChildSwitcher(
                                selectedChildId: effectiveChildId ?? '',
                                onSelectChild: (nextId) =>
                                    setState(() => _overrideChildId = nextId),
                              ),
                              // Edit Mode Banner
                              if (state.isEditMode) ...[
                                GlassCard(
                                  padding: const EdgeInsets.all(EklavyaSpacing.space3),
                                  child: Row(
                                    children: [
                                      const Icon(
                                        Icons.info_outline_rounded,
                                        color: EklavyaColors.secondary,
                                        size: 20,
                                      ),
                                      const SizedBox(width: EklavyaSpacing.space3),
                                      Expanded(
                                        child: Text(
                                          'An exam has already been scheduled for this student. You can update subject focus preferences below.',
                                          style: EklavyaTypography.bodySmall.copyWith(
                                            color: EklavyaColors.textSecondary,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: EklavyaSpacing.space4),
                              ],

                              // Section 1: Exam Type Selection
                              Text(
                                '1. Select Entrance Exam',
                                style: EklavyaTypography.h2.copyWith(
                                  color: EklavyaColors.textPrimary,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: EklavyaSpacing.space2),
                              ...state.availableExams.map((exam) {
                                final isSelected = state.selectedExamType == exam.examType;
                                return Padding(
                                  padding: const EdgeInsets.only(bottom: EklavyaSpacing.space2),
                                  child: Semantics(
                                    selected: isSelected,
                                    label: '${exam.examName}, ${isSelected ? "selected" : "not selected"}',
                                    child: GestureDetector(
                                      onTap: state.isEditMode
                                          ? null
                                          : () => controller.selectExamType(exam.examType),
                                      child: GlassCard(
                                        padding: const EdgeInsets.all(EklavyaSpacing.space3),
                                        child: Row(
                                          children: [
                                            Icon(
                                              isSelected
                                                  ? Icons.radio_button_checked_rounded
                                                  : Icons.radio_button_off_rounded,
                                              color: isSelected
                                                  ? EklavyaColors.secondary
                                                  : EklavyaColors.textSecondary,
                                            ),
                                            const SizedBox(width: EklavyaSpacing.space3),
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment: CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    exam.examName,
                                                    style: EklavyaTypography.body.copyWith(
                                                      fontWeight: FontWeight.bold,
                                                      color: EklavyaColors.textPrimary,
                                                    ),
                                                  ),
                                                  const SizedBox(height: 4),
                                                  Text(
                                                    exam.subjects.join(' · '),
                                                    style: EklavyaTypography.bodySmall.copyWith(
                                                      color: EklavyaColors.textSecondary,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            if (isSelected)
                                              const StatusPill(
                                                label: 'Selected',
                                                type: StatusPillType.info,
                                              ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              }),

                              const SizedBox(height: EklavyaSpacing.space4),

                              // Section 2: Exam Date Selection
                              Text(
                                '2. Target Exam Date',
                                style: EklavyaTypography.h2.copyWith(
                                  color: EklavyaColors.textPrimary,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: EklavyaSpacing.space2),
                              GlassCard(
                                padding: const EdgeInsets.all(EklavyaSpacing.space3),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    if (state.selectedDate != null) ...[
                                      Row(
                                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                        children: [
                                          Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                _formatDate(state.selectedDate!),
                                                style: EklavyaTypography.h2.copyWith(
                                                  color: EklavyaColors.secondary,
                                                  fontWeight: FontWeight.bold,
                                                ),
                                              ),
                                              const SizedBox(height: 4),
                                              Text(
                                                '${_calcDaysUntil(state.selectedDate!)} days until exam',
                                                style: EklavyaTypography.bodySmall.copyWith(
                                                  color: EklavyaColors.textSecondary,
                                                ),
                                              ),
                                            ],
                                          ),
                                          if (!state.isEditMode)
                                            IconButton(
                                              icon: const Icon(
                                                Icons.calendar_month_rounded,
                                                color: EklavyaColors.secondary,
                                              ),
                                              tooltip: 'Choose date',
                                              onPressed: () async {
                                                final now = DateTime.now();
                                                final minDate = now.add(const Duration(days: 30));
                                                final picked = await showDatePicker(
                                                  context: context,
                                                  initialDate: state.selectedDate!.isAfter(minDate)
                                                      ? state.selectedDate!
                                                      : minDate,
                                                  firstDate: minDate,
                                                  lastDate: now.add(const Duration(days: 365 * 3)),
                                                );
                                                if (picked != null) {
                                                  controller.selectDate(picked);
                                                }
                                              },
                                            ),
                                        ],
                                      ),
                                    ] else ...[
                                      Row(
                                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                        children: [
                                          Expanded(
                                            child: Text(
                                              'No date selected (must be ≥ 30 days ahead)',
                                              style: EklavyaTypography.body.copyWith(
                                                color: EklavyaColors.error,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: EklavyaSpacing.space2),
                                          GlassButton(
                                            text: 'Pick Date',
                                            variant: GlassButtonVariant.secondary,
                                            onPressed: () async {
                                              final now = DateTime.now();
                                              final minDate = now.add(const Duration(days: 30));
                                              final picked = await showDatePicker(
                                                context: context,
                                                initialDate: minDate,
                                                firstDate: minDate,
                                                lastDate: now.add(const Duration(days: 365 * 3)),
                                              );
                                              if (picked != null) {
                                                controller.selectDate(picked);
                                              }
                                            },
                                          ),
                                        ],
                                      ),
                                    ],

                                    // Quick date options from S1 if available and in future ≥ 30 days
                                    if (!state.isEditMode && state.selectedExam != null) ...[
                                      const SizedBox(height: EklavyaSpacing.space3),
                                      Text(
                                        'Official Exam Dates:',
                                        style: EklavyaTypography.bodySmall.copyWith(
                                          color: EklavyaColors.textSecondary,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      const SizedBox(height: EklavyaSpacing.space1),
                                      Wrap(
                                        spacing: EklavyaSpacing.space2,
                                        runSpacing: EklavyaSpacing.space1,
                                        children: state.selectedExam!.availableDates.map((dateStr) {
                                          DateTime? d;
                                          try {
                                            d = DateTime.parse(dateStr);
                                          } catch (_) {}

                                          final isAvailableFuture = d != null &&
                                              d.difference(DateTime.now()).inDays >= 30;
                                          final isSelected = d != null &&
                                              state.selectedDate != null &&
                                              d.year == state.selectedDate!.year &&
                                              d.month == state.selectedDate!.month &&
                                              d.day == state.selectedDate!.day;

                                          return ActionChip(
                                            label: Text(dateStr),
                                            backgroundColor: isSelected
                                                ? EklavyaColors.secondary.withValues(alpha: 0.3)
                                                : EklavyaColors.glassSurfaceStrong,
                                            labelStyle: TextStyle(
                                              color: isAvailableFuture
                                                  ? (isSelected
                                                      ? EklavyaColors.secondary
                                                      : EklavyaColors.textPrimary)
                                                  : EklavyaColors.textSecondary,
                                              decoration: isAvailableFuture
                                                  ? TextDecoration.none
                                                  : TextDecoration.lineThrough,
                                            ),
                                            onPressed: isAvailableFuture
                                                ? () => controller.selectDate(d!)
                                                : null,
                                          );
                                        }).toList(),
                                      ),
                                    ],
                                  ],
                                ),
                              ),

                              const SizedBox(height: EklavyaSpacing.space4),

                              // Section 3: Subject Preferences
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Expanded(
                                    child: Text(
                                      '3. Subject Weightages',
                                      style: EklavyaTypography.h2.copyWith(
                                        color: EklavyaColors.textPrimary,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: EklavyaSpacing.space2),
                                  StatusPill(
                                    label: state.remainingWeight == 0
                                        ? 'Total: 100%'
                                        : state.remainingWeight > 0
                                            ? '${state.remainingWeight}% left'
                                            : 'Over by ${-state.remainingWeight}%',
                                    type: state.remainingWeight == 0
                                        ? StatusPillType.success
                                        : state.remainingWeight > 0
                                            ? StatusPillType.warning
                                            : StatusPillType.error,
                                  ),
                                ],
                              ),
                              const SizedBox(height: EklavyaSpacing.space1),
                              Text(
                                'Assign focus percentage for each subject. Total must equal exactly 100%.',
                                style: EklavyaTypography.bodySmall.copyWith(
                                  color: EklavyaColors.textSecondary,
                                ),
                              ),
                              const SizedBox(height: EklavyaSpacing.space2),

                              ...state.subjectWeights.entries.map((entry) {
                                final subject = entry.key;
                                final weight = entry.value;

                                return Padding(
                                  padding: const EdgeInsets.only(bottom: EklavyaSpacing.space2),
                                  child: GlassCard(
                                    padding: const EdgeInsets.all(EklavyaSpacing.space3),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                          children: [
                                            Text(
                                              subject,
                                              style: EklavyaTypography.body.copyWith(
                                                fontWeight: FontWeight.bold,
                                                color: EklavyaColors.textPrimary,
                                              ),
                                            ),
                                            Text(
                                              '$weight%',
                                              style: EklavyaTypography.body.copyWith(
                                                fontWeight: FontWeight.bold,
                                                color: EklavyaColors.secondary,
                                              ),
                                            ),
                                          ],
                                        ),
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Slider(
                                                value: weight.toDouble(),
                                                min: 0,
                                                max: 100,
                                                divisions: 20,
                                                activeColor: EklavyaColors.secondary,
                                                inactiveColor: EklavyaColors.glassBorder,
                                                onChanged: (val) {
                                                  controller.updateWeight(subject, val.round());
                                                },
                                              ),
                                            ),
                                            IconButton(
                                              icon: const Icon(
                                                Icons.remove_circle_outline_rounded,
                                                size: 20,
                                                color: EklavyaColors.textSecondary,
                                              ),
                                              tooltip: 'Decrease 5%',
                                              onPressed: weight >= 5
                                                  ? () => controller.updateWeight(subject, weight - 5)
                                                  : null,
                                            ),
                                            IconButton(
                                              icon: const Icon(
                                                Icons.add_circle_outline_rounded,
                                                size: 20,
                                                color: EklavyaColors.secondary,
                                              ),
                                              tooltip: 'Increase 5%',
                                              onPressed: weight <= 95
                                                  ? () => controller.updateWeight(subject, weight + 5)
                                                  : null,
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              }),

                              const SizedBox(height: EklavyaSpacing.space4),

                              // Section 4: Review Summary Card
                              Text(
                                '4. Review & Confirmation',
                                style: EklavyaTypography.h2.copyWith(
                                  color: EklavyaColors.textPrimary,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: EklavyaSpacing.space2),
                              GlassCard(
                                padding: const EdgeInsets.all(EklavyaSpacing.space3),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        Text(
                                          'Selected Exam:',
                                          style: EklavyaTypography.body.copyWith(
                                            color: EklavyaColors.textSecondary,
                                          ),
                                        ),
                                        Text(
                                          state.selectedExam?.examName ?? state.selectedExamType ?? '--',
                                          style: EklavyaTypography.body.copyWith(
                                            fontWeight: FontWeight.bold,
                                            color: EklavyaColors.textPrimary,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        Text(
                                          'Exam Date:',
                                          style: EklavyaTypography.body.copyWith(
                                            color: EklavyaColors.textSecondary,
                                          ),
                                        ),
                                        Text(
                                          state.selectedDate != null
                                              ? '${_formatDate(state.selectedDate!)} (${_calcDaysUntil(state.selectedDate!)}d away)'
                                              : '--',
                                          style: EklavyaTypography.body.copyWith(
                                            fontWeight: FontWeight.bold,
                                            color: EklavyaColors.textPrimary,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    Text(
                                      'Weights: ${state.subjectWeights.entries.map((e) => "${e.key}: ${e.value}%").join(" · ")}',
                                      style: EklavyaTypography.bodySmall.copyWith(
                                        color: EklavyaColors.secondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),

                              // Inline Validation / Error Message Banner
                              if (state.errorMessage != null || state.validationError != null) ...[
                                const SizedBox(height: EklavyaSpacing.space3),
                                GlassCard(
                                  padding: const EdgeInsets.all(EklavyaSpacing.space3),
                                  child: Row(
                                    children: [
                                      Icon(
                                        state.errorMessage != null
                                            ? Icons.error_outline_rounded
                                            : Icons.info_outline_rounded,
                                        color: state.errorMessage != null
                                            ? EklavyaColors.error
                                            : EklavyaColors.warning,
                                      ),
                                      const SizedBox(width: EklavyaSpacing.space2),
                                      Expanded(
                                        child: Text(
                                          state.errorMessage ?? state.validationError!,
                                          style: EklavyaTypography.body.copyWith(
                                            color: state.errorMessage != null
                                                ? EklavyaColors.error
                                                : EklavyaColors.warning,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],

                              const SizedBox(height: EklavyaSpacing.space4),

                              // Confirm Submit Button
                              GlassButton(
                                text: state.isEditMode
                                    ? 'Update Preferences'
                                    : 'Confirm & Schedule Test',
                                variant: GlassButtonVariant.primary,
                                icon: state.isEditMode
                                    ? Icons.tune_rounded
                                    : Icons.check_circle_rounded,
                                isEnabled: state.canSubmit,
                                isLoading: state.isSubmitting,
                                onPressed: state.canSubmit
                                    ? () async {
                                        final response = await controller.submit();
                                        if (response != null && context.mounted) {
                                          // Refresh dashboard
                                          await ref
                                              .read(parentDashboardControllerProvider.notifier)
                                              .loadDashboard();

                                          if (context.mounted && GoRouter.maybeOf(context) != null) {
                                            context.go(
                                              AppRoutes.parentScheduleSuccess,
                                              extra: response,
                                            );
                                          }
                                        }
                                      }
                                    : null,
                              ),
                              const SizedBox(height: EklavyaSpacing.space4),
                            ],
                          ),
                        ),
        ),
      ),
    );
  }
}
