import 'package:flutter/services.dart';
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
import '../../../../core/utils/text_formatter.dart';
import '../../../../router/routes.dart';
import '../controllers/ctg_controller.dart';
import '../providers/custom_test_providers.dart';

/// Step 2 of the Custom Test Generator: per-chapter question allocation
/// steppers, suggested + custom duration (30–180 min), summary strip, and
/// `POST /api/custom-test/generate` (`Task 11.2`).
class CtgStep2Page extends ConsumerStatefulWidget {
  const CtgStep2Page({super.key});

  @override
  ConsumerState<CtgStep2Page> createState() => _CtgStep2PageState();
}

class _CtgStep2PageState extends ConsumerState<CtgStep2Page> {
  static const _difficulties = ['easy', 'mixed', 'medium', 'hard'];
  final TextEditingController _customDurationController =
      TextEditingController();

  @override
  void dispose() {
    _customDurationController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(ctgControllerProvider);
    final controller = ref.read(ctgControllerProvider.notifier);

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
            padding: const EdgeInsets.all(EklavyaSpacing.space4),
            children: [
              // Summary strip (total questions + total time)
              GlassCard(
                key: const Key('ctg_summary_strip'),
                padding: const EdgeInsets.all(EklavyaSpacing.space3),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Summary',
                          style: EklavyaTypography.caption.copyWith(
                            color: EklavyaColors.textSecondary,
                          ),
                        ),
                        Text(
                          '${state.totalAllocated} questions • ${state.durationMinutes} min',
                          style: EklavyaTypography.body.copyWith(
                            fontWeight: FontWeight.bold,
                            color: EklavyaColors.primaryStrong,
                          ),
                        ),
                      ],
                    ),
                    Text(
                      EklavyaTextFormatter.formatLabel(state.difficulty),
                      style: EklavyaTypography.caption.copyWith(
                        fontWeight: FontWeight.bold,
                        color: EklavyaColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: EklavyaSpacing.space4),

              Text(
                'Chapter Allocation',
                style: EklavyaTypography.h2.copyWith(
                  fontWeight: FontWeight.bold,
                  color: EklavyaColors.textPrimary,
                ),
              ),
              const SizedBox(height: EklavyaSpacing.space2),
              if (state.chapters.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(EklavyaSpacing.space6),
                  child: SkeletonLoader(height: 96, width: double.infinity),
                )
              else
                for (final c in state.chapters)
                  Padding(
                    padding:
                        const EdgeInsets.only(bottom: EklavyaSpacing.space2),
                    child: GlassCard(
                      padding: const EdgeInsets.all(EklavyaSpacing.space3),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  c.name,
                                  style: EklavyaTypography.bodySmall.copyWith(
                                    fontWeight: FontWeight.bold,
                                    color: EklavyaColors.textPrimary,
                                  ),
                                ),
                                Text(
                                  '${c.subject} • ${c.totalQuestions} available',
                                  style: EklavyaTypography.caption.copyWith(
                                    color: EklavyaColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            key: Key('ctg_dec_${c.id}'),
                            icon: const Icon(Icons.remove_circle_outline_rounded),
                            onPressed: (state.allocations[c.id] ?? 0) > 0
                                ? () => controller.decrementAllocation(c.id)
                                : null,
                          ),
                          Text(
                            '${state.allocations[c.id] ?? 0}',
                            key: Key('ctg_count_${c.id}'),
                            style: EklavyaTypography.body.copyWith(
                              fontWeight: FontWeight.bold,
                              color: EklavyaColors.textPrimary,
                            ),
                          ),
                          IconButton(
                            key: Key('ctg_inc_${c.id}'),
                            icon: const Icon(Icons.add_circle_outline_rounded),
                            onPressed: (state.allocations[c.id] ?? 0) <
                                    c.totalQuestions
                                ? () => controller.incrementAllocation(c.id)
                                : null,
                          ),
                        ],
                      ),
                    ),
                  ),
              const SizedBox(height: EklavyaSpacing.space3),

              // Duration selector: suggested chips + custom minutes (30-180)
              Text(
                'Test Duration (30–180 minutes)',
                style: EklavyaTypography.body.copyWith(
                  fontWeight: FontWeight.bold,
                  color: EklavyaColors.textPrimary,
                ),
              ),
              const SizedBox(height: EklavyaSpacing.space2),
              Wrap(
                spacing: EklavyaSpacing.space2,
                runSpacing: EklavyaSpacing.space2,
                children: [
                  for (final d in state.suggestedDurations)
                    GlassChip(
                      key: Key('ctg_duration_$d'),
                      label: '$d min',
                      isSelected: state.durationMinutes == d,
                      onSelected: (_) {
                        _customDurationController.clear();
                        controller.onDurationChanged(d);
                      },
                    ),
                ],
              ),
              const SizedBox(height: EklavyaSpacing.space2),
              TextField(
                key: const Key('ctg_custom_duration_input'),
                controller: _customDurationController,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(
                  labelText: 'Custom duration (30–180 min)',
                  hintText: 'e.g. 75',
                  border: OutlineInputBorder(),
                ),
                onChanged: (val) {
                  final parsed = int.tryParse(val.trim());
                  if (parsed != null) {
                    controller.onDurationChanged(parsed);
                  }
                },
              ),
              const SizedBox(height: EklavyaSpacing.space4),

              // Difficulty selector
              Text(
                'Difficulty Mix',
                style: EklavyaTypography.body.copyWith(
                  fontWeight: FontWeight.bold,
                  color: EklavyaColors.textPrimary,
                ),
              ),
              const SizedBox(height: EklavyaSpacing.space2),
              Wrap(
                spacing: EklavyaSpacing.space2,
                runSpacing: EklavyaSpacing.space2,
                children: [
                  for (final d in _difficulties)
                    GlassChip(
                      label: EklavyaTextFormatter.formatLabel(d),
                      isSelected: state.difficulty == d,
                      onSelected: (_) => controller.onDifficultyChanged(d),
                    ),
                ],
              ),
              const SizedBox(height: EklavyaSpacing.space5),

              if (state.generateError != null)
                Padding(
                  padding:
                      const EdgeInsets.only(bottom: EklavyaSpacing.space3),
                  child: ErrorState(
                    key: const Key('ctg_generate_error'),
                    title: 'Could not generate test',
                    message: state.generateError!,
                    onRetry: () => _generate(context, controller),
                  ),
                ),

              GlassButton(
                key: const Key('ctg_generate_btn'),
                text: state.isGenerating ? 'Generating…' : 'Generate Test',
                variant: GlassButtonVariant.primary,
                fullWidth: true,
                isLoading: state.isGenerating,
                onPressed: state.isGenerating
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
      await context.push(AppRoutes.childCustomRunnerPath(test.testId));
    }
  }
}
