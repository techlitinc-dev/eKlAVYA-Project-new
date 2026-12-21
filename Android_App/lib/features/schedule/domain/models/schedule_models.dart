import '../../data/dto/schedule_dtos.dart';

/// Task activity classification inside a [DayPlan].
enum ScheduleTaskType { study, practice, test, revision }

/// Completion status of a [ScheduleTask].
enum ScheduleTaskStatus { pending, inProgress, completed }

/// Supported resource kinds in [StudyMaterial] and `StudyMaterialsPanel`.
enum StudyMaterialKind { pdf, video, notes, practice }

/// Domain task inside a daily schedule plan (Task 8.2).
class ScheduleTask {
  const ScheduleTask({
    required this.taskId,
    required this.title,
    required this.subject,
    required this.topic,
    required this.durationMinutes,
    required this.type,
    required this.status,
  });

  final String taskId;
  final String title;
  final String subject;
  final String topic;
  final int durationMinutes;
  final ScheduleTaskType type;
  final ScheduleTaskStatus status;

  ScheduleTask copyWith({
    String? taskId,
    String? title,
    String? subject,
    String? topic,
    int? durationMinutes,
    ScheduleTaskType? type,
    ScheduleTaskStatus? status,
  }) {
    return ScheduleTask(
      taskId: taskId ?? this.taskId,
      title: title ?? this.title,
      subject: subject ?? this.subject,
      topic: topic ?? this.topic,
      durationMinutes: durationMinutes ?? this.durationMinutes,
      type: type ?? this.type,
      status: status ?? this.status,
    );
  }
}

/// Domain model representing one scheduled study day (Task 8.2).
class DayPlan {
  const DayPlan({
    required this.dayNumber,
    required this.date,
    required this.tasks,
    this.completionPercentage = 0.0,
    this.completed = false,
  });

  final int dayNumber;
  final String date;
  final List<ScheduleTask> tasks;
  final double completionPercentage;
  final bool completed;

  DayPlan copyWith({
    int? dayNumber,
    String? date,
    List<ScheduleTask>? tasks,
    double? completionPercentage,
    bool? completed,
  }) {
    return DayPlan(
      dayNumber: dayNumber ?? this.dayNumber,
      date: date ?? this.date,
      tasks: tasks ?? this.tasks,
      completionPercentage: completionPercentage ?? this.completionPercentage,
      completed: completed ?? this.completed,
    );
  }
}

/// Normalized domain model for a study schedule (Task 8.2).
class StudySchedule {
  const StudySchedule({
    required this.scheduleId,
    required this.studentId,
    required this.exam,
    required this.startDate,
    required this.daysTotal,
    required this.days,
    required this.generatedAt,
    required this.source,
    this.status = 'active',
  });

  final String scheduleId;
  final String studentId;
  final String exam;
  final String startDate;
  final int daysTotal;
  final List<DayPlan> days;
  final String generatedAt;
  final String source;
  final String status;

  /// Converts a backend [Schedule] DTO into the normalized domain [StudySchedule].
  factory StudySchedule.fromDto(Schedule dto) {
    final startDate =
        dto.days.isNotEmpty ? dto.days.first.scheduleDate : dto.generatedDate;
    final dayPlans = dto.days.map((day) {
      final isRevision = dto.revisionDays.contains(day.dayNumber);
      final isPractice = dto.practiceTestDays.contains(day.dayNumber);
      final defaultType = isPractice
          ? ScheduleTaskType.practice
          : (isRevision ? ScheduleTaskType.revision : ScheduleTaskType.study);
      final defaultStatus = day.completed || day.completionPercentage >= 100.0
          ? ScheduleTaskStatus.completed
          : (day.completionPercentage > 0.0
              ? ScheduleTaskStatus.inProgress
              : ScheduleTaskStatus.pending);

      final tasks = <ScheduleTask>[
        for (var i = 0; i < day.topics.length; i++)
          ScheduleTask(
            taskId: '${dto.scheduleId}_d${day.dayNumber}_t$i',
            title: day.topics[i].topic,
            subject: day.topics[i].subject,
            topic: day.topics[i].topic,
            durationMinutes: (day.topics[i].estimatedHours * 60).round(),
            type: defaultType,
            status: defaultStatus,
          ),
      ];

      return DayPlan(
        dayNumber: day.dayNumber,
        date: day.scheduleDate,
        tasks: tasks,
        completionPercentage: day.completionPercentage,
        completed: day.completed,
      );
    }).toList(growable: false);

    return StudySchedule(
      scheduleId: dto.scheduleId,
      studentId: dto.studentId,
      exam: dto.examType,
      startDate: startDate,
      daysTotal: dto.totalDays,
      days: dayPlans,
      generatedAt: dto.generatedDate,
      source: dto.source?.trim().isNotEmpty == true ? dto.source! : 'gemini',
      status: dto.status,
    );
  }

  StudySchedule copyWith({
    String? scheduleId,
    String? studentId,
    String? exam,
    String? startDate,
    int? daysTotal,
    List<DayPlan>? days,
    String? generatedAt,
    String? source,
    String? status,
  }) {
    return StudySchedule(
      scheduleId: scheduleId ?? this.scheduleId,
      studentId: studentId ?? this.studentId,
      exam: exam ?? this.exam,
      startDate: startDate ?? this.startDate,
      daysTotal: daysTotal ?? this.daysTotal,
      days: days ?? this.days,
      generatedAt: generatedAt ?? this.generatedAt,
      source: source ?? this.source,
      status: status ?? this.status,
    );
  }
}

/// Domain model for a single resolved study resource (`GET /api/study-materials/resolve`).
class StudyMaterial {
  const StudyMaterial({
    required this.materialId,
    required this.kind,
    required this.title,
    this.url,
    this.resolvedContent,
    this.resumeFrom,
    this.subject = '',
    this.topic = '',
    this.description = '',
    this.sourceName = '',
    this.durationMin,
    this.difficulty,
    this.available = true,
    this.completed = false,
  });

  final String materialId;
  final StudyMaterialKind kind;
  final String title;
  final String? url;
  final String? resolvedContent;
  final String? resumeFrom;
  final String subject;
  final String topic;
  final String description;
  final String sourceName;
  final int? durationMin;
  final String? difficulty;
  final bool available;
  final bool completed;

  static StudyMaterialKind parseKind(String? rawType) {
    switch ((rawType ?? '').toLowerCase().trim()) {
      case 'pdf':
      case 'ncert_textbook':
      case 'ncert_exemplar':
        return StudyMaterialKind.pdf;
      case 'video':
        return StudyMaterialKind.video;
      case 'practice':
        return StudyMaterialKind.practice;
      case 'notes':
      case 'revision':
      default:
        return StudyMaterialKind.notes;
    }
  }

  factory StudyMaterial.fromJson(
    Map<String, dynamic> json, {
    String? resumeFromId,
    bool completed = false,
  }) {
    final id = json['material_id']?.toString() ?? json['id']?.toString() ?? '';
    return StudyMaterial(
      materialId: id,
      kind: parseKind(json['material_type']?.toString() ?? json['kind']?.toString()),
      title: json['title']?.toString() ?? 'Study Material',
      url: json['source_url']?.toString() ?? json['url']?.toString(),
      resolvedContent: json['content']?.toString() ?? json['resolved_content']?.toString(),
      resumeFrom: json['resume_from']?.toString() ??
          (resumeFromId != null && resumeFromId == id ? id : null),
      subject: json['subject']?.toString() ?? '',
      topic: json['topic']?.toString() ?? '',
      description: json['description']?.toString() ?? '',
      sourceName: json['source_name']?.toString() ?? '',
      durationMin: (json['duration_min'] as num?)?.toInt(),
      difficulty: json['difficulty']?.toString(),
      available: json['available'] is bool ? json['available'] as bool : true,
      completed: completed,
    );
  }

  StudyMaterial copyWith({
    bool? completed,
    String? resumeFrom,
    String? resolvedContent,
  }) {
    return StudyMaterial(
      materialId: materialId,
      kind: kind,
      title: title,
      url: url,
      resolvedContent: resolvedContent ?? this.resolvedContent,
      resumeFrom: resumeFrom ?? this.resumeFrom,
      subject: subject,
      topic: topic,
      description: description,
      sourceName: sourceName,
      durationMin: durationMin,
      difficulty: difficulty,
      available: available,
      completed: completed ?? this.completed,
    );
  }
}

/// Option inside [MaterialPracticeQuestion].
class MaterialPracticeOption {
  const MaterialPracticeOption({
    required this.key,
    required this.html,
  });

  final String key;
  final String html;

  factory MaterialPracticeOption.fromJson(Map<String, dynamic> json) {
    return MaterialPracticeOption(
      key: json['key']?.toString() ?? '',
      html: json['html']?.toString() ?? '',
    );
  }
}

/// Question inside [MaterialPracticeSet].
class MaterialPracticeQuestion {
  const MaterialPracticeQuestion({
    required this.questionId,
    required this.questionHtml,
    required this.questionType,
    required this.options,
    this.difficulty = 'medium',
    this.sourceExam = '',
    this.sourceYear,
  });

  final String questionId;
  final String questionHtml;
  final String questionType;
  final List<MaterialPracticeOption> options;
  final String difficulty;
  final String sourceExam;
  final int? sourceYear;

  factory MaterialPracticeQuestion.fromJson(Map<String, dynamic> json) {
    final rawOpts = json['options'] as List? ?? const [];
    return MaterialPracticeQuestion(
      questionId: json['question_id']?.toString() ?? '',
      questionHtml: json['question_html']?.toString() ?? '',
      questionType: json['question_type']?.toString() ?? 'MCQ',
      options: rawOpts
          .whereType<Map>()
          .map((e) => MaterialPracticeOption.fromJson(Map<String, dynamic>.from(e)))
          .toList(growable: false),
      difficulty: json['difficulty']?.toString() ?? 'medium',
      sourceExam: json['source_exam']?.toString() ?? '',
      sourceYear: (json['source_year'] as num?)?.toInt(),
    );
  }
}

/// Embedded practice set resolved with a topic's study materials.
class MaterialPracticeSet {
  const MaterialPracticeSet({
    required this.setId,
    required this.title,
    this.description = '',
    this.questionCount = 0,
    this.originalQuestions = const [],
    this.pyqQuestions = const [],
  });

  final String setId;
  final String title;
  final String description;
  final int questionCount;
  final List<MaterialPracticeQuestion> originalQuestions;
  final List<MaterialPracticeQuestion> pyqQuestions;

  List<MaterialPracticeQuestion> get allQuestions =>
      <MaterialPracticeQuestion>[...originalQuestions, ...pyqQuestions];

  factory MaterialPracticeSet.fromJson(Map<String, dynamic> json) {
    final orig = (json['original_questions'] as List? ?? const [])
        .whereType<Map>()
        .map((e) => MaterialPracticeQuestion.fromJson(Map<String, dynamic>.from(e)))
        .toList(growable: false);
    final pyq = (json['pyq_questions'] as List? ?? const [])
        .whereType<Map>()
        .map((e) => MaterialPracticeQuestion.fromJson(Map<String, dynamic>.from(e)))
        .toList(growable: false);
    return MaterialPracticeSet(
      setId: json['set_id']?.toString() ?? '',
      title: json['title']?.toString() ?? 'Topic Practice',
      description: json['description']?.toString() ?? '',
      questionCount: (json['question_count'] as num?)?.toInt() ??
          (orig.length + pyq.length),
      originalQuestions: orig,
      pyqQuestions: pyq,
    );
  }
}

/// Graded result returned by `POST /api/study-materials/practice/{set_id}/submit`.
class MaterialPracticeGrade {
  const MaterialPracticeGrade({
    required this.setId,
    required this.total,
    required this.correct,
    required this.scorePercent,
  });

  final String setId;
  final int total;
  final int correct;
  final double scorePercent;

  factory MaterialPracticeGrade.fromJson(Map<String, dynamic> json) {
    final payload = json['data'] is Map
        ? Map<String, dynamic>.from(json['data'] as Map)
        : json;
    return MaterialPracticeGrade(
      setId: payload['set_id']?.toString() ?? '',
      total: (payload['total'] as num?)?.toInt() ?? 0,
      correct: (payload['correct'] as num?)?.toInt() ?? 0,
      scorePercent: (payload['score_percent'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

/// Resolved bundle of study materials and practice sets for a scheduled topic.
class TopicMaterialBundle {
  const TopicMaterialBundle({
    required this.examType,
    required this.subject,
    required this.topic,
    this.matchedTopics = const [],
    this.materials = const [],
    this.practiceSets = const [],
    this.unavailableCategories = const [],
    this.completedMaterialIds = const {},
    this.completedCount = 0,
    this.totalCount = 0,
    this.percent = 0.0,
    this.resumeMaterialId,
  });

  final String examType;
  final String subject;
  final String topic;
  final List<String> matchedTopics;
  final List<StudyMaterial> materials;
  final List<MaterialPracticeSet> practiceSets;
  final List<String> unavailableCategories;
  final Set<String> completedMaterialIds;
  final int completedCount;
  final int totalCount;
  final double percent;
  final String? resumeMaterialId;

  factory TopicMaterialBundle.fromJson(Map<String, dynamic> raw) {
    final json = raw['data'] is Map
        ? Map<String, dynamic>.from(raw['data'] as Map)
        : raw;

    final progress = json['progress'] is Map
        ? Map<String, dynamic>.from(json['progress'] as Map)
        : const <String, dynamic>{};
    final completedIds = (progress['completed_material_ids'] as List? ?? const [])
        .map((e) => e.toString())
        .toSet();
    final resumeId = json['resume_material_id']?.toString();

    final parsedMaterials = <StudyMaterial>[];
    final rawMaterials = json['materials'];
    if (rawMaterials is Map) {
      for (final entry in rawMaterials.entries) {
        final items = entry.value;
        if (items is List) {
          for (final item in items.whereType<Map>()) {
            final map = Map<String, dynamic>.from(item);
            final id = map['material_id']?.toString() ?? '';
            parsedMaterials.add(
              StudyMaterial.fromJson(
                map,
                resumeFromId: resumeId,
                completed: completedIds.contains(id),
              ),
            );
          }
        }
      }
    } else if (rawMaterials is List) {
      for (final item in rawMaterials.whereType<Map>()) {
        final map = Map<String, dynamic>.from(item);
        final id = map['material_id']?.toString() ?? '';
        parsedMaterials.add(
          StudyMaterial.fromJson(
            map,
            resumeFromId: resumeId,
            completed: completedIds.contains(id),
          ),
        );
      }
    }

    final sets = (json['practice_sets'] as List? ?? const [])
        .whereType<Map>()
        .map((e) => MaterialPracticeSet.fromJson(Map<String, dynamic>.from(e)))
        .toList(growable: false);

    return TopicMaterialBundle(
      examType: json['exam_type']?.toString() ?? '',
      subject: json['subject']?.toString() ?? '',
      topic: json['topic']?.toString() ?? '',
      matchedTopics: (json['matched_topics'] as List? ?? const [])
          .map((e) => e.toString())
          .toList(growable: false),
      materials: parsedMaterials,
      practiceSets: sets,
      unavailableCategories: (json['unavailable_categories'] as List? ?? const [])
          .map((e) => e.toString())
          .toList(growable: false),
      completedMaterialIds: completedIds,
      completedCount: (progress['completed_count'] as num?)?.toInt() ?? completedIds.length,
      totalCount: (progress['total_count'] as num?)?.toInt() ?? parsedMaterials.length,
      percent: (progress['percent'] as num?)?.toDouble() ?? 0.0,
      resumeMaterialId: resumeId,
    );
  }
}

/// Spaced-repetition due revision item (`GET /api/student/revision/due`).
class DueRevisionItem {
  const DueRevisionItem({
    required this.topicId,
    required this.topicName,
    required this.subject,
    required this.lastStudied,
    required this.dueDate,
    required this.priority,
    required this.estimatedTimeHours,
  });

  final String topicId;
  final String topicName;
  final String subject;
  final String lastStudied;
  final String dueDate;
  final String priority;
  final double estimatedTimeHours;

  factory DueRevisionItem.fromJson(Map<String, dynamic> json) {
    return DueRevisionItem(
      topicId: json['topic_id']?.toString() ?? '',
      topicName: json['topic_name']?.toString() ?? json['title']?.toString() ?? '',
      subject: json['subject']?.toString() ?? '',
      lastStudied: json['last_studied']?.toString() ?? '',
      dueDate: json['due_date']?.toString() ?? '',
      priority: json['priority']?.toString() ?? 'medium',
      estimatedTimeHours: (json['estimated_time'] as num?)?.toDouble() ?? 1.0,
    );
  }
}

/// Generation polling status payload supporting both sync and async schedule flows.
class ScheduleGenerationStatus {
  const ScheduleGenerationStatus({
    required this.status,
    this.schedule,
    this.stepLabel,
    this.errorMessage,
  });

  final String status;
  final Schedule? schedule;
  final String? stepLabel;
  final String? errorMessage;

  bool get isComplete =>
      status == 'completed' || status == 'ready' || schedule != null;
  bool get isFailed => status == 'failed';
  bool get isPending => !isComplete && !isFailed;

  factory ScheduleGenerationStatus.fromJson(Map<String, dynamic> json) {
    if (json.containsKey('schedule_id') && json.containsKey('days')) {
      final sched = Schedule.fromJson(json);
      return ScheduleGenerationStatus(status: 'completed', schedule: sched);
    }
    final rawSched = json['schedule'];
    final sched = rawSched is Map
        ? Schedule.fromJson(Map<String, dynamic>.from(rawSched))
        : null;
    return ScheduleGenerationStatus(
      status: json['status']?.toString().toLowerCase() ?? (sched != null ? 'completed' : 'pending'),
      schedule: sched,
      stepLabel: json['step']?.toString() ?? json['step_label']?.toString(),
      errorMessage: json['error']?.toString() ?? json['detail']?.toString(),
    );
  }
}
