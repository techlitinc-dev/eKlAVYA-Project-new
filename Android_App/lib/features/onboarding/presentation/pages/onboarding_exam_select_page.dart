import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/design_system/components/error_state.dart';
import '../../../../core/design_system/components/glass_button.dart';
import '../../../../core/design_system/components/glass_card.dart';
import '../../../../core/design_system/components/glass_chip.dart';
import '../../../../core/design_system/components/skeleton_loader.dart';
import '../../../../core/design_system/glass_background.dart';
import '../../../../core/design_system/tokens/design_tokens.dart';
import '../../../../router/routes.dart';
import '../providers/onboarding_providers.dart';
import '../controllers/onboarding_controller.dart';

/// Step 3 of the Phase 09 parent onboarding wizard — target exam selection,
/// exam date, and subject weightages (task.md 9.4), followed by micro-topic
/// seeding (task.md 9.5).
///
/// Requires the created child's id via the `child_id` query parameter.
class OnboardingExamSelectPage extends ConsumerStatefulWidget {
  const OnboardingExamSelectPage({super.key, required this.childId});

  final String childId;

  @override
  ConsumerState<OnboardingExamSelectPage> createState() =>
      _OnboardingExamSelectPageState();
}

class _OnboardingExamSelectPageState
    extends ConsumerState<OnboardingExamSelectPage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(onboardingControllerProvider.notifier).onChildCreated(widget.childId);
      ref.read(onboardingControllerProvider.notifier).loadAvailableExams();
    });
  }

  Future<void> _pickDate() async {
    final state = ref.read(onboardingControllerProvider);
    final initial = DateTime.tryParse(state.examDate) ??
        DateTime.now().add(const Duration(days: 60));
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime.now().add(const Duration(days: 30)),
      lastDate: DateTime.now().add(const Duration(days: 900)),
    );
    if (picked != null) {
      ref
          .read(onboardingControllerProvider.notifier)
          .onExamDateChanged(picked.toIso8601String());
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(onboardingControllerProvider);
    final controller = ref.read(onboardingControllerProvider.notifier);
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Parent Onboarding • Step 3 of 3'),
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      body: GlassBackground(
        child: SafeArea(
          child: state.examsLoading
              ? const Padding(
                  padding: EdgeInsets.all(DesignTokens.spacing24),
                  child: Column(
                    children: [
                      SkeletonLoader(height: 96, width: double.infinity),
                      SizedBox(height: DesignTokens.spacing16),
                      SkeletonLoader(height: 64, width: double.infinity),
                    ],
                  ),
                )
              : state.examsError != null && state.availableExams.isEmpty
                  ? ErrorState(
                      title: 'Could not load exams',
                      message: state.examsError!,
                      onRetry: controller.loadAvailableExams,
                    )
                  : ListView(
                      padding: const EdgeInsets.all(DesignTokens.spacing16),
                      children: [
                        Text(
                          'Target Exam & Subject Weightages',
                          style: textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.bold,
                            color: DesignTokens.textPrimaryDark,
                          ),
                        ),
                        const SizedBox(height: DesignTokens.spacing8),
                        Text(
                          'We will schedule a diagnostic benchmark and seed the syllabus micro-topic tree for the selected exam.',
                          style: textTheme.bodySmall?.copyWith(
                            color: DesignTokens.textSecondaryDark,
                          ),
                        ),
                        const SizedBox(height: DesignTokens.spacing24),

                        // Exam cards
                        Wrap(
                          spacing: DesignTokens.spacing8,
                          runSpacing: DesignTokens.spacing8,
                          children: [
                            for (final exam in state.availableExams)
                              GlassChip(
                                label: exam.examName,
                                isSelected: state.selectedExamType == exam.examType,
                                onSelected: (_) =>
                                    controller.onExamSelected(exam.examType),
                              ),
                          ],
                        ),
                        const SizedBox(height: DesignTokens.spacing16),

                        // Exam date — backend-provided dates as chips + picker
                        GlassCard(
                          padding: const EdgeInsets.all(DesignTokens.spacing16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Target Exam Date',
                                style: textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: DesignTokens.textPrimaryDark,
                                ),
                              ),
                              const SizedBox(height: DesignTokens.spacing12),
                              Wrap(
                                spacing: DesignTokens.spacing8,
                                runSpacing: DesignTokens.spacing8,
                                children: [
                                  for (final d
                                      in (state.selectedExam?.availableDates ??
                                          const <String>[]))
                                    GlassChip(
                                      label: d,
                                      isSelected: state.examDate == d,
                                      onSelected: (_) =>
                                          controller.onExamDateChanged(d),
                                    ),
                                  GlassChip(
                                    label: 'Pick a date…',
                                    isSelected: false,
                                    onSelected: (_) => _pickDate(),
                                  ),
                                ],
                              ),
                              if (state.examDate.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(
                                      top: DesignTokens.spacing8),
                                  child: Text(
                                    'Selected: ${state.examDate}',
                                    style: textTheme.bodySmall?.copyWith(
                                      color: DesignTokens.electricCyan,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(height: DesignTokens.spacing16),

                        // Subject weightage sliders
                        GlassCard(
                          padding: const EdgeInsets.all(DesignTokens.spacing16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    'Subject Weightages',
                                    style: textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.bold,
                                      color: DesignTokens.textPrimaryDark,
                                    ),
                                  ),
                                  Text(
                                    '${state.weightTotal}%',
                                    style: textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.bold,
                                      color: state.weightTotal == 100
                                          ? DesignTokens.success
                                          : DesignTokens.error,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: DesignTokens.spacing12),
                              for (final entry in state.subjectWeights.entries)
                                Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        Text(
                                          entry.key,
                                          style: textTheme.bodySmall?.copyWith(
                                            color:
                                                DesignTokens.textPrimaryDark,
                                          ),
                                        ),
                                        Text(
                                          '${entry.value}%',
                                          style: textTheme.bodySmall?.copyWith(
                                            fontWeight: FontWeight.bold,
                                            color: DesignTokens.electricCyan,
                                          ),
                                        ),
                                      ],
                                    ),
                                    Slider.adaptive(
                                      value: entry.value.toDouble(),
                                      min: 10,
                                      max: 70,
                                      divisions: 12,
                                      onChanged: (v) => controller
                                          .onWeightChanged(
                                              entry.key, v.round()),
                                    ),
                                  ],
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(height: DesignTokens.spacing24),

                        if (state.stepError != null)
                          Padding(
                            padding: const EdgeInsets.only(
                                bottom: DesignTokens.spacing12),
                            child: ErrorState(
                              title: 'Onboarding step failed',
                              message: state.stepError!,
                              onRetry: () => _submit(controller),
                            ),
                          ),

                        GlassButton(
                          text: 'Finish & Seed Syllabus Topics',
                          variant: GlassButtonVariant.primary,
                          fullWidth: true,
                          isLoading: state.isSubmittingStep,
                          onPressed:
                              state.isSubmittingStep ? null : () => _submit(controller),
                        ),
                      ],
                    ),
        ),
      ),
    );
  }

  Future<void> _submit(OnboardingController controller) async {
    final ok = await controller.submitExamSelection();
    if (ok && mounted) {
      context.go(AppRoutes.parentDashboard);
    }
  }
}
