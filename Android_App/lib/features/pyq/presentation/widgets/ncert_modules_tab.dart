import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/design_system/components/empty_state.dart';
import '../../../../core/design_system/components/error_state.dart';
import '../../../../core/design_system/components/glass_card.dart';
import '../../../../core/design_system/components/glass_chip.dart';
import '../../../../core/design_system/components/skeleton_loader.dart';
import '../../../../core/design_system/components/status_pill.dart';
import '../../../../core/design_system/tokens/colors.dart';
import '../../../../core/design_system/tokens/spacing.dart';
import '../../../../core/design_system/tokens/typography.dart';
import '../providers/pyq_providers.dart';

const List<({String id, String label})> kNcertSubjects = [
  (id: 'biology', label: 'Biology'),
  (id: 'chemistry', label: 'Chemistry'),
  (id: 'physics', label: 'Physics'),
];

/// NEET NCERT Line-by-Line Modules browser (`Task 10.5`).
class NcertModulesTab extends ConsumerWidget {
  const NcertModulesTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(pyqControllerProvider);
    final controller = ref.read(pyqControllerProvider.notifier);

    return ListView(
      padding: const EdgeInsets.all(EklavyaSpacing.space4),
      children: [
        Wrap(
          spacing: EklavyaSpacing.space2,
          runSpacing: EklavyaSpacing.space1,
          children: [
            for (final subj in kNcertSubjects)
              GlassChip(
                key: Key('ncert_subject_${subj.id}'),
                label: 'NCERT ${subj.label}',
                isSelected: state.ncertSubject == subj.id,
                onSelected: (_) => controller.loadNcertModules(subj.id),
              ),
          ],
        ),
        const SizedBox(height: EklavyaSpacing.space3),
        if (state.isLoadingNcert)
          const Column(
            key: Key('ncert_loading_skeletons'),
            children: [
              SkeletonLoader(height: 112, width: double.infinity),
              SizedBox(height: EklavyaSpacing.space2),
              SkeletonLoader(height: 112, width: double.infinity),
            ],
          )
        else if (state.ncertError != null)
          ErrorState(
            title: 'Could not load NCERT modules',
            message: state.ncertError!,
            onRetry: () => controller.loadNcertModules(),
          )
        else if (state.ncertModules.isEmpty)
          const EmptyState(
            title: 'No NCERT Modules',
            message: 'No NCERT modules found for this subject.',
          )
        else
          for (final mod in state.ncertModules)
            Padding(
              padding: const EdgeInsets.only(bottom: EklavyaSpacing.space3),
              child: GestureDetector(
                key: Key('ncert_module_card_${mod.moduleId}'),
                onTap: () => controller.openNcertModule(mod),
                child: GlassCard(
                  padding: const EdgeInsets.all(EklavyaSpacing.space4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          StatusPill(
                            label: mod.ncertPages.isNotEmpty
                                ? 'NCERT pp. ${mod.ncertPages}'
                                : 'NCERT Core',
                            type: StatusPillType.info,
                          ),
                          const Spacer(),
                          Text(
                            mod.book,
                            style: EklavyaTypography.caption.copyWith(
                              color: EklavyaColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: EklavyaSpacing.space2),
                      Text(
                        mod.chapterName,
                        style: EklavyaTypography.body.copyWith(
                          color: EklavyaColors.textPrimary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: EklavyaSpacing.space2),
                      Wrap(
                        spacing: EklavyaSpacing.space1,
                        runSpacing: EklavyaSpacing.space1,
                        children: [
                          if (mod.highYieldCount > 0)
                            StatusPill(
                              key: Key('ncert_high_yield_${mod.moduleId}'),
                              label: 'High-yield • ${mod.highYieldCount}',
                              type: StatusPillType.success,
                            ),
                          if (mod.mustReviseCount > 0)
                            StatusPill(
                              label: 'Must-Revise: ${mod.mustReviseCount}',
                              type: StatusPillType.warning,
                            ),
                          if (mod.trapZoneCount > 0)
                            StatusPill(
                              label: 'Trap Zone: ${mod.trapZoneCount}',
                              type: StatusPillType.error,
                            ),
                        ],
                      ),
                      const SizedBox(height: EklavyaSpacing.space3),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: LinearProgressIndicator(
                          key: Key('ncert_progress_${mod.moduleId}'),
                          value: mod.completionFraction,
                          minHeight: 7,
                          backgroundColor:
                              EklavyaColors.glassSurface,
                          valueColor: const AlwaysStoppedAnimation<Color>(
                            EklavyaColors.success,
                          ),
                        ),
                      ),
                      const SizedBox(height: EklavyaSpacing.space1),
                      Text(
                        '${mod.completedQuestions} / ${mod.totalQuestions} completed (${(mod.completionFraction * 100).round()}%)',
                        style: EklavyaTypography.caption.copyWith(
                          color: EklavyaColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
      ],
    );
  }
}
