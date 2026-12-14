import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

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
import '../../../../router/routes.dart';
import '../controllers/test_session_controller.dart';
import '../providers/diagnostic_test_providers.dart';

/// Test instructions, eligibility verification, and declarations screen (§7.1).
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
  @override
  void initState() {
    super.initState();
    // Ensure session is initialized
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(testSessionControllerProvider(widget.testId).notifier).init(widget.testId);
    });
  }

  void _showStartConfirmation(BuildContext context, TestSessionState state) {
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
            await ref
                .read(testSessionControllerProvider(widget.testId).notifier)
                .startTest(resume: false);
            if (context.mounted) {
              context.go(AppRoutes.childTestRunnerPath(widget.testId));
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
            TestSessionStatus.initial ||
            TestSessionStatus.loading =>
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

            // Capability gate (§6): TestUnavailableEmptyState
            TestSessionStatus.unavailableBackendPending =>
              EmptyState(
                icon: Icons.cloud_off_outlined,
                title: 'Test unavailable — backend change pending',
                message:
                    'The diagnostic test service requires a backend change (Gap #4 / Gap #7). Live questions cannot be loaded at this time.',
                actionLabel: 'Retry',
                onAction: () => controller.init(widget.testId),
              ),

            // Already completed (§5.2)
            TestSessionStatus.ineligibleCompleted =>
              EmptyState(
                icon: Icons.task_alt_outlined,
                title: 'Already completed',
                message:
                    'This diagnostic test has already been completed and submitted.',
                actionLabel: 'Back to Dashboard',
                onAction: () => context.go(AppRoutes.childDashboard),
              ),

            // Not yet open (§5.2)
            TestSessionStatus.ineligibleNotYetAvailable =>
              EmptyState(
                icon: Icons.lock_clock_outlined,
                title: 'Not yet available',
                message: state.opensAt != null
                    ? 'This test opens on ${state.opensAt!.toLocal().toString().split('.').first}.'
                    : 'This test is not yet open.',
                actionLabel: 'Back to Dashboard',
                onAction: () => context.go(AppRoutes.childDashboard),
              ),

            // Ineligible / Generic error
            TestSessionStatus.ineligibleGeneric =>
              ErrorState(
                title: 'Cannot load test',
                message: state.errorMessage ??
                    'Unable to retrieve test details. Please try again later.',
                onRetry: () => controller.init(widget.testId),
              ),

            // Active instructions
            TestSessionStatus.instructions =>
              SingleChildScrollView(
                padding: const EdgeInsets.all(EklavyaSpacing.space4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Header card
                    GlassCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                widget.examType ??
                                    state.metadata?.examType ??
                                    'DIAGNOSTIC TEST',
                                style: EklavyaTypography.caption.copyWith(
                                  color: EklavyaColors.primaryVariant,
                                  fontWeight: FontWeight.bold,
                                  letterSpacing: 1.2,
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: EklavyaSpacing.space2,
                                  vertical: EklavyaSpacing.space1,
                                ),
                                decoration: BoxDecoration(
                                  color: EklavyaColors.primary.withAlpha(0x28),
                                  borderRadius: BorderRadius.circular(
                                      EklavyaShapes.radiusS),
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
                          const SizedBox(height: EklavyaSpacing.space4),
                          // Key facts row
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
                                label:
                                    'Scheme: ${state.markingSchemeText}',
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),

                    // Saved progress banner (if resuming)
                    if (state.hasSavedProgress) ...[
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
                              'You have locally saved answers on this device. Would you like to resume your previous attempt?',
                              style: EklavyaTypography.body.copyWith(
                                color: EklavyaColors.textSecondary,
                              ),
                            ),
                            const SizedBox(height: EklavyaSpacing.space3),
                            Row(
                              children: [
                                Expanded(
                                  child: GlassButton(
                                    label: 'Resume Attempt',
                                    onPressed: () async {
                                      await controller.startTest(resume: true);
                                      if (context.mounted) {
                                        context.go(
                                            AppRoutes.childTestRunnerPath(
                                                widget.testId));
                                      }
                                    },
                                  ),
                                ),
                                const SizedBox(width: EklavyaSpacing.space3),
                                Expanded(
                                  child: GlassButton(
                                    label: 'Discard',
                                    variant: GlassButtonVariant.secondary,
                                    onPressed: () =>
                                        controller.discardProgress(),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],

                    const SizedBox(height: EklavyaSpacing.space4),

                    // General Instructions Card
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
                        ],
                      ),
                    ),

                    const SizedBox(height: EklavyaSpacing.space4),

                    // Sections Card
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
                            for (final section in state.test!.sections) ...[
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                    vertical: EklavyaSpacing.space1),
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
                                      style:
                                          EklavyaTypography.caption.copyWith(
                                        color: EklavyaColors.primaryVariant,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: EklavyaSpacing.space4),
                    ],

                    // Declarations Checklist (§7.1)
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
                            'Check all 4 statements before starting the test:',
                            style: EklavyaTypography.caption.copyWith(
                              color: EklavyaColors.textSecondary,
                            ),
                          ),
                          const SizedBox(height: EklavyaSpacing.space3),
                          _DeclarationRow(
                            value: state.declarationNonCheating,
                            label:
                                'I declare that I will take this test without unauthorized assistance or reference materials.',
                            onChanged: (v) =>
                                controller.setDeclarationNonCheating(v ?? false),
                          ),
                          _DeclarationRow(
                            value: state.declarationDevice,
                            label:
                                'I confirm that my device has sufficient battery and a stable internet connection.',
                            onChanged: (v) =>
                                controller.setDeclarationDevice(v ?? false),
                          ),
                          _DeclarationRow(
                            value: state.declarationTiming,
                            label:
                                'I understand that the timer will run continuously and answers will be auto-submitted at 00:00.',
                            onChanged: (v) =>
                                controller.setDeclarationTiming(v ?? false),
                          ),
                          _DeclarationRow(
                            value: state.declarationGuardian,
                            label:
                                'I confirm that my parent or guardian has permitted this test attempt.',
                            onChanged: (v) =>
                                controller.setDeclarationGuardian(v ?? false),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: EklavyaSpacing.space6),

                    // Start Test Button
                    GlassButton(
                      label: 'Start Test',
                      variant: GlassButtonVariant.primary,
                      enabled: state.allDeclarationsChecked,
                      onPressed: () => _showStartConfirmation(context, state),
                    ),

                    const SizedBox(height: EklavyaSpacing.space6),
                  ],
                ),
              ),

            // In progress or submitted already
            _ => Center(
                child: GlassButton(
                  label: 'Proceed to Test Runner',
                  onPressed: () => context
                      .go(AppRoutes.childTestRunnerPath(widget.testId)),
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
        constraints: const BoxConstraints(minHeight: EklavyaSpacing.minTouchTarget),
        child: InkWell(
          onTap: () => onChanged(!value),
          borderRadius: BorderRadius.circular(EklavyaShapes.radiusS),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: EklavyaSpacing.space1),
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
