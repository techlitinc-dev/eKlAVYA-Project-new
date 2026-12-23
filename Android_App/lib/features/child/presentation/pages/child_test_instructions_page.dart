import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/design_system/components/empty_state.dart';
import '../../../../core/design_system/components/error_state.dart';
import '../../../../core/design_system/components/glass_button.dart';
import '../../../../core/design_system/components/glass_card.dart';
import '../../../../core/design_system/components/glass_dialog.dart';
import '../../../../core/design_system/components/skeleton_loader.dart';
import '../../../../core/design_system/glass_background.dart';
import '../../../../core/design_system/tokens/colors.dart';
import '../../../../core/design_system/tokens/shapes.dart';
import '../../../../core/design_system/tokens/spacing.dart';
import '../../../../core/design_system/tokens/typography.dart';
import '../../../../core/session/session_providers.dart';
import '../../../../core/utils/text_formatter.dart';
import '../../../../router/routes.dart';
import '../../../test_engine/data/datasources/cbt_local_store.dart';
import '../../../test_engine/data/models/cbt_models.dart';
import '../../../test_engine/presentation/providers/test_engine_providers.dart';
import '../controllers/test_session_controller.dart';
import '../providers/diagnostic_test_providers.dart';

/// Test instructions, syllabus overview, rules, and resume/restart screen (§7.1).
class ChildTestInstructionsPage extends ConsumerStatefulWidget {
  const ChildTestInstructionsPage({
    super.key,
    required this.testId,
    this.examType,
    this.examDate,
  });

  final String testId;
  final String? examType;
  final String? examDate;

  @override
  ConsumerState<ChildTestInstructionsPage> createState() =>
      _ChildTestInstructionsPageState();
}

class _ChildTestInstructionsPageState
    extends ConsumerState<ChildTestInstructionsPage> {
  bool _hasEngineSavedSession = false;
  bool _isLaunching = false;
  String? _checkedOwnerKey;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await ref
          .read(testSessionControllerProvider(widget.testId).notifier)
          .init(widget.testId);
      if (mounted) {
        await _checkEngineSavedSession();
      }
    });
  }

  CbtLocalStore? _tryReadCbtStore() {
    try {
      return ref.read(cbtLocalStoreProvider);
    } catch (_) {
      return null;
    }
  }

  String _resolveStudentId(TestSessionState state) {
    if (state.studentId.isNotEmpty) return state.studentId;
    try {
      final session = ref.read(sessionManagerProvider).currentSession;
      return session?.childId ?? session?.actorId ?? '';
    } catch (_) {
      return '';
    }
  }

  Future<void> _checkEngineSavedSession() async {
    final store = _tryReadCbtStore();
    if (store == null) return;
    final state = ref.read(testSessionControllerProvider(widget.testId));
    final studentId = _resolveStudentId(state);
    if (studentId.isEmpty) return;

    final hasSaved = await store.hasSavedSession(
      studentId: studentId,
      testId: widget.testId,
    );
    if (!mounted) return;
    setState(() {
      _hasEngineSavedSession = hasSaved;
      _checkedOwnerKey = '$studentId:${widget.testId}';
    });
  }

  Future<void> _launchFreshTest(
    BuildContext context,
    TestSessionController controller,
    TestSessionState state,
  ) async {
    if (_isLaunching) return;
    setState(() => _isLaunching = true);
    try {
      await controller.startTest(resume: false);
      final latestState = ref.read(testSessionControllerProvider(widget.testId));
      final diagnosticTest = latestState.test ?? state.test;

      final store = _tryReadCbtStore();
      if (store != null && diagnosticTest != null) {
        final payload = CbtTestPayload.fromDiagnosticTest(diagnosticTest);
        await ref
            .read(cbtSessionControllerProvider.notifier)
            .start(payload, forceRestart: true);
      }

      if (!context.mounted) return;
      await context.push(AppRoutes.childTestRunnerPath(widget.testId));
      if (mounted) {
        unawaited(_checkEngineSavedSession());
      }
    } finally {
      if (mounted) {
        setState(() => _isLaunching = false);
      }
    }
  }

  Future<void> _handleResumeTest(
    BuildContext context,
    TestSessionController controller,
  ) async {
    if (_isLaunching) return;
    setState(() => _isLaunching = true);
    try {
      final store = _tryReadCbtStore();
      if (store != null && _hasEngineSavedSession) {
        await ref
            .read(cbtSessionControllerProvider.notifier)
            .restore(widget.testId);
      }
      await controller.startTest(resume: true);
      if (!context.mounted) return;
      await context.push(AppRoutes.childTestRunnerPath(widget.testId));
      if (mounted) {
        unawaited(_checkEngineSavedSession());
      }
    } finally {
      if (mounted) {
        setState(() => _isLaunching = false);
      }
    }
  }

  Future<void> _handleRestartTest(
    BuildContext context,
    TestSessionController controller,
    TestSessionState state,
  ) async {
    if (_isLaunching) return;
    final store = _tryReadCbtStore();
    final studentId = _resolveStudentId(state);
    if (store != null && studentId.isNotEmpty) {
      await store.clear(studentId: studentId, testId: widget.testId);
    }
    await controller.discardProgress();
    if (mounted) {
      setState(() => _hasEngineSavedSession = false);
    }
    if (!context.mounted) return;
    await _launchFreshTest(context, controller, state);
  }

  void _showStartConfirmation(BuildContext context, TestSessionState state) {
    final controller =
        ref.read(testSessionControllerProvider(widget.testId).notifier);
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) {
        return GlassDialog(
          title: 'Start Test?',
          content:
              'The test timer begins immediately and runs for ${state.test?.durationMinutes ?? 180} minutes. Answers will be auto-submitted when the timer expires. Make sure you are ready.',
          confirmLabel: 'Start Test',
          dismissLabel: 'Cancel',
          onConfirm: () async {
            Navigator.of(dialogCtx).pop();
            await _launchFreshTest(context, controller, state);
          },
          onDismiss: () => Navigator.of(dialogCtx).pop(),
        );
      },
    );
  }

  List<String> _extractSyllabusTopics(TestSessionState state) {
    final test = state.test;
    if (test == null) return const <String>[];

    final topics = <String>{};
    for (final q in state.allQuestions) {
      final topic = q.topic?.trim();
      if (topic != null && topic.isNotEmpty) {
        topics.add(topic);
      }
    }
    if (topics.isEmpty) {
      for (final section in test.sections) {
        final subject = section.subject.trim();
        if (subject.isNotEmpty) {
          topics.add(subject);
        }
      }
    }
    return topics.toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(testSessionControllerProvider(widget.testId));
    final controller =
        ref.read(testSessionControllerProvider(widget.testId).notifier);

    final effectiveStudentId = _resolveStudentId(state);
    final ownerKey = '$effectiveStudentId:${widget.testId}';
    if ((state.status == TestSessionStatus.instructions ||
            state.status == TestSessionStatus.inProgress) &&
        effectiveStudentId.isNotEmpty &&
        _checkedOwnerKey != ownerKey) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          unawaited(_checkEngineSavedSession());
        }
      });
    }

    final hasSavedSession = state.hasSavedProgress || _hasEngineSavedSession;
    final syllabusTopics = _extractSyllabusTopics(state);

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        title: const Text('Test Instructions'),
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          tooltip: 'Back to Dashboard',
          onPressed: () => context.go(AppRoutes.childDashboard),
        ),
      ),
      body: GlassBackground(
        child: SafeArea(
          child: switch (state.status) {
            TestSessionStatus.initial || TestSessionStatus.loading =>
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(EklavyaSpacing.space6),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SkeletonLoader(
                        width: double.infinity,
                        height: 120,
                        borderRadius: EklavyaShapes.radiusM,
                      ),
                      SizedBox(height: EklavyaSpacing.space4),
                      SkeletonLoader(
                        width: double.infinity,
                        height: 200,
                        borderRadius: EklavyaShapes.radiusM,
                      ),
                    ],
                  ),
                ),
              ),
            TestSessionStatus.unavailableBackendPending => EmptyState(
                icon: Icons.cloud_off_outlined,
                title: 'Test unavailable — backend change pending',
                message:
                    'The diagnostic test service requires a backend change (Gap #4 / Gap #7). Live questions cannot be loaded at this time.',
                actionLabel: 'Retry',
                onAction: () => controller.init(widget.testId),
              ),
            TestSessionStatus.ineligibleCompleted => EmptyState(
                icon: Icons.task_alt_outlined,
                title: 'Already completed',
                message:
                    'This diagnostic test has already been completed and submitted.',
                actionLabel: 'Back to Dashboard',
                onAction: () => context.go(AppRoutes.childDashboard),
              ),
            TestSessionStatus.ineligibleNotYetAvailable => EmptyState(
                icon: Icons.lock_clock_outlined,
                title: 'Not yet available',
                message: state.opensAt != null
                    ? 'This test opens on ${state.opensAt!.toLocal().toString().split('.').first}.'
                    : 'This test is not yet open.',
                actionLabel: 'Back to Dashboard',
                onAction: () => context.go(AppRoutes.childDashboard),
              ),
            TestSessionStatus.ineligibleGeneric => ErrorState(
                title: 'Cannot load test',
                message: state.errorMessage ??
                    'Unable to retrieve test details. Please try again later.',
                onRetry: () => controller.init(widget.testId),
              ),
            TestSessionStatus.instructions ||
            TestSessionStatus.inProgress =>
              SingleChildScrollView(
                padding: const EdgeInsets.all(EklavyaSpacing.space4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Test metadata glass card
                    GlassCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  EklavyaTextFormatter.formatExam(
                                    widget.examType ?? state.metadata?.examType,
                                    fallback: 'Diagnostic Test',
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                  style: EklavyaTypography.caption.copyWith(
                                    color: EklavyaColors.primaryVariant,
                                    fontWeight: FontWeight.bold,
                                    letterSpacing: 1.0,
                                  ),
                                ),
                              ),
                              const SizedBox(width: EklavyaSpacing.space2),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: EklavyaSpacing.space2,
                                  vertical: EklavyaSpacing.space1,
                                ),
                                decoration: BoxDecoration(
                                  color: EklavyaColors.primary.withAlpha(0x28),
                                  borderRadius: BorderRadius.circular(
                                    EklavyaShapes.radiusS,
                                  ),
                                ),
                                child: Text(
                                  'ID: ${widget.testId}',
                                  style: EklavyaTypography.caption.copyWith(
                                    color: EklavyaColors.textSecondary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: EklavyaSpacing.space3),
                          Text(
                            'Diagnostic Assessment',
                            style: EklavyaTypography.h1.copyWith(
                              color: EklavyaColors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: EklavyaSpacing.space1),
                          Text(
                            'Official timed benchmark to evaluate topic mastery, time-management, and predicted exam percentile.',
                            style: EklavyaTypography.body.copyWith(
                              color: EklavyaColors.textSecondary,
                              fontSize: 13,
                            ),
                          ),
                          const SizedBox(height: EklavyaSpacing.space4),
                          Wrap(
                            spacing: EklavyaSpacing.space4,
                            runSpacing: EklavyaSpacing.space2,
                            children: [
                              _FactChip(
                                icon: Icons.timer_outlined,
                                label:
                                    '${state.test?.durationMinutes ?? 180} Minutes',
                              ),
                              _FactChip(
                                icon: Icons.help_outline,
                                label:
                                    '${state.totalQuestionsCount} Questions',
                              ),
                              _FactChip(
                                icon: Icons.military_tech_outlined,
                                label:
                                    '${state.test?.totalMarks ?? 0} Total Marks',
                              ),
                              _FactChip(
                                icon: Icons.grading_outlined,
                                label: 'Scheme: ${state.markingSchemeText}',
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),

                    // Resume / Restart banner when stored in-progress session exists
                    if (hasSavedSession) ...[
                      const SizedBox(height: EklavyaSpacing.space4),
                      GlassCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Icon(
                                  Icons.restore,
                                  color: EklavyaColors.warning,
                                ),
                                const SizedBox(width: EklavyaSpacing.space2),
                                Text(
                                  'Incomplete Attempt Detected',
                                  style: EklavyaTypography.h2.copyWith(
                                    color: EklavyaColors.textPrimary,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: EklavyaSpacing.space2),
                            Text(
                              'You have locally saved answers on this device. Resume where you left off or restart fresh.',
                              style: EklavyaTypography.body.copyWith(
                                color: EklavyaColors.textSecondary,
                              ),
                            ),
                            const SizedBox(height: EklavyaSpacing.space3),
                            Row(
                              children: [
                                Expanded(
                                  child: GlassButton(
                                    label: 'Resume Test',
                                    variant: GlassButtonVariant.primary,
                                    enabled: !_isLaunching,
                                    onPressed: () =>
                                        _handleResumeTest(context, controller),
                                  ),
                                ),
                                const SizedBox(width: EklavyaSpacing.space3),
                                Expanded(
                                  child: GlassButton(
                                    label: 'Restart',
                                    variant: GlassButtonVariant.secondary,
                                    enabled: !_isLaunching,
                                    onPressed: () => _handleRestartTest(
                                      context,
                                      controller,
                                      state,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],

                    // Syllabus topics chips
                    if (syllabusTopics.isNotEmpty) ...[
                      const SizedBox(height: EklavyaSpacing.space4),
                      GlassCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Syllabus Topics',
                              style: EklavyaTypography.h2.copyWith(
                                color: EklavyaColors.textPrimary,
                              ),
                            ),
                            const SizedBox(height: EklavyaSpacing.space2),
                            Wrap(
                              spacing: EklavyaSpacing.space2,
                              runSpacing: EklavyaSpacing.space2,
                              children: syllabusTopics
                                  .map(
                                    (topic) => Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: EklavyaSpacing.space3,
                                        vertical: EklavyaSpacing.space1,
                                      ),
                                      decoration: BoxDecoration(
                                        color: EklavyaColors.primary
                                            .withAlpha(0x22),
                                        borderRadius: BorderRadius.circular(
                                          EklavyaShapes.radiusChip,
                                        ),
                                        border: Border.all(
                                          color: EklavyaColors.primary
                                              .withAlpha(0x55),
                                        ),
                                      ),
                                      child: Text(
                                        topic,
                                        style: EklavyaTypography.caption
                                            .copyWith(
                                          color: EklavyaColors.textPrimary,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  )
                                  .toList(growable: false),
                            ),
                          ],
                        ),
                      ),
                    ],

                    const SizedBox(height: EklavyaSpacing.space4),

                    // General Instructions & Rules list (web copy parity)
                    GlassCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'General Instructions',
                            style: EklavyaTypography.h2.copyWith(
                              color: EklavyaColors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: EklavyaSpacing.space2),
                          Text(
                            state.test?.instructions ??
                                'Read each question carefully before choosing an option. Each question carries marks per the marking scheme.',
                            style: EklavyaTypography.body.copyWith(
                              color: EklavyaColors.textSecondary,
                            ),
                          ),
                          const SizedBox(height: EklavyaSpacing.space3),
                          const _RuleItem(
                            number: 1,
                            text:
                                'Correct answers earn positive marks and incorrect MCQ responses deduct negative marks as shown in the marking scheme.',
                          ),
                          const _RuleItem(
                            number: 2,
                            text:
                                'The countdown timer runs continuously and will automatically submit your responses when time reaches 00:00.',
                          ),
                          const _RuleItem(
                            number: 3,
                            text:
                                'Use Save & Next, Mark for Review & Next, Clear Response, and the question palette to track progress across all sections.',
                          ),
                          const _RuleItem(
                            number: 4,
                            text:
                                'Answers are safely auto-saved locally on this device so brief network drops will not lose your progress.',
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: EklavyaSpacing.space4),

                    // Sections distribution card
                    if (state.test != null &&
                        state.test!.sections.isNotEmpty) ...[
                      GlassCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Sections (${state.test!.sections.length})',
                              style: EklavyaTypography.h2.copyWith(
                                color: EklavyaColors.textPrimary,
                              ),
                            ),
                            const SizedBox(height: EklavyaSpacing.space2),
                            for (final section in state.test!.sections)
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: EklavyaSpacing.space1,
                                ),
                                child: Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Expanded(
                                      child: Text(
                                        '${section.sectionName} (${section.subject})',
                                        style: EklavyaTypography.body.copyWith(
                                          fontWeight: FontWeight.w600,
                                          color: EklavyaColors.textPrimary,
                                        ),
                                      ),
                                    ),
                                    Text(
                                      '${section.questions.length} Qs • ${section.totalMarks} Marks',
                                      style: EklavyaTypography.caption.copyWith(
                                        color: EklavyaColors.primaryVariant,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: EklavyaSpacing.space4),
                    ],

                    // Candidate Declarations Checklist (§7.1, web parity)
                    GlassCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Candidate Declarations',
                            style: EklavyaTypography.h2.copyWith(
                              color: EklavyaColors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: EklavyaSpacing.space1),
                          Text(
                            'Please verify and check all 4 mandatory conditions before commencing your examination:',
                            style: EklavyaTypography.caption.copyWith(
                              color: EklavyaColors.textSecondary,
                            ),
                          ),
                          const SizedBox(height: EklavyaSpacing.space3),
                          _DeclarationRow(
                            value: state.declarationNonCheating,
                            label:
                                '1. Academic Honesty Declaration: I declare that I will take this test independently without unauthorized assistance, notes, or reference materials.',
                            onChanged: (v) => controller
                                .setDeclarationNonCheating(v ?? false),
                          ),
                          _DeclarationRow(
                            value: state.declarationDevice,
                            label:
                                '2. Device Readiness: I confirm that my device has sufficient battery life, active display, and a stable internet connection.',
                            onChanged: (v) =>
                                controller.setDeclarationDevice(v ?? false),
                          ),
                          _DeclarationRow(
                            value: state.declarationTiming,
                            label:
                                '3. Continuous Timer & Auto-Submit: I understand that the examination clock runs continuously and all answered selections will be automatically submitted at 00:00.',
                            onChanged: (v) =>
                                controller.setDeclarationTiming(v ?? false),
                          ),
                          _DeclarationRow(
                            value: state.declarationGuardian,
                            label:
                                '4. Guardian Consent: I confirm that my parent or guardian has scheduled and authorized this diagnostic benchmark attempt.',
                            onChanged: (v) =>
                                controller.setDeclarationGuardian(v ?? false),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: EklavyaSpacing.space6),

                    // Start Test CTA
                    GlassButton(
                      label: _isLaunching ? 'Starting...' : 'Start Test',
                      variant: GlassButtonVariant.primary,
                      enabled: state.allDeclarationsChecked && !_isLaunching,
                      onPressed: () => _showStartConfirmation(context, state),
                    ),

                    const SizedBox(height: EklavyaSpacing.space6),
                  ],
                ),
              ),
            _ => Center(
                child: GlassButton(
                  label: 'View Submission Status',
                  onPressed: () => context.push(
                    AppRoutes.childSubmissionStatusPath(widget.testId),
                  ),
                ),
              ),
          },
        ),
      ),
    );
  }
}

class _FactChip extends StatelessWidget {
  const _FactChip({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: EklavyaColors.primaryVariant),
        const SizedBox(width: EklavyaSpacing.space1),
        Text(
          label,
          style: EklavyaTypography.caption.copyWith(
            color: EklavyaColors.textPrimary,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }
}

class _RuleItem extends StatelessWidget {
  const _RuleItem({required this.number, required this.text});

  final int number;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: EklavyaSpacing.space2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 20,
            height: 20,
            alignment: Alignment.center,
            margin: const EdgeInsets.only(top: 1),
            decoration: BoxDecoration(
              color: EklavyaColors.primary.withAlpha(0x24),
              borderRadius: BorderRadius.circular(EklavyaShapes.radiusChip),
            ),
            child: Text(
              '$number',
              style: EklavyaTypography.caption.copyWith(
                color: EklavyaColors.primaryVariant,
                fontWeight: FontWeight.w700,
                fontSize: 11,
              ),
            ),
          ),
          const SizedBox(width: EklavyaSpacing.space2),
          Expanded(
            child: Text(
              text,
              style: EklavyaTypography.body.copyWith(
                color: EklavyaColors.textSecondary,
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DeclarationRow extends StatelessWidget {
  const _DeclarationRow({
    required this.value,
    required this.label,
    required this.onChanged,
  });

  final bool value;
  final String label;
  final ValueChanged<bool?> onChanged;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: label,
      checked: value,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minHeight: EklavyaSpacing.minTouchTarget,
        ),
        child: InkWell(
          onTap: () => onChanged(!value),
          borderRadius: BorderRadius.circular(EklavyaShapes.radiusS),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              vertical: EklavyaSpacing.space1,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Checkbox(
                  value: value,
                  onChanged: onChanged,
                  activeColor: EklavyaColors.primary,
                  checkColor: Colors.white,
                ),
                const SizedBox(width: EklavyaSpacing.space1),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 12.0),
                    child: Text(
                      label,
                      style: EklavyaTypography.body.copyWith(
                        color: EklavyaColors.textPrimary,
                        fontSize: 13,
                      ),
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
