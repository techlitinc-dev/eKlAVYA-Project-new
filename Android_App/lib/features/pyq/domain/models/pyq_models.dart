import 'package:flutter/foundation.dart';

import '../../data/dtos/pyq_dtos.dart';

/// Canonical exam filter options matching `StudentPyqAndNcert.tsx` + backend.
const List<({String value, String label, String subtitle})> kPyqExamOptions = [
  (value: 'jee_main', label: 'JEE Main', subtitle: 'Physics • Chemistry • Maths'),
  (
    value: 'jee_advanced',
    label: 'JEE Advanced',
    subtitle: 'Physics • Chemistry • Maths',
  ),
  (value: 'neet', label: 'NEET-UG', subtitle: 'Physics • Chemistry • Biology'),
  (value: 'mht_cet', label: 'MHT-CET', subtitle: 'PCM / PCB streams'),
];

const List<({String value, String label})> kPyqSubjectOptions = [
  (value: 'physics', label: 'Physics'),
  (value: 'chemistry', label: 'Chemistry'),
  (value: 'mathematics', label: 'Mathematics'),
  (value: 'biology', label: 'Biology'),
];

const List<({String value, String label})> kPyqAttemptFilterOptions = [
  (value: 'all', label: 'All'),
  (value: 'unattempted', label: 'Unattempted'),
  (value: 'incorrect', label: 'Incorrect'),
  (value: 'starred', label: 'Starred'),
];

const List<({String value, String label})> kPyqReportReasons = [
  (value: 'wrong_answer', label: 'Wrong Answer'),
  (value: 'typo', label: 'Typo / Formatting'),
  (value: 'unclear', label: 'Unclear Statement'),
  (value: 'duplicate', label: 'Duplicate Question'),
  (value: 'other', label: 'Other'),
];

/// Domain attempt state for a PYQ item.
enum PyqQuestionAttemptStatus {
  unattempted,
  correct,
  incorrect;

  static PyqQuestionAttemptStatus fromRaw(String? raw) {
    switch ((raw ?? '').toLowerCase().trim()) {
      case 'correct':
        return PyqQuestionAttemptStatus.correct;
      case 'incorrect':
        return PyqQuestionAttemptStatus.incorrect;
      case 'unattempted':
      default:
        return PyqQuestionAttemptStatus.unattempted;
    }
  }
}

/// Domain model for a PYQ question (`Task 10.2`).
@immutable
class PyqQuestion {
  const PyqQuestion({
    required this.id,
    required this.examId,
    required this.exam,
    required this.subjectId,
    required this.subject,
    required this.chapterId,
    required this.chapter,
    required this.topic,
    required this.year,
    required this.shift,
    required this.type,
    required this.difficulty,
    required this.revisionZone,
    required this.statementHtml,
    required this.options,
    required this.userAttemptStatus,
    this.isStarred = false,
    this.ncertPages = '',
    this.hasVideoSolution = false,
  });

  final String id;
  final String examId;
  final String exam;
  final String subjectId;
  final String subject;
  final String chapterId;
  final String chapter;
  final String topic;
  final int year;
  final String shift;
  final String type;
  final String difficulty;
  final String revisionZone;
  final String statementHtml;
  final List<PyqOptionDto> options;
  final PyqQuestionAttemptStatus userAttemptStatus;
  final bool isStarred;
  final String ncertPages;
  final bool hasVideoSolution;

  bool get isNat => type.toUpperCase() == 'NAT';

  PyqQuestion copyWith({
    PyqQuestionAttemptStatus? userAttemptStatus,
    bool? isStarred,
  }) =>
      PyqQuestion(
        id: id,
        examId: examId,
        exam: exam,
        subjectId: subjectId,
        subject: subject,
        chapterId: chapterId,
        chapter: chapter,
        topic: topic,
        year: year,
        shift: shift,
        type: type,
        difficulty: difficulty,
        revisionZone: revisionZone,
        statementHtml: statementHtml,
        options: options,
        userAttemptStatus: userAttemptStatus ?? this.userAttemptStatus,
        isStarred: isStarred ?? this.isStarred,
        ncertPages: ncertPages,
        hasVideoSolution: hasVideoSolution,
      );

  factory PyqQuestion.fromDto(PyqQuestionDto dto) => PyqQuestion(
        id: dto.id,
        examId: dto.examId,
        exam: dto.exam,
        subjectId: dto.subjectId,
        subject: dto.subject,
        chapterId: dto.chapterId,
        chapter: dto.chapter,
        topic: dto.topic,
        year: dto.year,
        shift: dto.shift,
        type: dto.type,
        difficulty: dto.difficulty,
        revisionZone: dto.revisionZone,
        statementHtml: dto.statementHtml,
        options: dto.options,
        userAttemptStatus:
            PyqQuestionAttemptStatus.fromRaw(dto.userAttempt.status),
        isStarred: dto.userAttempt.isStarred,
        ncertPages: dto.ncertPages,
        hasVideoSolution: dto.hasVideoSolution,
      );
}

/// Domain model for NEET NCERT line-by-line module (`Task 10.5`).
@immutable
class NcertModule {
  const NcertModule({
    required this.moduleId,
    required this.subjectId,
    required this.book,
    required this.chapterId,
    required this.chapterName,
    required this.ncertPages,
    required this.totalQuestions,
    required this.completedQuestions,
    required this.highYieldCount,
    required this.mustReviseCount,
    required this.trapZoneCount,
  });

  final String moduleId;
  final String subjectId;
  final String book;
  final String chapterId;
  final String chapterName;
  final String ncertPages;
  final int totalQuestions;
  final int completedQuestions;
  final int highYieldCount;
  final int mustReviseCount;
  final int trapZoneCount;

  double get completionFraction => totalQuestions <= 0
      ? 0.0
      : (completedQuestions / totalQuestions).clamp(0.0, 1.0);

  factory NcertModule.fromDto(NcertModuleDto dto) => NcertModule(
        moduleId: dto.moduleId,
        subjectId: dto.subjectId,
        book: dto.book,
        chapterId: dto.chapterId,
        chapterName: dto.chapterName,
        ncertPages: dto.ncertPages,
        totalQuestions: dto.totalQuestions,
        completedQuestions: dto.completedQuestions,
        highYieldCount: dto.highYieldCount,
        mustReviseCount: dto.mustReviseCount,
        trapZoneCount: dto.trapZoneCount,
      );
}
