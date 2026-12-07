/// DTOs for the Phase 15 Revision Hub feature (J7).
///
/// Field names mirror the live FastAPI contracts verified in Phase 05:
/// - `GET /api/rfc/subject/{s}/chapter/{c}/cards` → [RfcCardDto]
/// - `POST /api/rfc/mastery`                      → message
/// - `GET /api/notebook/smart`                    → [SmartNotebookDto] (raw list)
/// - `POST /api/notebook`                         → [SmartNotebookDto]
/// - `GET /api/notebook/{id}/questions`           → [NotebookQuestionDto]
/// - `GET /api/notebook/errors`                   → [ErrorNotebookItemDto]
library;

int _toInt(dynamic v) {
  if (v is int) return v;
  if (v is num) return v.toInt();
  if (v is String) return int.tryParse(v) ?? 0;
  return 0;
}

/// One revision flash card.
class RfcCardDto {
  const RfcCardDto({
    required this.cardId,
    required this.subjectId,
    required this.chapterId,
    required this.chapterName,
    required this.topicName,
    required this.title,
    required this.frontText,
    required this.backFormulaHtml,
    required this.keyTakeaways,
    required this.userMasteryLevel,
  });

  final String cardId;
  final String subjectId;
  final String chapterId;
  final String chapterName;
  final String topicName;
  final String title;
  final String frontText;
  final String backFormulaHtml;
  final String keyTakeaways;
  final String userMasteryLevel; // mastered | needs_revision | unseen

  factory RfcCardDto.fromJson(Map<String, dynamic> json) => RfcCardDto(
        cardId: json['cardId']?.toString() ?? json['card_id']?.toString() ?? '',
        subjectId: json['subjectId']?.toString() ?? '',
        chapterId: json['chapterId']?.toString() ?? '',
        chapterName: json['chapterName']?.toString() ?? '',
        topicName: json['topicName']?.toString() ?? '',
        title: json['title']?.toString() ?? '',
        frontText: json['frontText']?.toString() ?? '',
        backFormulaHtml: json['backFormulaHtml']?.toString() ?? '',
        keyTakeaways: json['keyTakeaways'] is List
            ? (json['keyTakeaways'] as List).map((e) => e.toString()).join(' • ')
            : json['keyTakeaways']?.toString() ?? '',
        userMasteryLevel:
            json['userMasteryLevel']?.toString() ?? 'unseen',
      );
}

class RfcDeckDto {
  const RfcDeckDto({
    required this.totalCards,
    required this.masteredCount,
    required this.needsRevisionCount,
    required this.cards,
  });

  final int totalCards;
  final int masteredCount;
  final int needsRevisionCount;
  final List<RfcCardDto> cards;

  factory RfcDeckDto.fromJson(Map<String, dynamic> json) => RfcDeckDto(
        totalCards: _toInt(json['totalCards'] ?? json['total_cards']),
        masteredCount: _toInt(json['masteredCount'] ?? json['mastered_count']),
        needsRevisionCount:
            _toInt(json['needsRevisionCount'] ?? json['needs_revision_count']),
        cards: json['cards'] is List
            ? (json['cards'] as List)
                .whereType<Map<String, dynamic>>()
                .map(RfcCardDto.fromJson)
                .toList()
            : const [],
      );
}

/// One smart notebook (raw list item from `/api/notebook/smart`).
class SmartNotebookDto {
  const SmartNotebookDto({
    required this.notebookId,
    required this.title,
    required this.colorHex,
    this.subjectId,
    required this.questionCount,
    required this.isPinned,
    required this.isArchived,
  });

  final String notebookId;
  final String title;
  final String colorHex;
  final String? subjectId;
  final int questionCount;
  final bool isPinned;
  final bool isArchived;

  factory SmartNotebookDto.fromJson(Map<String, dynamic> json) =>
      SmartNotebookDto(
        notebookId: json['notebookId']?.toString() ??
            json['notebook_id']?.toString() ??
            '',
        title: json['title']?.toString() ?? '',
        colorHex:
            json['colorHex']?.toString() ?? json['color_hex']?.toString() ?? '#1589EE',
        subjectId: json['subjectId']?.toString() ?? json['subject_id']?.toString(),
        questionCount: _toInt(json['questionCount'] ?? json['question_count']),
        isPinned: json['isPinned'] == true || json['is_pinned'] == true,
        isArchived: json['isArchived'] == true || json['is_archived'] == true,
      );
}

/// One bookmarked question inside a notebook.
class NotebookQuestionDto {
  const NotebookQuestionDto({
    required this.questionId,
    required this.exam,
    required this.year,
    required this.subject,
    required this.chapter,
    required this.topic,
    required this.statementHtml,
    this.studentNote,
  });

  final String questionId;
  final String exam;
  final int year;
  final String subject;
  final String chapter;
  final String topic;
  final String statementHtml;
  final String? studentNote;

  factory NotebookQuestionDto.fromJson(Map<String, dynamic> json) =>
      NotebookQuestionDto(
        questionId: json['questionId']?.toString() ?? '',
        exam: json['exam']?.toString() ?? '',
        year: _toInt(json['year']),
        subject: json['subject']?.toString() ?? '',
        chapter: json['chapter']?.toString() ?? '',
        topic: json['topic']?.toString() ?? '',
        statementHtml: json['statementHtml']?.toString() ?? '',
        studentNote: json['studentNote']?.toString() ??
            json['personalNote']?.toString(),
      );
}

/// One auto-logged error from GET `/api/notebook/errors`.
class ErrorNotebookItemDto {
  const ErrorNotebookItemDto({
    required this.errorId,
    required this.questionId,
    required this.testName,
    required this.subject,
    required this.chapter,
    required this.topic,
    required this.questionText,
    required this.studentSelectedOption,
    required this.correctOption,
    required this.solutionText,
    required this.mistakeType,
    required this.attemptCount,
    required this.isMastered,
    required this.createdAt,
  });

  final String errorId;
  final String questionId;
  final String testName;
  final String subject;
  final String chapter;
  final String topic;
  final String questionText;
  final String studentSelectedOption;
  final String correctOption;
  final String solutionText;
  final String mistakeType;
  final int attemptCount;
  final bool isMastered;
  final String createdAt;

  factory ErrorNotebookItemDto.fromJson(Map<String, dynamic> json) =>
      ErrorNotebookItemDto(
        errorId: json['errorId']?.toString() ?? '',
        questionId: json['questionId']?.toString() ?? '',
        testName: json['testName']?.toString() ?? '',
        subject: json['subject']?.toString() ?? '',
        chapter: json['chapter']?.toString() ?? '',
        topic: json['topic']?.toString() ?? '',
        questionText: json['questionText']?.toString() ?? '',
        studentSelectedOption:
            json['studentSelectedOption']?.toString() ?? '',
        correctOption: json['correctOption']?.toString() ?? '',
        solutionText: json['solutionText']?.toString() ?? '',
        mistakeType: json['mistakeType']?.toString() ?? 'conceptual',
        attemptCount: _toInt(json['attemptCount'] ?? json['attempt_count']),
        isMastered: json['isMastered'] == true || json['is_mastered'] == true,
        createdAt: json['createdAt']?.toString() ?? '',
      );
}
