import 'package:flutter_riverpod/legacy.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../core/network/api_result.dart';
import '../../data/dtos/mentor_dtos.dart';
import '../../domain/models/mentor_models.dart';
import '../../domain/repositories/mentor_repository.dart';

const String _kLangPrefPrefix = 'eklavya.hermes.lang.';
const String _kDefaultLangPrefKey = '${_kLangPrefPrefix}default';
const String kMentorUnavailableMessage = 'Mentor unavailable — try again';

/// Immutable state for [MentorChatController] (Task 9.2).
class MentorChatState {
  const MentorChatState({
    this.sessions = const <MentorSession>[],
    this.activeSessionId,
    this.messages = const <ChatMessage>[],
    this.language = 'en',
    this.selectedMicroTopicId,
    this.turnsUsed = 0,
    this.dailyCap = 5,
    this.turnsRemaining = 5,
    this.plan = 'free',
    this.isLoadingSessions = false,
    this.isLoadingMessages = false,
    this.isSending = false,
    this.turnCapExhausted = false,
    this.errorMessage,
  });

  final List<MentorSession> sessions;
  final String? activeSessionId;
  final List<ChatMessage> messages;
  final String language;
  final String? selectedMicroTopicId;
  final int turnsUsed;
  final int dailyCap;
  final int turnsRemaining;
  final String plan;
  final bool isLoadingSessions;
  final bool isLoadingMessages;
  final bool isSending;
  final bool turnCapExhausted;
  final String? errorMessage;

  HermesLanguageOption get activeLanguageOption =>
      kHermesLanguages.firstWhere(
        (lang) => lang.code == language,
        orElse: () => kHermesLanguages.first,
      );

  static const _sentinel = Object();

  MentorChatState copyWith({
    List<MentorSession>? sessions,
    Object? activeSessionId = _sentinel,
    List<ChatMessage>? messages,
    String? language,
    Object? selectedMicroTopicId = _sentinel,
    int? turnsUsed,
    int? dailyCap,
    int? turnsRemaining,
    String? plan,
    bool? isLoadingSessions,
    bool? isLoadingMessages,
    bool? isSending,
    bool? turnCapExhausted,
    Object? errorMessage = _sentinel,
  }) {
    return MentorChatState(
      sessions: sessions ?? this.sessions,
      activeSessionId: identical(activeSessionId, _sentinel)
          ? this.activeSessionId
          : activeSessionId as String?,
      messages: messages ?? this.messages,
      language: language ?? this.language,
      selectedMicroTopicId: identical(selectedMicroTopicId, _sentinel)
          ? this.selectedMicroTopicId
          : selectedMicroTopicId as String?,
      turnsUsed: turnsUsed ?? this.turnsUsed,
      dailyCap: dailyCap ?? this.dailyCap,
      turnsRemaining: turnsRemaining ?? this.turnsRemaining,
      plan: plan ?? this.plan,
      isLoadingSessions: isLoadingSessions ?? this.isLoadingSessions,
      isLoadingMessages: isLoadingMessages ?? this.isLoadingMessages,
      isSending: isSending ?? this.isSending,
      turnCapExhausted: turnCapExhausted ?? this.turnCapExhausted,
      errorMessage: identical(errorMessage, _sentinel)
          ? this.errorMessage
          : errorMessage as String?,
    );
  }
}

/// Core Hermes Mentor chat controller managing session history (`F031`),
/// multi-language persistence (`SharedPreferences`), turn-cap exhaustion,
/// and honest failure handling (`GAP-017`).
class MentorChatController extends StateNotifier<MentorChatState> {
  MentorChatController({
    required HermesRepository repository,
    required SharedPreferences prefs,
    DateTime Function()? clock,
  })  : _repository = repository,
        _prefs = prefs,
        _clock = clock ?? DateTime.now,
        super(
          MentorChatState(
            language: _readSavedLanguage(prefs, null) ?? 'en',
          ),
        );

  final HermesRepository _repository;
  final SharedPreferences _prefs;
  final DateTime Function() _clock;
  int _localMessageSeq = 0;

  static String? _readSavedLanguage(
    SharedPreferences prefs,
    String? sessionId,
  ) {
    final key = sessionId == null
        ? _kDefaultLangPrefKey
        : '$_kLangPrefPrefix$sessionId';
    final value = prefs.getString(key);
    if (value == null || value.isEmpty) return null;
    return value;
  }

  String _nextLocalId(String prefix) {
    _localMessageSeq += 1;
    return '${prefix}_${_clock().millisecondsSinceEpoch}_$_localMessageSeq';
  }

  /// Hydrates persisted session list (`GET /api/hermes/sessions`) and daily
  /// turn-budget (`GET /api/hermes/today`).
  Future<void> loadSessions() async {
    state = state.copyWith(isLoadingSessions: true, errorMessage: null);

    final sessionsResult = await _repository.listSessions();
    final todayResult = await _repository.getTodaySummary();

    var nextState = state.copyWith(isLoadingSessions: false);

    switch (sessionsResult) {
      case ApiSuccess(:final data):
        final hydrated = data
            .map(
              (session) => MentorSession(
                sessionId: session.sessionId,
                title: session.title,
                createdAt: session.createdAt,
                language: _readSavedLanguage(_prefs, session.sessionId) ??
                    session.language,
                status: session.status,
                messageCount: session.messageCount,
              ),
            )
            .toList(growable: false);
        nextState = nextState.copyWith(sessions: hydrated);
      case ApiFailure(:final error):
        nextState = nextState.copyWith(errorMessage: error.message);
    }

    if (todayResult case ApiSuccess(:final data)) {
      nextState = nextState.copyWith(
        turnsUsed: data.chatTurnsToday,
        dailyCap: data.chatDailyCap,
        turnsRemaining: data.turnsRemaining,
        plan: data.plan,
        turnCapExhausted: data.turnsRemaining <= 0,
      );
    }

    state = nextState;
  }

  /// Opens an existing persisted session and restores its messages (`F031`).
  Future<void> openSession(String sessionId) async {
    final savedLang = _readSavedLanguage(_prefs, sessionId);
    MentorSession? matched;
    for (final s in state.sessions) {
      if (s.sessionId == sessionId) {
        matched = s;
        break;
      }
    }

    state = state.copyWith(
      activeSessionId: sessionId,
      language: savedLang ?? matched?.language ?? state.language,
      isLoadingMessages: true,
      errorMessage: null,
    );

    final result = await _repository.getSessionMessages(sessionId);
    switch (result) {
      case ApiSuccess(:final data):
        state = state.copyWith(
          messages: data,
          isLoadingMessages: false,
        );
      case ApiFailure(:final error):
        state = state.copyWith(
          isLoadingMessages: false,
          errorMessage: error.message,
        );
    }
  }

  /// Clears active session state to begin a fresh mentor thread.
  void startNewSession() {
    final defaultLang = _readSavedLanguage(_prefs, null) ?? 'en';
    state = state.copyWith(
      activeSessionId: null,
      messages: const <ChatMessage>[],
      language: defaultLang,
      errorMessage: null,
    );
  }

  /// Ends the active session on the backend (`POST /api/hermes/sessions/{id}/end`).
  Future<void> endActiveSession() async {
    final sessionId = state.activeSessionId;
    if (sessionId == null || sessionId.isEmpty) return;

    final result = await _repository.endSession(sessionId);
    if (result case ApiFailure(:final error)) {
      state = state.copyWith(errorMessage: error.message);
      return;
    }

    final updated = state.sessions
        .map(
          (s) => s.sessionId == sessionId
              ? MentorSession(
                  sessionId: s.sessionId,
                  title: s.title,
                  createdAt: s.createdAt,
                  language: s.language,
                  status: 'ended',
                  messageCount: s.messageCount,
                )
              : s,
        )
        .toList(growable: false);
    state = state.copyWith(sessions: updated);
  }

  /// Sets or clears the grounded curriculum micro-topic for subsequent turns.
  void selectMicroTopic(String? microTopicId) {
    state = state.copyWith(selectedMicroTopicId: microTopicId);
  }

  /// Updates the active response language and persists it per session.
  Future<void> setLanguage(String code) async {
    final normalized = code.trim().toLowerCase();
    final isSupported = kHermesLanguages.any((l) => l.code == normalized);
    if (!isSupported) return;

    final sessionId = state.activeSessionId;
    if (sessionId != null && sessionId.isNotEmpty) {
      await _prefs.setString('$_kLangPrefPrefix$sessionId', normalized);
    }
    await _prefs.setString(_kDefaultLangPrefKey, normalized);

    final updatedSessions = state.sessions
        .map(
          (s) => s.sessionId == sessionId
              ? MentorSession(
                  sessionId: s.sessionId,
                  title: s.title,
                  createdAt: s.createdAt,
                  language: normalized,
                  status: s.status,
                  messageCount: s.messageCount,
                )
              : s,
        )
        .toList(growable: false);

    state = state.copyWith(
      language: normalized,
      sessions: updatedSessions,
    );
  }

  /// Sends a student turn optimistically and appends either the real mentor
  /// reply or an explicit error bubble (`GAP-017` — never fabricates answers).
  Future<void> send(String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty || state.isSending) return;

    final userMessage = ChatMessage(
      id: _nextLocalId('user'),
      role: ChatMessageRole.user,
      text: trimmed,
      createdAt: _clock(),
      metadata: <String, dynamic>{'language': state.language},
    );

    state = state.copyWith(
      messages: [...state.messages, userMessage],
      isSending: true,
      errorMessage: null,
    );

    final result = await _repository.sendChat(
      MentorChatRequest(
        message: trimmed,
        microTopicId: state.selectedMicroTopicId,
        language: state.language,
        sessionId: state.activeSessionId,
      ),
    );

    switch (result) {
      case ApiSuccess(:final data):
        final resolvedSessionId =
            data.sessionId.isNotEmpty ? data.sessionId : state.activeSessionId;
        if (resolvedSessionId != null && resolvedSessionId.isNotEmpty) {
          await _prefs.setString(
            '$_kLangPrefPrefix$resolvedSessionId',
            state.language,
          );
        }

        final mentorMessage = ChatMessage(
          id: data.messageId.isNotEmpty
              ? data.messageId
              : _nextLocalId('mentor'),
          role: ChatMessageRole.mentor,
          text: data.answer,
          createdAt: _clock(),
          metadata: <String, dynamic>{
            'mock': data.mock,
            'tokens_used': data.tokensUsed,
            'language': data.language,
          },
        );

        final nextCap = data.dailyCap ?? state.dailyCap;
        final nextUsed = data.turnsUsed ?? (state.turnsUsed + 1);
        final nextRemaining = data.turnsRemaining ??
            (data.turnsUsed != null
                ? (nextCap - data.turnsUsed!).clamp(0, nextCap)
                : (state.turnsRemaining - 1).clamp(0, nextCap));

        var updatedSessions = state.sessions;
        if (resolvedSessionId != null &&
            resolvedSessionId.isNotEmpty &&
            !updatedSessions.any((s) => s.sessionId == resolvedSessionId)) {
          updatedSessions = [
            MentorSession(
              sessionId: resolvedSessionId,
              title: trimmed.length > 48
                  ? '${trimmed.substring(0, 48)}...'
                  : trimmed,
              createdAt: _clock(),
              language: state.language,
              messageCount: state.messages.length + 1,
            ),
            ...updatedSessions,
          ];
        }

        state = state.copyWith(
          activeSessionId: resolvedSessionId,
          sessions: updatedSessions,
          messages: [...state.messages, mentorMessage],
          turnsUsed: nextUsed,
          dailyCap: nextCap,
          turnsRemaining: nextRemaining,
          turnCapExhausted: nextRemaining <= 0,
          isSending: false,
        );

      case ApiFailure(:final error):
        final isRateLimited = error.httpStatus == 429;
        final errorBubbleText = isRateLimited
            ? '$kMentorUnavailableMessage — daily turn limit reached'
            : kMentorUnavailableMessage;

        final errorMessage = ChatMessage(
          id: _nextLocalId('error'),
          role: ChatMessageRole.mentor,
          text: errorBubbleText,
          createdAt: _clock(),
          isError: true,
          metadata: <String, dynamic>{
            'code': error.code,
            if (error.httpStatus > 0) 'http_status': error.httpStatus,
          },
        );

        state = state.copyWith(
          messages: [...state.messages, errorMessage],
          turnsRemaining: isRateLimited ? 0 : state.turnsRemaining,
          turnCapExhausted: isRateLimited ? true : state.turnCapExhausted,
          isSending: false,
          errorMessage: error.message,
        );
    }
  }
}
