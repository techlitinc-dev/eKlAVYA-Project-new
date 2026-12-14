/// DTOs for the Phase 11 Hermes mentor feature (J3).
///
/// Field names mirror the live FastAPI contracts verified in Phase 05:
/// - `GET /api/hermes/topics`        → [MentorTopicDto] (flat list)
/// - `GET /api/hermes/progress`      → [MentorProgressDto]
/// - `POST /api/hermes/chat`         → [MentorChatResponseDto]
/// - `POST /api/hermes/quiz/attempt` → [MentorQuizResultDto]
/// - SSE `POST /api/ai-hub/chat/stream` → [DoubtSseChunkDto]
library;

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
  });

  final String messageId;
  final String sessionId;
  final String answer;
  final String language;
  final int tokensUsed;

  factory MentorChatResponseDto.fromJson(Map<String, dynamic> json) =>
      MentorChatResponseDto(
        messageId: json['message_id']?.toString() ?? '',
        sessionId: json['session_id']?.toString() ?? '',
        answer: json['answer']?.toString() ?? '',
        language: json['language']?.toString() ?? 'en',
        tokensUsed: _toInt(json['tokens_used']),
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
  });

  final String id;
  final String stage; // analyzing | reasoning | solution
  final String delta;

  factory DoubtSseChunkDto.fromJson(Map<String, dynamic> json) =>
      DoubtSseChunkDto(
        id: json['id']?.toString() ?? '',
        stage: json['stage']?.toString() ?? '',
        delta: json['delta']?.toString() ?? '',
      );
}
