import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/legacy.dart';

import '../../../../core/network/api_result.dart';
import '../../data/datasources/analytics_local_data_source.dart';
import '../../data/dto/analytics_dtos.dart';
import '../../domain/repositories/analytics_repository.dart';

/// Processing status enum matching text.md §4 state machine.
enum AiProcessingStatus {
  idle,
  triggering,
  polling,
  completed,
  failed,
  failedRetryable,
}

/// Immutable state for AI analytics processing.
@immutable
class AiProcessingState {
  const AiProcessingState({
    this.status = AiProcessingStatus.idle,
    this.testId = '',
    this.studentId = '',
    this.analyticsId,
    this.report,
    this.errorMessage,
    this.elapsedSeconds = 0,
    this.pollAttempt = 0,
  });

  final AiProcessingStatus status;
  final String testId;
  final String studentId;
  final String? analyticsId;
  final AnalyticsReport? report;
  final String? errorMessage;
  final int elapsedSeconds;
  final int pollAttempt;

  bool get isProcessing =>
      status == AiProcessingStatus.triggering ||
      status == AiProcessingStatus.polling;

  AiProcessingState copyWith({
    AiProcessingStatus? status,
    String? testId,
    String? studentId,
    String? analyticsId,
    AnalyticsReport? report,
    String? Function()? errorMessage,
    int? elapsedSeconds,
    int? pollAttempt,
  }) {
    return AiProcessingState(
      status: status ?? this.status,
      testId: testId ?? this.testId,
      studentId: studentId ?? this.studentId,
      analyticsId: analyticsId ?? this.analyticsId,
      report: report ?? this.report,
      errorMessage: errorMessage != null ? errorMessage() : this.errorMessage,
      elapsedSeconds: elapsedSeconds ?? this.elapsedSeconds,
      pollAttempt: pollAttempt ?? this.pollAttempt,
    );
  }
}

/// Controller managing AI processing state machine:
/// TRIGGERING -> POLLING -> COMPLETED / FAILED / FAILED_RETRYABLE
/// according to text.md §3 & §4.
class AiProcessingController extends StateNotifier<AiProcessingState> {
  AiProcessingController({
    required ChildAnalyticsRepository childRepository,
    required AnalyticsLocalDataSource localDataSource,
    List<int>? pollIntervals,
    Duration? overallTimeout,
    Future<void> Function(Duration duration)? delayFn,
  })  : _childRepo = childRepository,
        _local = localDataSource,
        _pollIntervals = pollIntervals ?? const [1, 3, 6, 12, 24, 30],
        _overallTimeout = overallTimeout ?? const Duration(minutes: 5),
        _delayFn = delayFn,
        super(const AiProcessingState());

  final ChildAnalyticsRepository _childRepo;
  final AnalyticsLocalDataSource _local;
  final List<int> _pollIntervals;
  final Duration _overallTimeout;
  final Future<void> Function(Duration duration)? _delayFn;

  Timer? _elapsedTimer;
  bool _isCancelled = false;

  Future<void> _sleep(Duration duration) async {
    final delay = _delayFn;
    if (delay != null) {
      await delay(duration);
    } else {
      await Future<void>.delayed(duration);
    }
  }

  /// Starts processing for the given [testId] and [studentId].
  Future<void> startProcessing({
    required String testId,
    required String studentId,
  }) async {
    _isCancelled = false;
    _stopElapsedTimer();

    // Check if report is already cached locally
    final cachedAnalyticsId = await _local.getLastAnalyticsId(testId);
    if (cachedAnalyticsId != null) {
      final cachedReport = await _local.getCachedReport(cachedAnalyticsId);
      if (cachedReport != null) {
        state = state.copyWith(
          status: AiProcessingStatus.completed,
          testId: testId,
          studentId: studentId,
          analyticsId: cachedAnalyticsId,
          report: cachedReport,
        );
        return;
      }
    }

    state = state.copyWith(
      status: AiProcessingStatus.triggering,
      testId: testId,
      studentId: studentId,
      analyticsId: cachedAnalyticsId,
      errorMessage: () => null,
      elapsedSeconds: 0,
      pollAttempt: 0,
    );

    _startElapsedTimer();

    // Retrieve submitted answers from Phase 09 handoff
    final answers = await _local.getSubmittedAnswers(testId);

    // If we have an existing analytics_id, we can proceed to poll directly
    if (cachedAnalyticsId != null && cachedAnalyticsId.isNotEmpty) {
      await _startPolling(cachedAnalyticsId);
      return;
    }

    // Trigger analysis with real Phase 09 answers
    final triggerResult = await _childRepo.triggerAnalysis(
      testId: testId,
      studentId: studentId,
      answers: answers ?? const {},
      includeAiInsights: true,
      useCache: true,
    );

    if (_isCancelled) return;

    if (triggerResult is ApiSuccess<AnalyticsResponse>) {
      final response = triggerResult.data;
      final analyticsId = response.analyticsId;
      state = state.copyWith(
        status: AiProcessingStatus.polling,
        analyticsId: analyticsId,
      );
      await _startPolling(analyticsId);
    } else if (triggerResult is ApiFailure<AnalyticsResponse>) {
      _stopElapsedTimer();
      final error = triggerResult.error;
      if (error.httpStatus == 400 || error.httpStatus == 403) {
        state = state.copyWith(
          status: AiProcessingStatus.failed,
          errorMessage: () => error.message,
        );
      } else {
        state = state.copyWith(
          status: AiProcessingStatus.failedRetryable,
          errorMessage: () => error.message.isNotEmpty
              ? error.message
              : 'Failed to start analysis. Please check your connection and retry.',
        );
      }
    }
  }

  /// Runs polling loop with backoff per text.md §3:
  /// Wait 1s, then 3s, 6s, 12s, 24s, capped at 30s.
  /// 5-minute overall timeout.
  Future<void> _startPolling(String analyticsId) async {
    state = state.copyWith(status: AiProcessingStatus.polling);
    final startTime = DateTime.now();
    var intervalIndex = 0;
    var attempt = 0;

    while (!_isCancelled && mounted) {
      final elapsed = DateTime.now().difference(startTime);
      if (elapsed >= _overallTimeout) {
        _stopElapsedTimer();
        state = state.copyWith(
          status: AiProcessingStatus.failedRetryable,
          errorMessage: () =>
              'Analysis is taking too long — check your connection and retry.',
        );
        return;
      }

      // Determine wait interval
      final secondsToWait = intervalIndex < _pollIntervals.length
          ? _pollIntervals[intervalIndex]
          : _pollIntervals.last;
      intervalIndex++;

      await _sleep(Duration(seconds: secondsToWait));
      if (_isCancelled || !mounted) return;

      attempt++;
      state = state.copyWith(pollAttempt: attempt);

      // Bare report fetch
      final reportResult = await _childRepo.getReport(analyticsId);
      if (_isCancelled || !mounted) return;

      if (reportResult is ApiSuccess<AnalyticsReport>) {
        _stopElapsedTimer();
        // Clear submitted answers upon terminal analytics success per text.md §5
        await _local.clearSubmittedAnswers(state.testId);
        state = state.copyWith(
          status: AiProcessingStatus.completed,
          report: reportResult.data,
        );
        return;
      } else if (reportResult is ApiFailure<AnalyticsReport>) {
        final error = reportResult.error;
        if (error.httpStatus == 404 || error.code == 'NOT_FOUND') {
          // 404 means analysis is still pending — continue polling
          continue;
        } else if (error.httpStatus == 400 || error.httpStatus == 403) {
          _stopElapsedTimer();
          state = state.copyWith(
            status: AiProcessingStatus.failed,
            errorMessage: () => error.message,
          );
          return;
        } else {
          // 5xx / transport error: count attempt and continue polling until overall timeout
          continue;
        }
      }
    }
  }

  /// Retries the analysis from current or initial step.
  Future<void> retry() async {
    final id = state.analyticsId;
    if (id != null && id.isNotEmpty) {
      _isCancelled = false;
      _startElapsedTimer();
      await _startPolling(id);
    } else if (state.testId.isNotEmpty && state.studentId.isNotEmpty) {
      await startProcessing(
        testId: state.testId,
        studentId: state.studentId,
      );
    }
  }

  /// Cancels polling loop without blocking navigation (text.md §3).
  void cancel() {
    _isCancelled = true;
    _stopElapsedTimer();
  }

  void _startElapsedTimer() {
    _elapsedTimer?.cancel();
    _elapsedTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (mounted) {
        state = state.copyWith(elapsedSeconds: state.elapsedSeconds + 1);
      }
    });
  }

  void _stopElapsedTimer() {
    _elapsedTimer?.cancel();
    _elapsedTimer = null;
  }

  @override
  void dispose() {
    _isCancelled = true;
    _stopElapsedTimer();
    super.dispose();
  }
}
