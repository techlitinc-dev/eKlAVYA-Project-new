import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/legacy.dart';

import '../../../../core/network/api_error.dart';
import '../../../../core/network/sse_client.dart';
import '../../data/datasources/ai_hub_remote_data_source.dart';
import '../../data/dtos/ai_hub_dtos.dart';

/// Ordered SSE stages (`Task 9.4`: `analyzing -> reasoning -> solution`).
const List<String> kDoubtSolverStages = <String>[
  'analyzing',
  'reasoning',
  'solution',
];

enum DoubtSolverStage {
  idle,
  analyzing,
  reasoning,
  solution,
  done,
  error,
  cancelled,
}

/// Stage-aware immutable state for [DoubtSolverController] (`Task 9.4`).
@immutable
class DoubtSolverState {
  const DoubtSolverState({
    this.query = '',
    this.subject = 'Physics',
    this.exam = 'jee_main',
    this.language = 'en',
    this.mode = 'step_by_step',
    this.stage = DoubtSolverStage.idle,
    this.stageBuffers = const <String, String>{},
    this.completedStages = const <String>{},
    this.isMockFallback = false,
    this.error,
  });

  final String query;
  final String subject;
  final String exam;
  final String language;
  final String mode;
  final DoubtSolverStage stage;
  final Map<String, String> stageBuffers;
  final Set<String> completedStages;
  final bool isMockFallback;
  final AppError? error;

  bool get isStreaming =>
      stage == DoubtSolverStage.analyzing ||
      stage == DoubtSolverStage.reasoning ||
      stage == DoubtSolverStage.solution;

  String bufferFor(String stageKey) => stageBuffers[stageKey] ?? '';

  /// Combined answer prioritizing the `solution` stage buffer when present,
  /// otherwise joining non-empty stage buffers cleanly.
  String get finalAnswer {
    final solutionText = bufferFor('solution').trim();
    if (solutionText.isNotEmpty) return solutionText;
    final parts = <String>[];
    for (final key in kDoubtSolverStages) {
      final chunk = bufferFor(key).trim();
      if (chunk.isNotEmpty) parts.add(chunk);
    }
    return parts.join('\n\n');
  }

  /// Complete ordered transcript across all streamed stages.
  String get fullTranscript {
    final parts = <String>[];
    for (final key in kDoubtSolverStages) {
      final chunk = bufferFor(key).trim();
      if (chunk.isNotEmpty) parts.add(chunk);
    }
    return parts.join('\n\n');
  }

  DoubtSolverState copyWith({
    String? query,
    String? subject,
    String? exam,
    String? language,
    String? mode,
    DoubtSolverStage? stage,
    Map<String, String>? stageBuffers,
    Set<String>? completedStages,
    bool? isMockFallback,
    AppError? Function()? error,
  }) {
    return DoubtSolverState(
      query: query ?? this.query,
      subject: subject ?? this.subject,
      exam: exam ?? this.exam,
      language: language ?? this.language,
      mode: mode ?? this.mode,
      stage: stage ?? this.stage,
      stageBuffers: stageBuffers ?? this.stageBuffers,
      completedStages: completedStages ?? this.completedStages,
      isMockFallback: isMockFallback ?? this.isMockFallback,
      error: error != null ? error() : this.error,
    );
  }
}

/// Stage-aware SSE streaming Doubt Solver controller (`Task 9.4`).
class DoubtSolverController extends StateNotifier<DoubtSolverState> {
  DoubtSolverController({
    required AiHubRemoteDataSource remoteDataSource,
  })  : _remote = remoteDataSource,
        super(const DoubtSolverState());

  final AiHubRemoteDataSource _remote;
  StreamSubscription<SseEvent>? _subscription;
  CancelToken? _cancelToken;
  int _streamEpoch = 0;

  void setQuery(String query) => state = state.copyWith(query: query);
  void setSubject(String subject) => state = state.copyWith(subject: subject);
  void setLanguage(String language) =>
      state = state.copyWith(language: language);
  void setMode(String mode) => state = state.copyWith(mode: mode);

  static DoubtSolverStage _parseStage(String raw, DoubtSolverStage fallback) {
    switch (raw.trim().toLowerCase()) {
      case 'analyzing':
        return DoubtSolverStage.analyzing;
      case 'reasoning':
        return DoubtSolverStage.reasoning;
      case 'solution':
        return DoubtSolverStage.solution;
      default:
        return fallback;
    }
  }

  /// Starts streaming staged deltas (`analyzing -> reasoning -> solution`)
  /// from `POST /api/ai-hub/chat/stream`.
  Future<void> start({
    String? query,
    String? subject,
    String? exam,
    String? language,
    String? mode,
  }) async {
    final effectiveQuery = (query ?? state.query).trim();
    if (effectiveQuery.isEmpty) return;

    await _cancelActiveHandles();
    final epoch = ++_streamEpoch;
    final token = CancelToken();
    _cancelToken = token;

    final nextSubject = subject ?? state.subject;
    final nextExam = exam ?? state.exam;
    final nextLanguage = language ?? state.language;
    final nextMode = mode ?? state.mode;

    state = DoubtSolverState(
      query: effectiveQuery,
      subject: nextSubject,
      exam: nextExam,
      language: nextLanguage,
      mode: nextMode,
      stage: DoubtSolverStage.analyzing,
      stageBuffers: const <String, String>{},
      completedStages: const <String>{},
      isMockFallback: false,
      error: null,
    );

    final stream = _remote.streamDoubtSolver(
      ChatStreamRequest(
        query: effectiveQuery,
        subject: nextSubject,
        exam: nextExam,
        language: nextLanguage,
        mode: nextMode,
      ),
      cancelToken: token,
    );

    _subscription = stream.listen(
      (event) {
        if (!mounted || epoch != _streamEpoch) return;
        final rawStage = event.stage.trim().toLowerCase();
        final activeKey = kDoubtSolverStages.contains(rawStage)
            ? rawStage
            : (state.stage == DoubtSolverStage.analyzing ||
                    state.stage == DoubtSolverStage.reasoning ||
                    state.stage == DoubtSolverStage.solution)
                ? state.stage.name
                : 'analyzing';

        final nextStage = _parseStage(activeKey, state.stage);
        final nextCompleted = Set<String>.from(state.completedStages);
        final activeIdx = kDoubtSolverStages.indexOf(activeKey);
        if (activeIdx > 0) {
          for (var i = 0; i < activeIdx; i++) {
            nextCompleted.add(kDoubtSolverStages[i]);
          }
        }

        final nextBuffers = Map<String, String>.from(state.stageBuffers);
        nextBuffers[activeKey] = (nextBuffers[activeKey] ?? '') + event.delta;

        state = state.copyWith(
          stage: nextStage,
          stageBuffers: nextBuffers,
          completedStages: nextCompleted,
          isMockFallback: state.isMockFallback || event.mock,
        );
      },
      onError: (Object err) {
        if (!mounted || epoch != _streamEpoch) return;
        final mapped = err is AppError
            ? err
            : AppError(
                code: 'DOUBT_STREAM_ERROR',
                message: err.toString(),
                httpStatus: 503,
                type: ApiErrorType.server,
              );
        state = state.copyWith(
          stage: DoubtSolverStage.error,
          error: () => mapped,
        );
      },
      onDone: () {
        if (!mounted || epoch != _streamEpoch) return;
        if (state.stage == DoubtSolverStage.error ||
            state.stage == DoubtSolverStage.cancelled) {
          return;
        }
        final finishedStages = Set<String>.from(state.completedStages);
        for (final key in kDoubtSolverStages) {
          if ((state.stageBuffers[key] ?? '').isNotEmpty) {
            finishedStages.add(key);
          }
        }
        state = state.copyWith(
          stage: DoubtSolverStage.done,
          completedStages: finishedStages,
        );
      },
      cancelOnError: true,
    );
  }

  /// Cancels any active stream and aborts the HTTP connection safely.
  Future<void> cancel() async {
    _streamEpoch += 1;
    await _cancelActiveHandles();
    if (!mounted) return;
    if (state.isStreaming) {
      state = state.copyWith(stage: DoubtSolverStage.cancelled);
    }
  }

  Future<void> _cancelActiveHandles() async {
    if (_cancelToken != null && !_cancelToken!.isCancelled) {
      _cancelToken!.cancel('User cancelled doubt solver stream');
    }
    _cancelToken = null;
    await _subscription?.cancel();
    _subscription = null;
  }

  @override
  void dispose() {
    _streamEpoch += 1;
    _cancelToken?.cancel('Controller disposed');
    _subscription?.cancel();
    super.dispose();
  }
}
