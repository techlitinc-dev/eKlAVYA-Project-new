/// DTOs for the Phase 11 Hermes mentor feature (J3).
library;

import '../../../../core/design_system/components/ai_fallback_badge.dart';

int _toInt(dynamic v) {
  if (v is int) return v;
  if (v is num) return v.toInt();
  if (v is String) return int.tryParse(v) ?? 0;
  return 0;
}

/// One syllabus micro-topic from GET `/api/hermes/topics`.
class MentorTopicDto {
  const MentorTopicDto({
    required this.microTopicId,
    required this.name,
    required this.subject,
    required this.chapter,
    required this.topic,
    required this.examCodes,
    required this.state,
    required this.conceptWallLocked,
  });

  final String microTopicId;
  final String name;
  final String subject;
  final String chapter;
  final String topic;
  final List<String> examCodes;
  final String state; // UNTOUCHED | LEARNING | MASTERED (+ WALL when locked)
  final bool conceptWallLocked;

  /// FR-J3-4 chip state: grey / blue / green / amber.
  String get displayState =>
      conceptWallLocked || state == 'WALL' ? 'WALL' : state;

  factory MentorTopicDto.fromJson(Map<String, dynamic> json) => MentorTopicDto(
        microTopicId: json['micro_topic_id']?.toString() ?? '',
        name: json['name']?.toString() ?? '',
        subject: json['subject']?.toString() ?? '',
        chapter: json['chapter']?.toString() ?? '',
        topic: json['topic']?.toString() ?? '',
        examCodes: json['exam_codes'] is List
            ? (json['exam_codes'] as List).map((e) => e.toString()).toList()
            : const [],
        state: json['state']?.toString() ?? 'UNTOUCHED',
        conceptWallLocked: json['concept_wall_locked'] == true,
      );
}

/// GET `/api/hermes/progress` — syllabus completion + wall status summary.
class MentorProgressDto {
  const MentorProgressDto({
    required this.childId,
    required this.examScope,
    required this.totalInScope,
    required this.counts,
    required this.completionPct,
    required this.lockedTopics,
  });

  final String childId;
  final List<String> examScope;
  final int totalInScope;
  final Map<String, int> counts;
  final double completionPct;
  final List<String> lockedTopics;

  factory MentorProgressDto.fromJson(Map<String, dynamic> json) =>
      MentorProgressDto(
        childId: json['child_id']?.toString() ?? '',
        examScope: json['exam_scope'] is List
            ? (json['exam_scope'] as List).map((e) => e.toString()).toList()
            : const [],
        totalInScope: _toInt(json['total_in_scope']),
        counts: json['counts'] is Map
            ? (json['counts'] as Map)
                .map((k, v) => MapEntry(k.toString(), _toInt(v)))
            : const {},
        completionPct: json['completion_pct'] is num
            ? (json['completion_pct'] as num).toDouble()
            : double.tryParse('${json['completion_pct'] ?? 0}') ?? 0,
        lockedTopics: json['locked_topics'] is List
            ? (json['locked_topics'] as List).map((e) => e.toString()).toList()
            : const [],
      );
}

/// Request body for POST `/api/hermes/chat`.
class MentorChatRequest {
  const MentorChatRequest({
    required this.message,
    this.microTopicId,
    this.language,
    this.sessionId,
  });

  final String message;
  final String? microTopicId;
  final String? language;
  final String? sessionId;

  Map<String, dynamic> toJson() => {
        'message': message,
        if (microTopicId != null) 'micro_topic_id': microTopicId,
        if (language != null) 'language': language,
        if (sessionId != null) 'session_id': sessionId,
      };
}

/// Response of POST `/api/hermes/chat`.
class MentorChatResponseDto {
  const MentorChatResponseDto({
    required this.messageId,
    required this.sessionId,
    required this.answer,
    required this.language,
    required this.tokensUsed,
    this.mock = false,
    this.turnsUsed,
    this.dailyCap,
    this.turnsRemaining,
  });

  final String messageId;
  final String sessionId;
  final String answer;
  final String language;
  final int tokensUsed;
  final bool mock;
  final int? turnsUsed;
  final int? dailyCap;
  final int? turnsRemaining;

  factory MentorChatResponseDto.fromJson(
    Map<String, dynamic> json, {
    int? headerTurnsRemaining,
    int? headerDailyCap,
  }) =>
      MentorChatResponseDto(
        messageId: json['message_id']?.toString() ?? '',
        sessionId: json['session_id']?.toString() ?? '',
        answer: json['answer']?.toString() ?? '',
        language: json['language']?.toString() ?? 'en',
        tokensUsed: _toInt(json['tokens_used']),
        mock: isAiFallbackPayload(json),
        turnsUsed: json['turns_used'] != null ? _toInt(json['turns_used']) : null,
        dailyCap: json['daily_cap'] != null
            ? _toInt(json['daily_cap'])
            : headerDailyCap,
        turnsRemaining: json['turns_remaining'] != null
            ? _toInt(json['turns_remaining'])
            : headerTurnsRemaining,
      );
}

/// Persisted session entry from GET `/api/hermes/sessions`.
class HermesSessionDto {
  const HermesSessionDto({
    required this.sessionId,
    required this.childId,
    required this.createdAt,
    required this.updatedAt,
    required this.messageCount,
    required this.status,
    this.title = '',
    this.language,
  });

  final String sessionId;
  final String childId;
  final String createdAt;
  final String updatedAt;
  final int messageCount;
  final String status;
  final String title;
  final String? language;

  factory HermesSessionDto.fromJson(Map<String, dynamic> json) =>
      HermesSessionDto(
        sessionId: json['session_id']?.toString() ?? '',
        childId: json['child_id']?.toString() ?? '',
        createdAt: json['created_at']?.toString() ?? '',
        updatedAt: json['updated_at']?.toString() ?? '',
        messageCount: _toInt(json['message_count']),
        status: json['status']?.toString() ?? 'active',
        title: json['title']?.toString() ?? '',
        language: json['language']?.toString(),
      );
}

/// Persisted message item from GET `/api/hermes/sessions/{session_id}/messages`.
class HermesMessageDto {
  const HermesMessageDto({
    required this.messageId,
    required this.sessionId,
    required this.role,
    required this.content,
    required this.createdAt,
    this.metadata = const <String, dynamic>{},
  });

  final String messageId;
  final String sessionId;
  final String role;
  final String content;
  final String createdAt;
  final Map<String, dynamic> metadata;

  factory HermesMessageDto.fromJson(Map<String, dynamic> json) =>
      HermesMessageDto(
        messageId: json['message_id']?.toString() ?? '',
        sessionId: json['session_id']?.toString() ?? '',
        role: json['role']?.toString() ?? 'hermes',
        content: json['content']?.toString() ?? json['text']?.toString() ?? '',
        createdAt: json['created_at']?.toString() ?? '',
        metadata: json['metadata'] is Map
            ? Map<String, dynamic>.from(json['metadata'] as Map)
            : (isAiFallbackPayload(json)
                ? const <String, dynamic>{'mock': true}
                : const <String, dynamic>{}),
      );
}

/// Daily turn-budget and summary DTO from GET `/api/hermes/today`.
class HermesTodayDto {
  const HermesTodayDto({
    this.childId = '',
    this.chatTurnsToday = 0,
    this.chatDailyCap = 5,
    this.plan = 'free',
    this.summaryAvailable = false,
    this.summaryText,
    this.lockedTopics = const <String>[],
  });

  final String childId;
  final int chatTurnsToday;
  final int chatDailyCap;
  final String plan;
  final bool summaryAvailable;
  final String? summaryText;
  final List<String> lockedTopics;

  factory HermesTodayDto.fromJson(Map<String, dynamic> json) => HermesTodayDto(
        childId: json['child_id']?.toString() ?? '',
        chatTurnsToday: _toInt(json['chat_turns_today']),
        chatDailyCap: json['chat_daily_cap'] != null
            ? _toInt(json['chat_daily_cap'])
            : 5,
        plan: json['plan']?.toString() ?? 'free',
        summaryAvailable: json['summary_available'] == true,
        summaryText: json['summary_text']?.toString() ??
            json['daily_summary']?.toString(),
        lockedTopics: json['locked_topics'] is List
            ? (json['locked_topics'] as List).map((e) => e.toString()).toList()
            : const <String>[],
      );
}

/// Request body for POST `/api/hermes/quiz/attempt`.
class MentorQuizAttemptRequest {
  const MentorQuizAttemptRequest({
    required this.microTopicId,
    required this.scorePct,
    this.totalQuestions = 5,
  });

  final String microTopicId;
  final double scorePct;
  final int totalQuestions;

  Map<String, dynamic> toJson() => {
        'micro_topic_id': microTopicId,
        'score_pct': scorePct,
        'total_questions': totalQuestions,
      };
}

/// Response of POST `/api/hermes/quiz/attempt` — state machine result.
class MentorQuizResultDto {
  const MentorQuizResultDto({
    required this.microTopicId,
    required this.passed,
    required this.state,
    required this.consecutivePasses,
    required this.consecutiveFailures,
    required this.conceptWallLocked,
    required this.events,
  });

  final String microTopicId;
  final bool passed;
  final String state;
  final int consecutivePasses;
  final int consecutiveFailures;
  final bool conceptWallLocked;
  final List<String> events;

  factory MentorQuizResultDto.fromJson(Map<String, dynamic> json) =>
      MentorQuizResultDto(
        microTopicId: json['micro_topic_id']?.toString() ?? '',
        passed: json['passed'] == true,
        state: json['state']?.toString() ?? '',
        consecutivePasses: _toInt(json['consecutive_passes']),
        consecutiveFailures: _toInt(json['consecutive_failures']),
        conceptWallLocked: json['concept_wall_locked'] == true,
        events: json['events'] is List
            ? (json['events'] as List).map((e) => e.toString()).toList()
            : const [],
      );
}

/// GAP-016: server-graded mastery quiz contract.
/// `POST /api/hermes/quiz/issue` → [MasteryQuizIssueResponseDto]
/// `POST /api/hermes/quiz/submit` → [MasteryQuizSubmitResponseDto]
/// (the old client-score `quiz/attempt` path is retired server-side).
class MasteryQuizQuestionDto {
  const MasteryQuizQuestionDto({
    required this.questionId,
    required this.statementHtml,
    required this.type,
    required this.options,
  });

  final String questionId;
  final String statementHtml;
  final String type;
  final List<Map<String, dynamic>> options;

  factory MasteryQuizQuestionDto.fromJson(Map<String, dynamic> json) =>
      MasteryQuizQuestionDto(
        questionId: json['questionId']?.toString() ?? '',
        statementHtml: json['statementHtml']?.toString() ?? '',
        type: json['type']?.toString() ?? 'MCQ',
        options: json['options'] is List
            ? (json['options'] as List).whereType<Map<String, dynamic>>().toList()
            : const [],
      );
}

class MasteryQuizIssueResponseDto {
  const MasteryQuizIssueResponseDto({
    required this.attemptId,
    required this.microTopicId,
    required this.questions,
  });

  final String attemptId;
  final String microTopicId;
  final List<MasteryQuizQuestionDto> questions;

  factory MasteryQuizIssueResponseDto.fromJson(Map<String, dynamic> json) =>
      MasteryQuizIssueResponseDto(
        attemptId: json['attempt_id']?.toString() ?? '',
        microTopicId: json['micro_topic_id']?.toString() ?? '',
        questions: json['questions'] is List
            ? (json['questions'] as List)
                .whereType<Map<String, dynamic>>()
                .map(MasteryQuizQuestionDto.fromJson)
                .toList()
            : const [],
      );
}

class MasteryQuizSubmitResponseDto {
  const MasteryQuizSubmitResponseDto({
    required this.attemptId,
    required this.scorePct,
    required this.correct,
    required this.totalQuestions,
    required this.passed,
    required this.state,
  });

  final String attemptId;
  final double scorePct;
  final int correct;
  final int totalQuestions;
  final bool passed;
  final String state;

  factory MasteryQuizSubmitResponseDto.fromJson(Map<String, dynamic> json) =>
      MasteryQuizSubmitResponseDto(
        attemptId: json['attempt_id']?.toString() ?? '',
        scorePct: (json['score_pct'] as num?)?.toDouble() ?? 0.0,
        correct: _toInt(json['correct']),
        totalQuestions: _toInt(json['total_questions']),
        passed: json['passed'] == true,
        state: json['state']?.toString() ?? '',
      );
}

/// One SSE event from POST `/api/ai-hub/chat/stream`.
///
/// Wire format: `data: {"id","stage","delta"}\n\n`, terminated by
/// `data: [DONE]\n\n`.
class DoubtSseChunkDto {
  const DoubtSseChunkDto({
    required this.id,
    required this.stage,
    required this.delta,
    this.mock = false,
  });

  final String id;
  final String stage; // analyzing | reasoning | solution
  final String delta;
  final bool mock;

  factory DoubtSseChunkDto.fromJson(Map<String, dynamic> json) =>
      DoubtSseChunkDto(
        id: json['id']?.toString() ?? '',
        stage: json['stage']?.toString() ?? '',
        delta: json['delta']?.toString() ?? '',
        mock: isAiFallbackPayload(json),
      );
}
