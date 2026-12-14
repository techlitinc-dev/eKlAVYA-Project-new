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
import '../../../../core/design_system/tokens/spacing.dart';
import '../../../../router/routes.dart';
import '../../data/dtos/ctg_dtos.dart';
import '../providers/custom_test_providers.dart';

/// Step 1 of the Custom Test Generator: target exam + subject selection
/// (task.md 13.4). Options come from GET `/api/custom-test/build/step1`.
class CtgStep1Page extends ConsumerStatefulWidget {
  const CtgStep1Page({super.key});

  @override
  ConsumerState<CtgStep1Page> createState() => _CtgStep1PageState();
}

class _CtgStep1PageState extends ConsumerState<CtgStep1Page> {
  @override
  Widget build(BuildContext context) {
    final state = ref.watch(ctgControllerProvider);
    final controller = ref.read(ctgControllerProvider.notifier);
    final textTheme = Theme.of(context).textTheme;

    CtgExamOptionDto? selectedExam;
    for (final e in state.exams) {
      if (e.id == state.selectedExamId) {
        selectedExam = e;
        break;
      }
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Custom Test • Step 1 of 2'),
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      body: GlassBackground(
        child: SafeArea(
          child: state.isLoadingOptions
              ? const Padding(
                  padding: EdgeInsets.all(EklavyaSpacing.space4),
                  child: Column(
                    children: [
                      SkeletonLoader(height: 72, width: double.infinity),
                      SizedBox(height: EklavyaSpacing.space2),
                      SkeletonLoader(height: 72, width: double.infinity),
                    ],
                  ),
                )
              : state.optionsError != null && state.exams.isEmpty
                  ? ErrorState(
                      title: 'Could not load test options',
                      message: state.optionsError!,
                      onRetry: controller.loadStep1,
                    )
                  : ListView(
                      padding: const EdgeInsets.all(EklavyaSpacing.space4),
                      children: [
                        Text(
                          'Select Target Examination',
                          style: textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.bold,
                            color: DesignTokens.textPrimaryDark,
                          ),
                        ),
                        const SizedBox(height: DesignTokens.spacing8),
                        Text(
                          'Choose the exam pattern and subjects. The NTA engine will synthesize a full-length mock with authentic +4 / −1 marking.',
                          style: textTheme.bodySmall?.copyWith(
                            color: DesignTokens.textSecondaryDark,
                          ),
                        ),
                        const SizedBox(height: DesignTokens.spacing16),

                        // Exam cards
                        Wrap(
                          spacing: DesignTokens.spacing8,
                          runSpacing: DesignTokens.spacing8,
                          children: [
                            for (final exam in state.exams)
                              GlassChip(
                                label: exam.name,
                                isSelected: state.selectedExamId == exam.id,
                                onSelected: (_) =>
                                    controller.onExamSelected(exam.id),
                              ),
                          ],
                        ),
                        const SizedBox(height: DesignTokens.spacing16),

                        // Subject multi-select with available counts
                        GlassCard(
                          padding: const EdgeInsets.all(DesignTokens.spacing16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Include Subjects (+4 / −1 NTA Marking)',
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
                                  for (final s in (selectedExam?.subjects ??
                                      const []))
                                    GlassChip(
                                      label:
                                          '${s.name} (${s.availableQuestions})',
                                      isSelected: state.selectedSubjectIds
                                          .contains(s.id),
                                      onSelected: (_) =>
                                          controller.toggleSubject(s.id),
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: DesignTokens.spacing24),

                        if (state.chaptersError != null)
                          Padding(
                            padding: const EdgeInsets.only(
                                bottom: DesignTokens.spacing12),
                            child: ErrorState(
                              title: 'Cannot continue',
                              message: state.chaptersError!,
                              onRetry: () => controller.goToStep2(),
                            ),
                          ),

                        GlassButton(
                          text: state.isLoadingChapters
                              ? 'Loading chapters…'
                              : 'Next — Choose Chapters',
                          variant: GlassButtonVariant.primary,
                          fullWidth: true,
                          isLoading: state.isLoadingChapters,
                          onPressed: state.isLoadingChapters
                              ? null
                              : () async {
                                  final ok = await controller.goToStep2();
                                  if (ok && context.mounted) {
                                    await context.push(AppRoutes.childCtgStep2);
                                  }
                                },
                        ),
                      ],
                    ),
        ),
      ),
    );
  }
}
