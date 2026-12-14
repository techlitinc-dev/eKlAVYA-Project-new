import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/design_system/components/glass_button.dart';
import '../../../../core/design_system/components/glass_card.dart';
import '../../../../core/design_system/components/glass_progress.dart';
import '../../../../core/design_system/components/status_pill.dart';
import '../../../../core/design_system/glass_background.dart';
import '../../../../core/design_system/tokens/colors.dart';
import '../../../../core/design_system/tokens/spacing.dart';
import '../../../../core/design_system/tokens/typography.dart';
import '../../../../router/routes.dart';
import '../controllers/ai_processing_controller.dart';
import '../providers/analytics_providers.dart';

/// Screen displaying AI analysis processing status with real backoff polling (§6.1).
class AiProcessingStatusPage extends ConsumerStatefulWidget {
  const AiProcessingStatusPage({
    super.key,
    required this.testId,
  });

  final String testId;

  @override
  ConsumerState<AiProcessingStatusPage> createState() =>
      _AiProcessingStatusPageState();
}

class _AiProcessingStatusPageState
    extends ConsumerState<AiProcessingStatusPage> {
  bool _hasNavigated = false;

  void _navigateToResults(String analyticsId) {
    if (_hasNavigated || !mounted) return;
    _hasNavigated = true;
    context.go(AppRoutes.childResultsDetailPath(analyticsId));
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(aiProcessingControllerProvider(widget.testId));
    final controller =
        ref.read(aiProcessingControllerProvider(widget.testId).notifier);

    // Listen for completion to automatically transition to results screen
    ref.listen<AiProcessingState>(
      aiProcessingControllerProvider(widget.testId),
      (previous, next) {
        if (next.status == AiProcessingStatus.completed) {
          final id = next.report?.analyticsId ?? next.analyticsId ?? '';
          if (id.isNotEmpty) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              _navigateToResults(id);
            });
          }
        }
      },
    );

    return Scaffold(
      body: GlassBackground(
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(EklavyaSpacing.space6),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 500),
                child: GlassCard(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Status Pill
                      _buildStatusPill(state),
                      const SizedBox(height: EklavyaSpacing.space4),

                      // Semantics Region for accessibility
                      Semantics(
                        label: _getSemanticsLabel(state),
                        liveRegion: true,
                        child: Column(
                          children: [
                            Text(
                              _getHeadingText(state),
                              style: EklavyaTypography.h1.copyWith(
                                color: EklavyaColors.textPrimary,
                              ),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: EklavyaSpacing.space2),
                            Text(
                              _getSubtitleText(state),
                              style: EklavyaTypography.body.copyWith(
                                color: EklavyaColors.textSecondary,
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: EklavyaSpacing.space6),

                      // Progress / State-specific visual
                      if (state.isProcessing) ...[
                        const GlassProgress(
                          value: null,
                          label: 'AI Diagnostic Pipeline',
                        ),
                        const SizedBox(height: EklavyaSpacing.space4),
                        Text(
                          '${state.elapsedSeconds}s elapsed',
                          style: EklavyaTypography.caption.copyWith(
                            color: EklavyaColors.textSecondary,
                          ),
                        ),
                      ] else if (state.status == AiProcessingStatus.completed) ...[
                        const Icon(
                          Icons.check_circle_outline_rounded,
                          size: 64,
                          color: EklavyaColors.success,
                        ),
                        const SizedBox(height: EklavyaSpacing.space4),
                        GlassButton(
                          label: 'View Results',
                          variant: GlassButtonVariant.primary,
                          onPressed: () {
                            final id = state.report?.analyticsId ??
                                state.analyticsId ??
                                '';
                            if (id.isNotEmpty) {
                              _navigateToResults(id);
                            }
                          },
                        ),
                      ] else ...[
                        Icon(
                          state.status == AiProcessingStatus.failedRetryable
                              ? Icons.sync_problem_rounded
                              : Icons.error_outline_rounded,
                          size: 64,
                          color: EklavyaColors.error,
                        ),
                        if (state.errorMessage != null) ...[
                          const SizedBox(height: EklavyaSpacing.space3),
                          Text(
                            state.errorMessage!,
                            style: EklavyaTypography.body.copyWith(
                              color: EklavyaColors.error,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ],

                      const SizedBox(height: EklavyaSpacing.space6),

                      // Action buttons
                      if (state.status == AiProcessingStatus.failedRetryable) ...[
                        GlassButton(
                          label: 'Retry Analysis',
                          variant: GlassButtonVariant.primary,
                          onPressed: () => controller.retry(),
                        ),
                        const SizedBox(height: EklavyaSpacing.space3),
                        GlassButton(
                          label: 'Back to Dashboard',
                          variant: GlassButtonVariant.secondary,
                          onPressed: () {
                            controller.cancel();
                            context.go(AppRoutes.childDashboard);
                          },
                        ),
                      ] else if (state.status == AiProcessingStatus.failed) ...[
                        GlassButton(
                          label: 'Back to Dashboard',
                          variant: GlassButtonVariant.secondary,
                          onPressed: () {
                            controller.cancel();
                            context.go(AppRoutes.childDashboard);
                          },
                        ),
                      ] else if (state.isProcessing ||
                          state.status == AiProcessingStatus.idle) ...[
                        TextButton(
                          onPressed: () {
                            controller.cancel();
                            context.go(AppRoutes.childDashboard);
                          },
                          child: Text(
                            'Cancel',
                            style: EklavyaTypography.body.copyWith(
                              color: EklavyaColors.textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStatusPill(AiProcessingState state) {
    return switch (state.status) {
      AiProcessingStatus.idle ||
      AiProcessingStatus.triggering ||
      AiProcessingStatus.polling =>
        const StatusPill(
          status: EklavyaStatus.pending,
          label: 'Pending',
        ),
      AiProcessingStatus.completed => const StatusPill(
          status: EklavyaStatus.completed,
          label: 'Completed',
        ),
      AiProcessingStatus.failedRetryable => const StatusPill(
          status: EklavyaStatus.failed,
          label: 'Retryable Error',
        ),
      AiProcessingStatus.failed => const StatusPill(
          status: EklavyaStatus.failed,
          label: 'Failed',
        ),
    };
  }

  String _getHeadingText(AiProcessingState state) {
    return switch (state.status) {
      AiProcessingStatus.idle ||
      AiProcessingStatus.triggering ||
      AiProcessingStatus.polling =>
        'Analyzing your performance',
      AiProcessingStatus.completed => 'Analysis Complete',
      AiProcessingStatus.failedRetryable => 'Analysis Delayed',
      AiProcessingStatus.failed => 'Analysis Failed',
    };
  }

  String _getSubtitleText(AiProcessingState state) {
    return switch (state.status) {
      AiProcessingStatus.idle ||
      AiProcessingStatus.triggering ||
      AiProcessingStatus.polling =>
        'This usually takes under a minute.',
      AiProcessingStatus.completed => 'Your report is ready to view.',
      AiProcessingStatus.failedRetryable =>
        'Analysis is taking longer than expected. Please check connection and retry.',
      AiProcessingStatus.failed =>
        'Unable to generate analytics for this test session.',
    };
  }

  String _getSemanticsLabel(AiProcessingState state) {
    return switch (state.status) {
      AiProcessingStatus.idle ||
      AiProcessingStatus.triggering ||
      AiProcessingStatus.polling =>
        'Analysis in progress',
      AiProcessingStatus.completed => 'Analysis completed',
      AiProcessingStatus.failedRetryable => 'Analysis delayed, retry available',
      AiProcessingStatus.failed => 'Analysis failed',
    };
  }
}
