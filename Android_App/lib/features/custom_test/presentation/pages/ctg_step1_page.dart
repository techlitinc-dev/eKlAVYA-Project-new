import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/design_system/components/error_state.dart';
import '../../../../core/design_system/components/glass_button.dart';
import '../../../../core/design_system/components/glass_card.dart';
import '../../../../core/design_system/components/glass_chip.dart';
import '../../../../core/design_system/components/skeleton_loader.dart';
import '../../../../core/design_system/glass_background.dart';
import '../../../../core/design_system/tokens/colors.dart';
import '../../../../core/design_system/tokens/spacing.dart';
import '../../../../core/design_system/tokens/typography.dart';
import '../../../../router/routes.dart';
import '../../data/dtos/ctg_dtos.dart';
import '../providers/custom_test_providers.dart';

/// Step 1 of the Custom Test Generator: target exam + multi-select subject
/// cards from `GET /api/custom-test/build/step1` (`Task 11.2`).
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
                          style: EklavyaTypography.h2.copyWith(
                            fontWeight: FontWeight.bold,
                            color: EklavyaColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: EklavyaSpacing.space2),
                        Text(
                          'Choose the exam pattern and subjects. The NTA engine will synthesize a full-length mock with authentic +4 / −1 marking.',
                          style: EklavyaTypography.bodySmall.copyWith(
                            color: EklavyaColors.textSecondary,
                          ),
                        ),
                        const SizedBox(height: EklavyaSpacing.space4),

                        // Exam selector
                        Wrap(
                          spacing: EklavyaSpacing.space2,
                          runSpacing: EklavyaSpacing.space2,
                          children: [
                            for (final exam in state.exams)
                              GlassChip(
                                key: Key('ctg_exam_${exam.id}'),
                                label: exam.name,
                                isSelected: state.selectedExamId == exam.id,
                                onSelected: (_) =>
                                    controller.onExamSelected(exam.id),
                              ),
                          ],
                        ),
                        const SizedBox(height: EklavyaSpacing.space4),

                        Text(
                          'Include Subjects (+4 / −1 NTA Marking)',
                          style: EklavyaTypography.body.copyWith(
                            fontWeight: FontWeight.bold,
                            color: EklavyaColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: EklavyaSpacing.space2),

                        // Subject cards with availableQuestions counts (multi-select)
                        for (final s
                            in (selectedExam?.subjects ?? const <CtgSubjectOptionDto>[]))
                          Padding(
                            padding: const EdgeInsets.only(
                                bottom: EklavyaSpacing.space2),
                            child: GestureDetector(
                              key: Key('ctg_subject_${s.id}'),
                              onTap: () => controller.toggleSubject(s.id),
                              child: GlassCard(
                                padding: const EdgeInsets.all(
                                    EklavyaSpacing.space3),
                                borderColor: state.selectedSubjectIds
                                        .contains(s.id)
                                    ? EklavyaColors.primaryStrong
                                    : null,
                                child: Row(
                                  children: [
                                    Icon(
                                      state.selectedSubjectIds.contains(s.id)
                                          ? Icons.check_box_rounded
                                          : Icons.check_box_outline_blank_rounded,
                                      color: state.selectedSubjectIds
                                              .contains(s.id)
                                          ? EklavyaColors.primaryStrong
                                          : EklavyaColors.textMuted,
                                    ),
                                    const SizedBox(width: EklavyaSpacing.space3),
                                    Expanded(
                                      child: Text(
                                        '${s.name} (${s.availableQuestions})',
                                        style: EklavyaTypography.body.copyWith(
                                          fontWeight: FontWeight.w600,
                                          color: EklavyaColors.textPrimary,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        const SizedBox(height: EklavyaSpacing.space4),

                        if (state.chaptersError != null)
                          Padding(
                            padding: const EdgeInsets.only(
                                bottom: EklavyaSpacing.space3),
                            child: ErrorState(
                              title: 'Cannot continue',
                              message: state.chaptersError!,
                              onRetry: () => controller.goToStep2(),
                            ),
                          ),

                        GlassButton(
                          key: const Key('ctg_next_step2_btn'),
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
