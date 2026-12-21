import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/design_system/components/ai_fallback_badge.dart';
import '../../../../core/design_system/components/error_state.dart';
import '../../../../core/design_system/components/glass_button.dart';
import '../../../../core/design_system/components/glass_card.dart';
import '../../../../core/design_system/components/latex_renderer.dart';
import '../../../../core/design_system/tokens/colors.dart';
import '../../../../core/design_system/tokens/spacing.dart';
import '../../../../core/design_system/tokens/typography.dart';
import '../controllers/doubt_solver_controller.dart';
import '../providers/ai_hub_providers.dart';

/// Opens the SSE streaming Doubt Solver sheet (`Task 9.4`), triggered from
/// the Hermes mentor input attachment icon, Snap & Solve OCR, or PYQ solutions.
Future<void> showDoubtSolverSheet(
  BuildContext context, {
  String initialQuery = '',
  String subject = 'Physics',
  String language = 'en',
  bool autoStart = false,
  ValueChanged<String>? onAskFollowUpInChat,
  ValueChanged<String>? onSimilarQuestions,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: EklavyaColors.glassFallbackSolid,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetContext) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.82,
      minChildSize: 0.52,
      maxChildSize: 0.95,
      builder: (_, scrollController) => DoubtSolverSheet(
        initialQuery: initialQuery,
        initialSubject: subject,
        initialLanguage: language,
        autoStart: autoStart,
        scrollController: scrollController,
        onAskFollowUpInChat: (prompt) {
          Navigator.of(sheetContext).pop();
          onAskFollowUpInChat?.call(prompt);
        },
        onSimilarQuestions: (q) {
          Navigator.of(sheetContext).pop();
          onSimilarQuestions?.call(q);
        },
      ),
    ),
  );
}

/// Stage-aware SSE streaming Doubt Solver modal content (`Task 9.4`).
class DoubtSolverSheet extends ConsumerStatefulWidget {
  const DoubtSolverSheet({
    super.key,
    this.initialQuery = '',
    this.initialSubject = 'Physics',
    this.initialLanguage = 'en',
    this.autoStart = false,
    this.scrollController,
    this.onAskFollowUpInChat,
    this.onSimilarQuestions,
  });

  final String initialQuery;
  final String initialSubject;
  final String initialLanguage;
  final bool autoStart;
  final ScrollController? scrollController;
  final ValueChanged<String>? onAskFollowUpInChat;
  final ValueChanged<String>? onSimilarQuestions;

  @override
  ConsumerState<DoubtSolverSheet> createState() => _DoubtSolverSheetState();
}

class _DoubtSolverSheetState extends ConsumerState<DoubtSolverSheet> {
  late final TextEditingController _queryController;

  @override
  void initState() {
    super.initState();
    _queryController = TextEditingController(text: widget.initialQuery);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final ctrl = ref.read(doubtSolverControllerProvider.notifier);
      ctrl.setSubject(widget.initialSubject);
      ctrl.setLanguage(widget.initialLanguage);
      if (widget.initialQuery.trim().isNotEmpty) {
        ctrl.setQuery(widget.initialQuery.trim());
        if (widget.autoStart) {
          ctrl.start(
            query: widget.initialQuery.trim(),
            subject: widget.initialSubject,
            language: widget.initialLanguage,
          );
        }
      }
    });
  }

  @override
  void dispose() {
    _queryController.dispose();
    super.dispose();
  }

  String _stageLabel(String key) => switch (key) {
        'analyzing' => 'Analyzing',
        'reasoning' => 'Reasoning',
        'solution' => 'Solution',
        _ => key,
      };

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(doubtSolverControllerProvider);
    final controller = ref.read(doubtSolverControllerProvider.notifier);

    return SafeArea(
      child: ListView(
        controller: widget.scrollController,
        padding: const EdgeInsets.fromLTRB(
          EklavyaSpacing.s5,
          EklavyaSpacing.s4,
          EklavyaSpacing.s5,
          EklavyaSpacing.s6,
        ),
        children: [
          Row(
            children: [
              const Icon(
                Icons.auto_fix_high_rounded,
                color: EklavyaColors.primaryStrong,
              ),
              const SizedBox(width: EklavyaSpacing.s2),
              Expanded(
                child: Text(
                  'SSE Doubt Solver',
                  style: EklavyaTypography.h2.copyWith(
                    color: EklavyaColors.textPrimary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (state.isMockFallback) const AiFallbackBadge(),
            ],
          ),
          const SizedBox(height: EklavyaSpacing.s3),
          TextField(
            key: const Key('doubt_solver_query_input'),
            controller: _queryController,
            maxLines: 3,
            onChanged: controller.setQuery,
            decoration: const InputDecoration(
              hintText: 'Enter or paste your JEE / NEET doubt or OCR result…',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: EklavyaSpacing.s2),
          Wrap(
            spacing: EklavyaSpacing.s2,
            runSpacing: EklavyaSpacing.s1,
            children: [
              ChoiceChip(
                label: const Text('Step-by-step'),
                selected: state.mode == 'step_by_step',
                onSelected: state.isStreaming
                    ? null
                    : (_) => controller.setMode('step_by_step'),
              ),
              ChoiceChip(
                label: const Text('Socratic hint'),
                selected: state.mode == 'socratic_hint',
                onSelected: state.isStreaming
                    ? null
                    : (_) => controller.setMode('socratic_hint'),
              ),
            ],
          ),
          const SizedBox(height: EklavyaSpacing.s3),
          Row(
            children: [
              Expanded(
                child: GlassButton(
                  key: const Key('doubt_solver_action_btn'),
                  text: state.isStreaming ? 'Cancel Stream' : 'Stream Solution',
                  variant: state.isStreaming
                      ? GlassButtonVariant.secondary
                      : GlassButtonVariant.primary,
                  icon: state.isStreaming
                      ? Icons.stop_circle_outlined
                      : Icons.stream_rounded,
                  onPressed: state.isStreaming
                      ? controller.cancel
                      : () => controller.start(query: _queryController.text),
                ),
              ),
            ],
          ),
          const SizedBox(height: EklavyaSpacing.s4),
          // Animated stage label chips (analyzing -> reasoning -> solution)
          Row(
            children: [
              for (var i = 0; i < kDoubtSolverStages.length; i++) ...[
                Expanded(
                  child: _StageStatusChip(
                    label: _stageLabel(kDoubtSolverStages[i]),
                    isCompleted:
                        state.completedStages.contains(kDoubtSolverStages[i]) ||
                            state.stage == DoubtSolverStage.done,
                    isActive: state.stage.name == kDoubtSolverStages[i] &&
                        state.isStreaming,
                  ),
                ),
                if (i < kDoubtSolverStages.length - 1)
                  const SizedBox(width: EklavyaSpacing.s2),
              ],
            ],
          ),
          if (state.error != null) ...[
            const SizedBox(height: EklavyaSpacing.s3),
            ErrorState(
              title: 'Doubt solver unavailable',
              message: state.error!.message,
              onRetry: () => controller.start(query: _queryController.text),
            ),
          ],
          if (state.stageBuffers.isNotEmpty) ...[
            const SizedBox(height: EklavyaSpacing.s4),
            for (final stageKey in kDoubtSolverStages)
              if (state.bufferFor(stageKey).isNotEmpty) ...[
                GlassCard(
                  key: Key('doubt_stage_card_$stageKey'),
                  padding: const EdgeInsets.all(EklavyaSpacing.s3),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _stageLabel(stageKey).toUpperCase(),
                        style: EklavyaTypography.caption.copyWith(
                          color: EklavyaColors.primaryStrong,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: EklavyaSpacing.s1),
                      LatexRenderer(
                        content: state.bufferFor(stageKey),
                        style: EklavyaTypography.body.copyWith(
                          color: EklavyaColors.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: EklavyaSpacing.s2),
              ],
          ],
          if (state.finalAnswer.isNotEmpty && !state.isStreaming) ...[
            const SizedBox(height: EklavyaSpacing.s2),
            Row(
              children: [
                if (widget.onAskFollowUpInChat != null)
                  Expanded(
                    child: GlassButton(
                      key: const Key('doubt_solver_follow_up_btn'),
                      text: 'Ask follow-up in chat',
                      variant: GlassButtonVariant.primary,
                      onPressed: () {
                        final prompt =
                            'Follow-up on "${state.query}":\n${state.finalAnswer}';
                        widget.onAskFollowUpInChat!(prompt);
                      },
                    ),
                  ),
                if (widget.onAskFollowUpInChat != null &&
                    widget.onSimilarQuestions != null)
                  const SizedBox(width: EklavyaSpacing.s2),
                if (widget.onSimilarQuestions != null)
                  Expanded(
                    child: GlassButton(
                      key: const Key('doubt_solver_similar_btn'),
                      text: 'Similar questions',
                      variant: GlassButtonVariant.secondary,
                      onPressed: () => widget.onSimilarQuestions!(state.query),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _StageStatusChip extends StatelessWidget {
  const _StageStatusChip({
    required this.label,
    required this.isCompleted,
    required this.isActive,
  });

  final String label;
  final bool isCompleted;
  final bool isActive;

  @override
  Widget build(BuildContext context) {
    final borderColor = isCompleted
        ? EklavyaColors.success
        : (isActive ? EklavyaColors.primaryStrong : EklavyaColors.glassBorder);
    final textColor = isCompleted
        ? EklavyaColors.emeraldText
        : (isActive ? EklavyaColors.primaryStrong : EklavyaColors.textMuted);

    return GlassCard(
      padding: const EdgeInsets.symmetric(
        horizontal: EklavyaSpacing.s2,
        vertical: EklavyaSpacing.s2,
      ),
      borderColor: borderColor,
      child: Column(
        children: [
          if (isActive)
            const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          else
            Icon(
              isCompleted
                  ? Icons.check_circle_rounded
                  : Icons.radio_button_unchecked_rounded,
              size: 16,
              color: textColor,
            ),
          const SizedBox(height: EklavyaSpacing.s1),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: EklavyaTypography.caption.copyWith(
              color: textColor,
              fontWeight:
                  (isActive || isCompleted) ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}
