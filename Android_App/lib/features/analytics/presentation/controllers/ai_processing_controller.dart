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

/// Visible pipeline steps during AI analysis (Task 7.2).
enum AiProcessingStep {
  scoring('Scoring responses'),
  topicAnalysis('Topic analysis'),
  strategyGeneration('Strategy generation');

  const AiProcessingStep(this.label);
  final String label;
}

/// Immutable state for AI analytics processing.
@immutable
class AiProcessingState {
  const AiProcessingState({
    this.status = AiProcessingStatus.idle,
    this.step = AiProcessingStep.scoring,
    this.testId = '',
    this.studentId = '',
    this.analyticsId,
    this.report,
    this.errorMessage,
    this.elapsedSeconds = 0,
    this.pollAttempt = 0,
    this.isTimedOut = false,
  });

  final AiProcessingStatus status;
  final AiProcessingStep step;
  final String testId;
  final String studentId;
  final String? analyticsId;
  final AnalyticsReport? report;
  final String? errorMessage;
  final int elapsedSeconds;
  final int pollAttempt;
  final bool isTimedOut;

  bool get isProcessing =>
      status == AiProcessingStatus.triggering ||
      status == AiProcessingStatus.polling;

  /// GAP-040: non-null ONLY when the backend explicitly supplied prediction data.
  Map<String, dynamic>? get predictionData {
    final meta = report?.metadata;
    if (meta == null) return null;
    final raw = meta['prediction'] ?? meta['rank_prediction'];
    if (raw is Map<String, dynamic>) return raw;
    if (raw is Map) return Map<String, dynamic>.from(raw);
    if (meta['prediction_gated'] == true || meta['predicted_rank'] != null) {
      return <String, dynamic>{
        'predicted_rank': meta['predicted_rank'],
        'prediction_gated': meta['prediction_gated'] == true,
      };
    }
    return null;
  }

  AiProcessingState copyWith({
    AiProcessingStatus? status,
    AiProcessingStep? step,
    String? testId,
    String? studentId,
    String? analyticsId,
    AnalyticsReport? report,
    String? Function()? errorMessage,
    int? elapsedSeconds,
    int? pollAttempt,
    bool? isTimedOut,
  }) {
    return AiProcessingState(
      status: status ?? this.status,
      step: step ?? this.step,
      testId: testId ?? this.testId,
      studentId: studentId ?? this.studentId,
      analyticsId: analyticsId ?? this.analyticsId,
      report: report ?? this.report,
      errorMessage: errorMessage != null ? errorMessage() : this.errorMessage,
      elapsedSeconds: elapsedSeconds ?? this.elapsedSeconds,
      pollAttempt: pollAttempt ?? this.pollAttempt,
      isTimedOut: isTimedOut ?? this.isTimedOut,
    );
  }
}

/// Controller managing AI processing state machine:
/// TRIGGERING -> POLLING -> COMPLETED / FAILED / FAILED_RETRYABLE (incl. timeout)
/// with exponential backoff `2s -> 4s -> 8s -> 16s -> 30s` (cap 30s, max 5m).
class AiProcessingController extends StateNotifier<AiProcessingState> {
  AiProcessingController({
    required ChildAnalyticsRepository childRepository,
    required AnalyticsLocalDataSource localDataSource,
    List<int>? pollIntervals,
    Duration? overallTimeout,
    Future<void> Function(Duration duration)? delayFn,
    DateTime Function()? clock,
  })  : _childRepo = childRepository,
        _local = localDataSource,
        _pollIntervals = pollIntervals ?? const <int>[2, 4, 8, 16, 30],
        _overallTimeout = overallTimeout ?? const Duration(minutes: 5),
        _delayFn = delayFn,
        _clock = clock ?? DateTime.now,
        super(const AiProcessingState());

  final ChildAnalyticsRepository _childRepo;
  final AnalyticsLocalDataSource _local;
  final List<int> _pollIntervals;
  final Duration _overallTimeout;
  final Future<void> Function(Duration duration)? _delayFn;
  final DateTime Function() _clock;

  Timer? _elapsedTimer;
  Timer? _pollTimer;
  Completer<void>? _pollSleepCompleter;
  bool _isCancelled = false;

  Future<void> _sleep(Duration duration) async {
    final delay = _delayFn;
    if (delay != null) {
      await delay(duration);
      return;
    }
    if (_isCancelled || !mounted) return;
    final completer = Completer<void>();
    _pollSleepCompleter = completer;
    _pollTimer?.cancel();
    _pollTimer = Timer(duration, () {
      if (!completer.isCompleted) {
        completer.complete();
      }
    });
    await completer.future;
  }

  AiProcessingStep _stepForAttempt(int attempt) {
    if (attempt <= 0) return AiProcessingStep.scoring;
    if (attempt == 1) return AiProcessingStep.topicAnalysis;
    return AiProcessingStep.strategyGeneration;
  }

  /// Starts processing for the given [testId] and [studentId].
  Future<void> startProcessing({
    required String testId,
    required String studentId,
  }) async {
    _isCancelled = false;
    _stopTimers();

    // Check if report is already cached locally
    final cachedAnalyticsId = await _local.getLastAnalyticsId(testId);
    if (cachedAnalyticsId != null) {
      final cachedReport = await _local.getCachedReport(cachedAnalyticsId);
      if (cachedReport != null) {
        state = state.copyWith(
          status: AiProcessingStatus.completed,
          step: AiProcessingStep.strategyGeneration,
          testId: testId,
          studentId: studentId,
          analyticsId: cachedAnalyticsId,
          report: cachedReport,
          isTimedOut: false,
        );
        return;
      }
    }

    state = state.copyWith(
      status: AiProcessingStatus.triggering,
      step: AiProcessingStep.scoring,
      testId: testId,
      studentId: studentId,
      analyticsId: cachedAnalyticsId,
      errorMessage: () => null,
      elapsedSeconds: 0,
      pollAttempt: 0,
      isTimedOut: false,
    );

    _startElapsedTimer();

    final answers = await _local.getSubmittedAnswers(testId);

    if (cachedAnalyticsId != null && cachedAnalyticsId.isNotEmpty) {
      await _startPolling(cachedAnalyticsId);
      return;
    }

    final triggerResult = await _childRepo.triggerAnalysis(
      testId: testId,
      studentId: studentId,
      answers: answers ?? const <String, String>{},
      includeAiInsights: true,
      useCache: true,
    );

    if (_isCancelled || !mounted) return;

    if (triggerResult is ApiSuccess<AnalyticsResponse>) {
      final response = triggerResult.data;
      final analyticsId = response.analyticsId;
      state = state.copyWith(
        status: AiProcessingStatus.polling,
        step: AiProcessingStep.scoring,
        analyticsId: analyticsId,
      );
      await _startPolling(analyticsId);
    } else if (triggerResult is ApiFailure<AnalyticsResponse>) {
      _stopTimers();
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

  /// Runs polling loop with exponential backoff (`2s -> 4s -> 8s -> 16s -> 30s`,
  /// capped at `30s`) and a `5-minute` overall timeout.
  Future<void> _startPolling(String analyticsId) async {
    state = state.copyWith(
      status: AiProcessingStatus.polling,
      isTimedOut: false,
    );
    final startTime = _clock();
    var intervalIndex = 0;
    var attempt = 0;

    while (!_isCancelled && mounted) {
      final elapsed = _clock().difference(startTime);
      if (elapsed >= _overallTimeout) {
        _stopTimers();
        state = state.copyWith(
          status: AiProcessingStatus.failedRetryable,
          isTimedOut: true,
          errorMessage: () =>
              'Analysis is taking too long — check your connection and retry.',
        );
        return;
      }

      final secondsToWait = intervalIndex < _pollIntervals.length
          ? _pollIntervals[intervalIndex]
          : _pollIntervals.last;
      intervalIndex++;

      await _sleep(Duration(seconds: secondsToWait));
      if (_isCancelled || !mounted) return;

      // Re-check elapsed time cleanly after waiting (supports both real & fake timers).
      if (_clock().difference(startTime) >= _overallTimeout &&
          attempt > 0) {
        _stopTimers();
        state = state.copyWith(
          status: AiProcessingStatus.failedRetryable,
          isTimedOut: true,
          errorMessage: () =>
              'Analysis is taking too long — check your connection and retry.',
        );
        return;
      }

      attempt++;
      state = state.copyWith(
        pollAttempt: attempt,
        step: _stepForAttempt(attempt),
      );

      final reportResult = await _childRepo.getReport(analyticsId);
      if (_isCancelled || !mounted) return;

      if (reportResult is ApiSuccess<AnalyticsReport>) {
        _stopTimers();
        await _local.clearSubmittedAnswers(state.testId);
        state = state.copyWith(
          status: AiProcessingStatus.completed,
          step: AiProcessingStep.strategyGeneration,
          report: reportResult.data,
          isTimedOut: false,
        );
        return;
      } else if (reportResult is ApiFailure<AnalyticsReport>) {
        final error = reportResult.error;
        if (error.httpStatus == 404 || error.code == 'NOT_FOUND') {
          // 404 means analysis is still pending — continue polling.
          continue;
        } else if (error.httpStatus == 400 || error.httpStatus == 403) {
          _stopTimers();
          state = state.copyWith(
            status: AiProcessingStatus.failed,
            errorMessage: () => error.message,
          );
          return;
        } else {
          // 5xx / transport error: count attempt and continue polling until overall timeout.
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

  /// Cancels polling loop without blocking navigation.
  void cancel() {
    _isCancelled = true;
    _stopTimers();
  }

  void _startElapsedTimer() {
    _elapsedTimer?.cancel();
    _elapsedTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && !_isCancelled) {
        state = state.copyWith(elapsedSeconds: state.elapsedSeconds + 1);
      }
    });
  }

  void _stopTimers() {
    _elapsedTimer?.cancel();
    _elapsedTimer = null;
    _pollTimer?.cancel();
    _pollTimer = null;
    final completer = _pollSleepCompleter;
    if (completer != null && !completer.isCompleted) {
      completer.complete();
    }
    _pollSleepCompleter = null;
  }

  @override
  void dispose() {
    _isCancelled = true;
    _stopTimers();
    super.dispose();
  }
}
