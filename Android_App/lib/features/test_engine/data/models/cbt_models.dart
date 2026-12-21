import 'package:flutter/foundation.dart';
import '../../../child/data/dto/diagnostic_test_dtos.dart';

/// Supported question interaction modes across Diagnostic & Custom CBT tests.
enum CbtQuestionType {
  mcq,
  nat;

  String get wireValue => name;

  static CbtQuestionType fromWire(String? raw) {
    final normalized = (raw ?? '').trim().toLowerCase();
    if (normalized == 'nat' ||
        normalized == 'numerical' ||
        normalized == 'integer') {
      return CbtQuestionType.nat;
    }
    return CbtQuestionType.mcq;
  }
}

/// 5-state NTA question palette contract matching web & Phase 06 spec.
enum PaletteStatus {
  notVisited,
  notAnswered,
  answered,
  markedForReview,
  answeredAndMarked;

  static PaletteStatus fromWire(String? raw) {
    for (final status in PaletteStatus.values) {
      if (status.name == raw) return status;
    }
    return PaletteStatus.notVisited;
  }
}

/// Single option entry on an MCQ question.
@immutable
class CbtOption {
  const CbtOption({
    required this.key,
    required this.html,
  });

  final String key;
  final String html;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'key': key,
        'html': html,
      };

  factory CbtOption.fromJson(Map<String, dynamic> json) => CbtOption(
        key: json['key']?.toString() ?? '',
        html: json['html']?.toString() ?? '',
      );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CbtOption &&
          runtimeType == other.runtimeType &&
          key == other.key &&
          html == other.html;

  @override
  int get hashCode => Object.hash(key, html);
}

/// Shared CBT question representation reused across Diagnostic and Custom tests.
///
/// [correctKey] is nullable and omitted during graded test persistence for
/// security (`only present in ungraded practice mode`).
@immutable
class CbtQuestion {
  const CbtQuestion({
    required this.id,
    required this.questionNumber,
    required this.type,
    required this.statementHtml,
    this.options,
    this.correctKey,
    this.marksCorrect = 4,
    this.marksNegative = -1,
    this.subject,
    this.topic,
  });

  final String id;
  final int questionNumber;
  final CbtQuestionType type;
  final String statementHtml;
  final List<CbtOption>? options;
  final String? correctKey;
  final int marksCorrect;
  final int marksNegative;
  final String? subject;
  final String? topic;

  CbtQuestion copyWithoutAnswerKey() {
    if (correctKey == null) return this;
    return CbtQuestion(
      id: id,
      questionNumber: questionNumber,
      type: type,
      statementHtml: statementHtml,
      options: options,
      correctKey: null,
      marksCorrect: marksCorrect,
      marksNegative: marksNegative,
      subject: subject,
      topic: topic,
    );
  }

  Map<String, dynamic> toJson({bool includeAnswerKey = false}) =>
      <String, dynamic>{
        'id': id,
        'questionNumber': questionNumber,
        'type': type.wireValue,
        'statementHtml': statementHtml,
        if (options != null)
          'options': options!.map((o) => o.toJson()).toList(),
        if (includeAnswerKey && correctKey != null) 'correctKey': correctKey,
        'marksCorrect': marksCorrect,
        'marksNegative': marksNegative,
        if (subject != null) 'subject': subject,
        if (topic != null) 'topic': topic,
      };

  factory CbtQuestion.fromJson(Map<String, dynamic> json) {
    final rawOptions = json['options'];
    List<CbtOption>? parsedOptions;
    if (rawOptions is List) {
      parsedOptions = rawOptions
          .whereType<Map>()
          .map((e) => CbtOption.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    } else if (rawOptions is Map) {
      parsedOptions = rawOptions.entries
          .map(
            (e) => CbtOption(
              key: e.key.toString(),
              html: e.value?.toString() ?? '',
            ),
          )
          .toList();
    }

    return CbtQuestion(
      id: json['id']?.toString() ?? '',
      questionNumber: (json['questionNumber'] as num?)?.toInt() ?? 0,
      type: CbtQuestionType.fromWire(json['type']?.toString()),
      statementHtml: json['statementHtml']?.toString() ?? '',
      options: parsedOptions,
      correctKey: json['correctKey']?.toString(),
      marksCorrect: (json['marksCorrect'] as num?)?.toInt() ?? 4,
      marksNegative: (json['marksNegative'] as num?)?.toInt() ?? -1,
      subject: json['subject']?.toString(),
      topic: json['topic']?.toString(),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CbtQuestion &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          questionNumber == other.questionNumber &&
          type == other.type &&
          statementHtml == other.statementHtml &&
          listEquals(options, other.options) &&
          correctKey == other.correctKey &&
          marksCorrect == other.marksCorrect &&
          marksNegative == other.marksNegative &&
          subject == other.subject &&
          topic == other.topic;

  @override
  int get hashCode => Object.hash(
        id,
        questionNumber,
        type,
        statementHtml,
        options == null ? null : Object.hashAll(options!),
        correctKey,
        marksCorrect,
        marksNegative,
        subject,
        topic,
      );
}

/// Complete test payload persisted locally before the countdown begins.
@immutable
class CbtTestPayload {
  const CbtTestPayload({
    required this.testId,
    required this.title,
    required this.durationSeconds,
    this.serverDeadlineIso,
    required this.questions,
    this.isPractice = false,
  });

  final String testId;
  final String title;
  final int durationSeconds;
  final String? serverDeadlineIso;
  final List<CbtQuestion> questions;
  final bool isPractice;

  /// Adapts backend [DiagnosticTest] DTO into the shared CBT engine payload,
  /// stripping any leaked answer keys because diagnostic tests are graded.
  factory CbtTestPayload.fromDiagnosticTest(
    DiagnosticTest test, {
    String? serverDeadlineIso,
  }) {
    final questions = <CbtQuestion>[];
    for (final section in test.sections) {
      for (final q in section.questions) {
        final opts = q.options?.entries
            .map((e) => CbtOption(key: e.key, html: e.value))
            .toList()
          ?..sort((a, b) => a.key.compareTo(b.key));
        questions.add(
          CbtQuestion(
            id: q.questionId,
            questionNumber: q.questionNumber,
            type: q.isNumerical ? CbtQuestionType.nat : CbtQuestionType.mcq,
            statementHtml: q.questionText,
            options: opts,
            correctKey: null, // Security: never store keys in graded tests
            marksCorrect: q.marks,
            marksNegative: q.negativeMarks,
            subject: q.subject ?? section.subject,
            topic: q.topic,
          ),
        );
      }
    }

    final examLabel =
        (test.metadata?.examType ?? 'Diagnostic Test').replaceAll('_', ' ');
    return CbtTestPayload(
      testId: test.testId,
      title: examLabel,
      durationSeconds: test.durationMinutes * 60,
      serverDeadlineIso: serverDeadlineIso,
      questions: List<CbtQuestion>.unmodifiable(questions),
      isPractice: false,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'testId': testId,
        'title': title,
        'durationSeconds': durationSeconds,
        if (serverDeadlineIso != null) 'serverDeadlineIso': serverDeadlineIso,
        'isPractice': isPractice,
        'questions': questions
            .map((q) => q.toJson(includeAnswerKey: isPractice))
            .toList(),
      };

  factory CbtTestPayload.fromJson(Map<String, dynamic> json) {
    final isPractice = json['isPractice'] == true;
    final rawQuestions = json['questions'] as List? ?? const <dynamic>[];
    final questions = rawQuestions
        .whereType<Map>()
        .map((e) {
          final parsed = CbtQuestion.fromJson(Map<String, dynamic>.from(e));
          return isPractice ? parsed : parsed.copyWithoutAnswerKey();
        })
        .toList();

    return CbtTestPayload(
      testId: json['testId']?.toString() ?? '',
      title: json['title']?.toString() ?? '',
      durationSeconds: (json['durationSeconds'] as num?)?.toInt() ?? 0,
      serverDeadlineIso: json['serverDeadlineIso']?.toString(),
      questions: List<CbtQuestion>.unmodifiable(questions),
      isPractice: isPractice,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CbtTestPayload &&
          runtimeType == other.runtimeType &&
          testId == other.testId &&
          title == other.title &&
          durationSeconds == other.durationSeconds &&
          serverDeadlineIso == other.serverDeadlineIso &&
          isPractice == other.isPractice &&
          listEquals(questions, other.questions);

  @override
  int get hashCode => Object.hash(
        testId,
        title,
        durationSeconds,
        serverDeadlineIso,
        isPractice,
        Object.hashAll(questions),
      );
}

/// Per-question state persisted in the NTA palette & restored on reload.
@immutable
class PaletteEntry {
  const PaletteEntry({
    this.status = PaletteStatus.notVisited,
    this.selectedOption,
    this.numericAnswer,
    this.timeSpentSeconds = 0,
  });

  final PaletteStatus status;
  final String? selectedOption;
  final String? numericAnswer;
  final int timeSpentSeconds;

  bool get hasResponse =>
      (selectedOption != null && selectedOption!.trim().isNotEmpty) ||
      (numericAnswer != null && numericAnswer!.trim().isNotEmpty);

  String get effectiveResponse =>
      (selectedOption?.trim().isNotEmpty == true)
          ? selectedOption!.trim()
          : (numericAnswer?.trim() ?? '');

  PaletteEntry copyWith({
    PaletteStatus? status,
    String? Function()? selectedOption,
    String? Function()? numericAnswer,
    int? timeSpentSeconds,
  }) {
    return PaletteEntry(
      status: status ?? this.status,
      selectedOption:
          selectedOption != null ? selectedOption() : this.selectedOption,
      numericAnswer:
          numericAnswer != null ? numericAnswer() : this.numericAnswer,
      timeSpentSeconds: timeSpentSeconds ?? this.timeSpentSeconds,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'status': status.name,
        if (selectedOption != null) 'selectedOption': selectedOption,
        if (numericAnswer != null) 'numericAnswer': numericAnswer,
        'timeSpentSeconds': timeSpentSeconds,
      };

  factory PaletteEntry.fromJson(Map<String, dynamic> json) => PaletteEntry(
        status: PaletteStatus.fromWire(json['status']?.toString()),
        selectedOption: json['selectedOption']?.toString(),
        numericAnswer: json['numericAnswer']?.toString(),
        timeSpentSeconds: (json['timeSpentSeconds'] as num?)?.toInt() ?? 0,
      );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PaletteEntry &&
          runtimeType == other.runtimeType &&
          status == other.status &&
          selectedOption == other.selectedOption &&
          numericAnswer == other.numericAnswer &&
          timeSpentSeconds == other.timeSpentSeconds;

  @override
  int get hashCode =>
      Object.hash(status, selectedOption, numericAnswer, timeSpentSeconds);
}

/// Complete snapshot returned by [CbtLocalStore.loadSnapshot].
@immutable
class CbtRestoredSession {
  const CbtRestoredSession({
    required this.studentId,
    required this.payload,
    required this.palette,
    required this.currentIndex,
    required this.secondsLeft,
    required this.deadlineEpochMs,
  });

  final String studentId;
  final CbtTestPayload payload;
  final List<PaletteEntry> palette;
  final int currentIndex;
  final int secondsLeft;
  final int deadlineEpochMs;
}

/// Offline-serializable submission envelope queued on network outage and sent
/// with idempotency key `<studentId>:<testId>`.
@immutable
class CbtSubmissionPayload {
  const CbtSubmissionPayload({
    required this.testId,
    required this.studentId,
    required this.idempotencyKey,
    required this.timeTakenSeconds,
    required this.submissionTimeIso,
    required this.answersByQuestionNumber,
    required this.answersByQuestionId,
    required this.timeSpentByQuestionId,
  });

  final String testId;
  final String studentId;
  final String idempotencyKey;
  final int timeTakenSeconds;
  final String submissionTimeIso;
  final Map<String, String> answersByQuestionNumber;
  final Map<String, String> answersByQuestionId;
  final Map<String, int> timeSpentByQuestionId;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'testId': testId,
        'studentId': studentId,
        'idempotencyKey': idempotencyKey,
        'timeTakenSeconds': timeTakenSeconds,
        'submissionTimeIso': submissionTimeIso,
        'answersByQuestionNumber': answersByQuestionNumber,
        'answersByQuestionId': answersByQuestionId,
        'timeSpentByQuestionId': timeSpentByQuestionId,
      };

  factory CbtSubmissionPayload.fromJson(Map<String, dynamic> json) {
    final byNumRaw = json['answersByQuestionNumber'] as Map? ?? const {};
    final byIdRaw = json['answersByQuestionId'] as Map? ?? const {};
    final timeRaw = json['timeSpentByQuestionId'] as Map? ?? const {};

    return CbtSubmissionPayload(
      testId: json['testId']?.toString() ?? '',
      studentId: json['studentId']?.toString() ?? '',
      idempotencyKey: json['idempotencyKey']?.toString() ?? '',
      timeTakenSeconds: (json['timeTakenSeconds'] as num?)?.toInt() ?? 0,
      submissionTimeIso: json['submissionTimeIso']?.toString() ?? '',
      answersByQuestionNumber:
          byNumRaw.map((k, v) => MapEntry(k.toString(), v?.toString() ?? '')),
      answersByQuestionId:
          byIdRaw.map((k, v) => MapEntry(k.toString(), v?.toString() ?? '')),
      timeSpentByQuestionId: timeRaw.map(
        (k, v) => MapEntry(k.toString(), (v as num?)?.toInt() ?? 0),
      ),
    );
  }
}

/// Counts derived across all 5 NTA palette states.
@immutable
class PaletteSummaryCounts {
  const PaletteSummaryCounts({
    this.notVisited = 0,
    this.notAnswered = 0,
    this.answered = 0,
    this.markedForReview = 0,
    this.answeredAndMarked = 0,
  });

  final int notVisited;
  final int notAnswered;
  final int answered;
  final int markedForReview;
  final int answeredAndMarked;

  int get totalAnswered => answered + answeredAndMarked;
}

/// Submission lifecycle states exposed to CBT runner and status pages.
enum CbtSubmissionOutcome {
  idle,
  submitting,
  submitted,
  duplicateConflictSuccess,
  queuedOffline,
  failed,
}
