import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/design_system/components/ai_fallback_badge.dart';
import '../../../../core/design_system/components/empty_state.dart';
import '../../../../core/design_system/components/error_state.dart';
import '../../../../core/design_system/components/glass_bottom_sheet.dart';
import '../../../../core/design_system/components/glass_button.dart';
import '../../../../core/design_system/components/glass_card.dart';
import '../../../../core/design_system/components/glass_chip.dart';
import '../../../../core/design_system/components/glass_dialog.dart';
import '../../../../core/design_system/components/latex_renderer.dart';
import '../../../../core/design_system/components/status_pill.dart';
import '../../../../core/design_system/tokens/colors.dart';
import '../../../../core/design_system/tokens/spacing.dart';
import '../../../../core/design_system/tokens/typography.dart';
import '../../../ai_hub/presentation/widgets/doubt_solver_sheet.dart';
import '../../domain/models/pyq_models.dart';
import '../providers/pyq_providers.dart';

/// In-page MCQ + NAT Practice Workspace (`Task 10.4`).
class PracticeWorkspace extends ConsumerStatefulWidget {
  const PracticeWorkspace({super.key});

  @override
  ConsumerState<PracticeWorkspace> createState() => _PracticeWorkspaceState();
}

class _PracticeWorkspaceState extends ConsumerState<PracticeWorkspace> {
  final TextEditingController _natController = TextEditingController();
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) {
        ref.read(pyqControllerProvider.notifier).tickSecond();
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _natController.dispose();
    super.dispose();
  }

  String _formatElapsed(int seconds) {
    final m = (seconds ~/ 60).toString().padLeft(2, '0');
    final s = (seconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(pyqControllerProvider);
    final controller = ref.read(pyqControllerProvider.notifier);
    final question = state.selectedQuestion;

    if (question == null) {
      return const EmptyState(
        title: 'No Question Selected',
        message: 'Pick a question from the list to start solving.',
      );
    }

    if (_natController.text != state.userAnswer && question.type != 'MCQ') {
      _natController.value = TextEditingValue(
        text: state.userAnswer,
        selection: TextSelection.collapsed(offset: state.userAnswer.length),
      );
    }

    final result = state.attemptResult;
    final isMcq = question.type == 'MCQ';
    final marksLabel = result != null
        ? (result.marksAwarded >= 0
            ? '+${result.marksAwarded}'
            : '${result.marksAwarded}')
        : '';

    return SingleChildScrollView(
      padding: const EdgeInsets.all(EklavyaSpacing.space4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
        // Top header: exam/year + timer chip + bookmark & report actions
        Row(
          children: [
            StatusPill(
              label: '${question.exam} ${question.year}',
              type: StatusPillType.info,
            ),
            const SizedBox(width: EklavyaSpacing.space2),
            StatusPill(
              key: const Key('practice_timer_chip'),
              label: _formatElapsed(state.elapsedSeconds),
              type: StatusPillType.neutral,
            ),
            const Spacer(),
            IconButton(
              key: const Key('practice_bookmark_btn'),
              icon: const Icon(
                Icons.bookmark_border_rounded,
                color: EklavyaColors.warning,
              ),
              tooltip: 'Bookmark to Smart Notebook',
              onPressed: () => showPyqBookmarkSheet(context, ref: ref),
            ),
            IconButton(
              key: const Key('practice_report_btn'),
              icon: const Icon(
                Icons.flag_outlined,
                color: EklavyaColors.textSecondary,
              ),
              tooltip: 'Report issue',
              onPressed: () => showPyqReportDialog(context, ref: ref),
            ),
          ],
        ),
        const SizedBox(height: EklavyaSpacing.space1),
        Text(
          '${question.subject} → ${question.chapter}',
          style: EklavyaTypography.bodySmall
              .copyWith(color: EklavyaColors.textSecondary),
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
                key: Key('practice_mcq_option_${opt.key}'),
                onTap: result == null
                    ? () => controller.onAnswerChanged(opt.key)
                    : null,
                child: GlassCard(
                  padding: const EdgeInsets.all(EklavyaSpacing.space3),
                  borderColor: state.userAnswer == opt.key
                      ? EklavyaColors.primaryStrong
                      : EklavyaColors.glassBorder,
                  child: Row(
                    children: [
                      Container(
                        width: 28,
                        height: 28,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: state.userAnswer == opt.key
                              ? EklavyaColors.primaryStrong
                                  .withValues(alpha: 0.14)
                              : EklavyaColors.glassSurfaceStrong,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: state.userAnswer == opt.key
                                ? EklavyaColors.primaryStrong
                                : EklavyaColors.glassBorder,
                          ),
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
                const SizedBox(height: EklavyaSpacing.space1),
                Text(
                  state.natRangeHint,
                  style: EklavyaTypography.caption
                      .copyWith(color: EklavyaColors.textSecondary),
                ),
                const SizedBox(height: EklavyaSpacing.space2),
                TextField(
                  key: const Key('practice_nat_input'),
                  controller: _natController,
                  enabled: result == null,
                  keyboardType: const TextInputType.numberWithOptions(
                    signed: true,
                    decimal: true,
                  ),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'^-?\d*\.?\d*$')),
                  ],
                  onChanged: controller.onAnswerChanged,
                  decoration: const InputDecoration(
                    hintText: 'Enter value or use keypad below',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: EklavyaSpacing.space2),
                _NumericKeypad(
                  enabled: result == null,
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
            child: ErrorState(
              title: 'Submission Failed',
              message: state.attemptError!,
              onRetry: controller.submitAnswer,
            ),
          ),

        if (result == null)
          GlassButton(
            key: const Key('practice_submit_btn'),
            text: state.isSubmitting ? 'Verifying…' : 'Submit Answer',
            variant: GlassButtonVariant.primary,
            fullWidth: true,
            isLoading: state.isSubmitting,
            onPressed: state.userAnswer.trim().isEmpty || state.isSubmitting
                ? null
                : controller.submitAnswer,
          )
        else ...[
          GlassCard(
            key: const Key('practice_result_card'),
            borderColor:
                result.isCorrect ? EklavyaColors.success : EklavyaColors.error,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(EklavyaSpacing.space2),
                  decoration: BoxDecoration(
                    color: result.isCorrect
                        ? EklavyaColors.emeraldBg
                        : EklavyaColors.roseBg,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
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
                              ? 'Correct! $marksLabel marks • +${result.userPointsEarned} pts'
                              : 'Incorrect — $marksLabel marks • correct key: ${result.correctOption ?? result.correctNumericalAnswer}',
                          style: EklavyaTypography.body.copyWith(
                            color: result.isCorrect
                                ? EklavyaColors.emeraldText
                                : EklavyaColors.roseText,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (result.loggedToErrorNotebook)
                  Padding(
                    padding: const EdgeInsets.only(top: EklavyaSpacing.space2),
                    child: StatusPill(
                      label: 'Logged to Error Notebook (${result.errorId ?? 'Saved'})',
                      type: StatusPillType.warning,
                    ),
                  ),
                const SizedBox(height: EklavyaSpacing.space3),
                Text(
                  'Step-by-step Solution',
                  style: EklavyaTypography.caption.copyWith(
                    color: EklavyaColors.primaryStrong,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: EklavyaSpacing.space1),
                LatexRenderer(
                  content: result.solutionHtml,
                  style: EklavyaTypography.bodySmall
                      .copyWith(color: EklavyaColors.textPrimary),
                ),
                const SizedBox(height: EklavyaSpacing.space3),
                Wrap(
                  spacing: EklavyaSpacing.space2,
                  runSpacing: EklavyaSpacing.space2,
                  children: [
                    GlassButton(
                      key: const Key('practice_explain_ai_btn'),
                      text: 'Explain with AI',
                      variant: GlassButtonVariant.secondary,
                      icon: Icons.auto_fix_high_rounded,
                      onPressed: () => showDoubtSolverSheet(
                        context,
                        initialQuery: stripSimpleHtml(question.statementHtml),
                        subject: question.subject,
                        autoStart: true,
                      ),
                    ),
                    GlassButton(
                      key: const Key('practice_similar_btn'),
                      text: state.isGeneratingSimilar
                          ? 'Generating…'
                          : 'Practice 3 Similar Questions',
                      variant: GlassButtonVariant.secondary,
                      icon: Icons.psychology_rounded,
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
                ),
              ],
            ),
          ),
        ],

        const SizedBox(height: EklavyaSpacing.space4),
        Row(
          children: [
            Expanded(
              child: GlassButton(
                key: const Key('practice_prev_btn'),
                text: 'Previous',
                variant: GlassButtonVariant.secondary,
                icon: Icons.chevron_left_rounded,
                onPressed:
                    state.hasPrevious ? controller.previousQuestion : null,
              ),
            ),
            const SizedBox(width: EklavyaSpacing.space2),
            Expanded(
              child: GlassButton(
                key: const Key('practice_next_btn'),
                text: 'Next',
                variant: GlassButtonVariant.secondary,
                icon: Icons.chevron_right_rounded,
                onPressed: state.hasNext ? controller.nextQuestion : null,
              ),
            ),
          ],
        ),
        ],
      ),
    );
  }
}

/// Prompts before leaving workspace so unsubmitted state is acknowledged safely.
Future<void> confirmWorkspaceExit(
  BuildContext context, {
  required VoidCallback onConfirmExit,
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => GlassDialog(
      title: 'Exit Practice Workspace?',
      content:
          'All submitted attempts are already saved on the server. Return to the PYQ bank browser?',
      confirmLabel: 'Exit',
      onConfirm: () => Navigator.of(dialogContext).pop(true),
      dismissLabel: 'Stay',
      onDismiss: () => Navigator.of(dialogContext).pop(false),
    ),
  );
  if (confirmed == true) {
    onConfirmExit();
  }
}

/// Bookmark-to-Notebook sheet (`Task 10.4` -> `POST /api/notebook/question`).
Future<void> showPyqBookmarkSheet(
  BuildContext context, {
  required WidgetRef ref,
}) async {
  final controller = ref.read(pyqControllerProvider.notifier);
  await controller.loadNotebooks();
  if (!context.mounted) return;

  await showGlassBottomSheet<void>(
    context: context,
    title: 'Bookmark to Smart Notebook',
    child: _BookmarkSheetBody(hostContext: context),
  );
}

class _BookmarkSheetBody extends ConsumerStatefulWidget {
  const _BookmarkSheetBody({required this.hostContext});

  final BuildContext hostContext;

  @override
  ConsumerState<_BookmarkSheetBody> createState() => _BookmarkSheetBodyState();
}

class _BookmarkSheetBodyState extends ConsumerState<_BookmarkSheetBody> {
  final TextEditingController _noteController = TextEditingController();

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _saveTo(String notebookId) async {
    final controller = ref.read(pyqControllerProvider.notifier);
    final messenger = ScaffoldMessenger.maybeOf(widget.hostContext);
    final ok = await controller.bookmarkToNotebook(
      notebookId: notebookId,
      personalNote: _noteController.text,
    );
    if (mounted) {
      Navigator.of(context).pop();
    }
    if (ok) {
      messenger?.showSnackBar(
        const SnackBar(content: Text('Saved to Smart Notebook!')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(pyqControllerProvider);
    final notebooks = state.notebooks;
    final selectedNb = notebooks.isNotEmpty
        ? notebooks.first.notebookId
        : 'nb_default_physics';

    return Padding(
      padding: const EdgeInsets.all(EklavyaSpacing.space4),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (notebooks.isEmpty)
            Text(
              'Saving to your default Smart Notebook.',
              style: EklavyaTypography.bodySmall
                  .copyWith(color: EklavyaColors.textSecondary),
            )
          else ...[
            Text(
              'Choose notebook:',
              style: EklavyaTypography.caption.copyWith(
                color: EklavyaColors.textSecondary,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: EklavyaSpacing.space2),
            for (final nb in notebooks)
              ListTile(
                key: Key('bookmark_nb_${nb.notebookId}'),
                dense: true,
                leading: const Icon(Icons.menu_book_rounded),
                title: Text(nb.title),
                onTap: () => _saveTo(nb.notebookId),
              ),
          ],
          const SizedBox(height: EklavyaSpacing.space2),
          TextField(
            key: const Key('bookmark_note_input'),
            controller: _noteController,
            decoration: const InputDecoration(
              hintText: 'Optional study note…',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: EklavyaSpacing.space3),
          GlassButton(
            key: const Key('bookmark_save_default_btn'),
            text: 'Save Bookmark',
            variant: GlassButtonVariant.primary,
            fullWidth: true,
            onPressed: () => _saveTo(selectedNb),
          ),
        ],
      ),
    );
  }
}

/// Issue report dialog (`POST /api/cpyqb/questions/{id}/report`).
Future<void> showPyqReportDialog(
  BuildContext context, {
  required WidgetRef ref,
}) {
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => _ReportDialogBody(hostContext: context),
  );
}

class _ReportDialogBody extends ConsumerStatefulWidget {
  const _ReportDialogBody({required this.hostContext});

  final BuildContext hostContext;

  @override
  ConsumerState<_ReportDialogBody> createState() => _ReportDialogBodyState();
}

class _ReportDialogBodyState extends ConsumerState<_ReportDialogBody> {
  final TextEditingController _noteController = TextEditingController();
  String _selectedReason = kPyqReportReasons.first.value;

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Report Question Issue'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: EklavyaSpacing.space1,
              runSpacing: EklavyaSpacing.space1,
              children: [
                for (final r in kPyqReportReasons)
                  GlassChip(
                    key: Key('report_reason_${r.value}'),
                    label: r.label,
                    isSelected: _selectedReason == r.value,
                    onSelected: (_) =>
                        setState(() => _selectedReason = r.value),
                  ),
              ],
            ),
            const SizedBox(height: EklavyaSpacing.space3),
            TextField(
              key: const Key('report_note_input'),
              controller: _noteController,
              maxLines: 3,
              decoration: const InputDecoration(
                hintText: 'Optional details (typo, wrong key, unclear figure)…',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        TextButton(
          key: const Key('report_submit_btn'),
          onPressed: () async {
            final navigator = Navigator.of(context);
            final messenger = ScaffoldMessenger.maybeOf(widget.hostContext);
            final ok = await ref
                .read(pyqControllerProvider.notifier)
                .reportSelectedQuestion(
                  reason: _selectedReason,
                  note: _noteController.text,
                );
            final msg = ref.read(pyqControllerProvider).reportMessage;
            if (mounted) {
              navigator.pop();
            }
            if (msg != null) {
              messenger?.showSnackBar(
                SnackBar(
                  content: Text(ok ? msg : 'Report failed: $msg'),
                ),
              );
            }
          },
          child: const Text('Submit Report'),
        ),
      ],
    );
  }
}

/// NTA virtual numeric keypad for NAT questions (`Task 10.4`).
class _NumericKeypad extends StatelessWidget {
  const _NumericKeypad({
    required this.enabled,
    required this.onDigit,
    required this.onBackspace,
    required this.onClear,
  });

  final bool enabled;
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
                onTap: enabled ? onTap : null,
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

/// Bottom sheet with the 3 AI-generated twin questions (`GAP-019` / `GAP-049`).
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
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (state.similarIsMockFallback) ...[
                const AiFallbackBadge(),
                const SizedBox(height: EklavyaSpacing.space2),
              ],
              for (var i = 0; i < state.similarQuestions.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: EklavyaSpacing.space2),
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
