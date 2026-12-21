import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/design_system/components/glass_button.dart';
import '../../../../core/design_system/components/glass_card.dart';
import '../../../../core/design_system/components/result_card.dart';
import '../../../../core/design_system/glass_background.dart';
import '../../../../core/design_system/tokens/colors.dart';
import '../../../../core/design_system/tokens/shapes.dart';
import '../../../../core/design_system/tokens/spacing.dart';
import '../../../../core/design_system/tokens/typography.dart';
import '../../../../core/session/session_providers.dart';
import '../../../../router/routes.dart';
import '../../../test_engine/data/datasources/cbt_local_store.dart';
import '../../../test_engine/data/models/cbt_models.dart';
import '../../../test_engine/presentation/controllers/test_session_controller.dart'
    as engine;
import '../../../test_engine/presentation/providers/test_engine_providers.dart';
import '../controllers/test_session_controller.dart';
import '../providers/diagnostic_test_providers.dart';

/// Submission status & result confirmation screen (Task 6.6 / §7.4–§7.5).
///
/// Surfaces all 5 outcomes cleanly:
/// - `submitting`: in-progress upload indicator;
/// - `queuedOffline`: honest "will submit when online" message with retry;
/// - `submitted`: confirmed scorecard + auto-advance notice to analytics/results;
/// - `duplicateConflictSuccess`: 409 Conflict treated as idempotent success;
/// - `failed`: honest error message + retry button with local data preserved.
class ChildSubmissionStatusPage extends ConsumerStatefulWidget {
  const ChildSubmissionStatusPage({
    super.key,
    required this.testId,
    this.autoAdvanceDelay = const Duration(seconds: 3),
    this.onAutoAdvance,
  });

  final String testId;
  final Duration autoAdvanceDelay;
  final VoidCallback? onAutoAdvance;

  @override
  ConsumerState<ChildSubmissionStatusPage> createState() =>
      _ChildSubmissionStatusPageState();
}

class _ChildSubmissionStatusPageState
    extends ConsumerState<ChildSubmissionStatusPage> {
  bool _probingRemoteStatus = false;
  CbtSubmissionOutcome? _probedOutcome;
  String? _probedError;
  Timer? _autoAdvanceTimer;
  bool _autoAdvanceScheduled = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _probeIfIdle());
  }

  @override
  void dispose() {
    _autoAdvanceTimer?.cancel();
    super.dispose();
  }

  CbtLocalStore? _tryReadCbtStore() {
    try {
      return ref.read(cbtLocalStoreProvider);
    } catch (_) {
      return null;
    }
  }

  engine.TestSessionState? _tryWatchCbtState() {
    try {
      return ref.watch(cbtSessionControllerProvider);
    } catch (_) {
      return null;
    }
  }

  String _resolveStudentId() {
    try {
      final session = ref.read(sessionManagerProvider).currentSession;
      return session?.childId ?? session?.actorId ?? '';
    } catch (_) {
      return '';
    }
  }

  Future<void> _probeIfIdle() async {
    if (!mounted) return;
    final cbtState = _tryReadCbtStateSafe();
    final legacyState = ref.read(testSessionControllerProvider(widget.testId));

    if ((cbtState != null &&
            cbtState.submissionOutcome != CbtSubmissionOutcome.idle) ||
        legacyState.status != TestSessionStatus.initial) {
      return;
    }

    setState(() {
      _probingRemoteStatus = true;
      _probedError = null;
    });

    final store = _tryReadCbtStore();
    final studentId = _resolveStudentId();
    if (store != null && studentId.isNotEmpty) {
      final pending = await store.loadPendingSubmission(
        studentId: studentId,
        testId: widget.testId,
      );
      if (!mounted) return;
      if (pending != null) {
        setState(() {
          _probingRemoteStatus = false;
          _probedOutcome = CbtSubmissionOutcome.queuedOffline;
        });
        return;
      }
    }

    final statusRes =
        await ref.read(diagnosticTestRepositoryProvider).fetchStatus(widget.testId);
    if (!mounted) return;

    statusRes.when(
      success: (data) {
        final rawStatus =
            (data['status']?.toString() ?? '').trim().toLowerCase();
        if (rawStatus == 'completed' ||
            rawStatus == 'submitted' ||
            rawStatus == 'duplicate_conflict') {
          setState(() {
            _probingRemoteStatus = false;
            _probedOutcome = rawStatus == 'duplicate_conflict'
                ? CbtSubmissionOutcome.duplicateConflictSuccess
                : CbtSubmissionOutcome.submitted;
          });
        } else {
          setState(() => _probingRemoteStatus = false);
        }
      },
      failure: (err) {
        if (err.httpStatus == 409) {
          setState(() {
            _probingRemoteStatus = false;
            _probedOutcome = CbtSubmissionOutcome.duplicateConflictSuccess;
          });
        } else if (err.isNetwork) {
          setState(() {
            _probingRemoteStatus = false;
            _probedOutcome = CbtSubmissionOutcome.queuedOffline;
            _probedError = err.message;
          });
        } else {
          setState(() {
            _probingRemoteStatus = false;
            _probedOutcome = CbtSubmissionOutcome.failed;
            _probedError = err.message;
          });
        }
      },
    );
  }

  engine.TestSessionState? _tryReadCbtStateSafe() {
    try {
      return ref.read(cbtSessionControllerProvider);
    } catch (_) {
      return null;
    }
  }

  void _scheduleAutoAdvanceIfNeeded() {
    if (_autoAdvanceScheduled) return;
    _autoAdvanceScheduled = true;
    _autoAdvanceTimer?.cancel();
    _autoAdvanceTimer = Timer(widget.autoAdvanceDelay, () {
      if (!mounted) return;
      final overrideCallback = widget.onAutoAdvance;
      if (overrideCallback != null) {
        overrideCallback();
        return;
      }
      try {
        context.go(AppRoutes.childAiStatusPath(widget.testId));
      } catch (_) {
        // Ignore if widget test router omits analytics destination route.
      }
    });
  }

  Future<void> _handleRetry() async {
    final cbtState = _tryReadCbtStateSafe();
    if (cbtState != null) {
      final cbtController = ref.read(cbtSessionControllerProvider.notifier);
      if (cbtState.hasPendingSubmission) {
        final retried =
            await cbtController.retryPendingSubmission(widget.testId);
        if (retried || !mounted) return;
      }
      if (cbtState.hasTest) {
        await cbtController.submit();
        return;
      }
    }

    final legacyState = ref.read(testSessionControllerProvider(widget.testId));
    if (legacyState.status == TestSessionStatus.submissionFailed) {
      await ref
          .read(testSessionControllerProvider(widget.testId).notifier)
          .retrySubmission();
      return;
    }

    await _probeIfIdle();
  }

  @override
  Widget build(BuildContext context) {
    final cbtState = _tryWatchCbtState();
    final legacyState = ref.watch(testSessionControllerProvider(widget.testId));

    final effectiveOutcome = _resolveOutcome(cbtState, legacyState);
    if (effectiveOutcome == CbtSubmissionOutcome.submitted) {
      _scheduleAutoAdvanceIfNeeded();
    }

    final isResultTitle = effectiveOutcome == CbtSubmissionOutcome.submitted ||
        effectiveOutcome == CbtSubmissionOutcome.duplicateConflictSuccess;

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        title: Text(isResultTitle ? 'Test Results' : 'Submission Status'),
        backgroundColor: Colors.transparent,
        elevation: 0,
        automaticallyImplyLeading: false,
      ),
      body: GlassBackground(
        child: SafeArea(
          child: switch (effectiveOutcome) {
            CbtSubmissionOutcome.submitting => const _SubmissionInProgressView(),
            CbtSubmissionOutcome.queuedOffline => _QueuedOfflineView(
                onRetry: _handleRetry,
              ),
            CbtSubmissionOutcome.duplicateConflictSuccess =>
              _DuplicateSuccessView(
                testId: widget.testId,
                results: cbtState?.results ?? legacyState.results,
                examType: legacyState.metadata?.examType ?? 'Diagnostic Test',
              ),
            CbtSubmissionOutcome.submitted => _SubmissionResultView(
                testId: widget.testId,
                results: cbtState?.results ?? legacyState.results,
                examType: legacyState.metadata?.examType ?? 'Diagnostic Test',
                autoAdvanceSeconds: widget.autoAdvanceDelay.inSeconds,
                onCancelAutoAdvance: () => _autoAdvanceTimer?.cancel(),
              ),
            CbtSubmissionOutcome.failed => _SubmissionFailedView(
                errorMessage: cbtState?.error?.message ??
                    legacyState.errorMessage ??
                    _probedError,
                onRetry: _handleRetry,
              ),
            CbtSubmissionOutcome.idle => _probingRemoteStatus
                ? const _SubmissionInProgressView(
                    label: 'Checking submission status…',
                  )
                : Center(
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
                            onPressed: () =>
                                context.go(AppRoutes.childDashboard),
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

  CbtSubmissionOutcome _resolveOutcome(
    engine.TestSessionState? cbtState,
    TestSessionState legacyState,
  ) {
    final cbtOutcome = cbtState?.submissionOutcome;
    if (cbtOutcome != null && cbtOutcome != CbtSubmissionOutcome.idle) {
      return cbtOutcome;
    }

    switch (legacyState.status) {
      case TestSessionStatus.submitting:
        return CbtSubmissionOutcome.submitting;
      case TestSessionStatus.submitted:
        return CbtSubmissionOutcome.submitted;
      case TestSessionStatus.submissionFailed:
        return CbtSubmissionOutcome.failed;
      default:
        break;
    }

    return _probedOutcome ?? CbtSubmissionOutcome.idle;
  }
}

class _SubmissionInProgressView extends StatelessWidget {
  const _SubmissionInProgressView({
    this.label = 'Submitting your answers…',
  });

  final String label;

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
              label,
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

class _QueuedOfflineView extends StatelessWidget {
  const _QueuedOfflineView({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(EklavyaSpacing.space6),
        child: GlassCard(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.wifi_off_rounded,
                size: 56,
                color: EklavyaColors.warning,
              ),
              const SizedBox(height: EklavyaSpacing.space4),
              Text(
                'Queued Offline',
                style: EklavyaTypography.h1.copyWith(
                  color: EklavyaColors.textPrimary,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: EklavyaSpacing.space2),
              Text(
                'Your responses are saved locally on this device and will submit when online. We will automatically upload once your connection returns.',
                style: EklavyaTypography.body.copyWith(
                  color: EklavyaColors.textSecondary,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: EklavyaSpacing.space6),
              GlassButton(
                label: 'Retry Now',
                variant: GlassButtonVariant.primary,
                onPressed: onRetry,
              ),
              const SizedBox(height: EklavyaSpacing.space3),
              GlassButton(
                label: 'Back to Dashboard',
                variant: GlassButtonVariant.secondary,
                onPressed: () => context.go(AppRoutes.childDashboard),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DuplicateSuccessView extends StatelessWidget {
  const _DuplicateSuccessView({
    required this.testId,
    required this.results,
    required this.examType,
  });

  final String testId;
  final dynamic results;
  final String examType;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(EklavyaSpacing.space6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GlassCard(
            child: Column(
              children: [
                const Icon(
                  Icons.check_circle_outline,
                  size: 56,
                  color: EklavyaColors.success,
                ),
                const SizedBox(height: EklavyaSpacing.space3),
                Text(
                  'Already Submitted',
                  style: EklavyaTypography.h1.copyWith(
                    color: EklavyaColors.textPrimary,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: EklavyaSpacing.space2),
                Text(
                  'Your previous submission was already received by the server (409 idempotency check). Local draft data has been safely cleared.',
                  style: EklavyaTypography.body.copyWith(
                    color: EklavyaColors.textSecondary,
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
          if (results != null) ...[
            const SizedBox(height: EklavyaSpacing.space4),
            ResultCard(
              percentage: (results.percentage as num).toDouble(),
              score: (results.totalScore as num).toDouble(),
              totalMarks: (results.totalMarks as num).toDouble(),
              examType: examType,
            ),
          ],
          const SizedBox(height: EklavyaSpacing.space6),
          GlassButton(
            label: 'Continue to Analytics',
            variant: GlassButtonVariant.primary,
            onPressed: () => context.go(AppRoutes.childAiStatusPath(testId)),
          ),
          const SizedBox(height: EklavyaSpacing.space3),
          GlassButton(
            label: 'Back to Dashboard',
            variant: GlassButtonVariant.secondary,
            onPressed: () => context.go(AppRoutes.childDashboard),
          ),
        ],
      ),
    );
  }
}

class _SubmissionFailedView extends StatelessWidget {
  const _SubmissionFailedView({
    required this.errorMessage,
    required this.onRetry,
  });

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
                    color: EklavyaColors.dangerText,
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

class _SubmissionResultView extends StatelessWidget {
  const _SubmissionResultView({
    required this.testId,
    required this.results,
    required this.examType,
    required this.autoAdvanceSeconds,
    required this.onCancelAutoAdvance,
  });

  final String testId;
  final dynamic results;
  final String examType;
  final int autoAdvanceSeconds;
  final VoidCallback onCancelAutoAdvance;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(EklavyaSpacing.space4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GlassCard(
            child: Row(
              children: [
                const Icon(
                  Icons.auto_awesome,
                  color: EklavyaColors.success,
                  size: 22,
                ),
                const SizedBox(width: EklavyaSpacing.space2),
                Expanded(
                  child: Text(
                    'Submission confirmed! Auto-advancing to results in ${autoAdvanceSeconds}s…',
                    style: EklavyaTypography.caption.copyWith(
                      color: EklavyaColors.emeraldText,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: EklavyaSpacing.space4),
          if (results != null) ...[
            ResultCard(
              percentage: (results.percentage as num).toDouble(),
              score: (results.totalScore as num).toDouble(),
              totalMarks: (results.totalMarks as num).toDouble(),
              examType: examType,
            ),
            const SizedBox(height: EklavyaSpacing.space4),
            Row(
              children: [
                Expanded(
                  child: _ResultSummaryBox(
                    label: 'Correct',
                    count: results.correctCount as int,
                    color: EklavyaColors.success,
                    icon: Icons.check_circle_outline,
                  ),
                ),
                const SizedBox(width: EklavyaSpacing.space2),
                Expanded(
                  child: _ResultSummaryBox(
                    label: 'Incorrect',
                    count: results.incorrectCount as int,
                    color: EklavyaColors.error,
                    icon: Icons.cancel_outlined,
                  ),
                ),
                const SizedBox(width: EklavyaSpacing.space2),
                Expanded(
                  child: _ResultSummaryBox(
                    label: 'Unattempted',
                    count: results.unattemptedCount as int,
                    color: EklavyaColors.textSecondary,
                    icon: Icons.radio_button_unchecked,
                  ),
                ),
              ],
            ),
            const SizedBox(height: EklavyaSpacing.space4),
            if ((results.sectionScores as Map).isNotEmpty) ...[
              Text(
                'Section Breakdown',
                style: EklavyaTypography.h2.copyWith(
                  color: EklavyaColors.textPrimary,
                ),
              ),
              const SizedBox(height: EklavyaSpacing.space2),
              for (final entry in (results.sectionScores as Map).entries) ...[
                GlassCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              entry.value.sectionName as String,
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
                      Wrap(
                        spacing: EklavyaSpacing.space3,
                        runSpacing: EklavyaSpacing.space1,
                        children: [
                          _MiniStat(
                            label: 'Correct',
                            value: '${entry.value.correct}',
                            color: EklavyaColors.success,
                          ),
                          _MiniStat(
                            label: 'Incorrect',
                            value: '${entry.value.incorrect}',
                            color: EklavyaColors.error,
                          ),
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
          GlassButton(
            label: 'Continue to Analytics',
            variant: GlassButtonVariant.primary,
            onPressed: () {
              onCancelAutoAdvance();
              context.go(AppRoutes.childAiStatusPath(testId));
            },
          ),
          const SizedBox(height: EklavyaSpacing.space3),
          GlassButton(
            label: 'Back to Dashboard',
            variant: GlassButtonVariant.secondary,
            onPressed: () {
              onCancelAutoAdvance();
              context.go(AppRoutes.childDashboard);
            },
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
