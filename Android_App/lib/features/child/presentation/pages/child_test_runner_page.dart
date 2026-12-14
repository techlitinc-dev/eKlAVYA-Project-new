import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/design_system/components/glass_bottom_sheet.dart';
import '../../../../core/design_system/components/glass_button.dart';
import '../../../../core/design_system/components/glass_dialog.dart';
import '../../../../core/design_system/components/glass_text_field.dart';
import '../../../../core/design_system/components/test_question_card.dart';
import '../../../../core/design_system/glass_background.dart';
import '../../../../core/design_system/glass_surface.dart';
import '../../../../core/design_system/tokens/colors.dart';
import '../../../../core/design_system/tokens/shapes.dart';
import '../../../../core/design_system/tokens/spacing.dart';
import '../../../../core/design_system/tokens/typography.dart';
import '../../../../router/routes.dart';
import '../../data/dto/diagnostic_test_dtos.dart';
import '../controllers/test_session_controller.dart';
import '../providers/diagnostic_test_providers.dart';

/// Active test runner screen with single-question PageView, countdown timer,
/// question palette bottom sheet, and duplicate-safe submission (§7.2).
class ChildTestRunnerPage extends ConsumerStatefulWidget {
  const ChildTestRunnerPage({
    super.key,
    required this.testId,
  });

  final String testId;

  @override
  ConsumerState<ChildTestRunnerPage> createState() =>
      _ChildTestRunnerPageState();
}

class _ChildTestRunnerPageState extends ConsumerState<ChildTestRunnerPage> {
  late PageController _pageController;

  @override
  void initState() {
    super.initState();
    final state = ref.read(testSessionControllerProvider(widget.testId));
    _pageController = PageController(initialPage: state.currentQuestionIndex);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  String _formatTime(int totalSeconds) {
    final hours = totalSeconds ~/ 3600;
    final minutes = (totalSeconds % 3600) ~/ 60;
    final seconds = totalSeconds % 60;
    if (hours > 0) {
      return '${hours.toString().padLeft(2, '0')}:${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
    }
    return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }

  void _showPalette(BuildContext context, TestSessionState state) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (bottomSheetCtx) {
        return GlassBottomSheet(
          title: 'Question Palette',
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(context).size.height * 0.7,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Palette Summary
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _StatusLegendItem(
                        color: EklavyaColors.success,
                        label: 'Answered (${state.answeredCount})',
                      ),
                      _StatusLegendItem(
                        color: EklavyaColors.warning,
                        label: 'Flagged (${state.flaggedCount})',
                      ),
                      _StatusLegendItem(
                        color: EklavyaColors.glassBorder,
                        label: 'Unanswered (${state.unansweredCount})',
                      ),
                    ],
                  ),
                  const SizedBox(height: EklavyaSpacing.space4),
                  // Grid of questions
                  GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: state.allQuestions.length,
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 5,
                      mainAxisSpacing: EklavyaSpacing.space2,
                      crossAxisSpacing: EklavyaSpacing.space2,
                      childAspectRatio: 1.1,
                    ),
                    itemBuilder: (context, idx) {
                      final q = state.allQuestions[idx];
                      final isAnswered =
                          (state.answers[q.questionNumber]?.trim().isNotEmpty ??
                              false);
                      final isFlagged =
                          state.flaggedQuestions.contains(q.questionNumber);
                      final isCurrent = idx == state.currentQuestionIndex;

                      Color bgCol = EklavyaColors.glassSurfaceStrong;
                      Color textCol = EklavyaColors.textPrimary;
                      Border? border;

                      if (isAnswered) {
                        bgCol = EklavyaColors.success.withAlpha(0x40);
                      }
                      if (isFlagged) {
                        bgCol = EklavyaColors.warning.withAlpha(0x4D);
                      }
                      if (isCurrent) {
                        border = Border.all(
                          color: EklavyaColors.primaryVariant,
                          width: 2.0,
                        );
                      }

                      final stateDescription = isFlagged
                          ? 'flagged'
                          : (isAnswered ? 'answered' : 'unanswered');

                      return Semantics(
                        button: true,
                        label:
                            'Question ${q.questionNumber}, $stateDescription',
                        child: Material(
                          color: Colors.transparent,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(
                                EklavyaShapes.radiusS),
                            onTap: () {
                              Navigator.of(bottomSheetCtx).pop();
                              unawaited(
                                _pageController.animateToPage(
                                  idx,
                                  duration: const Duration(milliseconds: 300),
                                  curve: Curves.easeInOut,
                                ),
                              );
                            },
                            child: Container(
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: bgCol,
                                borderRadius: BorderRadius.circular(
                                    EklavyaShapes.radiusS),
                                border: border ??
                                    Border.all(color: EklavyaColors.glassBorder),
                              ),
                              child: Text(
                                '${q.questionNumber}',
                                style: EklavyaTypography.body.copyWith(
                                  fontWeight: isCurrent
                                      ? FontWeight.bold
                                      : FontWeight.w500,
                                  color: textCol,
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: EklavyaSpacing.space4),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  void _showSubmitConfirmation(BuildContext context, TestSessionState state) {
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) {
        return GlassDialog(
          title: 'Submit Test?',
          content:
              'Summary of your test:\n• Answered: ${state.answeredCount}\n• Unanswered: ${state.unansweredCount}\n• Flagged for review: ${state.flaggedCount}\n• Time taken: ${_formatTime(state.timeTakenSeconds)}\n\nAre you sure you want to finalize your submission? This action cannot be undone.',
          confirmLabel: 'Confirm & Submit',
          dismissLabel: 'Review Answers',
          onConfirm: () async {
            Navigator.of(dialogCtx).pop();
            // Fire submission
            await ref
                .read(testSessionControllerProvider(widget.testId).notifier)
                .submitTest();
            if (context.mounted) {
              context.go(AppRoutes.childSubmissionStatusPath(widget.testId));
            }
          },
          onDismiss: () => Navigator.of(dialogCtx).pop(),
        );
      },
    );
  }

  void _showExitConfirmation(BuildContext context, TestSessionState state) {
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) {
        return GlassDialog(
          title: 'Exit Test?',
          content:
              'Your answers are saved on this device. Do you want to submit your test before leaving, or continue taking the test?',
          confirmLabel: 'Submit & Exit',
          dismissLabel: 'Continue Test',
          onConfirm: () async {
            Navigator.of(dialogCtx).pop();
            await ref
                .read(testSessionControllerProvider(widget.testId).notifier)
                .submitTest();
            if (context.mounted) {
              context.go(AppRoutes.childSubmissionStatusPath(widget.testId));
            }
          },
          onDismiss: () => Navigator.of(dialogCtx).pop(),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(testSessionControllerProvider(widget.testId));
    final controller =
        ref.read(testSessionControllerProvider(widget.testId).notifier);

    // Auto-navigate to submission status if submitting or submitted
    if (state.status == TestSessionStatus.submitting ||
        state.status == TestSessionStatus.submitted ||
        state.status == TestSessionStatus.submissionFailed) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          context.go(AppRoutes.childSubmissionStatusPath(widget.testId));
        }
      });
    }

    final questions = state.allQuestions;
    final totalQuestions = questions.length;
    final currentQ = (totalQuestions > 0 &&
            state.currentQuestionIndex >= 0 &&
            state.currentQuestionIndex < totalQuestions)
        ? questions[state.currentQuestionIndex]
        : null;

    final progressVal = state.totalDurationSeconds > 0
        ? (state.remainingSeconds / state.totalDurationSeconds).clamp(0.0, 1.0)
        : 1.0;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) {
          _showExitConfirmation(context, state);
        }
      },
      child: Scaffold(
        extendBodyBehindAppBar: true,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          leading: IconButton(
            icon: const Icon(Icons.close),
            tooltip: 'Exit Test',
            onPressed: () => _showExitConfirmation(context, state),
          ),
          title: Semantics(
            liveRegion: true,
            label: 'Time remaining: ${_formatTime(state.remainingSeconds)}',
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.alarm,
                  size: 20,
                  color: state.remainingSeconds < 300
                      ? EklavyaColors.error
                      : EklavyaColors.primaryVariant,
                ),
                const SizedBox(width: EklavyaSpacing.space1),
                Text(
                  _formatTime(state.remainingSeconds),
                  style: EklavyaTypography.h2.copyWith(
                    color: state.remainingSeconds < 300
                        ? EklavyaColors.error
                        : EklavyaColors.textPrimary,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
          actions: [
            // Flag Question button
            if (currentQ != null)
              IconButton(
                icon: Icon(
                  state.flaggedQuestions.contains(currentQ.questionNumber)
                      ? Icons.flag
                      : Icons.flag_outlined,
                  color: state.flaggedQuestions.contains(currentQ.questionNumber)
                      ? EklavyaColors.warning
                      : EklavyaColors.textSecondary,
                ),
                tooltip: state.flaggedQuestions.contains(currentQ.questionNumber)
                    ? 'Unflag question'
                    : 'Flag question for review',
                onPressed: () => controller.toggleFlag(currentQ.questionNumber),
              ),
            // Palette toggle button
            IconButton(
              icon: const Icon(Icons.grid_view_rounded),
              tooltip: 'Question Palette',
              onPressed: () => _showPalette(context, state),
            ),
          ],
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(4.0),
            child: LinearProgressIndicator(
              value: progressVal,
              backgroundColor: EklavyaColors.glassBorder,
              valueColor: AlwaysStoppedAnimation<Color>(
                state.remainingSeconds < 300
                    ? EklavyaColors.error
                    : EklavyaColors.primary,
              ),
            ),
          ),
        ),
        body: GlassBackground(
          child: SafeArea(
            child: Column(
              children: [
                // Question index banner
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: EklavyaSpacing.space4,
                    vertical: EklavyaSpacing.space2,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Question ${state.currentQuestionIndex + 1} of $totalQuestions',
                        style: EklavyaTypography.caption.copyWith(
                          color: EklavyaColors.textSecondary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (currentQ?.subject != null)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: EklavyaSpacing.space2,
                            vertical: EklavyaSpacing.space1,
                          ),
                          decoration: BoxDecoration(
                            color: EklavyaColors.primary.withAlpha(0x28),
                            borderRadius:
                                BorderRadius.circular(EklavyaShapes.radiusS),
                          ),
                          child: Text(
                            currentQ!.subject!,
                            style: EklavyaTypography.caption.copyWith(
                              color: EklavyaColors.primaryVariant,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),

                // Question PageView
                Expanded(
                  child: totalQuestions == 0
                      ? const Center(
                          child: Text('No questions available in this test.'),
                        )
                      : PageView.builder(
                          controller: _pageController,
                          itemCount: totalQuestions,
                          onPageChanged: (idx) {
                            controller.goToQuestion(idx);
                          },
                          itemBuilder: (context, idx) {
                            final question = questions[idx];
                            return SingleChildScrollView(
                              padding: const EdgeInsets.all(
                                  EklavyaSpacing.space4),
                              child: _buildQuestionCard(
                                question,
                                state,
                                controller,
                              ),
                            );
                          },
                        ),
                ),

                // Runner Navigation Footer
                Container(
                  padding: const EdgeInsets.all(EklavyaSpacing.space4),
                  decoration: const BoxDecoration(
                    color: EklavyaColors.glassSurfaceStrong,
                    border: Border(
                      top: BorderSide(color: EklavyaColors.glassBorder),
                    ),
                  ),
                  child: Row(
                    children: [
                      // Previous button
                      Expanded(
                        child: GlassButton(
                          label: 'Previous',
                          variant: GlassButtonVariant.secondary,
                          enabled: state.currentQuestionIndex > 0,
                          onPressed: () {
                            if (state.currentQuestionIndex > 0) {
                              unawaited(
                                _pageController.previousPage(
                                  duration: const Duration(milliseconds: 250),
                                  curve: Curves.easeInOut,
                                ),
                              );
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: EklavyaSpacing.space3),
                      // Next / Submit button
                      Expanded(
                        child: state.currentQuestionIndex < totalQuestions - 1
                            ? GlassButton(
                                label: 'Next',
                                variant: GlassButtonVariant.primary,
                                onPressed: () {
                                  unawaited(
                                    _pageController.nextPage(
                                      duration:
                                          const Duration(milliseconds: 250),
                                      curve: Curves.easeInOut,
                                    ),
                                  );
                                },
                              )
                            : GlassButton(
                                label: 'Submit Test',
                                variant: GlassButtonVariant.primary,
                                onPressed: () =>
                                    _showSubmitConfirmation(context, state),
                              ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildQuestionCard(
    Question question,
    TestSessionState state,
    TestSessionController controller,
  ) {
    // 1. MCQ Single Correct
    if (question.questionType == 'single_correct') {
      final optionsMap = question.options ?? {};
      final optionKeys = ['A', 'B', 'C', 'D'];
      final optionValues = optionKeys.map((k) => optionsMap[k] ?? '').toList();

      final currentSelected = state.answers[question.questionNumber];
      int? selectedIndex;
      if (currentSelected != null && optionKeys.contains(currentSelected)) {
        selectedIndex = optionKeys.indexOf(currentSelected);
      }

      return TestQuestionCard(
        questionNumber: question.questionNumber,
        stem: question.questionText,
        options: optionValues,
        selectedOptionIndex: selectedIndex,
        onSelectOption: (idx) {
          final chosenKey = optionKeys[idx];
          controller.selectAnswer(question.questionNumber, chosenKey);
        },
      );
    }

    // 2. Numerical / Integer Input
    if (question.questionType == 'numerical' ||
        question.questionType == 'integer') {
      final currentAnswer = state.answers[question.questionNumber] ?? '';
      return _NumericalQuestionCard(
        key: ValueKey(question.questionNumber),
        question: question,
        currentAnswer: currentAnswer,
        onAnswerChanged: (val) {
          controller.selectAnswer(question.questionNumber, val);
        },
      );
    }

    // 3. Multiple Correct (§7.3 gap)
    return GlassSurface(
      padding: const EdgeInsets.all(EklavyaSpacing.space4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: EklavyaSpacing.space2,
                  vertical: EklavyaSpacing.space1,
                ),
                decoration: BoxDecoration(
                  color: EklavyaColors.primary.withAlpha(0x3D),
                  borderRadius: BorderRadius.circular(EklavyaShapes.radiusS),
                  border: Border.all(color: EklavyaColors.primaryVariant),
                ),
                child: Text(
                  'Q${question.questionNumber}',
                  style: EklavyaTypography.caption.copyWith(
                    color: EklavyaColors.primaryVariant,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(width: EklavyaSpacing.space2),
              Text(
                'Question ${question.questionNumber}',
                style: EklavyaTypography.h2.copyWith(
                  color: EklavyaColors.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: EklavyaSpacing.space3),
          Text(
            question.questionText,
            style: EklavyaTypography.body.copyWith(
              color: EklavyaColors.textPrimary,
            ),
          ),
          const SizedBox(height: EklavyaSpacing.space4),
          Container(
            padding: const EdgeInsets.all(EklavyaSpacing.space3),
            decoration: BoxDecoration(
              color: EklavyaColors.warning.withAlpha(0x28),
              borderRadius: BorderRadius.circular(EklavyaShapes.radiusS),
              border: Border.all(color: EklavyaColors.warning),
            ),
            child: const Row(
              children: [
                Icon(Icons.info_outline, color: EklavyaColors.warning),
                SizedBox(width: EklavyaSpacing.space2),
                Expanded(
                  child: Text(
                    'Multiple-answer questions are not supported by the current submission format (Gap #4).',
                    style: TextStyle(
                      color: EklavyaColors.textPrimary,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusLegendItem extends StatelessWidget {
  const _StatusLegendItem({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: EklavyaSpacing.space1),
        Text(
          label,
          style: EklavyaTypography.caption.copyWith(
            color: EklavyaColors.textSecondary,
          ),
        ),
      ],
    );
  }
}

class _NumericalQuestionCard extends StatefulWidget {
  const _NumericalQuestionCard({
    super.key,
    required this.question,
    required this.currentAnswer,
    required this.onAnswerChanged,
  });

  final Question question;
  final String currentAnswer;
  final ValueChanged<String> onAnswerChanged;

  @override
  State<_NumericalQuestionCard> createState() => _NumericalQuestionCardState();
}

class _NumericalQuestionCardState extends State<_NumericalQuestionCard> {
  late TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.currentAnswer);
  }

  @override
  void didUpdateWidget(covariant _NumericalQuestionCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.question.questionNumber != widget.question.questionNumber ||
        oldWidget.currentAnswer != widget.currentAnswer) {
      if (_controller.text != widget.currentAnswer) {
        _controller.text = widget.currentAnswer;
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GlassSurface(
      padding: const EdgeInsets.all(EklavyaSpacing.space4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: EklavyaSpacing.space2,
                  vertical: EklavyaSpacing.space1,
                ),
                decoration: BoxDecoration(
                  color: EklavyaColors.primary.withAlpha(0x3D),
                  borderRadius: BorderRadius.circular(EklavyaShapes.radiusS),
                  border: Border.all(color: EklavyaColors.primaryVariant),
                ),
                child: Text(
                  'Q${widget.question.questionNumber}',
                  style: EklavyaTypography.caption.copyWith(
                    color: EklavyaColors.primaryVariant,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(width: EklavyaSpacing.space2),
              Text(
                'Question ${widget.question.questionNumber}',
                style: EklavyaTypography.h2.copyWith(
                  color: EklavyaColors.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: EklavyaSpacing.space3),
          Text(
            widget.question.questionText,
            style: EklavyaTypography.body.copyWith(
              color: EklavyaColors.textPrimary,
            ),
          ),
          const SizedBox(height: EklavyaSpacing.space4),
          GlassTextField(
            label: 'Numerical Answer',
            hint: 'Enter your answer (e.g. 42 or 3.14)',
            controller: _controller,
            keyboardType: const TextInputType.numberWithOptions(
              decimal: true,
              signed: true,
            ),
            onChanged: (val) {
              widget.onAnswerChanged(val.trim());
            },
          ),
        ],
      ),
    );
  }
}
