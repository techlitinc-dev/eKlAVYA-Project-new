import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/design_system/components/glass_button.dart';
import '../../../../core/design_system/components/glass_card.dart';
import '../../../../core/design_system/components/result_card.dart';
import '../../../../core/design_system/glass_background.dart';
import '../../../../core/design_system/tokens/colors.dart';
import '../../../../core/design_system/tokens/shapes.dart';
import '../../../../core/design_system/tokens/spacing.dart';
import '../../../../core/design_system/tokens/typography.dart';
import '../../../../router/routes.dart';
import '../controllers/test_session_controller.dart';
import '../providers/diagnostic_test_providers.dart';

/// Screen presenting submission progress, submission results, or failure states (§7.4 & §7.5).
class ChildSubmissionStatusPage extends ConsumerWidget {
  const ChildSubmissionStatusPage({
    super.key,
    required this.testId,
  });

  final String testId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(testSessionControllerProvider(testId));
    final controller =
        ref.read(testSessionControllerProvider(testId).notifier);

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        title: Text(
          state.status == TestSessionStatus.submitted
              ? 'Test Results'
              : 'Submission Status',
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        automaticallyImplyLeading: false,
      ),
      body: GlassBackground(
        child: SafeArea(
          child: switch (state.status) {
            // 1. Submitting state (§7.4)
            TestSessionStatus.submitting => const _SubmissionInProgressView(),

            // 2. Submission Failed state (§7.4)
            TestSessionStatus.submissionFailed => _SubmissionFailedView(
                testId: testId,
                errorMessage: state.errorMessage,
                onRetry: () => controller.retrySubmission(),
              ),

            // 3. Submitted / Success state (§7.5)
            TestSessionStatus.submitted => _SubmissionResultView(
                testId: testId,
                state: state,
              ),

            // Fallback for unexpected direct route access
            _ => Center(
                child: Padding(
                  padding: const EdgeInsets.all(EklavyaSpacing.space6),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'No submission in progress.',
                        style: EklavyaTypography.h2.copyWith(
                          color: EklavyaColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: EklavyaSpacing.space4),
                      GlassButton(
                        label: 'Return to Dashboard',
                        onPressed: () => context.go(AppRoutes.childDashboard),
                      ),
                    ],
                  ),
                ),
              ),
          },
        ),
      ),
    );
  }
}

/// In-progress submission view with indeterminate spinner (§7.4).
class _SubmissionInProgressView extends StatelessWidget {
  const _SubmissionInProgressView();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(EklavyaSpacing.space6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(
              valueColor:
                  AlwaysStoppedAnimation<Color>(EklavyaColors.primaryVariant),
            ),
            const SizedBox(height: EklavyaSpacing.space6),
            Text(
              'Submitting your answers…',
              style: EklavyaTypography.h2.copyWith(
                color: EklavyaColors.textPrimary,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: EklavyaSpacing.space2),
            Text(
              'Please do not close the app while your answers are being processed.',
              style: EklavyaTypography.body.copyWith(
                color: EklavyaColors.textSecondary,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

/// Submission failure view with retry option and device preservation guarantee (§7.4).
class _SubmissionFailedView extends StatelessWidget {
  const _SubmissionFailedView({
    required this.testId,
    required this.errorMessage,
    required this.onRetry,
  });

  final String testId;
  final String? errorMessage;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(EklavyaSpacing.space6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.cloud_off,
              size: 56,
              color: EklavyaColors.error,
            ),
            const SizedBox(height: EklavyaSpacing.space4),
            Text(
              'Submission failed',
              style: EklavyaTypography.h1.copyWith(
                color: EklavyaColors.textPrimary,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: EklavyaSpacing.space2),
            Text(
              'Your answers are saved on this device. You can retry submission now or exit to your dashboard.',
              style: EklavyaTypography.body.copyWith(
                color: EklavyaColors.textSecondary,
              ),
              textAlign: TextAlign.center,
            ),
            if (errorMessage != null && errorMessage!.isNotEmpty) ...[
              const SizedBox(height: EklavyaSpacing.space3),
              Container(
                padding: const EdgeInsets.all(EklavyaSpacing.space3),
                decoration: BoxDecoration(
                  color: EklavyaColors.error.withAlpha(0x28),
                  borderRadius: BorderRadius.circular(EklavyaShapes.radiusS),
                  border: Border.all(color: EklavyaColors.error),
                ),
                child: Text(
                  errorMessage!,
                  style: EklavyaTypography.caption.copyWith(
                    color: EklavyaColors.error,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
            ],
            const SizedBox(height: EklavyaSpacing.space6),
            GlassButton(
              label: 'Retry Submission',
              variant: GlassButtonVariant.primary,
              onPressed: onRetry,
            ),
            const SizedBox(height: EklavyaSpacing.space3),
            GlassButton(
              label: 'Exit to Dashboard',
              variant: GlassButtonVariant.secondary,
              onPressed: () => context.go(AppRoutes.childDashboard),
            ),
          ],
        ),
      ),
    );
  }
}

/// Final test result view with ResultCard and section breakdown (§7.5).
class _SubmissionResultView extends StatelessWidget {
  const _SubmissionResultView({
    required this.testId,
    required this.state,
  });

  final String testId;
  final TestSessionState state;

  @override
  Widget build(BuildContext context) {
    final results = state.results;
    final examType = state.metadata?.examType ?? 'Diagnostic Test';

    return SingleChildScrollView(
      padding: const EdgeInsets.all(EklavyaSpacing.space4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Headline ResultCard
          if (results != null) ...[
            ResultCard(
              percentage: results.percentage,
              score: results.totalScore.toDouble(),
              totalMarks: results.totalMarks.toDouble(),
              examType: examType,
            ),
            const SizedBox(height: EklavyaSpacing.space4),

            // Performance chips row
            Row(
              children: [
                Expanded(
                  child: _ResultSummaryBox(
                    label: 'Correct',
                    count: results.correctCount,
                    color: EklavyaColors.success,
                    icon: Icons.check_circle_outline,
                  ),
                ),
                const SizedBox(width: EklavyaSpacing.space2),
                Expanded(
                  child: _ResultSummaryBox(
                    label: 'Incorrect',
                    count: results.incorrectCount,
                    color: EklavyaColors.error,
                    icon: Icons.cancel_outlined,
                  ),
                ),
                const SizedBox(width: EklavyaSpacing.space2),
                Expanded(
                  child: _ResultSummaryBox(
                    label: 'Unattempted',
                    count: results.unattemptedCount,
                    color: EklavyaColors.textSecondary,
                    icon: Icons.radio_button_unchecked,
                  ),
                ),
              ],
            ),
            const SizedBox(height: EklavyaSpacing.space4),

            // Section performance breakdown
            if (results.sectionScores.isNotEmpty) ...[
              Text(
                'Section Breakdown',
                style: EklavyaTypography.h2.copyWith(
                  color: EklavyaColors.textPrimary,
                ),
              ),
              const SizedBox(height: EklavyaSpacing.space2),
              for (final entry in results.sectionScores.entries) ...[
                GlassCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              entry.value.sectionName,
                              style: EklavyaTypography.body.copyWith(
                                fontWeight: FontWeight.bold,
                                color: EklavyaColors.textPrimary,
                              ),
                            ),
                          ),
                          Text(
                            '${entry.value.score} / ${entry.value.totalMarks} Marks',
                            style: EklavyaTypography.caption.copyWith(
                              fontWeight: FontWeight.bold,
                              color: EklavyaColors.primaryVariant,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: EklavyaSpacing.space2),
                      Row(
                        children: [
                          _MiniStat(
                            label: 'Correct',
                            value: '${entry.value.correct}',
                            color: EklavyaColors.success,
                          ),
                          const SizedBox(width: EklavyaSpacing.space3),
                          _MiniStat(
                            label: 'Incorrect',
                            value: '${entry.value.incorrect}',
                            color: EklavyaColors.error,
                          ),
                          const SizedBox(width: EklavyaSpacing.space3),
                          _MiniStat(
                            label: 'Unattempted',
                            value: '${entry.value.unattempted}',
                            color: EklavyaColors.textSecondary,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: EklavyaSpacing.space2),
              ],
            ],
          ] else ...[
            GlassCard(
              child: Column(
                children: [
                  const Icon(
                    Icons.check_circle,
                    size: 48,
                    color: EklavyaColors.success,
                  ),
                  const SizedBox(height: EklavyaSpacing.space3),
                  Text(
                    'Test Submitted Successfully',
                    style: EklavyaTypography.h1.copyWith(
                      color: EklavyaColors.textPrimary,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: EklavyaSpacing.space2),
                  Text(
                    'Your answers have been recorded. Detailed scorecard generation is in progress.',
                    style: EklavyaTypography.body.copyWith(
                      color: EklavyaColors.textSecondary,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ],

          const SizedBox(height: EklavyaSpacing.space6),

          // Primary and secondary navigation buttons
          GlassButton(
            label: 'Continue to Analytics',
            variant: GlassButtonVariant.primary,
            onPressed: () {
              // Handoff to Phase 10 AI Processing
              context.go(AppRoutes.childAiStatusPath(testId));
            },
          ),
          const SizedBox(height: EklavyaSpacing.space3),
          GlassButton(
            label: 'Back to Dashboard',
            variant: GlassButtonVariant.secondary,
            onPressed: () => context.go(AppRoutes.childDashboard),
          ),
          const SizedBox(height: EklavyaSpacing.space6),
        ],
      ),
    );
  }
}

class _ResultSummaryBox extends StatelessWidget {
  const _ResultSummaryBox({
    required this.label,
    required this.count,
    required this.color,
    required this.icon,
  });

  final String label;
  final int count;
  final Color color;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        vertical: EklavyaSpacing.space3,
        horizontal: EklavyaSpacing.space2,
      ),
      decoration: BoxDecoration(
        color: EklavyaColors.glassSurfaceStrong,
        borderRadius: BorderRadius.circular(EklavyaShapes.radiusS),
        border: Border.all(color: EklavyaColors.glassBorder),
      ),
      child: Column(
        children: [
          Icon(icon, size: 20, color: color),
          const SizedBox(height: EklavyaSpacing.space1),
          Text(
            '$count',
            style: EklavyaTypography.h2.copyWith(
              color: color,
              fontWeight: FontWeight.bold,
            ),
          ),
          Text(
            label,
            style: EklavyaTypography.caption.copyWith(
              color: EklavyaColors.textSecondary,
              fontSize: 11,
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: EklavyaSpacing.space1),
        Text(
          '$label: $value',
          style: EklavyaTypography.caption.copyWith(
            color: EklavyaColors.textSecondary,
            fontSize: 12,
          ),
        ),
      ],
    );
  }
}
