import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/design_system/components/error_state.dart';
import '../../../../core/design_system/components/glass_card.dart';
import '../../../../core/design_system/components/latex_renderer.dart';
import '../../../../core/design_system/tokens/colors.dart';
import '../../../../core/design_system/tokens/spacing.dart';
import '../../../../core/design_system/tokens/typography.dart';
import '../controllers/mentor_controller.dart';
import '../providers/mentor_providers.dart';

/// Opens the server-graded Mastery Gate Quiz in a modal bottom sheet (`Task 9.3`),
/// sharing [MasteryQuizPanel] with the Mentor Quiz tab and reacting live via
/// [mentorControllerProvider].
Future<void> showMasteryQuizSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: EklavyaColors.glassFallbackSolid,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetContext) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.78,
      minChildSize: 0.5,
      maxChildSize: 0.94,
      builder: (_, scrollController) => Consumer(
        builder: (context, ref, _) => MasteryQuizPanel(
          state: ref.watch(mentorControllerProvider),
          controller: ref.read(mentorControllerProvider.notifier),
          scrollController: scrollController,
        ),
      ),
    ),
  );
}

/// Shared server-graded Mastery Quiz body used by both `_QuizTab` and
/// [showMasteryQuizSheet] (`GAP-016` compliant — zero self-report sliders).
class MasteryQuizPanel extends StatelessWidget {
  const MasteryQuizPanel({
    super.key,
    required this.state,
    required this.controller,
    this.scrollController,
  });

  final MentorState state;
  final MentorController controller;
  final ScrollController? scrollController;

  @override
  Widget build(BuildContext context) {
    final topic = state.selectedTopic;
    final result = state.quizResult;
    return ListView(
      controller: scrollController,
      padding: const EdgeInsets.all(EklavyaSpacing.space4),
      children: [
        Text(
          'Mastery Gate Quiz',
          style: EklavyaTypography.h2.copyWith(
            color: EklavyaColors.textPrimary,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: EklavyaSpacing.space2),
        Text(
          'Answer 5 real questions on "${topic?.name ?? 'the selected topic'}". The server grades your answers and derives the score — passing twice (≥70%) transitions the node to MASTERED; three failures lock a Concept Wall.',
          style: EklavyaTypography.bodySmall
              .copyWith(color: EklavyaColors.textSecondary),
        ),
        const SizedBox(height: EklavyaSpacing.space4),
        if (state.quizPhase == MasteryQuizPhase.running) ...[
          for (final q in state.quizQuestions) ...[
            GlassCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    q.type,
                    style: EklavyaTypography.caption
                        .copyWith(color: EklavyaColors.primaryVariant),
                  ),
                  const SizedBox(height: EklavyaSpacing.space1),
                  LatexRenderer(
                    content: q.statementHtml,
                    style: EklavyaTypography.body,
                  ),
                  const SizedBox(height: EklavyaSpacing.space2),
                  for (final opt in q.options)
                    RadioGroup<String>(
                      groupValue: state.quizAnswers[q.questionId],
                      onChanged: (v) =>
                          controller.selectQuizAnswer(q.questionId, v),
                      child: RadioListTile<String>(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        value: opt['key']?.toString() ?? '',
                        title: Text(
                          '${opt['key']}. ${stripSimpleHtml((opt['html'] ?? '').toString())}',
                          style: EklavyaTypography.bodySmall,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: EklavyaSpacing.space2),
          ],
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed:
                  state.quizSubmitting ? null : controller.submitQuizAnswers,
              icon: const Icon(Icons.fact_check_outlined),
              label: Text(
                state.quizSubmitting
                    ? 'Grading on the server…'
                    : 'Submit answers for grading',
              ),
            ),
          ),
          const SizedBox(height: EklavyaSpacing.space3),
        ] else if (state.quizPhase == MasteryQuizPhase.graded &&
            state.quizGraded != null) ...[
          GlassCard(
            child: Column(
              children: [
                Text(
                  'Server-graded score: ${state.quizGraded!.scorePct}%',
                  style: EklavyaTypography.h2.copyWith(
                    color: state.quizGraded!.passed
                        ? EklavyaColors.success
                        : EklavyaColors.warning,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  '${state.quizGraded!.correct}/${state.quizGraded!.totalQuestions} correct — state: ${state.quizGraded!.state}',
                  style: EklavyaTypography.bodySmall
                      .copyWith(color: EklavyaColors.textSecondary),
                ),
              ],
            ),
          ),
          const SizedBox(height: EklavyaSpacing.space3),
        ] else ...[
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: (topic == null || state.quizSubmitting)
                  ? null
                  : controller.startQuiz,
              icon: const Icon(Icons.quiz_outlined),
              label: const Text('Start 5-question mastery quiz'),
            ),
          ),
          const SizedBox(height: EklavyaSpacing.space3),
        ],
        if (state.quizError != null)
          Padding(
            padding: const EdgeInsets.only(bottom: EklavyaSpacing.space2),
            child: ErrorState(
              title: 'Quiz attempt failed',
              message: state.quizError!,
              onRetry: state.quizPhase == MasteryQuizPhase.running
                  ? controller.submitQuizAnswers
                  : controller.startQuiz,
            ),
          ),
        if (result != null) ...[
          const SizedBox(height: EklavyaSpacing.space4),
          GlassCard(
            borderColor: result.conceptWallLocked
                ? EklavyaColors.warning
                : result.passed
                    ? EklavyaColors.success
                    : EklavyaColors.glassBorder,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      result.conceptWallLocked
                          ? Icons.lock_rounded
                          : result.passed
                              ? Icons.emoji_events_rounded
                              : Icons.refresh_rounded,
                      color: result.conceptWallLocked
                          ? EklavyaColors.warning
                          : result.passed
                              ? EklavyaColors.success
                              : EklavyaColors.textSecondary,
                    ),
                    const SizedBox(width: EklavyaSpacing.space2),
                    Expanded(
                      child: Text(
                        'State: ${result.state} — ${result.passed ? 'quiz passed' : 'quiz failed'}',
                        style: EklavyaTypography.h2.copyWith(
                          color: EklavyaColors.textPrimary,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: EklavyaSpacing.space2),
                Text(
                  'Consecutive passes: ${result.consecutivePasses} • failures: ${result.consecutiveFailures}'
                  '${result.conceptWallLocked ? ' • Concept Wall LOCKED' : ''}'
                  '${result.events.isNotEmpty ? ' • Events: ${result.events.join(', ')}' : ''}',
                  style: EklavyaTypography.bodySmall
                      .copyWith(color: EklavyaColors.textSecondary),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
