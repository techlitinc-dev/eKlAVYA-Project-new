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
import '../controllers/ctg_controller.dart';
import '../providers/custom_test_providers.dart';

/// Step 2 of the Custom Test Generator: per-chapter question allocation,
/// duration, and difficulty (task.md 13.5).
class CtgStep2Page extends ConsumerStatefulWidget {
  const CtgStep2Page({super.key});

  @override
  ConsumerState<CtgStep2Page> createState() => _CtgStep2PageState();
}

class _CtgStep2PageState extends ConsumerState<CtgStep2Page> {
  static const _difficulties = ['easy', 'mixed', 'medium', 'hard'];

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(ctgControllerProvider);
    final controller = ref.read(ctgControllerProvider.notifier);
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Custom Test • Step 2 of 2'),
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () {
            controller.backToStep1();
            context.pop();
          },
        ),
      ),
      body: GlassBackground(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(DesignTokens.spacing16),
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Chapter Allocation',
                    style: textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: DesignTokens.textPrimaryDark,
                    ),
                  ),
                  Text(
                    '${state.totalAllocated} questions',
                    style: textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: DesignTokens.electricCyan,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: DesignTokens.spacing8),
              if (state.chapters.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(DesignTokens.spacing24),
                  child: SkeletonLoader(height: 96, width: double.infinity),
                )
              else
                for (final c in state.chapters)
                  Padding(
                    padding:
                        const EdgeInsets.only(bottom: DesignTokens.spacing8),
                    child: GlassCard(
                      padding: const EdgeInsets.all(DesignTokens.spacing12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  c.name,
                                  style: textTheme.bodySmall?.copyWith(
                                    fontWeight: FontWeight.bold,
                                    color: DesignTokens.textPrimaryDark,
                                  ),
                                ),
                              ),
                              Text(
                                '${c.subject} • ${c.totalQuestions} available',
                                style: textTheme.bodySmall?.copyWith(
                                  color: DesignTokens.textSecondaryDark,
                                ),
                              ),
                            ],
                          ),
                          Slider.adaptive(
                            value: (state.allocations[c.id] ?? 0).toDouble(),
                            min: 0,
                            max: c.totalQuestions.clamp(0, 20).toDouble(),
                            divisions: c.totalQuestions.clamp(0, 20),
                            label: '${state.allocations[c.id] ?? 0} Qs',
                            onChanged: (v) => controller.setAllocation(
                                c.id, v.round()),
                          ),
                        ],
                      ),
                    ),
                  ),
              const SizedBox(height: DesignTokens.spacing8),

              // Duration selector
              Text(
                'Test Duration (minutes)',
                style: textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: DesignTokens.textPrimaryDark,
                ),
              ),
              const SizedBox(height: DesignTokens.spacing8),
              Wrap(
                spacing: DesignTokens.spacing8,
                runSpacing: DesignTokens.spacing8,
                children: [
                  for (final d in state.suggestedDurations)
                    GlassChip(
                      label: '$d min',
                      isSelected: state.durationMinutes == d,
                      onSelected: (_) => controller.onDurationChanged(d),
                    ),
                ],
              ),
              const SizedBox(height: DesignTokens.spacing16),

              // Difficulty selector
              Text(
                'Difficulty Mix',
                style: textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: DesignTokens.textPrimaryDark,
                ),
              ),
              const SizedBox(height: DesignTokens.spacing8),
              Wrap(
                spacing: DesignTokens.spacing8,
                runSpacing: DesignTokens.spacing8,
                children: [
                  for (final d in _difficulties)
                    GlassChip(
                      label: d,
                      isSelected: state.difficulty == d,
                      onSelected: (_) => controller.onDifficultyChanged(d),
                    ),
                ],
              ),
              const SizedBox(height: DesignTokens.spacing24),

              if (state.generateError != null)
                Padding(
                  padding:
                      const EdgeInsets.only(bottom: DesignTokens.spacing12),
                  child: ErrorState(
                    title: 'Could not generate test',
                    message: state.generateError!,
                    onRetry: () => _generate(context, controller),
                  ),
                ),

              GlassButton(
                text: state.isGenerating
                    ? 'Generating…'
                    : 'Generate NTA CBT Test',
                variant: GlassButtonVariant.primary,
                fullWidth: true,
                isLoading: state.isGenerating,
                onPressed: state.isGenerating || state.totalAllocated == 0
                    ? null
                    : () => _generate(context, controller),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _generate(BuildContext context, CtgController controller) async {
    final test = await controller.generateTest();
    if (test != null && context.mounted) {
      await context.push('${AppRoutes.childCustomRunner}?testId=${test.testId}');
    }
  }
}
