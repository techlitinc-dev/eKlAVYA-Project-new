import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/legacy.dart';
import '../../../../core/network/api_error.dart';
import '../../../child/data/dto/diagnostic_test_dtos.dart';
import '../../data/datasources/cbt_local_store.dart';
import '../../data/models/cbt_models.dart';
import '../../domain/cbt_submission_gateway.dart';

/// Immutable UI & timer state managed by [TestSessionController].
@immutable
class TestSessionState {
  const TestSessionState({
    this.payload,
    this.palette = const <PaletteEntry>[],
    this.currentIndex = 0,
    this.remainingSeconds = 0,
    this.deadlineEpochMs = 0,
    this.isRunning = false,
    this.submissionOutcome = CbtSubmissionOutcome.idle,
    this.results,
    this.error,
    this.hasPendingSubmission = false,
  });

  final CbtTestPayload? payload;
  final List<PaletteEntry> palette;
  final int currentIndex;
  final int remainingSeconds;
  final int deadlineEpochMs;
  final bool isRunning;
  final CbtSubmissionOutcome submissionOutcome;
  final TestResults? results;
  final ApiError? error;
  final bool hasPendingSubmission;

  bool get hasTest => payload != null && payload!.questions.isNotEmpty;

  CbtQuestion? get currentQuestion {
    if (!hasTest) return null;
    final idx = currentIndex.clamp(0, payload!.questions.length - 1);
    return payload!.questions[idx];
  }

  PaletteEntry? get currentPaletteEntry {
    if (palette.isEmpty) return null;
    final idx = currentIndex.clamp(0, palette.length - 1);
    return palette[idx];
  }

  PaletteSummaryCounts get counts {
    var notVisited = 0;
    var notAnswered = 0;
    var answered = 0;
    var marked = 0;
    var answeredAndMarked = 0;
    for (final entry in palette) {
      switch (entry.status) {
        case PaletteStatus.notVisited:
          notVisited++;
        case PaletteStatus.notAnswered:
          notAnswered++;
        case PaletteStatus.answered:
          answered++;
        case PaletteStatus.markedForReview:
          marked++;
        case PaletteStatus.answeredAndMarked:
          answeredAndMarked++;
      }
    }
    return PaletteSummaryCounts(
      notVisited: notVisited,
      notAnswered: notAnswered,
      answered: answered,
      markedForReview: marked,
      answeredAndMarked: answeredAndMarked,
    );
  }

  TestSessionState copyWith({
    CbtTestPayload? Function()? payload,
    List<PaletteEntry>? palette,
    int? currentIndex,
    int? remainingSeconds,
    int? deadlineEpochMs,
    bool? isRunning,
    CbtSubmissionOutcome? submissionOutcome,
    TestResults? Function()? results,
    ApiError? Function()? error,
    bool? hasPendingSubmission,
  }) {
    return TestSessionState(
      payload: payload != null ? payload() : this.payload,
      palette: palette ?? this.palette,
      currentIndex: currentIndex ?? this.currentIndex,
      remainingSeconds: remainingSeconds ?? this.remainingSeconds,
      deadlineEpochMs: deadlineEpochMs ?? this.deadlineEpochMs,
      isRunning: isRunning ?? this.isRunning,
      submissionOutcome: submissionOutcome ?? this.submissionOutcome,
      results: results != null ? results() : this.results,
      error: error != null ? error() : this.error,
      hasPendingSubmission: hasPendingSubmission ?? this.hasPendingSubmission,
    );
  }
}

/// Shared offline-safe, owner-scoped CBT engine controller for Phase 06 & Phase 11.
class TestSessionController extends StateNotifier<TestSessionState> {
  TestSessionController({
    required CbtLocalStore localStore,
    required CbtSubmissionGateway gateway,
    required String? Function() studentIdReader,
    DateTime Function()? clock,
    Stream<bool>? onlineChanges,
    Duration tickInterval = const Duration(seconds: 1),
    Duration persistDebounce = const Duration(milliseconds: 50),
  })  : _localStore = localStore,
        _gateway = gateway,
        _studentIdReader = studentIdReader,
        _clock = clock ?? DateTime.now,
        _onlineChanges = onlineChanges,
        _tickInterval = tickInterval,
        _persistDebounce = persistDebounce,
        super(const TestSessionState());

  final CbtLocalStore _localStore;
  final CbtSubmissionGateway _gateway;
  final String? Function() _studentIdReader;
  final DateTime Function() _clock;
  final Stream<bool>? _onlineChanges;
  final Duration _tickInterval;
  final Duration _persistDebounce;

  Timer? _countdownTimer;
  Timer? _persistTimer;
  StreamSubscription<bool>? _reconnectSub;
  Future<bool>? _inFlightSubmit;
  DateTime? _questionEnteredAt;
  final Stopwatch _sessionStopwatch = Stopwatch();
  int _secondsAtRunStart = 0;

  String? get _activeStudentId {
    final sid = (_studentIdReader() ?? '').trim();
    return sid.isEmpty ? null : sid;
  }

  /// Persists the test payload & seeded palette BEFORE starting the 1s timer.
  /// Restores any matching owner session unless [forceRestart] is true.
  Future<void> start(
    CbtTestPayload payload, {
    bool forceRestart = false,
  }) async {
    final studentId = _activeStudentId;
    if (studentId == null) {
      state = state.copyWith(
        error: () => const ApiError(
          code: 'UNAUTHENTICATED',
          message: 'Active student session required to start test.',
          type: ApiErrorType.authentication,
        ),
      );
      return;
    }

    if (forceRestart) {
      await _localStore.clear(studentId: studentId, testId: payload.testId);
      await _localStore.clearPendingSubmission(
        studentId: studentId,
        testId: payload.testId,
      );
    } else {
      final restored = await restore(payload.testId);
      if (restored && state.payload?.testId == payload.testId) {
        return;
      }
    }

    final now = _clock().toUtc();
    final deadlineUtc = _computeInitialDeadline(payload, now);
    final deadlineMs = deadlineUtc.millisecondsSinceEpoch;
    final initialRemaining =
        deadlineUtc.difference(now).inSeconds.clamp(0, payload.durationSeconds);

    final seededPalette = List<PaletteEntry>.generate(
      payload.questions.length,
      (i) => i == 0
          ? const PaletteEntry(status: PaletteStatus.notAnswered)
          : const PaletteEntry(),
    );

    // Persist full payload & initial snapshot BEFORE starting countdown.
    await _localStore.savePayload(studentId: studentId, payload: payload);
    await _localStore.savePalette(
      studentId: studentId,
      testId: payload.testId,
      palette: seededPalette,
    );
    await _localStore.saveIndex(
      studentId: studentId,
      testId: payload.testId,
      index: 0,
    );
    await _localStore.saveSecondsLeft(
      studentId: studentId,
      testId: payload.testId,
      secondsLeft: initialRemaining,
    );
    await _localStore.saveDeadline(
      studentId: studentId,
      testId: payload.testId,
      deadlineEpochMs: deadlineMs,
    );
    if (!mounted) return;

    state = TestSessionState(
      payload: payload,
      palette: List<PaletteEntry>.unmodifiable(seededPalette),
      currentIndex: 0,
      remainingSeconds: initialRemaining,
      deadlineEpochMs: deadlineMs,
      isRunning: initialRemaining > 0,
      submissionOutcome: CbtSubmissionOutcome.idle,
    );

    _beginClock(initialRemaining);
    if (initialRemaining <= 0) {
      unawaited(submit());
    }
  }

  /// Attempts to restore an owner-scoped saved test snapshot.
  /// Returns `false` cleanly (and blocks cross-account leakage) if absent or foreign.
  Future<bool> restore(String testId) async {
    final studentId = _activeStudentId;
    if (studentId == null) return false;

    final snapshot = await _localStore.loadSnapshot(
      studentId: studentId,
      testId: testId,
    );
    if (!mounted || snapshot == null) return false;

    final nowMs = _clock().toUtc().millisecondsSinceEpoch;
    final deadlineRemaining = snapshot.deadlineEpochMs > 0
        ? ((snapshot.deadlineEpochMs - nowMs) / 1000)
            .floor()
            .clamp(0, snapshot.payload.durationSeconds)
        : snapshot.secondsLeft;

    // Anti-clock-rollback invariant: remaining cannot exceed stored secondsLeft
    // or stored absolute deadline.
    final safeRemaining = deadlineRemaining < snapshot.secondsLeft
        ? deadlineRemaining
        : snapshot.secondsLeft;

    final pending = await _localStore.loadPendingSubmission(
      studentId: studentId,
      testId: testId,
    );
    if (!mounted) return false;

    state = TestSessionState(
      payload: snapshot.payload,
      palette: List<PaletteEntry>.unmodifiable(snapshot.palette),
      currentIndex: snapshot.currentIndex,
      remainingSeconds: safeRemaining,
      deadlineEpochMs: snapshot.deadlineEpochMs,
      isRunning: pending == null && safeRemaining > 0,
      submissionOutcome: pending != null
          ? CbtSubmissionOutcome.queuedOffline
          : CbtSubmissionOutcome.idle,
      hasPendingSubmission: pending != null,
    );

    if (pending != null) {
      _registerReconnectListenerOnce(testId);
      return true;
    }

    _beginClock(safeRemaining);
    if (safeRemaining <= 0) {
      unawaited(submit());
    }
    return true;
  }

  /// Synchronously updates the active question response, advances to next
  /// question (when not at the end), and schedules a 50 ms debounced persist.
  void saveAndNext({String? option, String? numericAnswer}) {
    if (!state.hasTest || state.palette.isEmpty) return;

    final idx = state.currentIndex;
    final current = state.palette[idx];
    final accumulated = _consumeCurrentQuestionElapsedSeconds(current);
    final cleanOpt = option?.trim();
    final cleanNum = numericAnswer?.trim();
    final resolvedOpt = cleanOpt ?? (cleanNum == null ? current.selectedOption : null);
    final resolvedNum = cleanNum ?? (cleanOpt == null ? current.numericAnswer : null);
    final hasAns = (resolvedOpt != null && resolvedOpt.isNotEmpty) ||
        (resolvedNum != null && resolvedNum.isNotEmpty);

    final nextPalette = List<PaletteEntry>.from(state.palette);
    nextPalette[idx] = current.copyWith(
      status: hasAns ? PaletteStatus.answered : PaletteStatus.notAnswered,
      selectedOption: () => (resolvedOpt?.isNotEmpty == true) ? resolvedOpt : null,
      numericAnswer: () => (resolvedNum?.isNotEmpty == true) ? resolvedNum : null,
      timeSpentSeconds: accumulated,
    );

    final nextIdx =
        idx < nextPalette.length - 1 ? idx + 1 : idx;
    if (nextIdx != idx &&
        nextPalette[nextIdx].status == PaletteStatus.notVisited) {
      nextPalette[nextIdx] = nextPalette[nextIdx].copyWith(
        status: PaletteStatus.notAnswered,
      );
    }

    state = state.copyWith(
      palette: List<PaletteEntry>.unmodifiable(nextPalette),
      currentIndex: nextIdx,
    );
    _scheduleDebouncedPersist();
  }

  /// Synchronously marks the active question for review (`markedForReview` or
  /// `answeredAndMarked`), optionally advancing to the next question.
  void markForReview({
    String? option,
    String? numericAnswer,
    bool advance = true,
  }) {
    if (!state.hasTest || state.palette.isEmpty) return;

    final idx = state.currentIndex;
    final current = state.palette[idx];
    final accumulated = _consumeCurrentQuestionElapsedSeconds(current);
    final resolvedOpt = option?.trim() ?? current.selectedOption;
    final resolvedNum = numericAnswer?.trim() ?? current.numericAnswer;
    final hasAns = (resolvedOpt != null && resolvedOpt.isNotEmpty) ||
        (resolvedNum != null && resolvedNum.isNotEmpty);

    final nextPalette = List<PaletteEntry>.from(state.palette);
    nextPalette[idx] = current.copyWith(
      status: hasAns
          ? PaletteStatus.answeredAndMarked
          : PaletteStatus.markedForReview,
      selectedOption: () => (resolvedOpt?.isNotEmpty == true) ? resolvedOpt : null,
      numericAnswer: () => (resolvedNum?.isNotEmpty == true) ? resolvedNum : null,
      timeSpentSeconds: accumulated,
    );

    final nextIdx = (advance && idx < nextPalette.length - 1) ? idx + 1 : idx;
    if (nextIdx != idx &&
        nextPalette[nextIdx].status == PaletteStatus.notVisited) {
      nextPalette[nextIdx] = nextPalette[nextIdx].copyWith(
        status: PaletteStatus.notAnswered,
      );
    }

    state = state.copyWith(
      palette: List<PaletteEntry>.unmodifiable(nextPalette),
      currentIndex: nextIdx,
    );
    _scheduleDebouncedPersist();
  }

  /// Synchronously clears any response on the current question.
  void clearResponse() {
    if (!state.hasTest || state.palette.isEmpty) return;

    final idx = state.currentIndex;
    final current = state.palette[idx];
    final accumulated = _consumeCurrentQuestionElapsedSeconds(current);

    final nextPalette = List<PaletteEntry>.from(state.palette);
    nextPalette[idx] = current.copyWith(
      status: PaletteStatus.notAnswered,
      selectedOption: () => null,
      numericAnswer: () => null,
      timeSpentSeconds: accumulated,
    );

    state = state.copyWith(
      palette: List<PaletteEntry>.unmodifiable(nextPalette),
    );
    _scheduleDebouncedPersist();
  }

  /// Synchronously jumps to [targetIndex], preserving elapsed time on current
  /// question and flipping any `notVisited` destination to `notAnswered`.
  void jumpTo(int targetIndex) {
    if (!state.hasTest || state.palette.isEmpty) return;
    final bounded = targetIndex.clamp(0, state.palette.length - 1);
    if (bounded == state.currentIndex) return;

    final nextPalette = List<PaletteEntry>.from(state.palette);
    final oldIdx = state.currentIndex;
    final oldEntry = nextPalette[oldIdx];
    final accumulated = _consumeCurrentQuestionElapsedSeconds(oldEntry);

    nextPalette[oldIdx] = oldEntry.copyWith(
      status: oldEntry.status == PaletteStatus.notVisited
          ? PaletteStatus.notAnswered
          : oldEntry.status,
      timeSpentSeconds: accumulated,
    );

    if (nextPalette[bounded].status == PaletteStatus.notVisited) {
      nextPalette[bounded] = nextPalette[bounded].copyWith(
        status: PaletteStatus.notAnswered,
      );
    }

    state = state.copyWith(
      palette: List<PaletteEntry>.unmodifiable(nextPalette),
      currentIndex: bounded,
    );
    _scheduleDebouncedPersist();
  }

  /// Single 1s countdown tick checked against absolute UTC deadline AND
  /// monotonic stopwatch elapsed time so device clock rollbacks cannot extend time.
  void tick() {
    if (!state.isRunning || !state.hasTest) return;

    final payload = state.payload!;
    final nowMs = _clock().toUtc().millisecondsSinceEpoch;
    final deadlineRemaining = state.deadlineEpochMs > 0
        ? ((state.deadlineEpochMs - nowMs) / 1000)
            .floor()
            .clamp(0, payload.durationSeconds)
        : state.remainingSeconds;

    final monotonicElapsed = _sessionStopwatch.elapsed.inSeconds;
    final monotonicRemaining =
        (_secondsAtRunStart - monotonicElapsed).clamp(0, payload.durationSeconds);

    // Take minimum across previous remaining, deadline remaining, and monotonic
    // budget so neither backwards nor forwards clock jumps inflate time.
    final nextRemaining = [
      state.remainingSeconds,
      deadlineRemaining,
      monotonicRemaining,
    ].reduce((a, b) => a < b ? a : b);

    // Accumulate measured per-question time if at least 1s elapsed.
    final nextPalette = List<PaletteEntry>.from(state.palette);
    if (nextPalette.isNotEmpty) {
      final idx = state.currentIndex.clamp(0, nextPalette.length - 1);
      final updatedTime = _consumeCurrentQuestionElapsedSeconds(nextPalette[idx]);
      if (updatedTime != nextPalette[idx].timeSpentSeconds) {
        nextPalette[idx] = nextPalette[idx].copyWith(
          timeSpentSeconds: updatedTime,
        );
      }
    }

    state = state.copyWith(
      palette: List<PaletteEntry>.unmodifiable(nextPalette),
      remainingSeconds: nextRemaining,
    );
    _scheduleDebouncedPersist();

    if (nextRemaining <= 0) {
      _stopTimers();
      state = state.copyWith(isRunning: false);
      unawaited(submit());
    }
  }

  /// Single-flight submit path shared by manual submit, timer expiry, and
  /// offline reconnect retry. Duplicate concurrent or post-success calls never
  /// send a second network request.
  Future<bool> submit() {
    if (state.submissionOutcome == CbtSubmissionOutcome.submitted ||
        state.submissionOutcome ==
            CbtSubmissionOutcome.duplicateConflictSuccess) {
      return Future<bool>.value(true);
    }
    if (_inFlightSubmit != null) {
      return _inFlightSubmit!;
    }
    final future = _performSubmit();
    _inFlightSubmit = future;
    future.whenComplete(() {
      if (identical(_inFlightSubmit, future)) {
        _inFlightSubmit = null;
      }
    });
    return future;
  }

  /// Retries any locally queued submission (`pending_submission_<testId>`).
  Future<bool> retryPendingSubmission(String testId) async {
    final studentId = _activeStudentId;
    if (studentId == null) return false;
    if (state.submissionOutcome == CbtSubmissionOutcome.submitted ||
        state.submissionOutcome ==
            CbtSubmissionOutcome.duplicateConflictSuccess) {
      return true;
    }
    if (_inFlightSubmit != null) {
      return _inFlightSubmit!;
    }

    final pending = await _localStore.loadPendingSubmission(
      studentId: studentId,
      testId: testId,
    );
    if (pending == null) return false;

    final future = _dispatchSubmission(studentId, pending);
    _inFlightSubmit = future;
    try {
      return await future;
    } finally {
      if (identical(_inFlightSubmit, future)) {
        _inFlightSubmit = null;
      }
    }
  }

  Future<bool> _performSubmit() async {
    final payload = state.payload;
    final studentId = _activeStudentId;
    if (payload == null || studentId == null) return false;

    _stopTimers();
    _persistTimer?.cancel();

    // Flush active question elapsed time cleanly.
    final finalPalette = List<PaletteEntry>.from(state.palette);
    if (finalPalette.isNotEmpty) {
      final idx = state.currentIndex.clamp(0, finalPalette.length - 1);
      finalPalette[idx] = finalPalette[idx].copyWith(
        timeSpentSeconds: _consumeCurrentQuestionElapsedSeconds(
          finalPalette[idx],
        ),
      );
    }

    final byNumber = <String, String>{};
    final byId = <String, String>{};
    final timeById = <String, int>{};

    for (var i = 0; i < payload.questions.length; i++) {
      final q = payload.questions[i];
      final entry = i < finalPalette.length ? finalPalette[i] : const PaletteEntry();
      final answer = entry.effectiveResponse;
      byNumber[q.questionNumber.toString()] = answer;
      byId[q.id] = answer;
      timeById[q.id] = entry.timeSpentSeconds;
    }

    final elapsedTotal =
        (payload.durationSeconds - state.remainingSeconds).clamp(0, payload.durationSeconds);

    final submission = CbtSubmissionPayload(
      testId: payload.testId,
      studentId: studentId,
      idempotencyKey: '$studentId:${payload.testId}',
      timeTakenSeconds: elapsedTotal,
      submissionTimeIso: _clock().toUtc().toIso8601String(),
      answersByQuestionNumber: byNumber,
      answersByQuestionId: byId,
      timeSpentByQuestionId: timeById,
    );

    state = state.copyWith(
      palette: List<PaletteEntry>.unmodifiable(finalPalette),
      isRunning: false,
      submissionOutcome: CbtSubmissionOutcome.submitting,
      error: () => null,
    );

    return _dispatchSubmission(studentId, submission);
  }

  Future<bool> _dispatchSubmission(
    String studentId,
    CbtSubmissionPayload submission,
  ) async {
    state = state.copyWith(
      submissionOutcome: CbtSubmissionOutcome.submitting,
      error: () => null,
    );

    final result = await _gateway.submit(submission);
    if (!mounted) return false;

    return result.when(
      success: (results) async {
        await _localStore.clearPendingSubmission(
          studentId: studentId,
          testId: submission.testId,
        );
        await _localStore.clear(
          studentId: studentId,
          testId: submission.testId,
        );
        await _reconnectSub?.cancel();
        _reconnectSub = null;
        if (!mounted) return true;
        state = state.copyWith(
          submissionOutcome: CbtSubmissionOutcome.submitted,
          results: () => results,
          hasPendingSubmission: false,
          error: () => null,
        );
        return true;
      },
      failure: (err) async {
        // HTTP 409 Conflict indicates server already accepted the idempotent attempt.
        if (err.httpStatus == 409) {
          await _localStore.clearPendingSubmission(
            studentId: studentId,
            testId: submission.testId,
          );
          await _localStore.clear(
            studentId: studentId,
            testId: submission.testId,
          );
          await _reconnectSub?.cancel();
          _reconnectSub = null;
          if (!mounted) return true;
          state = state.copyWith(
            submissionOutcome: CbtSubmissionOutcome.duplicateConflictSuccess,
            hasPendingSubmission: false,
            error: () => null,
          );
          return true;
        }

        if (err.isNetwork) {
          await _localStore.savePendingSubmission(
            studentId: studentId,
            payload: submission,
          );
          _registerReconnectListenerOnce(submission.testId);
          if (!mounted) return false;
          state = state.copyWith(
            submissionOutcome: CbtSubmissionOutcome.queuedOffline,
            hasPendingSubmission: true,
            error: () => err,
          );
          return false;
        }

        // Preserve local store on non-accepted server errors so answers are never lost.
        state = state.copyWith(
          submissionOutcome: CbtSubmissionOutcome.failed,
          error: () => err,
        );
        return false;
      },
    );
  }

  void _registerReconnectListenerOnce(String testId) {
    if (_reconnectSub != null || _onlineChanges == null) return;
    _reconnectSub = _onlineChanges.listen((isOnline) {
      if (isOnline) {
        unawaited(retryPendingSubmission(testId));
      }
    });
  }

  DateTime _computeInitialDeadline(CbtTestPayload payload, DateTime nowUtc) {
    if (payload.serverDeadlineIso != null &&
        payload.serverDeadlineIso!.trim().isNotEmpty) {
      final parsed = DateTime.tryParse(payload.serverDeadlineIso!.trim());
      if (parsed != null) {
        return parsed.toUtc();
      }
    }
    return nowUtc.add(Duration(seconds: payload.durationSeconds));
  }

  void _beginClock(int initialRemaining) {
    _stopTimers();
    _secondsAtRunStart = initialRemaining;
    _sessionStopwatch
      ..reset()
      ..start();
    _questionEnteredAt = _clock().toUtc();
    if (initialRemaining > 0) {
      _countdownTimer = Timer.periodic(_tickInterval, (_) => tick());
    }
  }

  int _consumeCurrentQuestionElapsedSeconds(PaletteEntry entry) {
    final now = _clock().toUtc();
    final entered = _questionEnteredAt;
    _questionEnteredAt = now;
    if (entered == null) return entry.timeSpentSeconds;
    final delta = now.difference(entered).inSeconds;
    if (delta <= 0) return entry.timeSpentSeconds;
    return entry.timeSpentSeconds + delta;
  }

  void _scheduleDebouncedPersist() {
    _persistTimer?.cancel();
    _persistTimer = Timer(_persistDebounce, () {
      unawaited(_flushPersistNow());
    });
  }

  Future<void> _flushPersistNow() async {
    final payload = state.payload;
    final studentId = _activeStudentId;
    if (payload == null || studentId == null) return;
    await Future.wait(<Future<void>>[
      _localStore.savePalette(
        studentId: studentId,
        testId: payload.testId,
        palette: state.palette,
      ),
      _localStore.saveIndex(
        studentId: studentId,
        testId: payload.testId,
        index: state.currentIndex,
      ),
      _localStore.saveSecondsLeft(
        studentId: studentId,
        testId: payload.testId,
        secondsLeft: state.remainingSeconds,
      ),
    ]);
  }

  void _stopTimers() {
    _countdownTimer?.cancel();
    _countdownTimer = null;
    _sessionStopwatch.stop();
  }

  @override
  void dispose() {
    _stopTimers();
    _persistTimer?.cancel();
    _persistTimer = null;
    unawaited(_reconnectSub?.cancel());
    _reconnectSub = null;
    super.dispose();
  }
}
