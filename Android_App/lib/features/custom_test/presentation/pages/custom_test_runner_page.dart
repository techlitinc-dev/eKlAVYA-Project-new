import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/design_system/components/error_state.dart';
import '../../../../core/design_system/components/glass_bottom_sheet.dart';
import '../../../../core/design_system/components/glass_button.dart';
import '../../../../core/design_system/components/glass_card.dart';
import '../../../../core/design_system/components/latex_renderer.dart';
import '../../../../core/design_system/components/status_pill.dart';
import '../../../../core/design_system/glass_background.dart';
import '../../../../core/design_system/tokens/colors.dart';
import '../../../../core/design_system/tokens/spacing.dart';
import '../../../../core/design_system/tokens/typography.dart';
import '../../../../router/routes.dart';
import '../controllers/ctg_controller.dart';
import '../providers/custom_test_providers.dart';

/// Fullscreen NTA-style CBT runner for custom tests (task.md 13.6).
///
/// Four-state question palette (Not Visited / Unattempted / Answered /
/// Marked for Review), Save & Next / Mark for Review & Next / Clear Response,
/// live countdown, and offline-first persistence (NFR-2).
class CustomTestRunnerPage extends ConsumerStatefulWidget {
  const CustomTestRunnerPage({super.key, this.testId});

  /// Optional deep-link id; when the in-memory payload is absent the runner
  /// restores it from the local CBT store.
  final String? testId;

  @override
  ConsumerState<CustomTestRunnerPage> createState() =>
      _CustomTestRunnerPageState();
}

class _CustomTestRunnerPageState extends ConsumerState<CustomTestRunnerPage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final state = ref.read(ctgControllerProvider);
      if (state.test == null && widget.testId != null) {
        ref
            .read(ctgControllerProvider.notifier)
            .restoreTestFromLocal(widget.testId!);
      }
    });
  }

  String _clock(int seconds) {
    final m = (seconds ~/ 60).toString().padLeft(2, '0');
    final s = (seconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  Color _paletteColor(CbtPaletteState s) => switch (s) {
        CbtPaletteState.notVisited => EklavyaColors.glassSurface,
        CbtPaletteState.unattempted => EklavyaColors.error.withAlpha(0x55),
        CbtPaletteState.answered => EklavyaColors.success.withAlpha(0x66),
        CbtPaletteState.markedForReview =>
          EklavyaColors.primaryVariant.withAlpha(0x77),
      };

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(ctgControllerProvider);
    final controller = ref.read(ctgControllerProvider.notifier);
    final test = state.test;

    if (test == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Custom Test')),
        body: ErrorState(
          title: 'Test payload unavailable',
          message: widget.testId != null
              ? 'Restoring your saved test…'
              : 'Generate a custom test first, or restore an in-progress session.',
          onRetry: () {
            if (widget.testId != null) {
              controller.restoreTestFromLocal(widget.testId!);
            }
          },
        ),
      );
    }

    final idx = state.currentIndex;
    final q = test.questions[idx];
    final isLast = idx == test.questions.length - 1;
    final answer = state.answers[q.id] ?? '';

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text('Q${idx + 1} / ${test.questions.length}'),
        backgroundColor: Colors.transparent,
        elevation: 0,
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: EklavyaSpacing.space3),
            child: Center(
              child: StatusPill(
                label: _clock(state.secondsLeft),
                type: state.secondsLeft < 300
                    ? StatusPillType.error
                    : StatusPillType.info,
              ),
            ),
          ),
        ],
      ),
      body: GlassBackground(
        child: SafeArea(
          child: Column(
            children: [
              if (state.restoredFromLocal)
                Padding(
                  padding: const EdgeInsets.symmetric(
                      horizontal: EklavyaSpacing.space4),
                  child: Text(
                    'Session restored from local storage (offline-safe)',
                    style: EklavyaTypography.caption
                        .copyWith(color: EklavyaColors.warning),
                  ),
                ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.all(EklavyaSpacing.space4),
                  children: [
                    Row(
                      children: [
                        StatusPill(
                          label: q.subject.isEmpty ? q.exam : q.subject,
                          type: StatusPillType.info,
                        ),
                        const SizedBox(width: EklavyaSpacing.space2),
                        Expanded(
                          child: Text(
                            '${q.chapter.isEmpty ? q.shift : q.chapter} • ${q.type} • +4 / ${q.type == 'MCQ' ? '−1' : '0'}',
                            style: EklavyaTypography.caption.copyWith(
                              color: EklavyaColors.textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: EklavyaSpacing.space3),
                    GlassCard(
                      child: LatexRenderer(
                        content: q.statementHtml,
                        style: EklavyaTypography.body
                            .copyWith(color: EklavyaColors.textPrimary),
                      ),
                    ),
                    const SizedBox(height: EklavyaSpacing.space3),
                    if (q.type == 'MCQ')
                      ...q.options.map(
                        (opt) => Padding(
                          padding: const EdgeInsets.only(
                              bottom: EklavyaSpacing.space2),
                          child: GestureDetector(
                            onTap: () =>
                                controller.answerCurrentQuestion(opt.key),
                            child: GlassCard(
                              padding:
                                  const EdgeInsets.all(EklavyaSpacing.space3),
                              borderColor: answer == opt.key
                                  ? EklavyaColors.primary
                                  : EklavyaColors.glassBorder,
                              child: Row(
                                children: [
                                  Text(
                                    '${opt.key}. ',
                                    style: EklavyaTypography.body.copyWith(
                                      color: EklavyaColors.textPrimary,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  Expanded(
                                    child: LatexRenderer(
                                      content: opt.html,
                                      style: EklavyaTypography.bodySmall
                                          .copyWith(
                                              color:
                                                  EklavyaColors.textPrimary),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      )
                    else
                      TextField(
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true, signed: true),
                        decoration: const InputDecoration(
                          hintText: 'Numerical answer',
                          border: OutlineInputBorder(),
                        ),
                        onChanged: controller.answerCurrentQuestion,
                      ),
                    const SizedBox(height: EklavyaSpacing.space4),

                    // NTA action row
                    Row(
                      children: [
                        Expanded(
                          child: GlassButton(
                            text: 'Clear',
                            variant: GlassButtonVariant.ghost,
                            onPressed: controller.clearResponse,
                          ),
                        ),
                        const SizedBox(width: EklavyaSpacing.space2),
                        Expanded(
                          child: GlassButton(
                            text: 'Mark for Review',
                            variant: GlassButtonVariant.secondary,
                            onPressed: controller.markForReviewAndNext,
                          ),
                        ),
                        const SizedBox(width: EklavyaSpacing.space2),
                        Expanded(
                          flex: 2,
                          child: GlassButton(
                            text: isLast ? 'Save' : 'Save & Next',
                            variant: GlassButtonVariant.primary,
                            onPressed: isLast
                                ? controller.saveAndNext
                                : controller.saveAndNext,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              // Palette strip + submit
              Padding(
                padding: const EdgeInsets.all(EklavyaSpacing.space3),
                child: Row(
                  children: [
                    Expanded(
                      child: GlassButton(
                        text: 'Question Palette',
                        variant: GlassButtonVariant.secondary,
                        icon: Icons.grid_view_rounded,
                        onPressed: () => _showPalette(context, controller),
                      ),
                    ),
                    const SizedBox(width: EklavyaSpacing.space2),
                    Expanded(
                      child: GlassButton(
                        text: state.submissionQueuedOffline
                            ? 'Queued Offline'
                            : 'Submit Test',
                        variant: GlassButtonVariant.primary,
                        isLoading: state.isSubmitting,
                        onPressed: state.isSubmitting
                            ? null
                            : () async {
                                final ok = await controller.submitTest();
                                if (context.mounted) {
                                  if (ok) {
                                    context.pushReplacement(
                                      '${AppRoutes.childCustomReport}?testId=${test.testId}',
                                    );
                                  } else if (state.submissionQueuedOffline) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text(
                                          'You appear offline — your submission is queued and will retry automatically.',
                                        ),
                                      ),
                                    );
                                  }
                                }
                              },
                      ),
                    ),
                  ],
                ),
              ),
              if (state.submitError != null && !state.submissionQueuedOffline)
                Padding(
                  padding: const EdgeInsets.only(
                      bottom: EklavyaSpacing.space2),
                  child: Text(
                    state.submitError!,
                    style: EklavyaTypography.caption
                        .copyWith(color: EklavyaColors.error),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _showPalette(BuildContext context, CtgController controller) {
    showGlassBottomSheet(
      context: context,
      title: 'Question Palette',
      child: Consumer(
        builder: (context, ref, _) {
          final state = ref.watch(ctgControllerProvider);
          final test = state.test;
          if (test == null) return const SizedBox.shrink();
          return Padding(
            padding: const EdgeInsets.all(EklavyaSpacing.space4),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Wrap(
                  spacing: EklavyaSpacing.space2,
                  runSpacing: EklavyaSpacing.space2,
                  children: [
                    for (var i = 0; i < test.questions.length; i++)
                      GestureDetector(
                        onTap: () {
                          controller.goToQuestion(i);
                          Navigator.of(context).pop();
                        },
                        child: Container(
                          width: 40,
                          height: 40,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: _paletteColor(
                                controller.paletteStateOf(test.questions[i].id)),
                            borderRadius: BorderRadius.circular(8),
                            border: i == state.currentIndex
                                ? Border.all(
                                    color: EklavyaColors.primaryVariant,
                                    width: 2)
                                : Border.all(
                                    color: EklavyaColors.glassBorder),
                          ),
                          child: Text(
                            '${i + 1}',
                            style: EklavyaTypography.bodySmall.copyWith(
                              color: EklavyaColors.textPrimary,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: EklavyaSpacing.space3),
                Row(
                  children: [
                    _legend(EklavyaColors.success.withAlpha(0x66), 'Answered'),
                    _legend(EklavyaColors.error.withAlpha(0x55), 'Not answered'),
                    _legend(EklavyaColors.primaryVariant.withAlpha(0x77),
                        'Marked'),
                    _legend(EklavyaColors.glassSurface, 'Not visited'),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _legend(Color color, String label) => Expanded(
        child: Row(
          children: [
            Container(width: 12, height: 12, color: color),
            const SizedBox(width: 4),
            Expanded(
              child: Text(
                label,
                style: EklavyaTypography.caption
                    .copyWith(color: EklavyaColors.textSecondary),
              ),
            ),
          ],
        ),
      );
}
