/// DTOs for the Phase 13 Custom Test Generator + NTA CBT + Homework feature (J5).
///
/// Field names mirror the live FastAPI contracts verified in Phase 05:
/// - `GET /api/custom-test/build/step1`     → [CtgStep1ResponseDto]
/// - `POST /api/custom-test/build/step2`    → [CtgStep2ResponseDto]
/// - `POST /api/custom-test/generate`       → [CtgGeneratedTestDto]
/// - `POST /api/custom-test/submit`         → [CtgSubmitResultDto]
/// - `GET /api/custom-test/analysis/{id}`   → [CtgAnalysisDto] (under `data`)
/// - `GET /api/assignment/student/id/{code}` → [HomeworkAssignmentDto] (under `data`)
/// - `POST /api/assignment/student/id/{code}/submit` → [HomeworkSubmitResultDto]
library;

int _toInt(dynamic v) {
  if (v is int) return v;
  if (v is num) return v.toInt();
  if (v is String) return int.tryParse(v) ?? 0;
  return 0;
}

double _toDouble(dynamic v) {
  if (v is num) return v.toDouble();
  if (v is String) return double.tryParse(v) ?? 0;
  return 0;
}

class CtgSubjectOptionDto {
  const CtgSubjectOptionDto({
    required this.id,
    required this.name,
    required this.availableQuestions,
  });

  final String id;
  final String name;
  final int availableQuestions;

  factory CtgSubjectOptionDto.fromJson(Map<String, dynamic> json) =>
      CtgSubjectOptionDto(
        id: json['id']?.toString() ?? '',
        name: json['name']?.toString() ?? '',
        availableQuestions:
            _toInt(json['availableQuestions'] ?? json['available_questions']),
      );
}

class CtgExamOptionDto {
  const CtgExamOptionDto({
    required this.id,
    required this.name,
    required this.subjects,
  });

  final String id;
  final String name;
  final List<CtgSubjectOptionDto> subjects;

  factory CtgExamOptionDto.fromJson(Map<String, dynamic> json) =>
      CtgExamOptionDto(
        id: json['id']?.toString() ?? '',
        name: json['name']?.toString() ?? '',
        subjects: json['subjects'] is List
            ? (json['subjects'] as List)
                .whereType<Map<String, dynamic>>()
                .map(CtgSubjectOptionDto.fromJson)
                .toList()
            : const [],
      );
}

class CtgStep1ResponseDto {
  const CtgStep1ResponseDto({required this.exams});

  final List<CtgExamOptionDto> exams;

  factory CtgStep1ResponseDto.fromJson(Map<String, dynamic> json) =>
      CtgStep1ResponseDto(
        exams: json['exams'] is List
            ? (json['exams'] as List)
                .whereType<Map<String, dynamic>>()
                .map(CtgExamOptionDto.fromJson)
                .toList()
            : const [],
      );
}

class CtgChapterInfoDto {
  const CtgChapterInfoDto({
    required this.id,
    required this.name,
    required this.subject,
    required this.totalQuestions,
  });

  final String id;
  final String name;
  final String subject;
  final int totalQuestions;

  factory CtgChapterInfoDto.fromJson(Map<String, dynamic> json) =>
      CtgChapterInfoDto(
        id: json['id']?.toString() ?? '',
        name: json['name']?.toString() ?? '',
        subject: json['subject']?.toString() ?? '',
        totalQuestions: _toInt(json['totalQuestions'] ?? json['total_questions']),
      );
}

class CtgStep2ResponseDto {
  const CtgStep2ResponseDto({
    required this.chapters,
    required this.suggestedTimeDurations,
  });

  final List<CtgChapterInfoDto> chapters;
  final List<int> suggestedTimeDurations;

  factory CtgStep2ResponseDto.fromJson(Map<String, dynamic> json) =>
      CtgStep2ResponseDto(
        chapters: json['chapters'] is List
            ? (json['chapters'] as List)
                .whereType<Map<String, dynamic>>()
                .map(CtgChapterInfoDto.fromJson)
                .toList()
            : const [],
        suggestedTimeDurations:
            json['suggestedTimeDurations'] is List
                ? (json['suggestedTimeDurations'] as List).map(_toInt).toList()
                : const [30, 45, 60, 90, 180],
      );
}

class CtgChapterAllocation {
  const CtgChapterAllocation({
    required this.chapterId,
    required this.questionCount,
  });

  final String chapterId;
  final int questionCount;

  Map<String, dynamic> toJson() => {
        'chapterId': chapterId,
        'questionCount': questionCount,
      };
}

class CtgOptionDto {
  const CtgOptionDto({required this.key, required this.html});

  final String key;
  final String html;

  factory CtgOptionDto.fromJson(Map<String, dynamic> json) => CtgOptionDto(
        key: json['key']?.toString() ?? '',
        html: json['html']?.toString() ?? '',
      );
}

/// One CBT question. Lenient across the custom-test `questions` and the
/// homework-assignment `questions` shapes.
class CtgQuestionDto {
  const CtgQuestionDto({
    required this.id,
    required this.questionNumber,
    required this.exam,
    required this.subject,
    required this.chapter,
    required this.year,
    required this.shift,
    required this.type,
    required this.statementHtml,
    required this.options,
  });

  final String id;
  final int questionNumber;
  final String exam;
  final String subject;
  final String chapter;
  final int year;
  final String shift;
  final String type;
  final String statementHtml;
  final List<CtgOptionDto> options;

  factory CtgQuestionDto.fromJson(Map<String, dynamic> json) => CtgQuestionDto(
        id: json['id']?.toString() ?? '',
        questionNumber: _toInt(json['questionNumber'] ?? json['question_number']),
        exam: json['exam']?.toString() ?? '',
        subject: json['subject']?.toString() ?? '',
        chapter: json['chapter']?.toString() ?? '',
        year: _toInt(json['year']),
        shift: json['shift']?.toString() ?? '',
        type: json['type']?.toString() ?? 'MCQ',
        statementHtml: json['statementHtml']?.toString() ??
            json['statement_html']?.toString() ??
            '',
        options: json['options'] is List
            ? (json['options'] as List)
                .whereType<Map<String, dynamic>>()
                .map(CtgOptionDto.fromJson)
                .toList()
            : const [],
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'questionNumber': questionNumber,
        'exam': exam,
        'subject': subject,
        'chapter': chapter,
        'year': year,
        'shift': shift,
        'type': type,
        'statementHtml': statementHtml,
        'options': [
          for (final o in options) {'key': o.key, 'html': o.html},
        ],
      };
}

class CtgGeneratedTestDto {
  const CtgGeneratedTestDto({
    required this.testId,
    required this.title,
    required this.examId,
    required this.durationMinutes,
    required this.totalQuestions,
    required this.totalMarks,
    required this.questions,
  });

  final String testId;
  final String title;
  final String examId;
  final int durationMinutes;
  final int totalQuestions;
  final int totalMarks;
  final List<CtgQuestionDto> questions;

  factory CtgGeneratedTestDto.fromJson(Map<String, dynamic> json) =>
      CtgGeneratedTestDto(
        testId: json['testId']?.toString() ?? json['test_id']?.toString() ?? '',
        title: json['title']?.toString() ?? 'Custom Test',
        examId: json['examId']?.toString() ?? json['exam_id']?.toString() ?? '',
        durationMinutes:
            _toInt(json['durationMinutes'] ?? json['duration_minutes']),
        totalQuestions:
            _toInt(json['totalQuestions'] ?? json['total_questions']),
        totalMarks: _toInt(json['totalMarks'] ?? json['total_marks']),
        questions: json['questions'] is List
            ? (json['questions'] as List)
                .whereType<Map<String, dynamic>>()
                .map(CtgQuestionDto.fromJson)
                .toList()
            : const [],
      );

  Map<String, dynamic> toJson() => {
        'testId': testId,
        'title': title,
        'examId': examId,
        'durationMinutes': durationMinutes,
        'totalQuestions': totalQuestions,
        'totalMarks': totalMarks,
        'questions': [for (final q in questions) q.toJson()],
      };
}

class CtgResponseItem {
  const CtgResponseItem({
    required this.questionId,
    this.selectedOption,
    this.numericalValue,
    this.status = 'answered',
    this.timeTaken = 60,
  });

  final String questionId;
  final String? selectedOption;
  final double? numericalValue;
  final String status;
  final int timeTaken;

  Map<String, dynamic> toJson() => {
        'questionId': questionId,
        if (selectedOption != null) 'selectedOption': selectedOption,
        if (numericalValue != null) 'numericalValue': numericalValue,
        'status': status,
        'timeTaken': timeTaken,
      };
}

class CtgSubmitResultDto {
  const CtgSubmitResultDto({
    required this.attemptId,
    required this.testId,
    required this.totalMarks,
    required this.score,
    required this.totalQuestions,
    required this.attempted,
    required this.correct,
    required this.incorrect,
    required this.unattempted,
  });

  final String attemptId;
  final String testId;
  final int totalMarks;
  final int score;
  final int totalQuestions;
  final int attempted;
  final int correct;
  final int incorrect;
  final int unattempted;

  factory CtgSubmitResultDto.fromJson(Map<String, dynamic> json) =>
      CtgSubmitResultDto(
        attemptId:
            json['attemptId']?.toString() ?? json['attempt_id']?.toString() ?? '',
        testId: json['testId']?.toString() ?? json['test_id']?.toString() ?? '',
        totalMarks: _toInt(json['totalMarks'] ?? json['total_marks']),
        score: _toInt(json['score']),
        totalQuestions:
            _toInt(json['totalQuestions'] ?? json['total_questions']),
        attempted: _toInt(json['attempted']),
        correct: _toInt(json['correct']),
        incorrect: _toInt(json['incorrect']),
        unattempted: _toInt(json['unattempted']),
      );
}

class CtgQuestionDetailDto {
  const CtgQuestionDetailDto({
    required this.questionId,
    required this.status,
    required this.marks,
    required this.timeTaken,
    required this.correctOption,
    required this.solutionHtml,
  });

  final String questionId;
  final String status; // correct | incorrect | unattempted
  final int marks;
  final int timeTaken;
  final String? correctOption;
  final String solutionHtml;

  factory CtgQuestionDetailDto.fromJson(Map<String, dynamic> json) =>
      CtgQuestionDetailDto(
        questionId: json['questionId']?.toString() ?? '',
        status: json['status']?.toString() ?? 'unattempted',
        marks: _toInt(json['marks']),
        timeTaken: _toInt(json['timeTaken'] ?? json['time_taken']),
        correctOption: json['correctOption']?.toString(),
        solutionHtml: json['solutionHtml']?.toString() ?? '',
      );
}

/// GET `/api/custom-test/analysis/{testId}` — payload nests under `data`.
class CtgAnalysisDto {
  const CtgAnalysisDto({
    required this.attemptId,
    required this.testId,
    required this.testTitle,
    required this.studentScore,
    required this.totalMarks,
    required this.topperScore,
    required this.averageScore,
    required this.accuracy,
    required this.percentile,
    required this.subjectBreakdown,
    required this.weakTopics,
    required this.strongTopics,
    required this.questionDetails,
  });

  final String attemptId;
  final String testId;
  final String testTitle;
  final double studentScore;
  final int totalMarks;
  final double topperScore;
  final double averageScore;
  final double accuracy;
  final double percentile;
  final Map<String, Map<String, double>> subjectBreakdown;
  final List<String> weakTopics;
  final List<String> strongTopics;
  final List<CtgQuestionDetailDto> questionDetails;

  factory CtgAnalysisDto.fromJson(Map<String, dynamic> json) {
    final data = json['data'] is Map<String, dynamic>
        ? json['data'] as Map<String, dynamic>
        : json;
    final breakdown = <String, Map<String, double>>{};
    if (data['subjectBreakdown'] is Map) {
      (data['subjectBreakdown'] as Map).forEach((k, v) {
        if (v is Map) {
          breakdown[k.toString()] = v.map((sk, sv) => MapEntry(sk.toString(), _toDouble(sv)));
        }
      });
    }
    return CtgAnalysisDto(
      attemptId: data['attemptId']?.toString() ?? '',
      testId: data['testId']?.toString() ?? '',
      testTitle: data['testTitle']?.toString() ?? 'Custom Test',
      studentScore: _toDouble(data['studentScore']),
      totalMarks: _toInt(data['totalMarks']),
      topperScore: _toDouble(data['topperScore']),
      averageScore: _toDouble(data['averageScore']),
      accuracy: _toDouble(data['accuracy']),
      percentile: _toDouble(data['percentile']),
      subjectBreakdown: breakdown,
      weakTopics: data['weakTopics'] is List
          ? (data['weakTopics'] as List).map((e) => e.toString()).toList()
          : const [],
      strongTopics: data['strongTopics'] is List
          ? (data['strongTopics'] as List).map((e) => e.toString()).toList()
          : const [],
      questionDetails: data['questionDetails'] is List
          ? (data['questionDetails'] as List)
              .whereType<Map<String, dynamic>>()
              .map(CtgQuestionDetailDto.fromJson)
              .toList()
          : const [],
    );
  }
}

/// GET `/api/assignment/student/id/{code}` — payload nests under `data`.
class HomeworkAssignmentDto {
  const HomeworkAssignmentDto({
    required this.assignmentId,
    required this.title,
    required this.joinCode,
    required this.dueDate,
    required this.timeLimitMinutes,
    required this.totalQuestions,
    required this.questions,
  });

  final String assignmentId;
  final String title;
  final String joinCode;
  final String dueDate;
  final int timeLimitMinutes;
  final int totalQuestions;
  final List<CtgQuestionDto> questions;

  factory HomeworkAssignmentDto.fromJson(Map<String, dynamic> json) {
    final data = json['data'] is Map<String, dynamic>
        ? json['data'] as Map<String, dynamic>
        : json;
    return HomeworkAssignmentDto(
      assignmentId: data['assignmentId']?.toString() ?? '',
      title: data['title']?.toString() ?? 'Homework Assignment',
      joinCode: data['joinCode']?.toString() ?? '',
      dueDate: data['dueDate']?.toString() ?? '',
      timeLimitMinutes: _toInt(data['timeLimitMinutes']),
      totalQuestions: _toInt(data['totalQuestions']),
      questions: data['questions'] is List
          ? (data['questions'] as List)
              .whereType<Map<String, dynamic>>()
              .map(CtgQuestionDto.fromJson)
              .toList()
          : const [],
    );
  }
}

/// POST `/api/assignment/student/id/{code}/submit` — nests under `data`.
class HomeworkSubmitResultDto {
  const HomeworkSubmitResultDto({
    required this.submissionId,
    required this.score,
    required this.totalMarks,
    required this.correct,
    required this.incorrect,
    required this.timeTakenSeconds,
    required this.rank,
    required this.totalStudents,
  });

  final String submissionId;
  final double score;
  final int totalMarks;
  final int correct;
  final int incorrect;
  final int timeTakenSeconds;
  final int rank;
  final int totalStudents;

  factory HomeworkSubmitResultDto.fromJson(Map<String, dynamic> json) {
    final data = json['data'] is Map<String, dynamic>
        ? json['data'] as Map<String, dynamic>
        : json;
    return HomeworkSubmitResultDto(
      submissionId: data['submissionId']?.toString() ?? '',
      score: _toDouble(data['score']),
      totalMarks: _toInt(data['totalMarks']),
      correct: _toInt(data['correct']),
      incorrect: _toInt(data['incorrect']),
      timeTakenSeconds: _toInt(data['timeTakenSeconds']),
      rank: _toInt(data['rank']),
      totalStudents: _toInt(data['totalStudents']),
    );
  }
}
