import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/legacy.dart';
import '../../../../core/network/api_result.dart';
import '../../data/datasources/mentor_remote_data_source.dart';
import '../../data/dtos/mentor_dtos.dart';
import '../../domain/models/mentor_models.dart';
import '../../domain/repositories/mentor_repository.dart';

/// 11-language selector options (FR-J3-2).
const List<({String code, String label})> kMentorLanguages = [
  (code: 'en', label: 'English'),
  (code: 'hi', label: 'Hindi'),
  (code: 'hinglish', label: 'Hinglish'),
  (code: 'mr', label: 'Marathi'),
  (code: 'ta', label: 'Tamil'),
  (code: 'te', label: 'Telugu'),
  (code: 'pa', label: 'Punjabi'),
  (code: 'bn', label: 'Bengali'),
  (code: 'gu', label: 'Gujarati'),
  (code: 'kn', label: 'Kannada'),
  (code: 'ml', label: 'Malayalam'),
];

/// Ordered SSE stages (FR-J6-3 / NFR-4).
const List<String> kSseStages = ['analyzing', 'reasoning', 'solution'];

@immutable
class MentorChatMessage {
  const MentorChatMessage({
    required this.role,
    required this.text,
    this.meta,
    this.createdAt,
    this.isMockFallback = false,
    this.isError = false,
  });

  final String role; // user | assistant | system
  final String text;
  final String? meta;
  final DateTime? createdAt;
  final bool isMockFallback;
  final bool isError;
}

/// Phase of the Hermes mentor mastery quiz.
enum MasteryQuizPhase { idle, running, graded }

/// State for the Hermes mentor screen (task.md 11.3).

class MentorState {
  const MentorState({
    this.topics = const [],
    this.isLoadingTopics = true,
    this.topicsError,
    this.progress,
    this.isLoadingProgress = true,
    this.progressError,
    this.selectedTopicId,
    this.language = 'en',
    this.messages = const [],
    this.chatLoading = false,
    this.chatError,
    this.sessionId,
    this.sessions = const [],
    this.turnsUsed = 0,
    this.dailyCap = 50,
    this.plan = 'free',
    this.dailySummary,
    // SSE doubt solver
    this.ssePrompt = '',
    this.sseStageReached,
    this.sseBuffer = '',
    this.sseStreaming = false,
    this.sseIsMockFallback = false,
    this.sseError,
    // Mastery quiz (GAP-016: server-graded)
    this.quizPhase = MasteryQuizPhase.idle,
    this.quizAttemptId,
    this.quizQuestions = const [],
    this.quizAnswers = const {},
    this.quizSubmitting = false,
    this.quizGraded,
    this.quizResult,
    this.quizError,
  });

  final List<MentorTopicDto> topics;
  final bool isLoadingTopics;
  final String? topicsError;
  final MentorProgressDto? progress;
  final bool isLoadingProgress;
  final String? progressError;

  final String? selectedTopicId;
  final String language;
  final List<MentorChatMessage> messages;
  final bool chatLoading;
  final String? chatError;
  final String? sessionId;
  final List<MentorSession> sessions;
  final int turnsUsed;
  final int dailyCap;
  final String plan;
  final HermesDailySummary? dailySummary;

  final String ssePrompt;
  final String? sseStageReached;
  final String sseBuffer;
  final bool sseStreaming;
  final bool sseIsMockFallback;
  final String? sseError;

  final MasteryQuizPhase quizPhase;
  final String? quizAttemptId;
  final List<MasteryQuizQuestionDto> quizQuestions;
  final Map<String, String?> quizAnswers;
  final bool quizSubmitting;
  final MasteryQuizSubmitResponseDto? quizGraded;
  final MentorQuizResultDto? quizResult;
  final String? quizError;

  MentorTopicDto? get selectedTopic {
    for (final t in topics) {
      if (t.microTopicId == selectedTopicId) return t;
    }
    return null;
  }

  bool get conceptWallActive =>
      selectedTopic?.conceptWallLocked == true ||
      (progress?.lockedTopics.isNotEmpty ?? false);

  int get turnsRemaining =>
      dailyCap > turnsUsed ? dailyCap - turnsUsed : 0;

  MentorState copyWith({
    List<MentorTopicDto>? topics,
    bool? isLoadingTopics,
    String? Function()? topicsError,
    MentorProgressDto? Function()? progress,
    bool? isLoadingProgress,
    String? Function()? progressError,
    String? Function()? selectedTopicId,
    String? language,
    List<MentorChatMessage>? messages,
    bool? chatLoading,
    String? Function()? chatError,
    String? Function()? sessionId,
    List<MentorSession>? sessions,
    int? turnsUsed,
    int? dailyCap,
    String? plan,
    HermesDailySummary? Function()? dailySummary,
    String? ssePrompt,
    String? Function()? sseStageReached,
    String? sseBuffer,
    bool? sseStreaming,
    bool? sseIsMockFallback,
    String? Function()? sseError,
    MasteryQuizPhase? quizPhase,
    String? Function()? quizAttemptId,
    List<MasteryQuizQuestionDto>? quizQuestions,
    Map<String, String?>? quizAnswers,
    bool? quizSubmitting,
    MasteryQuizSubmitResponseDto? Function()? quizGraded,
    MentorQuizResultDto? Function()? quizResult,
    String? Function()? quizError,
  }) {
    return MentorState(
      topics: topics ?? this.topics,
      isLoadingTopics: isLoadingTopics ?? this.isLoadingTopics,
      topicsError: topicsError != null ? topicsError() : this.topicsError,
      progress: progress != null ? progress() : this.progress,
      isLoadingProgress: isLoadingProgress ?? this.isLoadingProgress,
      progressError: progressError != null ? progressError() : this.progressError,
      selectedTopicId:
          selectedTopicId != null ? selectedTopicId() : this.selectedTopicId,
      language: language ?? this.language,
      messages: messages ?? this.messages,
      chatLoading: chatLoading ?? this.chatLoading,
      chatError: chatError != null ? chatError() : this.chatError,
      sessionId: sessionId != null ? sessionId() : this.sessionId,
      sessions: sessions ?? this.sessions,
      turnsUsed: turnsUsed ?? this.turnsUsed,
      dailyCap: dailyCap ?? this.dailyCap,
      plan: plan ?? this.plan,
      dailySummary:
          dailySummary != null ? dailySummary() : this.dailySummary,
      ssePrompt: ssePrompt ?? this.ssePrompt,
      sseStageReached: sseStageReached != null
          ? sseStageReached()
          : this.sseStageReached,
      sseBuffer: sseBuffer ?? this.sseBuffer,
      sseStreaming: sseStreaming ?? this.sseStreaming,
      sseIsMockFallback: sseIsMockFallback ?? this.sseIsMockFallback,
      sseError: sseError != null ? sseError() : this.sseError,
      quizPhase: quizPhase ?? this.quizPhase,
      quizAttemptId: quizAttemptId != null ? quizAttemptId() : this.quizAttemptId,
      quizQuestions: quizQuestions ?? this.quizQuestions,
      quizAnswers: quizAnswers ?? this.quizAnswers,
      quizSubmitting: quizSubmitting ?? this.quizSubmitting,
      quizGraded: quizGraded != null ? quizGraded() : this.quizGraded,
      quizResult: quizResult != null ? quizResult() : this.quizResult,
      quizError: quizError != null ? quizError() : this.quizError,
    );
  }
}

/// Controller for the Hermes 1-to-1 Socratic mentor screen (task.md 11.3).
class MentorController extends StateNotifier<MentorState> {
  MentorController({
    required MentorRepository repository,
    required MentorRemoteDataSource remoteDataSource,
  })  : _repository = repository,
        _remote = remoteDataSource,
        super(const MentorState()) {
    loadTopics();
    loadProgress();
    if (_repository is HermesRepository) {
      loadDailySummary();
      loadSessions();
    }
  }

  final MentorRepository _repository;
  final MentorRemoteDataSource _remote;
  StreamSubscription<DoubtSseChunkDto>? _sseSubscription;

  // ── Topic tree ──────────────────────────────────────────────────────────

  Future<void> loadTopics({String? exam}) async {
    state = state.copyWith(isLoadingTopics: true, topicsError: () => null);
    final result = await _repository.getTopics(exam: exam);
    switch (result) {
      case ApiSuccess(:final data):
        state = state.copyWith(
          isLoadingTopics: false,
          topics: data,
          selectedTopicId: () =>
              state.selectedTopicId ??
              (data.isNotEmpty ? data.first.microTopicId : null),
          topicsError: () => null,
        );
      case ApiFailure(:final error):
        state = state.copyWith(
          isLoadingTopics: false,
          topicsError: () => error.message,
        );
    }
  }

  Future<void> loadProgress() async {
    final result = await _repository.getProgress();
    switch (result) {
      case ApiSuccess(:final data):
        state = state.copyWith(
          isLoadingProgress: false,
          progress: () => data,
          progressError: () => null,
        );
      case ApiFailure(:final error):
        state = state.copyWith(
          isLoadingProgress: false,
          progressError: () => error.message,
        );
    }
  }

  Future<void> loadDailySummary() async {
    final repo = _repository;
    if (repo is! HermesRepository) return;
    final result = await repo.getTodaySummary();
    if (result case ApiSuccess(:final data)) {
      state = state.copyWith(
        dailySummary: () => data,
        turnsUsed: data.chatTurnsToday,
        dailyCap: data.chatDailyCap,
        plan: data.plan,
      );
    }
  }

  Future<void> loadSessions() async {
    final repo = _repository;
    if (repo is! HermesRepository) return;
    final result = await repo.listSessions();
    if (result case ApiSuccess(:final data)) {
      state = state.copyWith(sessions: data);
    }
  }

  Future<void> openSession(String sessionId) async {
    final repo = _repository;
    if (repo is! HermesRepository) return;
    state = state.copyWith(
      sessionId: () => sessionId,
      chatLoading: true,
      chatError: () => null,
    );
    final result = await repo.getSessionMessages(sessionId);
    switch (result) {
      case ApiSuccess(:final data):
        state = state.copyWith(
          chatLoading: false,
          messages: data
              .map(
                (m) => MentorChatMessage(
                  role: m.role == ChatMessageRole.user ? 'user' : 'assistant',
                  text: m.text,
                  createdAt: m.createdAt,
                  isMockFallback: m.isMockFallback,
                  isError: m.isError,
                ),
              )
              .toList(growable: false),
        );
      case ApiFailure(:final error):
        state = state.copyWith(
          chatLoading: false,
          chatError: () => error.message,
        );
    }
  }

  void startNewSession() {
    state = state.copyWith(
      sessionId: () => null,
      messages: const [],
      chatError: () => null,
    );
  }

  void selectTopic(String microTopicId) =>
      state = state.copyWith(selectedTopicId: () => microTopicId);

  void onLanguageChanged(String language) =>
      state = state.copyWith(language: language);

  // ── Socratic chat ───────────────────────────────────────────────────────

  /// Retries the most recent student turn after an explicit failure.
  Future<void> retryLastMessage() async {
    for (var i = state.messages.length - 1; i >= 0; i--) {
      if (state.messages[i].role == 'user') {
        final prompt = state.messages[i].text;
        await sendMessage(prompt);
        return;
      }
    }
  }

  Future<void> sendMessage(String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty || state.chatLoading) return;

    final now = DateTime.now();
    state = state.copyWith(
      messages: [
        ...state.messages,
        MentorChatMessage(role: 'user', text: trimmed, createdAt: now),
      ],
      chatLoading: true,
      chatError: () => null,
    );

    final result = await _repository.sendChat(MentorChatRequest(
      message: trimmed,
      microTopicId: state.selectedTopic?.microTopicId,
      language: state.language,
      sessionId: state.sessionId,
    ));

    switch (result) {
      case ApiSuccess(:final data):
        final nextCap = data.dailyCap ?? state.dailyCap;
        final nextUsed = data.turnsUsed ??
            (data.turnsRemaining != null
                ? (nextCap - data.turnsRemaining!).clamp(0, nextCap)
                : state.turnsUsed + 1);
        state = state.copyWith(
          chatLoading: false,
          sessionId: () => data.sessionId.isEmpty ? state.sessionId : data.sessionId,
          turnsUsed: nextUsed,
          dailyCap: nextCap,
          messages: [
            ...state.messages,
            MentorChatMessage(
              role: 'assistant',
              text: data.answer,
              meta:
                  '${state.selectedTopic?.name ?? 'General'} • ${data.language.toUpperCase()}',
              createdAt: DateTime.now(),
              isMockFallback: data.mock,
            ),
          ],
        );
      case ApiFailure(:final error):
        state = state.copyWith(
          chatLoading: false,
          turnsUsed: error.httpStatus == 429 ? state.dailyCap : state.turnsUsed,
          chatError: () => error.message,
        );
    }
  }

  // ── SSE doubt solver (task.md 11.7) ─────────────────────────────────────

  void onSsePromptChanged(String value) =>
      state = state.copyWith(ssePrompt: value);

  Future<void> runDoubtSolver() async {
    if (state.ssePrompt.trim().isEmpty || state.sseStreaming) return;
    await _sseSubscription?.cancel();
    state = state.copyWith(
      sseStageReached: () => '',
      sseBuffer: '',
      sseStreaming: true,
      sseIsMockFallback: false,
      sseError: () => null,
    );

    final stream = _remote.streamDoubtSolution(
      query: state.ssePrompt.trim(),
      subject: state.selectedTopic?.subject ?? 'Physics',
      language: state.language,
    );

    _sseSubscription = stream.listen(
      (chunk) {
        state = state.copyWith(
          sseStageReached: () => chunk.stage.isEmpty
              ? state.sseStageReached
              : chunk.stage,
          sseBuffer: state.sseBuffer + chunk.delta,
          sseIsMockFallback: state.sseIsMockFallback || chunk.mock,
        );
      },
      onError: (Object err) {
        state = state.copyWith(
          sseStreaming: false,
          sseError: () => err.toString(),
        );
      },
      onDone: () {
        state = state.copyWith(sseStreaming: false);
      },
      cancelOnError: true,
    );
  }

  void stopDoubtSolver() {
    _sseSubscription?.cancel();
    _sseSubscription = null;
    state = state.copyWith(sseStreaming: false);
  }

  // ── Mastery quiz (task.md 11.6) ─────────────────────────────────────────

  // GAP-016: server-graded mastery quiz. The backend issues real questions,
  // grades the answers, and derives the score — client-computed scores are
  // no longer accepted.
  void selectQuizAnswer(String questionId, String? optionKey) {
    state = state.copyWith(
      quizAnswers: {...state.quizAnswers, questionId: optionKey},
    );
  }

  Future<void> startQuiz() async {
    final topic = state.selectedTopic;
    if (topic == null || state.quizSubmitting) return;
    state = state.copyWith(
      quizSubmitting: true,
      quizError: () => null,
      quizGraded: () => null,
    );
    final result = await _repository.issueMasteryQuiz(
      microTopicId: topic.microTopicId,
      count: 5,
    );
    switch (result) {
      case ApiSuccess(:final data):
        state = state.copyWith(
          quizSubmitting: false,
          quizPhase: MasteryQuizPhase.running,
          quizAttemptId: () => data.attemptId,
          quizQuestions: data.questions,
          quizAnswers: const {},
        );
      case ApiFailure(:final error):
        state = state.copyWith(
          quizSubmitting: false,
          quizError: () => error.message,
        );
    }
  }

  Future<void> submitQuizAnswers() async {
    final attemptId = state.quizAttemptId;
    if (attemptId == null || state.quizSubmitting) return;
    state = state.copyWith(quizSubmitting: true, quizError: () => null);
    final result = await _repository.submitMasteryQuiz(
      attemptId: attemptId,
      answers: state.quizAnswers,
    );
    switch (result) {
      case ApiSuccess(:final data):
        state = state.copyWith(
          quizSubmitting: false,
          quizPhase: MasteryQuizPhase.graded,
          quizAttemptId: () => null,
          quizGraded: () => data,
        );
        // Refresh the topic tree so the new state renders immediately.
        await loadTopics();
      case ApiFailure(:final error):
        state = state.copyWith(
          quizSubmitting: false,
          quizError: () => error.message,
        );
    }
  }

  @override
  void dispose() {
    _sseSubscription?.cancel();
    super.dispose();
  }
}
