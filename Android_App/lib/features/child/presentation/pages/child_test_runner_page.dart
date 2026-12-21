import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/design_system/components/glass_button.dart';
import '../../../../core/design_system/components/glass_dialog.dart';
import '../../../../core/design_system/components/latex_renderer.dart';
import '../../../../core/design_system/components/skeleton_loader.dart';
import '../../../../core/design_system/glass_background.dart';
import '../../../../core/design_system/glass_surface.dart';
import '../../../../core/design_system/tokens/colors.dart';
import '../../../../core/design_system/tokens/shapes.dart';
import '../../../../core/design_system/tokens/spacing.dart';
import '../../../../core/design_system/tokens/typography.dart';
import '../../../../router/routes.dart';
import '../../../test_engine/data/models/cbt_models.dart';
import '../../../test_engine/presentation/controllers/test_session_controller.dart'
    as engine;
import '../../../test_engine/presentation/providers/test_engine_providers.dart';
import '../../../test_engine/presentation/widgets/cbt_nat_keypad.dart';
import '../../../test_engine/presentation/widgets/cbt_palette_grid.dart';
import '../providers/diagnostic_test_providers.dart';

/// Fullscreen, offline-safe CBT examination runner backed by `features/test_engine`.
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
  String? _draftOption;
  String? _draftNumeric;
  int? _syncedIndex;
  String? _syncedTestId;
  bool _navigatedToSubmission = false;

  @override
  void initState() {
    super.initState();
    unawaited(
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) => _ensureHydrated());
  }

  @override
  void dispose() {
    unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
    super.dispose();
  }

  Future<void> _ensureHydrated() async {
    if (!mounted) return;
    final cbtController = ref.read(cbtSessionControllerProvider.notifier);
    final current = ref.read(cbtSessionControllerProvider);
    if (current.hasTest && current.payload?.testId == widget.testId) {
      _syncDraftFromState(current);
      return;
    }

    final restored = await cbtController.restore(widget.testId);
    if (restored) {
      if (mounted) {
        _syncDraftFromState(ref.read(cbtSessionControllerProvider));
      }
      return;
    }

    // Fall back to legacy diagnostic controller payload or direct fetch when deep-linked.
    final legacyState = ref.read(testSessionControllerProvider(widget.testId));
    var diagnosticTest = legacyState.test;
    if (diagnosticTest == null) {
      final fetched =
          await ref.read(diagnosticTestRepositoryProvider).fetchTest(widget.testId);
      diagnosticTest = fetched.dataOrNull;
    }
    if (!mounted || diagnosticTest == null) return;

    await cbtController.start(
      CbtTestPayload.fromDiagnosticTest(diagnosticTest),
    );
    if (mounted) {
      _syncDraftFromState(ref.read(cbtSessionControllerProvider));
    }
  }

  void _syncDraftFromState(engine.TestSessionState state) {
    final testId = state.payload?.testId;
    if (_syncedIndex == state.currentIndex && _syncedTestId == testId) {
      return;
    }
    final entry = state.currentPaletteEntry;
    _syncedIndex = state.currentIndex;
    _syncedTestId = testId;
    _draftOption = entry?.selectedOption;
    _draftNumeric = entry?.numericAnswer;
  }

  void _commitPendingDraftForCurrentQuestion(
    engine.TestSessionController controller,
    engine.TestSessionState state,
  ) {
    final question = state.currentQuestion;
    final entry = state.currentPaletteEntry;
    if (question == null || entry == null) return;

    if (question.type == CbtQuestionType.mcq) {
      if (_draftOption != null &&
          _draftOption!.isNotEmpty &&
          _draftOption != entry.selectedOption) {
        final idx = state.currentIndex;
        controller.saveAndNext(option: _draftOption);
        final updated = ref.read(cbtSessionControllerProvider);
        if (updated.currentIndex != idx) {
          controller.jumpTo(idx);
        }
      }
    } else {
      final cleanNum = _draftNumeric?.trim() ?? '';
      if (cleanNum.isNotEmpty && cleanNum != (entry.numericAnswer ?? '')) {
        final idx = state.currentIndex;
        controller.saveAndNext(numericAnswer: cleanNum);
        final updated = ref.read(cbtSessionControllerProvider);
        if (updated.currentIndex != idx) {
          controller.jumpTo(idx);
        }
      }
    }
  }

  String _formatTime(int totalSeconds) {
    final safe = totalSeconds < 0 ? 0 : totalSeconds;
    final hours = safe ~/ 3600;
    final minutes = (safe % 3600) ~/ 60;
    final seconds = safe % 60;
    if (hours > 0) {
      return '${hours.toString().padLeft(2, '0')}:'
          '${minutes.toString().padLeft(2, '0')}:'
          '${seconds.toString().padLeft(2, '0')}';
    }
    return '${minutes.toString().padLeft(2, '0')}:'
        '${seconds.toString().padLeft(2, '0')}';
  }

  void _handleSaveAndNext() {
    final controller = ref.read(cbtSessionControllerProvider.notifier);
    final state = ref.read(cbtSessionControllerProvider);
    final question = state.currentQuestion;
    if (question == null) return;

    if (question.type == CbtQuestionType.mcq) {
      controller.saveAndNext(option: _draftOption ?? '');
    } else {
      controller.saveAndNext(numericAnswer: _draftNumeric ?? '');
    }
    _syncedIndex = null;
  }

  void _handleMarkForReviewAndNext() {
    final controller = ref.read(cbtSessionControllerProvider.notifier);
    final state = ref.read(cbtSessionControllerProvider);
    final question = state.currentQuestion;
    if (question == null) return;

    if (question.type == CbtQuestionType.mcq) {
      controller.markForReview(option: _draftOption, advance: true);
    } else {
      controller.markForReview(numericAnswer: _draftNumeric, advance: true);
    }
    _syncedIndex = null;
  }

  void _handleClearResponse() {
    setState(() {
      _draftOption = null;
      _draftNumeric = null;
    });
    ref.read(cbtSessionControllerProvider.notifier).clearResponse();
  }

  void _handleJumpTo(int targetIndex) {
    final controller = ref.read(cbtSessionControllerProvider.notifier);
    final state = ref.read(cbtSessionControllerProvider);
    _commitPendingDraftForCurrentQuestion(controller, state);
    controller.jumpTo(targetIndex);
    _syncedIndex = null;
  }

  void _showPaletteSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) {
        return Consumer(
          builder: (context, ref, _) {
            final state = ref.watch(cbtSessionControllerProvider);
            final questions = state.payload?.questions ?? const <CbtQuestion>[];
            return DraggableScrollableSheet(
              initialChildSize: 0.62,
              minChildSize: 0.35,
              maxChildSize: 0.88,
              expand: false,
              builder: (context, scrollController) {
                return GlassSurface(
                  isStrong: true,
                  blur: EklavyaShapes.blurLarge,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(EklavyaShapes.xl),
                  ),
                  elevation: EklavyaShapes.elevationHigh,
                  padding: const EdgeInsets.fromLTRB(
                    EklavyaSpacing.space5,
                    EklavyaSpacing.space3,
                    EklavyaSpacing.space5,
                    EklavyaSpacing.space5,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: Container(
                          width: 40,
                          height: 4,
                          decoration: BoxDecoration(
                            color: EklavyaColors.primary.withValues(alpha: 0.45),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                      const SizedBox(height: EklavyaSpacing.space3),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Question Palette',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: EklavyaTypography.h2.copyWith(
                                color: EklavyaColors.textPrimary,
                              ),
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.close),
                            tooltip: 'Close Palette',
                            onPressed: () => Navigator.of(sheetCtx).pop(),
                          ),
                        ],
                      ),
                      const SizedBox(height: EklavyaSpacing.space2),
                      Expanded(
                        child: SingleChildScrollView(
                          controller: scrollController,
                          child: CbtPaletteGrid(
                            questions: questions,
                            palette: state.palette,
                            currentIndex: state.currentIndex,
                            counts: state.counts,
                            onSelectQuestion: (idx) {
                              Navigator.of(sheetCtx).pop();
                              _handleJumpTo(idx);
                            },
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            );
          },
        );
      },
    );
  }

  void _openSubmitSummaryDialog() {
    final controller = ref.read(cbtSessionControllerProvider.notifier);
    final preState = ref.read(cbtSessionControllerProvider);
    _commitPendingDraftForCurrentQuestion(controller, preState);
    final state = ref.read(cbtSessionControllerProvider);
    final counts = state.counts;
    final markedTotal = counts.markedForReview + counts.answeredAndMarked;
    final timeLeftStr = _formatTime(state.remainingSeconds);

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) {
        return GlassDialog(
          title: 'Submit Test?',
          content:
              'Summary of your test:\n'
              '• Answered: ${counts.answered}\n'
              '• Not Answered: ${counts.notAnswered}\n'
              '• Marked for Review: $markedTotal\n'
              '• Not Visited: ${counts.notVisited}\n\n'
              '${state.remainingSeconds > 0 ? 'Warning: You still have $timeLeftStr left.' : 'Time has expired.'}\n'
              'Are you sure you want to finish and submit your test?',
          confirmLabel: 'Confirm & Submit',
          dismissLabel: 'Continue Test',
          onConfirm: () async {
            Navigator.of(dialogCtx).pop();
            _navigatedToSubmission = true;
            await controller.submit();
            if (mounted) {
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
    final state = ref.watch(cbtSessionControllerProvider);
    final payload = state.payload;

    // Navigate automatically when timer expires and triggers background auto-submit.
    if (!_navigatedToSubmission &&
        !state.isRunning &&
        state.hasTest &&
        state.submissionOutcome != CbtSubmissionOutcome.idle &&
        state.submissionOutcome != CbtSubmissionOutcome.submitting) {
      _navigatedToSubmission = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          context.go(AppRoutes.childSubmissionStatusPath(widget.testId));
        }
      });
    }

    if (payload == null) {
      return const Scaffold(
        body: GlassBackground(
          child: SafeArea(
            child: Padding(
              padding: EdgeInsets.all(EklavyaSpacing.space6),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SkeletonLoader(
                    width: double.infinity,
                    height: 140,
                    borderRadius: EklavyaShapes.radiusM,
                  ),
                  SizedBox(height: EklavyaSpacing.space4),
                  SkeletonLoader(
                    width: double.infinity,
                    height: 220,
                    borderRadius: EklavyaShapes.radiusM,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    _syncDraftFromState(state);

    final questions = payload.questions;
    final currentQuestion = state.currentQuestion;
    final currentEntry = state.currentPaletteEntry ?? const PaletteEntry();
    final isUrgent = state.remainingSeconds < 300;
    final size = MediaQuery.sizeOf(context);
    final orientation = MediaQuery.orientationOf(context);
    final isLandscape =
        orientation == Orientation.landscape || size.width >= 720;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          _openSubmitSummaryDialog();
        }
      },
      child: Scaffold(
        body: GlassBackground(
          child: SafeArea(
            child: Column(
              children: [
                // Top Bar: test title, countdown chip (turns rose < 5m), Submit button
                GlassSurface(
                  isStrong: true,
                  borderRadius: BorderRadius.zero,
                  padding: const EdgeInsets.symmetric(
                    horizontal: EklavyaSpacing.space2,
                    vertical: EklavyaSpacing.space2,
                  ),
                  child: Row(
                    children: [
                      IconButton(
                        icon: const Icon(Icons.arrow_back),
                        tooltip: 'Back to Submit',
                        visualDensity: VisualDensity.compact,
                        onPressed: _openSubmitSummaryDialog,
                      ),
                      Expanded(
                        child: Text(
                          payload.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: EklavyaTypography.h2.copyWith(
                            color: EklavyaColors.textPrimary,
                            fontSize: 15,
                          ),
                        ),
                      ),
                      const SizedBox(width: EklavyaSpacing.space1),
                      Semantics(
                        liveRegion: true,
                        label:
                            'Time remaining ${_formatTime(state.remainingSeconds)}',
                        child: Container(
                          key: const Key('cbt_countdown_chip'),
                          padding: const EdgeInsets.symmetric(
                            horizontal: EklavyaSpacing.space2,
                            vertical: EklavyaSpacing.space1,
                          ),
                          decoration: BoxDecoration(
                            color: isUrgent
                                ? EklavyaColors.error.withAlpha(0x28)
                                : EklavyaColors.glassSurface,
                            borderRadius: BorderRadius.circular(
                              EklavyaShapes.radiusChip,
                            ),
                            border: Border.all(
                              color: isUrgent
                                  ? EklavyaColors.error
                                  : EklavyaColors.glassBorder,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.alarm,
                                size: 15,
                                color: isUrgent
                                    ? EklavyaColors.error
                                    : EklavyaColors.primaryStrong,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                _formatTime(state.remainingSeconds),
                                style: EklavyaTypography.caption.copyWith(
                                  color: isUrgent
                                      ? EklavyaColors.dangerText
                                      : EklavyaColors.textPrimary,
                                  fontWeight: FontWeight.w800,
                                  fontFeatures: const <FontFeature>[
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (!isLandscape)
                        IconButton(
                          icon: const Icon(Icons.grid_view_rounded),
                          tooltip: 'Question Palette',
                          visualDensity: VisualDensity.compact,
                          onPressed: () => _showPaletteSheet(context),
                        ),
                      const SizedBox(width: EklavyaSpacing.space1),
                      Semantics(
                        button: true,
                        label: 'Submit',
                        child: Material(
                          key: const Key('cbt_top_submit_button'),
                          color: EklavyaColors.primaryStrong,
                          borderRadius:
                              BorderRadius.circular(EklavyaShapes.radiusS),
                          child: InkWell(
                            onTap: _openSubmitSummaryDialog,
                            borderRadius:
                                BorderRadius.circular(EklavyaShapes.radiusS),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: EklavyaSpacing.space3,
                                vertical: EklavyaSpacing.space2,
                              ),
                              child: Text(
                                'Submit',
                                style: EklavyaTypography.caption.copyWith(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // Main Content: Question + Action Row (+ Right Rail on Landscape)
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: Column(
                          children: [
                            Expanded(
                              child: currentQuestion == null
                                  ? const Center(
                                      child: Text(
                                        'No questions available in this test.',
                                      ),
                                    )
                                  : SingleChildScrollView(
                                      padding: const EdgeInsets.all(
                                        EklavyaSpacing.space4,
                                      ),
                                      child: _QuestionContentArea(
                                        question: currentQuestion,
                                        questionIndex: state.currentIndex,
                                        totalQuestions: questions.length,
                                        entry: currentEntry,
                                        selectedOption: _draftOption,
                                        numericAnswer: _draftNumeric ?? '',
                                        onSelectOption: (key) {
                                          setState(() => _draftOption = key);
                                        },
                                        onNumericChanged: (val) {
                                          setState(() => _draftNumeric = val);
                                        },
                                        onNumericApply: (val) {
                                          setState(() => _draftNumeric = val);
                                          ref
                                              .read(
                                                cbtSessionControllerProvider
                                                    .notifier,
                                              )
                                              .saveAndNext(numericAnswer: val);
                                          _syncedIndex = null;
                                        },
                                      ),
                                    ),
                            ),

                            // Action Row (exact web order/labels)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: EklavyaSpacing.space4,
                                vertical: EklavyaSpacing.space3,
                              ),
                              decoration: const BoxDecoration(
                                color: EklavyaColors.glassSurfaceStrong,
                                border: Border(
                                  top: BorderSide(
                                    color: EklavyaColors.glassBorder,
                                  ),
                                ),
                              ),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Wrap(
                                    spacing: EklavyaSpacing.space2,
                                    runSpacing: EklavyaSpacing.space2,
                                    alignment: WrapAlignment.spaceBetween,
                                    children: [
                                      GlassButton(
                                        key: const Key('cbt_mark_review_btn'),
                                        label: 'Mark for Review & Next',
                                        variant: GlassButtonVariant.secondary,
                                        onPressed: _handleMarkForReviewAndNext,
                                      ),
                                      GlassButton(
                                        key: const Key('cbt_clear_response_btn'),
                                        label: 'Clear Response',
                                        variant: GlassButtonVariant.secondary,
                                        onPressed: _handleClearResponse,
                                      ),
                                      GlassButton(
                                        key: const Key('cbt_save_next_btn'),
                                        label: 'Save & Next',
                                        variant: GlassButtonVariant.primary,
                                        onPressed: _handleSaveAndNext,
                                      ),
                                    ],
                                  ),
                                  if (!isLandscape) ...[
                                    const SizedBox(
                                      height: EklavyaSpacing.space2,
                                    ),
                                    InkWell(
                                      key: const Key('cbt_palette_drag_bar'),
                                      onTap: () => _showPaletteSheet(context),
                                      borderRadius: BorderRadius.circular(
                                        EklavyaShapes.radiusChip,
                                      ),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: EklavyaSpacing.space4,
                                          vertical: EklavyaSpacing.space1,
                                        ),
                                        decoration: BoxDecoration(
                                          color: EklavyaColors.glassSurface,
                                          borderRadius: BorderRadius.circular(
                                            EklavyaShapes.radiusChip,
                                          ),
                                          border: Border.all(
                                            color: EklavyaColors.glassBorder,
                                          ),
                                        ),
                                        child: Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            const Icon(
                                              Icons.keyboard_arrow_up_rounded,
                                              size: 18,
                                            ),
                                            const SizedBox(
                                              width: EklavyaSpacing.space1,
                                            ),
                                            Text(
                                              'Palette (${state.counts.answered}/${questions.length} Answered)',
                                              style: EklavyaTypography.caption
                                                  .copyWith(
                                                color: EklavyaColors
                                                    .textSecondary,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),

                      // Landscape Right Rail Palette
                      if (isLandscape)
                        SizedBox(
                          key: const Key('cbt_landscape_right_rail'),
                          width: 300,
                          child: Container(
                            decoration: const BoxDecoration(
                              color: EklavyaColors.glassSurfaceStrong,
                              border: Border(
                                left: BorderSide(
                                  color: EklavyaColors.glassBorder,
                                ),
                              ),
                            ),
                            padding:
                                const EdgeInsets.all(EklavyaSpacing.space4),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  'Question Palette',
                                  style: EklavyaTypography.h2.copyWith(
                                    color: EklavyaColors.textPrimary,
                                  ),
                                ),
                                const SizedBox(height: EklavyaSpacing.space3),
                                Expanded(
                                  child: SingleChildScrollView(
                                    child: CbtPaletteGrid(
                                      questions: questions,
                                      palette: state.palette,
                                      currentIndex: state.currentIndex,
                                      counts: state.counts,
                                      crossAxisCount: 4,
                                      onSelectQuestion: _handleJumpTo,
                                    ),
                                  ),
                                ),
                              ],
                            ),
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
}

class _QuestionContentArea extends StatelessWidget {
  const _QuestionContentArea({
    required this.question,
    required this.questionIndex,
    required this.totalQuestions,
    required this.entry,
    required this.selectedOption,
    required this.numericAnswer,
    required this.onSelectOption,
    required this.onNumericChanged,
    required this.onNumericApply,
  });

  final CbtQuestion question;
  final int questionIndex;
  final int totalQuestions;
  final PaletteEntry entry;
  final String? selectedOption;
  final String numericAnswer;
  final ValueChanged<String> onSelectOption;
  final ValueChanged<String> onNumericChanged;
  final ValueChanged<String> onNumericApply;

  @override
  Widget build(BuildContext context) {
    final typeLabel =
        question.type == CbtQuestionType.nat ? 'NAT' : 'MCQ';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Question number + type chip + question timer badge
        Wrap(
          spacing: EklavyaSpacing.space2,
          runSpacing: EklavyaSpacing.space2,
          crossAxisAlignment: WrapCrossAlignment.center,
          alignment: WrapAlignment.spaceBetween,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Question ${questionIndex + 1} of $totalQuestions',
                  style: EklavyaTypography.h2.copyWith(
                    color: EklavyaColors.textPrimary,
                    fontSize: 16,
                  ),
                ),
                const SizedBox(width: EklavyaSpacing.space2),
                Container(
                  key: const Key('cbt_question_type_chip'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: EklavyaSpacing.space2,
                    vertical: EklavyaSpacing.space1,
                  ),
                  decoration: BoxDecoration(
                    color: EklavyaColors.primary.withAlpha(0x28),
                    borderRadius:
                        BorderRadius.circular(EklavyaShapes.radiusChip),
                  ),
                  child: Text(
                    typeLabel,
                    style: EklavyaTypography.caption.copyWith(
                      color: EklavyaColors.primaryStrong,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (question.subject != null && question.subject!.isNotEmpty)
                  Container(
                    margin: const EdgeInsets.only(right: EklavyaSpacing.space2),
                    padding: const EdgeInsets.symmetric(
                      horizontal: EklavyaSpacing.space2,
                      vertical: EklavyaSpacing.space1,
                    ),
                    decoration: BoxDecoration(
                      color: EklavyaColors.softPink,
                      borderRadius: BorderRadius.circular(EklavyaShapes.radiusS),
                    ),
                    child: Text(
                      question.subject!,
                      style: EklavyaTypography.caption.copyWith(
                        color: EklavyaColors.primaryDeep,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                Container(
                  key: const Key('question_time_spent'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: EklavyaSpacing.space2,
                    vertical: EklavyaSpacing.space1,
                  ),
                  decoration: BoxDecoration(
                    color: EklavyaColors.glassSurface,
                    borderRadius: BorderRadius.circular(EklavyaShapes.radiusS),
                    border: Border.all(color: EklavyaColors.glassBorder),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.timer_outlined,
                        size: 14,
                        color: EklavyaColors.textSecondary,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '${entry.timeSpentSeconds}s',
                        style: EklavyaTypography.caption.copyWith(
                          color: EklavyaColors.textSecondary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: EklavyaSpacing.space3),

        // Question Statement rendered with LatexRenderer
        GlassSurface(
          padding: const EdgeInsets.all(EklavyaSpacing.space4),
          borderRadius: EklavyaShapes.borderRadiusM,
          child: LatexRenderer(
            content: question.statementHtml,
            style: EklavyaTypography.body.copyWith(
              color: EklavyaColors.textPrimary,
              height: 1.5,
            ),
          ),
        ),
        const SizedBox(height: EklavyaSpacing.space4),

        // MCQ Options (emerald tint selected) OR NAT Numeric Keypad
        if (question.type == CbtQuestionType.mcq)
          Column(
            children: [
              for (final option in question.options ?? const <CbtOption>[])
                Padding(
                  padding: const EdgeInsets.only(bottom: EklavyaSpacing.space3),
                  child: _McqOptionTile(
                    key: ValueKey<String>('mcq_option_${option.key}'),
                    option: option,
                    isSelected: selectedOption == option.key,
                    onTap: () => onSelectOption(option.key),
                  ),
                ),
            ],
          )
        else
          CbtNatKeypad(
            value: numericAnswer,
            onChanged: onNumericChanged,
            onApply: onNumericApply,
          ),
      ],
    );
  }
}

class _McqOptionTile extends StatelessWidget {
  const _McqOptionTile({
    super.key,
    required this.option,
    required this.isSelected,
    required this.onTap,
  });

  final CbtOption option;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final bgColor = isSelected
        ? EklavyaColors.success.withAlpha(0x28)
        : EklavyaColors.glassSurface;
    final borderColor =
        isSelected ? EklavyaColors.success : EklavyaColors.glassBorder;

    return Semantics(
      button: true,
      selected: isSelected,
      label: 'Option ${option.key}',
      child: Material(
        color: bgColor,
        borderRadius: BorderRadius.circular(EklavyaShapes.radiusM),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(EklavyaShapes.radiusM),
          child: Container(
            padding: const EdgeInsets.all(EklavyaSpacing.space3),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(EklavyaShapes.radiusM),
              border: Border.all(
                color: borderColor,
                width: isSelected ? 2.0 : 1.0,
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Container(
                  width: 32,
                  height: 32,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: isSelected
                        ? EklavyaColors.success
                        : EklavyaColors.primary.withAlpha(0x28),
                    borderRadius: BorderRadius.circular(EklavyaShapes.radiusS),
                  ),
                  child: Text(
                    option.key,
                    style: EklavyaTypography.body.copyWith(
                      color: isSelected
                          ? Colors.white
                          : EklavyaColors.primaryDeep,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(width: EklavyaSpacing.space3),
                Expanded(
                  child: LatexRenderer(
                    content: option.html,
                    style: EklavyaTypography.body.copyWith(
                      color: EklavyaColors.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
