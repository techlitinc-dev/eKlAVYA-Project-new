import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/design_system/components/error_state.dart';
import '../../../../core/design_system/components/glass_bottom_sheet.dart';
import '../../../../core/design_system/components/glass_button.dart';
import '../../../../core/design_system/components/glass_card.dart';
import '../../../../core/design_system/components/glass_chip.dart';
import '../../../../core/design_system/components/glass_dialog.dart';
import '../../../../core/design_system/components/latex_renderer.dart';
import '../../../../core/design_system/components/status_pill.dart';
import '../../../../core/design_system/glass_background.dart';
import '../../../../core/design_system/tokens/colors.dart';
import '../../../../core/design_system/tokens/shapes.dart';
import '../../../../core/design_system/tokens/spacing.dart';
import '../../../../core/design_system/tokens/typography.dart';
import '../../../../core/network/api_result.dart';
import '../../../analytics/presentation/pages/child_results_page.dart';
import '../../../test_engine/data/models/cbt_models.dart';
import '../../../test_engine/presentation/controllers/test_session_controller.dart';
import '../../../test_engine/presentation/widgets/cbt_nat_keypad.dart';
import '../../../test_engine/presentation/widgets/cbt_palette_grid.dart';
import '../../data/repositories/custom_cbt_submission_gateway.dart';
import '../providers/custom_test_providers.dart';

/// Fullscreen NTA-style CBT runner for Custom Tests reusing the Phase-06
/// [TestSessionController] engine (`Task 11.3`).
class CustomTestRunnerPage extends ConsumerStatefulWidget {
  const CustomTestRunnerPage({super.key, this.testId});

  final String? testId;

  @override
  ConsumerState<CustomTestRunnerPage> createState() =>
      _CustomTestRunnerPageState();
}

class _CustomTestRunnerPageState extends ConsumerState<CustomTestRunnerPage> {
  String? _draftOption;
  String? _draftNumeric;
  int? _syncedIndex;
  String? _syncedTestId;
  String _selectedSection = 'All';
  bool _navigatedToResults = false;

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
    final cbtController =
        ref.read(customCbtSessionControllerProvider.notifier);
    final current = ref.read(customCbtSessionControllerProvider);
    final targetId = widget.testId;
    if (current.hasTest &&
        (targetId == null || current.payload?.testId == targetId)) {
      _syncDraftFromState(current);
      return;
    }

    if (targetId != null && targetId.isNotEmpty) {
      final restored = await cbtController.restore(targetId);
      if (restored) {
        if (mounted) {
          _syncDraftFromState(ref.read(customCbtSessionControllerProvider));
        }
        return;
      }
    }

    final ctgTest = ref.read(ctgControllerProvider).test;
    if (ctgTest != null &&
        (targetId == null || targetId.isEmpty || ctgTest.testId == targetId)) {
      await cbtController.start(customTestToCbtPayload(ctgTest));
      if (mounted) {
        _syncDraftFromState(ref.read(customCbtSessionControllerProvider));
      }
    }
  }

  void _syncDraftFromState(TestSessionState state) {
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

  void _commitAndSaveNext(
    TestSessionController controller,
    TestSessionState state,
  ) {
    final q = state.currentQuestion;
    if (q == null) return;
    if (q.type == CbtQuestionType.mcq) {
      controller.saveAndNext(option: _draftOption);
    } else {
      controller.saveAndNext(numericAnswer: _draftNumeric);
    }
  }

  void _commitAndMarkForReview(
    TestSessionController controller,
    TestSessionState state,
  ) {
    final q = state.currentQuestion;
    if (q == null) return;
    if (q.type == CbtQuestionType.mcq) {
      controller.markForReview(option: _draftOption, advance: true);
    } else {
      controller.markForReview(numericAnswer: _draftNumeric, advance: true);
    }
  }

  void _commitCurrentDraft(
    TestSessionController controller,
    TestSessionState state,
  ) {
    final q = state.currentQuestion;
    final entry = state.currentPaletteEntry;
    if (q == null || entry == null) return;
    final idx = state.currentIndex;
    if (q.type == CbtQuestionType.mcq &&
        _draftOption != null &&
        _draftOption!.isNotEmpty &&
        _draftOption != entry.selectedOption) {
      controller.saveAndNext(option: _draftOption);
      controller.jumpTo(idx);
    } else if (q.type == CbtQuestionType.nat &&
        _draftNumeric != null &&
        _draftNumeric!.isNotEmpty &&
        _draftNumeric != entry.numericAnswer) {
      controller.saveAndNext(numericAnswer: _draftNumeric);
      controller.jumpTo(idx);
    }
  }

  String _clock(int seconds) {
    final m = (seconds ~/ 60).toString().padLeft(2, '0');
    final s = (seconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  List<String> _subjectsOf(CbtTestPayload payload) {
    final seen = <String>[];
    for (final q in payload.questions) {
      final subj = (q.subject ?? '').trim();
      if (subj.isNotEmpty && !seen.contains(subj)) {
        seen.add(subj);
      }
    }
    return seen;
  }

  List<int> _visibleIndicesForSection(CbtTestPayload payload, String section) {
    if (section == 'All') {
      return List<int>.generate(payload.questions.length, (i) => i);
    }
    return [
      for (var i = 0; i < payload.questions.length; i++)
        if ((payload.questions[i].subject ?? '').trim() == section) i,
    ];
  }

  Future<void> _confirmAndSubmit() async {
    final state = ref.read(customCbtSessionControllerProvider);
    final controller = ref.read(customCbtSessionControllerProvider.notifier);
    _commitCurrentDraft(controller, state);
    final latest = ref.read(customCbtSessionControllerProvider);
    final counts = latest.counts;

    final confirmed = await showGlassDialog<bool>(
      context: context,
      title: 'Submit Custom Test?',
      content:
          'Answered: ${counts.answered + counts.answeredAndMarked} • '
          'Not Answered: ${counts.notAnswered} • '
          'Marked: ${counts.markedForReview + counts.answeredAndMarked} • '
          'Not Visited: ${counts.notVisited}',
      confirmLabel: 'Submit Now',
      dismissLabel: 'Continue Test',
    );
    if (confirmed != true || !mounted) return;

    await controller.submit();
    if (!mounted) return;
    final after = ref.read(customCbtSessionControllerProvider);
    if (after.submissionOutcome == CbtSubmissionOutcome.submitted ||
        after.submissionOutcome == CbtSubmissionOutcome.queuedOffline) {
      await _navigateToAnalysis(after.payload!.testId);
    }
  }

  Future<void> _navigateToAnalysis(String testId) async {
    if (_navigatedToResults || !mounted) return;
    _navigatedToResults = true;

    Map<String, dynamic>? initialPayload;
    final analysisRes =
        await ref.read(customTestRepositoryProvider).getAnalysis(testId);
    if (analysisRes case ApiSuccess(:final data)) {
      initialPayload = customAnalysisToReportPayload(data);
    }

    if (!mounted) return;
    await Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => ChildResultsPage(
          analyticsId: testId,
          initialReportPayload: initialPayload,
        ),
      ),
    );
  }

  void _openPaletteSheet(BuildContext context) {
    final state = ref.read(customCbtSessionControllerProvider);
    final payload = state.payload;
    if (payload == null) return;
    final subjects = _subjectsOf(payload);

    showGlassBottomSheet<void>(
      context: context,
      title: 'Question Palette',
      child: StatefulBuilder(
        builder: (sheetCtx, setSheetState) {
          final visible = _visibleIndicesForSection(payload, _selectedSection);
          return SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (subjects.length > 1) ...[
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final sec in ['All', ...subjects]) ...[
                          GlassChip(
                            key: Key('custom_palette_tab_$sec'),
                            label: sec,
                            isSelected: _selectedSection == sec,
                            onSelected: (_) {
                              setState(() => _selectedSection = sec);
                              setSheetState(() {});
                            },
                          ),
                          const SizedBox(width: EklavyaSpacing.space2),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: EklavyaSpacing.space3),
                ],
                CbtPaletteGrid(
                  questions: payload.questions,
                  palette: state.palette,
                  currentIndex: state.currentIndex,
                  counts: state.counts,
                  visibleIndices: visible,
                  onSelectQuestion: (idx) {
                    ref
                        .read(customCbtSessionControllerProvider.notifier)
                        .jumpTo(idx);
                    Navigator.of(sheetCtx).pop();
                  },
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(customCbtSessionControllerProvider);
    final controller = ref.read(customCbtSessionControllerProvider.notifier);
    final payload = state.payload;

    if (payload == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Custom Test')),
        body: GlassBackground(
          child: ErrorState(
            title: 'Test payload unavailable',
            message: widget.testId != null
                ? 'Restoring your saved test…'
                : 'Generate a custom test first, or restore an in-progress session.',
            onRetry: _ensureHydrated,
          ),
        ),
      );
    }

    _syncDraftFromState(state);

    final q = state.currentQuestion!;
    final idx = state.currentIndex;
    final isLast = idx == payload.questions.length - 1;
    final subjects = _subjectsOf(payload);
    final negativeLabel = q.marksNegative < 0
        ? '${q.marksNegative}'
        : (q.marksNegative == 0 ? '0' : '-${q.marksNegative}');
    final markingLabel = '+${q.marksCorrect} / $negativeLabel';

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text('Q${idx + 1} / ${payload.questions.length}'),
        backgroundColor: Colors.transparent,
        elevation: 0,
        actions: [
          IconButton(
            key: const Key('custom_palette_open_btn'),
            icon: const Icon(Icons.grid_view_rounded),
            tooltip: 'Question Palette',
            onPressed: () => _openPaletteSheet(context),
          ),
          Padding(
            padding: const EdgeInsets.only(right: EklavyaSpacing.space3),
            child: Center(
              child: RepaintBoundary(
                child: StatusPill(
                  key: const Key('custom_runner_timer'),
                  label: _clock(state.remainingSeconds),
                  type: state.remainingSeconds < 300
                      ? StatusPillType.error
                      : StatusPillType.info,
                ),
              ),
            ),
          ),
        ],
      ),
      body: GlassBackground(
        child: SafeArea(
          child: Column(
            children: [
              // Exam-derived marking scheme banner + section indicator
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: EklavyaSpacing.space4,
                ),
                child: Row(
                  children: [
                    StatusPill(
                      key: const Key('custom_marking_banner'),
                      label: 'Marking: $markingLabel',
                      type: StatusPillType.info,
                    ),
                    const SizedBox(width: EklavyaSpacing.space2),
                    if ((q.subject ?? '').isNotEmpty)
                      StatusPill(
                        label: q.subject!,
                        type: StatusPillType.neutral,
                      ),
                  ],
                ),
              ),
              if (subjects.length > 1)
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    EklavyaSpacing.space4,
                    EklavyaSpacing.space2,
                    EklavyaSpacing.space4,
                    0,
                  ),
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final sec in ['All', ...subjects]) ...[
                          GlassChip(
                            key: Key('custom_section_tab_$sec'),
                            label: sec,
                            isSelected: _selectedSection == sec,
                            onSelected: (_) =>
                                setState(() => _selectedSection = sec),
                          ),
                          const SizedBox(width: EklavyaSpacing.space2),
                        ],
                      ],
                    ),
                  ),
                ),

              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(EklavyaSpacing.space4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      RepaintBoundary(
                        key: const Key('custom_question_repaint_boundary'),
                        child: GlassCard(
                          child: LatexRenderer(
                            content: q.statementHtml,
                            style: EklavyaTypography.body.copyWith(
                              color: EklavyaColors.textPrimary,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: EklavyaSpacing.space3),
                      if (q.type == CbtQuestionType.mcq)
                        ...(q.options ?? const <CbtOption>[]).map((opt) {
                          final selected = _draftOption == opt.key;
                          return Padding(
                            padding: const EdgeInsets.only(
                              bottom: EklavyaSpacing.space2,
                            ),
                            child: GestureDetector(
                              key: Key('custom_mcq_opt_${opt.key}'),
                              onTap: () =>
                                  setState(() => _draftOption = opt.key),
                              child: GlassCard(
                                padding: const EdgeInsets.all(
                                  EklavyaSpacing.space3,
                                ),
                                borderColor: selected
                                    ? EklavyaColors.primaryStrong
                                    : null,
                                child: Row(
                                  children: [
                                    Container(
                                      width: 28,
                                      height: 28,
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                        color: selected
                                            ? EklavyaColors.primaryStrong
                                            : EklavyaColors.glassSurface,
                                        borderRadius: BorderRadius.circular(
                                          EklavyaShapes.radiusS,
                                        ),
                                      ),
                                      child: Text(
                                        opt.key,
                                        style: EklavyaTypography.caption.copyWith(
                                          color: selected
                                              ? Colors.white
                                              : EklavyaColors.textPrimary,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: EklavyaSpacing.space3),
                                    Expanded(
                                      child: LatexRenderer(
                                        content: opt.html,
                                        style: EklavyaTypography.bodySmall
                                            .copyWith(
                                          color: EklavyaColors.textPrimary,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        })
                      else
                        CbtNatKeypad(
                          value: _draftNumeric ?? '',
                          onChanged: (val) =>
                              setState(() => _draftNumeric = val),
                          onApply: (val) {
                            setState(() => _draftNumeric = val);
                            controller.saveAndNext(numericAnswer: val);
                          },
                        ),
                    ],
                  ),
                ),
              ),

              // Bottom action bar
              Padding(
                padding: const EdgeInsets.all(EklavyaSpacing.space3),
                child: Wrap(
                  spacing: EklavyaSpacing.space2,
                  runSpacing: EklavyaSpacing.space2,
                  alignment: WrapAlignment.spaceBetween,
                  children: [
                    GlassButton(
                      key: const Key('custom_clear_btn'),
                      text: 'Clear',
                      variant: GlassButtonVariant.ghost,
                      onPressed: () {
                        setState(() {
                          _draftOption = null;
                          _draftNumeric = null;
                        });
                        controller.clearResponse();
                      },
                    ),
                    GlassButton(
                      key: const Key('custom_mark_next_btn'),
                      text: 'Mark & Next',
                      variant: GlassButtonVariant.secondary,
                      onPressed: () {
                        _commitAndMarkForReview(controller, state);
                      },
                    ),
                    GlassButton(
                      key: const Key('custom_save_next_btn'),
                      text: isLast ? 'Save' : 'Save & Next',
                      variant: GlassButtonVariant.primary,
                      onPressed: () {
                        _commitAndSaveNext(controller, state);
                      },
                    ),
                    GlassButton(
                      key: const Key('custom_submit_btn'),
                      text: state.submissionOutcome ==
                              CbtSubmissionOutcome.submitting
                          ? 'Submitting…'
                          : 'Submit',
                      variant: GlassButtonVariant.primary,
                      isLoading: state.submissionOutcome ==
                          CbtSubmissionOutcome.submitting,
                      onPressed: state.submissionOutcome ==
                              CbtSubmissionOutcome.submitting
                          ? null
                          : _confirmAndSubmit,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
