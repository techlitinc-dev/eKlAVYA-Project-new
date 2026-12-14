import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/design_system/components/empty_state.dart';
import '../../../../core/design_system/components/error_state.dart';
import '../../../../core/design_system/components/glass_bottom_sheet.dart';
import '../../../../core/design_system/components/glass_button.dart';
import '../../../../core/design_system/components/glass_card.dart';
import '../../../../core/design_system/components/glass_chip.dart';
import '../../../../core/design_system/components/latex_renderer.dart';
import '../../../../core/design_system/components/skeleton_loader.dart';
import '../../../../core/design_system/components/status_pill.dart';
import '../../../../core/design_system/glass_background.dart';
import '../../../../core/design_system/tokens/colors.dart';
import '../../../../core/design_system/tokens/spacing.dart';
import '../../../../core/design_system/tokens/typography.dart';
import '../../data/dtos/pyq_dtos.dart';
import '../controllers/pyq_controller.dart';
import '../providers/pyq_providers.dart';

/// Chapter-wise PYQ bank with an integrated practice workspace (Phase 12 / J4).
class PyqBankPage extends ConsumerWidget {
  const PyqBankPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(pyqControllerProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('PYQ Question Bank'),
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: state.showWorkspace
            ? IconButton(
                icon: const Icon(Icons.arrow_back_rounded),
                onPressed:
                    ref.read(pyqControllerProvider.notifier).closeWorkspace,
              )
            : null,
      ),
      body: GlassBackground(
        child: SafeArea(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            child: state.showWorkspace
                ? const _PracticeWorkspace()
                : const _QuestionList(),
          ),
        ),
      ),
    );
  }
}

// ─── Filter bar + question list ─────────────────────────────────────────────

class _QuestionList extends ConsumerWidget {
  const _QuestionList();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(pyqControllerProvider);
    final controller = ref.read(pyqControllerProvider.notifier);

    return ListView(
      padding: const EdgeInsets.all(EklavyaSpacing.space4),
      children: [
        // Static filters
        _FilterRow(
          label: 'Exam',
          options: [
            for (final f in kExamFilters)
              GlassChip(
                label: f.label,
                isSelected: state.examFilter == f.value,
                onSelected: (_) async {
                  controller.setExamFilter(f.value);
                  await controller.loadQuestions();
                },
              ),
          ],
        ),
        _FilterRow(
          label: 'Subject',
          options: [
            for (final f in kSubjectFilters)
              GlassChip(
                label: f.label,
                isSelected: state.subjectFilter == f.value,
                onSelected: (_) async {
                  controller.setSubjectFilter(f.value);
                  await controller.loadQuestions();
                },
              ),
          ],
        ),
        _FilterRow(
          label: 'Type',
          options: [
            for (final f in kTypeFilters)
              GlassChip(
                label: f.label,
                isSelected: state.typeFilter == f.value,
                onSelected: (_) async {
                  controller.setTypeFilter(f.value);
                  await controller.loadQuestions();
                },
              ),
            ...[
              for (final f in kZoneFilters)
                GlassChip(
                  label: f.label,
                  isSelected: state.zoneFilter == f.value,
                  onSelected: (_) async {
                    controller.setZoneFilter(f.value);
                    await controller.loadQuestions();
                  },
                ),
            ],
          ],
        ),
        // Dynamic chapter + year chips derived from the loaded list
        if (state.chapterOptions.isNotEmpty)
          _FilterRow(
            label: 'Chapter',
            options: [
              for (final c in state.chapterOptions.take(12))
                GlassChip(
                  label: c.label,
                  isSelected: state.chapterFilter == c.id,
                  onSelected: (_) async {
                    controller.setChapterFilter(c.id);
                    await controller.loadQuestions();
                  },
                ),
            ],
          ),
        if (state.yearOptions.isNotEmpty)
          _FilterRow(
            label: 'Year',
            options: [
              for (final y in state.yearOptions.take(10))
                GlassChip(
                  label: '$y',
                  isSelected: state.yearFilter == '$y',
                  onSelected: (_) async {
                    controller.setYearFilter('$y');
                    await controller.loadQuestions();
                  },
                ),
            ],
          ),
        const SizedBox(height: EklavyaSpacing.space3),

        if (state.isLoadingList)
          const Padding(
            padding: EdgeInsets.all(EklavyaSpacing.space4),
            child: Column(
              children: [
                SkeletonLoader(height: 84, width: double.infinity),
                SizedBox(height: EklavyaSpacing.space2),
                SkeletonLoader(height: 84, width: double.infinity),
              ],
            ),
          )
        else if (state.listError != null)
          ErrorState(
            title: 'Unable to Load Questions',
            message: state.listError!,
            onRetry: controller.loadQuestions,
          )
        else if (state.questions.isEmpty)
          const EmptyState(
            title: 'No Questions Match',
            message: 'Try widening the filters — exam, subject, or year.',
          )
        else ...[
          Text(
            '${state.totalCount} questions',
            style: EklavyaTypography.caption
                .copyWith(color: EklavyaColors.textSecondary),
          ),
          const SizedBox(height: EklavyaSpacing.space2),
          for (final q in state.questions) _QuestionTile(question: q),
        ],
      ],
    );
  }
}

class _FilterRow extends StatelessWidget {
  const _FilterRow({required this.label, required this.options});

  final String label;
  final List<Widget> options;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: EklavyaSpacing.space2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 64,
            child: Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                label,
                style: EklavyaTypography.caption
                    .copyWith(color: EklavyaColors.textSecondary),
              ),
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: [
                for (final o in options) ...[
                  o,
                  const SizedBox(width: EklavyaSpacing.space1),
                ],
              ]),
            ),
          ),
        ],
      ),
    );
  }
}

class _QuestionTile extends ConsumerWidget {
  const _QuestionTile({required this.question});

  final PyqQuestionDto question;

  StatusPillType? _attemptPill(String status) => switch (status) {
        'incorrect' => StatusPillType.error,
        'correct' => StatusPillType.success,
        _ => null,
      };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.read(pyqControllerProvider.notifier);
    final attemptPill = _attemptPill(question.userAttempt.status);

    return Padding(
      padding: const EdgeInsets.only(bottom: EklavyaSpacing.space2),
      child: GestureDetector(
        onTap: () => controller.openQuestion(question.id),
        child: GlassCard(
          padding: const EdgeInsets.all(EklavyaSpacing.space3),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    '${question.exam} ${question.year} • ${question.subject}',
                    style: EklavyaTypography.caption.copyWith(
                      color: EklavyaColors.primaryVariant,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const Spacer(),
                  if (attemptPill != null)
                    Padding(
                      padding:
                          const EdgeInsets.only(right: EklavyaSpacing.space1),
                      child: StatusPill(
                        label: question.userAttempt.status.toUpperCase(),
                        type: attemptPill,
                      ),
                    ),
                  StatusPill(
                    label: '${question.type} • ${question.difficulty}',
                    type: StatusPillType.neutral,
                  ),
                ],
              ),
              const SizedBox(height: EklavyaSpacing.space1),
              Text(
                question.chapter,
                style: EklavyaTypography.bodySmall.copyWith(
                  color: EklavyaColors.textPrimary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: EklavyaSpacing.space1),
              LatexRenderer(
                content: question.statementHtml,
                style: EklavyaTypography.bodySmall
                    .copyWith(color: EklavyaColors.textSecondary),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Practice workspace (MCQ + NAT keypad) ──────────────────────────────────

class _PracticeWorkspace extends ConsumerWidget {
  const _PracticeWorkspace();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(pyqControllerProvider);
    final controller = ref.read(pyqControllerProvider.notifier);
    final question = state.selectedQuestion;

    if (question == null) {
      return const EmptyState(
        title: 'No Question Selected',
        message: 'Pick a question from the list to start solving.',
      );
    }

    final result = state.attemptResult;
    final isMcq = question.type == 'MCQ';

    return ListView(
      padding: const EdgeInsets.all(EklavyaSpacing.space4),
      children: [
        Row(
          children: [
            StatusPill(
              label: '${question.exam} ${question.year}',
              type: StatusPillType.info,
            ),
            const SizedBox(width: EklavyaSpacing.space2),
            Expanded(
              child: Text(
                '${question.subject} → ${question.chapter}',
                style: EklavyaTypography.bodySmall
                    .copyWith(color: EklavyaColors.textSecondary),
              ),
            ),
            IconButton(
              icon: const Icon(Icons.bookmark_border_rounded,
                  color: EklavyaColors.warning),
              tooltip: 'Bookmark to Smart Notebook',
              onPressed: () async {
                await controller.bookmarkSelected();
                if (context.mounted) {
                  final msg = ref.read(pyqControllerProvider).bookmarkMessage;
                  if (msg != null) {
                    ScaffoldMessenger.of(context)
                        .showSnackBar(SnackBar(content: Text(msg)));
                    controller.clearBookmarkMessage();
                  }
                }
              },
            ),
          ],
        ),
        Text(
          'Topic: ${question.topic} (NCERT: ${question.ncertPages.isEmpty ? 'Std' : question.ncertPages})',
          style: EklavyaTypography.caption
              .copyWith(color: EklavyaColors.textSecondary),
        ),
        const SizedBox(height: EklavyaSpacing.space3),

        GlassCard(
          child: LatexRenderer(
            content: question.statementHtml,
            style: EklavyaTypography.body
                .copyWith(color: EklavyaColors.textPrimary),
          ),
        ),
        const SizedBox(height: EklavyaSpacing.space3),

        if (isMcq)
          ...question.options.map(
            (opt) => Padding(
              padding: const EdgeInsets.only(bottom: EklavyaSpacing.space2),
              child: GestureDetector(
                onTap: result == null
                    ? () => controller.onAnswerChanged(opt.key)
                    : null,
                child: GlassCard(
                  padding: const EdgeInsets.all(EklavyaSpacing.space3),
                  borderColor: state.userAnswer == opt.key
                      ? EklavyaColors.primary
                      : EklavyaColors.glassBorder,
                  child: Row(
                    children: [
                      Container(
                        width: 28,
                        height: 28,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: EklavyaColors.glassSurfaceStrong,
                          borderRadius: BorderRadius.circular(8),
                          border:
                              Border.all(color: EklavyaColors.glassBorder),
                        ),
                        child: Text(
                          opt.key,
                          style: EklavyaTypography.bodySmall.copyWith(
                            color: EklavyaColors.textPrimary,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      const SizedBox(width: EklavyaSpacing.space3),
                      Expanded(
                        child: LatexRenderer(
                          content: opt.html,
                          style: EklavyaTypography.bodySmall
                              .copyWith(color: EklavyaColors.textPrimary),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          )
        else ...[
          GlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Numerical Answer (NAT)',
                  style: EklavyaTypography.bodySmall.copyWith(
                    color: EklavyaColors.warning,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: EklavyaSpacing.space2),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: EklavyaSpacing.space3,
                    vertical: EklavyaSpacing.space3,
                  ),
                  decoration: BoxDecoration(
                    color: EklavyaColors.glassSurface,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: EklavyaColors.glassBorder),
                  ),
                  child: Text(
                    state.userAnswer.isEmpty ? 'Use the keypad below' : state.userAnswer,
                    style: EklavyaTypography.body.copyWith(
                      color: state.userAnswer.isEmpty
                          ? EklavyaColors.textSecondary
                          : EklavyaColors.textPrimary,
                      fontFamily: 'monospace',
                    ),
                  ),
                ),
                const SizedBox(height: EklavyaSpacing.space2),
                _NumericKeypad(
                  onDigit: controller.keyDigit,
                  onBackspace: controller.keyBackspace,
                  onClear: controller.clearAnswer,
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: EklavyaSpacing.space3),

        if (state.attemptError != null)
          Padding(
            padding: const EdgeInsets.only(bottom: EklavyaSpacing.space2),
            child: Text(
              state.attemptError!,
              style:
                  EklavyaTypography.bodySmall.copyWith(color: EklavyaColors.error),
            ),
          ),

        if (result == null)
          GlassButton(
            text: state.isSubmitting ? 'Verifying…' : 'Submit Answer',
            variant: GlassButtonVariant.primary,
            fullWidth: true,
            isLoading: state.isSubmitting,
            onPressed:
                state.userAnswer.trim().isEmpty || state.isSubmitting
                    ? null
                    : controller.submitAnswer,
          )
        else ...[
          GlassCard(
            borderColor:
                result.isCorrect ? EklavyaColors.success : EklavyaColors.error,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      result.isCorrect
                          ? Icons.check_circle_rounded
                          : Icons.cancel_rounded,
                      color: result.isCorrect
                          ? EklavyaColors.success
                          : EklavyaColors.error,
                    ),
                    const SizedBox(width: EklavyaSpacing.space2),
                    Expanded(
                      child: Text(
                        result.isCorrect
                            ? 'Correct! +${result.marksAwarded} marks • +${result.userPointsEarned} pts'
                            : 'Incorrect — ${result.marksAwarded} marks • correct key: ${result.correctOption ?? result.correctNumericalAnswer}',
                        style: EklavyaTypography.body.copyWith(
                          color: EklavyaColors.textPrimary,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
                if (result.loggedToErrorNotebook)
                  Padding(
                    padding:
                        const EdgeInsets.only(top: EklavyaSpacing.space2),
                    child: StatusPill(
                      label: 'Logged to Error Notebook (${result.errorId})',
                      type: StatusPillType.warning,
                    ),
                  ),
                const SizedBox(height: EklavyaSpacing.space2),
                LatexRenderer(
                  content: result.solutionHtml,
                  style: EklavyaTypography.bodySmall
                      .copyWith(color: EklavyaColors.textPrimary),
                ),
                if (!result.isCorrect) ...[
                  const SizedBox(height: EklavyaSpacing.space2),
                  GlassButton(
                    text: state.isGeneratingSimilar
                        ? 'Generating…'
                        : 'Practice 3 Similar Questions',
                    variant: GlassButtonVariant.secondary,
                    icon: Icons.auto_awesome_rounded,
                    isLoading: state.isGeneratingSimilar,
                    onPressed: state.isGeneratingSimilar
                        ? null
                        : () async {
                            await controller.generateSimilar();
                            if (context.mounted) {
                              showSimilarQuestionsSheet(context);
                            }
                          },
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// NTA virtual numeric keypad for NAT questions (task.md 12.6).
class _NumericKeypad extends StatelessWidget {
  const _NumericKeypad({
    required this.onDigit,
    required this.onBackspace,
    required this.onClear,
  });

  final ValueChanged<String> onDigit;
  final VoidCallback onBackspace;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    Widget key(String label, VoidCallback onTap, {bool danger = false}) =>
        Expanded(
          child: Padding(
            padding: const EdgeInsets.all(2),
            child: Material(
              color: danger
                  ? EklavyaColors.error.withAlpha(0x33)
                  : EklavyaColors.glassSurfaceStrong,
              borderRadius: BorderRadius.circular(8),
              child: InkWell(
                onTap: onTap,
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  height: 44,
                  alignment: Alignment.center,
                  child: Text(
                    label,
                    style: EklavyaTypography.body.copyWith(
                      color: danger
                          ? EklavyaColors.error
                          : EklavyaColors.textPrimary,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );

    return Column(
      children: [
        Row(children: [
          key('7', () => onDigit('7')),
          key('8', () => onDigit('8')),
          key('9', () => onDigit('9')),
        ]),
        Row(children: [
          key('4', () => onDigit('4')),
          key('5', () => onDigit('5')),
          key('6', () => onDigit('6')),
        ]),
        Row(children: [
          key('1', () => onDigit('1')),
          key('2', () => onDigit('2')),
          key('3', () => onDigit('3')),
        ]),
        Row(children: [
          key('.', () => onDigit('.')),
          key('0', () => onDigit('0')),
          key('−', () => onDigit('-')),
        ]),
        Row(children: [
          key('⌫', onBackspace),
          key('C', onClear, danger: true),
          const Expanded(child: SizedBox()),
        ]),
      ],
    );
  }
}

/// Bottom sheet with the 3 AI-generated twin questions.
void showSimilarQuestionsSheet(BuildContext context) {
  showGlassBottomSheet(
    context: context,
    title: '3 Similar Practice Questions',
    child: Consumer(
      builder: (context, ref, _) {
        final state = ref.watch(pyqControllerProvider);
        if (state.similarError != null) {
          return Padding(
            padding: const EdgeInsets.all(EklavyaSpacing.space4),
            child: ErrorState(
              title: 'Generation failed',
              message: state.similarError!,
              onRetry: () =>
                  ref.read(pyqControllerProvider.notifier).generateSimilar(),
            ),
          );
        }
        if (state.similarQuestions.isEmpty) {
          return const Padding(
            padding: EdgeInsets.all(EklavyaSpacing.space4),
            child: Text('No similar questions were generated.'),
          );
        }
        return Padding(
          padding: const EdgeInsets.all(EklavyaSpacing.space4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < state.similarQuestions.length; i++)
                Padding(
                  padding:
                      const EdgeInsets.only(bottom: EklavyaSpacing.space2),
                  child: GlassCard(
                    padding: const EdgeInsets.all(EklavyaSpacing.space3),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Twin Q${i + 1}',
                          style: EklavyaTypography.bodySmall.copyWith(
                            color: EklavyaColors.primaryVariant,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        LatexRenderer(
                          content: state.similarQuestions[i].questionText,
                          style: EklavyaTypography.bodySmall
                              .copyWith(color: EklavyaColors.textPrimary),
                        ),
                        const SizedBox(height: EklavyaSpacing.space1),
                        Text(
                          'Answer: ${state.similarQuestions[i].correctOption}',
                          style: EklavyaTypography.caption
                              .copyWith(color: EklavyaColors.success),
                        ),
                        LatexRenderer(
                          content: state.similarQuestions[i].explanation,
                          style: EklavyaTypography.caption
                              .copyWith(color: EklavyaColors.textSecondary),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    ),
  );
}
