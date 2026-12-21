import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/design_system/components/error_state.dart';
import '../../../../core/design_system/components/glass_button.dart';
import '../../../../core/design_system/components/glass_card.dart';
import '../../../../core/design_system/components/glass_dialog.dart';
import '../../../../core/design_system/components/glass_progress.dart';
import '../../../../core/design_system/components/status_pill.dart';
import '../../../../core/design_system/glass_background.dart';
import '../../../../core/design_system/tokens/colors.dart';
import '../../../../core/design_system/tokens/shapes.dart';
import '../../../../core/design_system/tokens/spacing.dart';
import '../../../../core/design_system/tokens/typography.dart';
import '../../../../router/routes.dart';
import '../controllers/ai_processing_controller.dart';
import '../providers/analytics_providers.dart';

/// Screen displaying animated "Analyzing with AI" status, step progress,
/// exponential backoff polling (`2s -> 4s -> 8s -> 30s`), and honest
/// terminal states (`ready`, `failed`, `timeout`, `GAP-040` prediction card).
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

class _AiProcessingStatusPageState extends ConsumerState<AiProcessingStatusPage>
    with SingleTickerProviderStateMixin {
  bool _hasNavigated = false;
  late final AnimationController _sheenController;

  @override
  void initState() {
    super.initState();
    _sheenController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    );
  }

  @override
  void dispose() {
    _sheenController.dispose();
    super.dispose();
  }

  void _navigateToResults(String analyticsId) {
    if (_hasNavigated || !mounted) return;
    _hasNavigated = true;
    context.go(AppRoutes.childResultsDetailPath(analyticsId));
  }

  void _viewRawScore(BuildContext context, AiProcessingController controller) {
    controller.cancel();
    context.go(AppRoutes.childSubmissionStatusPath(widget.testId));
  }

  void _showSupportDialog(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (dialogCtx) => GlassDialog(
        title: 'Support & Diagnostics',
        content:
            'Your AI analysis is still queued after 5 minutes (Test ID: ${widget.testId}). You can view your raw score immediately or email support@eklavya.ai if this persists.',
        confirmLabel: 'OK',
        onConfirm: () => Navigator.of(dialogCtx).pop(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(aiProcessingControllerProvider(widget.testId));
    final controller =
        ref.read(aiProcessingControllerProvider(widget.testId).notifier);

    final shouldAnimate =
        state.isProcessing || state.status == AiProcessingStatus.idle;
    if (shouldAnimate && !_sheenController.isAnimating) {
      _sheenController.repeat();
    } else if (!shouldAnimate && _sheenController.isAnimating) {
      _sheenController.stop();
    }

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

    final prediction = state.predictionData;

    return Scaffold(
      body: GlassBackground(
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(EklavyaSpacing.space6),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    GlassCard(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _buildStatusPill(state),
                          const SizedBox(height: EklavyaSpacing.space4),
                          Semantics(
                            liveRegion: true,
                            label: _getSemanticsLabel(state),
                            child: Column(
                              children: [
                                if (state.isProcessing ||
                                    state.status == AiProcessingStatus.idle)
                                  Text(
                                    'Analyzing with AI',
                                    style: EklavyaTypography.caption.copyWith(
                                      color: EklavyaColors.primaryStrong,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 1.0,
                                    ),
                                  ),
                                const SizedBox(height: EklavyaSpacing.space1),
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
                          const SizedBox(height: EklavyaSpacing.space5),
                          if (state.isProcessing ||
                              state.status == AiProcessingStatus.idle) ...[
                            _LavenderSheenProgressBar(
                              animation: _sheenController,
                            ),
                            const SizedBox(height: EklavyaSpacing.space4),
                            const GlassProgress(
                              value: null,
                              label: 'AI Diagnostic Pipeline',
                            ),
                            const SizedBox(height: EklavyaSpacing.space4),
                            _StepProgressList(activeStep: state.step),
                            const SizedBox(height: EklavyaSpacing.space3),
                            Text(
                              '${state.elapsedSeconds}s elapsed',
                              style: EklavyaTypography.caption.copyWith(
                                color: EklavyaColors.textSecondary,
                              ),
                            ),
                          ] else if (state.status ==
                              AiProcessingStatus.completed) ...[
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
                          ] else if (state.isTimedOut) ...[
                            const Icon(
                              Icons.schedule_outlined,
                              size: 56,
                              color: EklavyaColors.warning,
                            ),
                            const SizedBox(height: EklavyaSpacing.space3),
                            Text(
                              'Report generation exceeded the 5-minute polling window. You can view your raw score immediately, retry polling, or contact support.',
                              style: EklavyaTypography.body.copyWith(
                                color: EklavyaColors.textSecondary,
                              ),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: EklavyaSpacing.space4),
                            GlassButton(
                              label: 'Retry Analysis',
                              variant: GlassButtonVariant.primary,
                              onPressed: () => controller.retry(),
                            ),
                            const SizedBox(height: EklavyaSpacing.space2),
                            GlassButton(
                              label: 'View Raw Score',
                              variant: GlassButtonVariant.secondary,
                              onPressed: () => _viewRawScore(context, controller),
                            ),
                            const SizedBox(height: EklavyaSpacing.space2),
                            TextButton.icon(
                              onPressed: () => _showSupportDialog(context),
                              icon: const Icon(Icons.support_agent_outlined),
                              label: const Text('Contact Support'),
                            ),
                          ] else ...[
                            ErrorState(
                              title: state.status ==
                                      AiProcessingStatus.failedRetryable
                                  ? 'Analysis Delayed'
                                  : 'Analysis Failed',
                              message: state.errorMessage ??
                                  _getSubtitleText(state),
                              onRetry: state.status ==
                                      AiProcessingStatus.failedRetryable
                                  ? () => controller.retry()
                                  : null,
                            ),
                            const SizedBox(height: EklavyaSpacing.space3),
                            GlassButton(
                              label: 'View Raw Score',
                              variant: GlassButtonVariant.secondary,
                              onPressed: () => _viewRawScore(context, controller),
                            ),
                            const SizedBox(height: EklavyaSpacing.space2),
                            GlassButton(
                              label: 'Back to Dashboard',
                              variant: GlassButtonVariant.secondary,
                              onPressed: () {
                                controller.cancel();
                                context.go(AppRoutes.childDashboard);
                              },
                            ),
                          ],
                          if (state.isProcessing ||
                              state.status == AiProcessingStatus.idle) ...[
                            const SizedBox(height: EklavyaSpacing.space4),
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

                    // GAP-040: Premium prediction placeholder rendered ONLY when API supplies prediction data.
                    if (prediction != null) ...[
                      const SizedBox(height: EklavyaSpacing.space4),
                      _PremiumPredictionPlaceholder(prediction: prediction),
                    ],
                  ],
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
      AiProcessingStatus.failedRetryable => StatusPill(
          status: EklavyaStatus.failed,
          label: state.isTimedOut ? 'Timed Out' : 'Retryable Error',
        ),
      AiProcessingStatus.failed => const StatusPill(
          status: EklavyaStatus.failed,
          label: 'Failed',
        ),
    };
  }

  String _getHeadingText(AiProcessingState state) {
    if (state.isTimedOut) return 'Analysis Timed Out';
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
    if (state.isTimedOut) {
      return 'We could not finish AI report generation within 5 minutes.';
    }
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
    if (state.isTimedOut) return 'Analysis timed out';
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

class _LavenderSheenProgressBar extends StatelessWidget {
  const _LavenderSheenProgressBar({required this.animation});

  final Animation<double> animation;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: animation,
      builder: (context, _) {
        final stop = animation.value;
        return Container(
          key: const Key('ai_lavender_sheen_bar'),
          height: 8,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(EklavyaShapes.radiusChip),
            gradient: LinearGradient(
              colors: const <Color>[
                EklavyaColors.softPink,
                EklavyaColors.primary,
                EklavyaColors.primaryStrong,
                EklavyaColors.softPink,
              ],
              stops: <double>[
                (stop - 0.3).clamp(0.0, 1.0),
                stop.clamp(0.0, 1.0),
                (stop + 0.15).clamp(0.0, 1.0),
                (stop + 0.4).clamp(0.0, 1.0),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _StepProgressList extends StatelessWidget {
  const _StepProgressList({required this.activeStep});

  final AiProcessingStep activeStep;

  @override
  Widget build(BuildContext context) {
    final activeIdx = activeStep.index;
    return Column(
      children: [
        for (final step in AiProcessingStep.values) ...[
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                Icon(
                  step.index < activeIdx
                      ? Icons.check_circle
                      : (step.index == activeIdx
                          ? Icons.autorenew_rounded
                          : Icons.radio_button_unchecked),
                  size: 18,
                  color: step.index <= activeIdx
                      ? EklavyaColors.primaryStrong
                      : EklavyaColors.textSecondary,
                ),
                const SizedBox(width: EklavyaSpacing.space2),
                Text(
                  step.label,
                  style: EklavyaTypography.caption.copyWith(
                    color: step.index == activeIdx
                        ? EklavyaColors.textPrimary
                        : EklavyaColors.textSecondary,
                    fontWeight: step.index == activeIdx
                        ? FontWeight.w700
                        : FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _PremiumPredictionPlaceholder extends StatelessWidget {
  const _PremiumPredictionPlaceholder({required this.prediction});

  final Map<String, dynamic> prediction;

  @override
  Widget build(BuildContext context) {
    final isGated = prediction['prediction_gated'] == true;
    final rank = prediction['predicted_rank']?.toString();

    return GlassCard(
      key: const Key('ai_premium_prediction_card'),
      child: Row(
        children: [
          const Icon(
            Icons.workspace_premium_outlined,
            color: EklavyaColors.primaryStrong,
          ),
          const SizedBox(width: EklavyaSpacing.space3),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Rank Prediction',
                  style: EklavyaTypography.h2.copyWith(
                    color: EklavyaColors.textPrimary,
                    fontSize: 15,
                  ),
                ),
                Text(
                  isGated
                      ? 'Available with eKlAVYA Premium analytics.'
                      : 'API Estimate: ${rank ?? 'Available in report'}',
                  style: EklavyaTypography.caption.copyWith(
                    color: EklavyaColors.textSecondary,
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
