import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/design_system/components/empty_state.dart';
import '../../../../core/design_system/components/error_state.dart';
import '../../../../core/design_system/components/glass_button.dart';
import '../../../../core/design_system/components/glass_card.dart';
import '../../../../core/design_system/components/glass_progress.dart';
import '../../../../core/design_system/components/status_pill.dart';
import '../../../../core/design_system/glass_background.dart';
import '../../../../core/design_system/tokens/colors.dart';
import '../../../../core/design_system/tokens/spacing.dart';
import '../../../../core/design_system/tokens/typography.dart';
import '../../../../core/utils/text_formatter.dart';
import '../../../../router/routes.dart';
import '../controllers/schedule_generate_controller.dart';
import '../providers/schedule_providers.dart';
import '../widgets/parent_child_switcher.dart';

/// Screen for parent to generate a personalized study plan from real assessment data
/// with multi-child selection, step-labeled polling, and honest 503 AI fallback
/// (Task 8.4 / GAP-038).
class ScheduleGeneratePage extends ConsumerStatefulWidget {
  const ScheduleGeneratePage({
    super.key,
    required this.childId,
    this.initialAnalyticsId,
  });

  final String childId;
  final String? initialAnalyticsId;

  @override
  ConsumerState<ScheduleGeneratePage> createState() =>
      _ScheduleGeneratePageState();
}

class _ScheduleGeneratePageState extends ConsumerState<ScheduleGeneratePage> {
  late String _selectedChildId;

  @override
  void initState() {
    super.initState();
    _selectedChildId = widget.childId;
  }

  @override
  void didUpdateWidget(covariant ScheduleGeneratePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.childId != widget.childId && widget.childId.isNotEmpty) {
      _selectedChildId = widget.childId;
    }
  }

  String _childDisplayName(List<Map<String, dynamic>> children, String childId) {
    for (final c in children) {
      final id = (c['child_id'] ?? c['student_id'] ?? '').toString();
      if (id == childId) {
        final name = c['name']?.toString().trim();
        if (name != null && name.isNotEmpty) return name;
      }
    }
    return childId;
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(scheduleGenerateControllerProvider(_selectedChildId));
    final controller =
        ref.read(scheduleGenerateControllerProvider(_selectedChildId).notifier);
    final children = ref.watch(parentLinkedChildrenProvider).asData?.value ??
        const <Map<String, dynamic>>[];

    // Auto-navigate to viewer on successful generation
    ref.listen<ScheduleGenerateState>(
      scheduleGenerateControllerProvider(_selectedChildId),
      (previous, next) {
        if (next.generatedSchedule != null && previous?.generatedSchedule == null) {
          ref.invalidate(activeScheduleProvider(_selectedChildId));
          try {
            context.pushReplacement(AppRoutes.parentSchedulePath(_selectedChildId));
          } catch (_) {
            // No GoRouter in context (e.g. standalone test harness)
          }
        }
      },
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('Generate Study Plan'),
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      body: GlassBackground(
        child: SafeArea(
          child: Stack(
            children: [
              _buildContent(context, state, controller, children),
              if (state.showExistingScheduleDialog)
                _buildExistingScheduleDialog(context, state, controller),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildContent(
    BuildContext context,
    ScheduleGenerateState state,
    ScheduleGenerateController controller,
    List<Map<String, dynamic>> children,
  ) {
    if (state.isLoadingPrefetch) {
      return Center(
        child: Semantics(
          label: 'Loading assessment history',
          child: const CircularProgressIndicator(),
        ),
      );
    }

    if (state.prefetchError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(EklavyaSpacing.space4),
          child: ErrorState(
            message: state.prefetchError!,
            onRetry: controller.loadPrefetchData,
          ),
        ),
      );
    }

    if (state.isBackendUnavailable || state.isAiUnavailable) {
      final isAi = state.isAiUnavailable;
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(EklavyaSpacing.space4),
          child: GlassCard(
            key: const Key('schedule_ai_unavailable_card'),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                StatusPill(
                  status: EklavyaStatus.failed,
                  label: isAi ? 'AI PLANNER UNAVAILABLE' : 'BACKEND UNAVAILABLE',
                ),
                const SizedBox(height: EklavyaSpacing.space3),
                Text(
                  isAi
                      ? 'AI planner unavailable, try later'
                      : 'Schedule unavailable — backend change pending',
                  style: EklavyaTypography.h2,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: EklavyaSpacing.space2),
                Text(
                  isAi
                      ? 'The AI planner is temporarily unavailable (503). Please try again later; no schedule was created.'
                      : (state.generationError ??
                          'The study schedule could not be created because required collections are not yet available on the backend.'),
                  style: EklavyaTypography.body.copyWith(
                    color: EklavyaColors.textSecondary,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: EklavyaSpacing.space4),
                GlassButton(
                  label: 'Retry',
                  onPressed: () => controller.submitForm(bypassExistingCheck: true),
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (state.isGenerating) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(EklavyaSpacing.space6),
          child: GlassCard(
            key: const Key('schedule_generating_card'),
            child: Semantics(
              liveRegion: true,
              label: "Building your child's study plan — this can take up to a minute",
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const GlassProgress(),
                  const SizedBox(height: EklavyaSpacing.space4),
                  const Text(
                    "Building your child's study plan...",
                    style: EklavyaTypography.h2,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: EklavyaSpacing.space3),
                  for (final step in ScheduleGenerationStep.values) ...[
                    Row(
                      children: [
                        Icon(
                          step.index < state.generationStep.index
                              ? Icons.check_circle_rounded
                              : (step == state.generationStep
                                  ? Icons.sync_rounded
                                  : Icons.radio_button_unchecked),
                          size: 18,
                          color: step.index <= state.generationStep.index
                              ? EklavyaColors.primaryStrong
                              : EklavyaColors.textDisabled,
                        ),
                        const SizedBox(width: EklavyaSpacing.space2),
                        Text(
                          step.label,
                          style: EklavyaTypography.body.copyWith(
                            fontWeight: step == state.generationStep
                                ? FontWeight.bold
                                : FontWeight.normal,
                            color: step.index <= state.generationStep.index
                                ? EklavyaColors.textPrimary
                                : EklavyaColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: EklavyaSpacing.space1),
                  ],
                  const SizedBox(height: EklavyaSpacing.space2),
                  Text(
                    'This can take up to a minute as our AI calculates optimal topic pacing and priority milestones.',
                    style: EklavyaTypography.caption.copyWith(
                      color: EklavyaColors.textSecondary,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final displayName = _childDisplayName(children, _selectedChildId);

    return ListView(
      padding: const EdgeInsets.all(EklavyaSpacing.space4),
      children: [
        ParentChildSwitcher(
          selectedChildId: _selectedChildId,
          onSelectChild: (nextId) => setState(() => _selectedChildId = nextId),
        ),
        GlassCard(
          key: const Key('schedule_generate_child_card'),
          child: Row(
            children: [
              const Icon(Icons.school_outlined, color: EklavyaColors.primaryStrong),
              const SizedBox(width: EklavyaSpacing.space2),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Generating Schedule For',
                      style: EklavyaTypography.caption.copyWith(
                        color: EklavyaColors.textSecondary,
                      ),
                    ),
                    Text(
                      displayName,
                      style: EklavyaTypography.h2.copyWith(fontSize: 16),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: EklavyaSpacing.space3),
        const Text(
          'Personalized Study Plan',
          style: EklavyaTypography.h1,
        ),
        const SizedBox(height: EklavyaSpacing.space1),
        Text(
          'Configure real assessment baseline, exam date, and daily study capacity to generate an adaptive AI study schedule.',
          style: EklavyaTypography.caption.copyWith(
            color: EklavyaColors.textSecondary,
          ),
        ),
        const SizedBox(height: EklavyaSpacing.space4),

        // 1. Baseline Assessment Picker
        _buildAssessmentPicker(context, state, controller),
        const SizedBox(height: EklavyaSpacing.space4),

        // 2. Exam Date Selection
        _buildExamDatePicker(context, state, controller),
        const SizedBox(height: EklavyaSpacing.space4),

        // 3. Daily Study Hours Stepper (2-8 hrs)
        _buildStudyHoursStepper(context, state, controller),
        const SizedBox(height: EklavyaSpacing.space4),

        // General error banner if generation failed with 500 / timeout
        if (state.generationError != null) ...[
          ErrorState(
            message: state.generationError!,
            onRetry: () => controller.submitForm(bypassExistingCheck: true),
          ),
          const SizedBox(height: EklavyaSpacing.space4),
        ],

        // 4. Generate Button
        GlassButton(
          key: const Key('generate_ai_schedule_cta'),
          label: 'Generate AI Schedule',
          onPressed: controller.submitForm,
        ),
        const SizedBox(height: EklavyaSpacing.space6),
      ],
    );
  }

  Widget _buildAssessmentPicker(
    BuildContext context,
    ScheduleGenerateState state,
    ScheduleGenerateController controller,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text('1. Baseline Assessment', style: EklavyaTypography.h2),
            if (state.selectedAnalytics != null)
              StatusPill(
                status: EklavyaStatus.completed,
                label: EklavyaTextFormatter.formatExam(
                  state.selectedAnalytics!.overview.examType,
                ),
              ),
          ],
        ),
        const SizedBox(height: EklavyaSpacing.space2),
        if (state.analyticsList.isEmpty)
          const EmptyState(
            title: 'No Assessments',
            message: 'No completed assessments found. Complete a diagnostic test first.',
          )
        else ...[
          for (final report in state.analyticsList) ...[
            GestureDetector(
              onTap: () => controller.selectAnalytics(report),
              child: GlassCard(
                borderColor: state.selectedAnalytics?.analyticsId == report.analyticsId
                    ? EklavyaColors.primaryVariant
                    : EklavyaColors.glassBorder,
                child: Row(
                  children: [
                    Icon(
                      state.selectedAnalytics?.analyticsId == report.analyticsId
                          ? Icons.radio_button_checked
                          : Icons.radio_button_unchecked,
                      color: state.selectedAnalytics?.analyticsId == report.analyticsId
                          ? EklavyaColors.primaryVariant
                          : EklavyaColors.textDisabled,
                    ),
                    const SizedBox(width: EklavyaSpacing.space3),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            report.overview.examType,
                            style: EklavyaTypography.body.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            'Accuracy: ${report.overview.accuracy.toStringAsFixed(1)}% • ${report.overview.totalQuestions} Questions',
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
            const SizedBox(height: EklavyaSpacing.space2),
          ],
        ],
        if (state.isDerivationNoted) ...[
          const SizedBox(height: EklavyaSpacing.space1),
          Text(
            'Note: Assessment combo mapped to JEE_MAIN for study schedule generation.',
            style: EklavyaTypography.caption.copyWith(
              color: EklavyaColors.warning,
            ),
          ),
        ],
        if (state.fieldErrors.containsKey('analytics_id'))
          Padding(
            padding: const EdgeInsets.only(top: EklavyaSpacing.space1),
            child: Text(
              state.fieldErrors['analytics_id']!,
              style: EklavyaTypography.caption.copyWith(
                color: EklavyaColors.error,
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildExamDatePicker(
    BuildContext context,
    ScheduleGenerateState state,
    ScheduleGenerateController controller,
  ) {
    final now = DateTime.now();
    final dateText = state.examDate != null
        ? '${state.examDate!.year}-${state.examDate!.month.toString().padLeft(2, '0')}-${state.examDate!.day.toString().padLeft(2, '0')}'
        : 'Select Target Exam Date';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('2. Target Exam Date', style: EklavyaTypography.h2),
        const SizedBox(height: EklavyaSpacing.space2),
        GestureDetector(
          onTap: () async {
            final picked = await showDatePicker(
              context: context,
              initialDate: state.examDate ?? now.add(const Duration(days: 60)),
              firstDate: now.add(const Duration(days: 1)),
              lastDate: now.add(const Duration(days: 365 * 3)),
            );
            if (picked != null) {
              controller.setExamDate(picked);
            }
          },
          child: GlassCard(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    const Icon(Icons.calendar_month, color: EklavyaColors.primaryVariant),
                    const SizedBox(width: EklavyaSpacing.space3),
                    Text(
                      dateText,
                      style: EklavyaTypography.body.copyWith(
                        color: state.examDate != null
                            ? EklavyaColors.textPrimary
                            : EklavyaColors.textSecondary,
                      ),
                    ),
                  ],
                ),
                const Icon(Icons.arrow_forward_ios, size: 16, color: EklavyaColors.textSecondary),
              ],
            ),
          ),
        ),
        if (state.fieldErrors.containsKey('exam_date'))
          Padding(
            padding: const EdgeInsets.only(top: EklavyaSpacing.space1),
            child: Text(
              state.fieldErrors['exam_date']!,
              style: EklavyaTypography.caption.copyWith(
                color: EklavyaColors.error,
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildStudyHoursStepper(
    BuildContext context,
    ScheduleGenerateState state,
    ScheduleGenerateController controller,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('3. Daily Study Hours', style: EklavyaTypography.h2),
        const SizedBox(height: EklavyaSpacing.space1),
        Text(
          'Target realistic daily hours between 2.0 and 8.0 hours.',
          style: EklavyaTypography.caption.copyWith(
            color: EklavyaColors.textSecondary,
          ),
        ),
        const SizedBox(height: EklavyaSpacing.space2),
        GlassCard(
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Semantics(
                    button: true,
                    label: 'Decrease daily study hours',
                    child: SizedBox(
                      width: 48,
                      height: 48,
                      child: IconButton(
                        icon: const Icon(Icons.remove_circle_outline),
                        color: state.dailyStudyHours > 2.0
                            ? EklavyaColors.primaryVariant
                            : EklavyaColors.textDisabled,
                        onPressed: state.dailyStudyHours > 2.0
                            ? controller.decrementHours
                            : null,
                      ),
                    ),
                  ),
                  Text(
                    '${state.dailyStudyHours.toStringAsFixed(1)} hrs / day',
                    style: EklavyaTypography.h2,
                  ),
                  Semantics(
                    button: true,
                    label: 'Increase daily study hours',
                    child: SizedBox(
                      width: 48,
                      height: 48,
                      child: IconButton(
                        icon: const Icon(Icons.add_circle_outline),
                        color: state.dailyStudyHours < 8.0
                            ? EklavyaColors.primaryVariant
                            : EklavyaColors.textDisabled,
                        onPressed: state.dailyStudyHours < 8.0
                            ? controller.incrementHours
                            : null,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: EklavyaSpacing.space1),
              Text(
                '≈ ${(state.dailyStudyHours * 7).toStringAsFixed(1)} hours/week',
                style: EklavyaTypography.caption.copyWith(
                  color: EklavyaColors.secondary,
                ),
              ),
            ],
          ),
        ),
        if (state.fieldErrors.containsKey('daily_study_hours'))
          Padding(
            padding: const EdgeInsets.only(top: EklavyaSpacing.space1),
            child: Text(
              state.fieldErrors['daily_study_hours']!,
              style: EklavyaTypography.caption.copyWith(
                color: EklavyaColors.error,
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildExistingScheduleDialog(
    BuildContext context,
    ScheduleGenerateState state,
    ScheduleGenerateController controller,
  ) {
    return Container(
      color: Colors.black54,
      alignment: Alignment.center,
      padding: const EdgeInsets.all(EklavyaSpacing.space4),
      child: GlassCard(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Active Study Plan Exists',
              style: EklavyaTypography.h2,
            ),
            const SizedBox(height: EklavyaSpacing.space2),
            Text(
              'An active study plan already exists for this student. You can view the existing plan, or generate a new one anyway.',
              style: EklavyaTypography.body.copyWith(
                color: EklavyaColors.textSecondary,
              ),
            ),
            const SizedBox(height: EklavyaSpacing.space4),
            Row(
              children: [
                Expanded(
                  child: GlassButton(
                    label: 'View Existing',
                    onPressed: () {
                      controller.dismissExistingDialog();
                      context.push(AppRoutes.parentSchedulePath(_selectedChildId));
                    },
                  ),
                ),
                const SizedBox(width: EklavyaSpacing.space2),
                Expanded(
                  child: GlassButton(
                    label: 'Generate Anyway',
                    onPressed: () => controller.submitForm(bypassExistingCheck: true),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
