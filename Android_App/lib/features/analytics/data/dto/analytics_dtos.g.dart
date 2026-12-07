// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'analytics_dtos.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

AnalyticsRequest _$AnalyticsRequestFromJson(Map<String, dynamic> json) =>
    AnalyticsRequest(
      testId: json['test_id'] as String,
      studentId: json['student_id'] as String,
      answers: _toMapStringString(json['answers']),
      includeAiInsights: json['include_ai_insights'] as bool? ?? true,
      useCache: json['use_cache'] as bool? ?? true,
    );

Map<String, dynamic> _$AnalyticsRequestToJson(AnalyticsRequest instance) =>
    <String, dynamic>{
      'test_id': instance.testId,
      'student_id': instance.studentId,
      'answers': instance.answers,
      'include_ai_insights': instance.includeAiInsights,
      'use_cache': instance.useCache,
    };

AnalyticsResponse _$AnalyticsResponseFromJson(Map<String, dynamic> json) =>
    AnalyticsResponse(
      analyticsId: json['analytics_id'] as String,
      status: json['status'] as String,
      message: json['message'] as String?,
      report: json['report'] == null
          ? null
          : AnalyticsReport.fromJson(json['report'] as Map<String, dynamic>),
      error: json['error'] as String?,
      progress: _toNullableDouble(json['progress']),
    );

Map<String, dynamic> _$AnalyticsResponseToJson(AnalyticsResponse instance) =>
    <String, dynamic>{
      'analytics_id': instance.analyticsId,
      'status': instance.status,
      'message': instance.message,
      'report': instance.report,
      'error': instance.error,
      'progress': instance.progress,
    };

AnalyticsOverview _$AnalyticsOverviewFromJson(Map<String, dynamic> json) =>
    AnalyticsOverview(
      testId: json['test_id'] as String,
      studentId: json['student_id'] as String,
      examType: json['exam_type'] as String,
      totalScore: _toInt(json['total_score']),
      maxScore: _toInt(json['max_score']),
      percentage: _toDouble(json['percentage']),
      percentile: _toNullableDouble(json['percentile']),
      accuracy: _toDouble(json['accuracy']),
      timeTaken: _toNullableInt(json['time_taken']),
      totalQuestions: _toInt(json['total_questions']),
      attempted: _toInt(json['attempted']),
      correct: _toInt(json['correct']),
      incorrect: _toInt(json['incorrect']),
      unattempted: _toInt(json['unattempted']),
    );

Map<String, dynamic> _$AnalyticsOverviewToJson(AnalyticsOverview instance) =>
    <String, dynamic>{
      'test_id': instance.testId,
      'student_id': instance.studentId,
      'exam_type': instance.examType,
      'total_score': instance.totalScore,
      'max_score': instance.maxScore,
      'percentage': instance.percentage,
      'percentile': instance.percentile,
      'accuracy': instance.accuracy,
      'time_taken': instance.timeTaken,
      'total_questions': instance.totalQuestions,
      'attempted': instance.attempted,
      'correct': instance.correct,
      'incorrect': instance.incorrect,
      'unattempted': instance.unattempted,
    };

SubjectAnalysis _$SubjectAnalysisFromJson(Map<String, dynamic> json) =>
    SubjectAnalysis(
      subject: json['subject'] as String,
      score: _toInt(json['score']),
      maxScore: _toInt(json['max_score']),
      percentage: _toDouble(json['percentage']),
      accuracy: _toDouble(json['accuracy']),
      totalQuestions: _toInt(json['total_questions']),
      attempted: _toInt(json['attempted']),
      correct: _toInt(json['correct']),
      incorrect: _toInt(json['incorrect']),
      strengths: json['strengths'] == null
          ? const []
          : _toStringList(json['strengths']),
      weaknesses: json['weaknesses'] == null
          ? const []
          : _toStringList(json['weaknesses']),
      aiInsights: json['ai_insights'] as String?,
      topTopics: json['top_topics'] == null
          ? const []
          : _toStringList(json['top_topics']),
      weakTopics: json['weak_topics'] == null
          ? const []
          : _toStringList(json['weak_topics']),
    );

Map<String, dynamic> _$SubjectAnalysisToJson(SubjectAnalysis instance) =>
    <String, dynamic>{
      'subject': instance.subject,
      'score': instance.score,
      'max_score': instance.maxScore,
      'percentage': instance.percentage,
      'accuracy': instance.accuracy,
      'total_questions': instance.totalQuestions,
      'attempted': instance.attempted,
      'correct': instance.correct,
      'incorrect': instance.incorrect,
      'strengths': instance.strengths,
      'weaknesses': instance.weaknesses,
      'ai_insights': instance.aiInsights,
      'top_topics': instance.topTopics,
      'weak_topics': instance.weakTopics,
    };

TopicAnalysis _$TopicAnalysisFromJson(Map<String, dynamic> json) =>
    TopicAnalysis(
      topic: json['topic'] as String,
      subject: json['subject'] as String,
      accuracy: _toDouble(json['accuracy']),
      totalQuestions: _toInt(json['total_questions']),
      correct: _toInt(json['correct']),
      incorrect: _toInt(json['incorrect']),
      priority: json['priority'] as String,
      estimatedHours: _toDouble(json['estimated_hours']),
      recommendation: json['recommendation'] as String,
      performanceLevel: json['performance_level'] as String?,
      gapFromBenchmark: _toNullableDouble(json['gap_from_benchmark']),
    );

Map<String, dynamic> _$TopicAnalysisToJson(TopicAnalysis instance) =>
    <String, dynamic>{
      'topic': instance.topic,
      'subject': instance.subject,
      'accuracy': instance.accuracy,
      'total_questions': instance.totalQuestions,
      'correct': instance.correct,
      'incorrect': instance.incorrect,
      'priority': instance.priority,
      'estimated_hours': instance.estimatedHours,
      'recommendation': instance.recommendation,
      'performance_level': instance.performanceLevel,
      'gap_from_benchmark': instance.gapFromBenchmark,
    };

AnalyticsInsights _$AnalyticsInsightsFromJson(Map<String, dynamic> json) =>
    AnalyticsInsights(
      strengths: json['strengths'] == null
          ? const []
          : _toMapList(json['strengths']),
      weaknesses: json['weaknesses'] == null
          ? const []
          : _toMapList(json['weaknesses']),
      learningPatterns: json['learning_patterns'] == null
          ? const []
          : _toStringList(json['learning_patterns']),
      overallAssessment: json['overall_assessment'] as String? ?? '',
      studyStrategy: json['study_strategy'] as String? ?? '',
    );

Map<String, dynamic> _$AnalyticsInsightsToJson(AnalyticsInsights instance) =>
    <String, dynamic>{
      'strengths': instance.strengths,
      'weaknesses': instance.weaknesses,
      'learning_patterns': instance.learningPatterns,
      'overall_assessment': instance.overallAssessment,
      'study_strategy': instance.studyStrategy,
    };

PriorityTopic _$PriorityTopicFromJson(Map<String, dynamic> json) =>
    PriorityTopic(
      topic: json['topic'] as String,
      subject: json['subject'] as String,
      priority: json['priority'] as String,
      reason: json['reason'] as String,
      estimatedHours: _toDouble(json['estimated_hours']),
      currentAccuracy: _toDouble(json['current_accuracy']),
      targetAccuracy: _toDouble(json['target_accuracy']),
      actionItems: json['action_items'] == null
          ? const []
          : _toStringList(json['action_items']),
    );

Map<String, dynamic> _$PriorityTopicToJson(PriorityTopic instance) =>
    <String, dynamic>{
      'topic': instance.topic,
      'subject': instance.subject,
      'priority': instance.priority,
      'reason': instance.reason,
      'estimated_hours': instance.estimatedHours,
      'current_accuracy': instance.currentAccuracy,
      'target_accuracy': instance.targetAccuracy,
      'action_items': instance.actionItems,
    };

VisualizationData _$VisualizationDataFromJson(Map<String, dynamic> json) =>
    VisualizationData(
      accuracyBySubject: json['accuracy_by_subject'] as Map<String, dynamic>?,
      timeSpentBySubject:
          json['time_spent_by_subject'] as Map<String, dynamic>?,
      scoreComparison: json['score_comparison'] as Map<String, dynamic>?,
    );

Map<String, dynamic> _$VisualizationDataToJson(VisualizationData instance) =>
    <String, dynamic>{
      'accuracy_by_subject': instance.accuracyBySubject,
      'time_spent_by_subject': instance.timeSpentBySubject,
      'score_comparison': instance.scoreComparison,
    };

AnalyticsReport _$AnalyticsReportFromJson(Map<String, dynamic> json) =>
    AnalyticsReport(
      analyticsId: json['analytics_id'] as String?,
      overview: AnalyticsOverview.fromJson(
        json['overview'] as Map<String, dynamic>,
      ),
      subjectAnalysis:
          (json['subject_analysis'] as List<dynamic>?)
              ?.map((e) => SubjectAnalysis.fromJson(e as Map<String, dynamic>))
              .toList() ??
          const [],
      topicAnalysis:
          (json['topic_analysis'] as List<dynamic>?)
              ?.map((e) => TopicAnalysis.fromJson(e as Map<String, dynamic>))
              .toList() ??
          const [],
      aiInsights: json['ai_insights'] == null
          ? null
          : AnalyticsInsights.fromJson(
              json['ai_insights'] as Map<String, dynamic>,
            ),
      priorityTopics:
          (json['priority_topics'] as List<dynamic>?)
              ?.map((e) => PriorityTopic.fromJson(e as Map<String, dynamic>))
              .toList() ??
          const [],
      visualizationData: json['visualization_data'] == null
          ? null
          : VisualizationData.fromJson(
              json['visualization_data'] as Map<String, dynamic>,
            ),
      metadata: json['metadata'] as Map<String, dynamic>?,
      generatedAt: json['generated_at'] as String?,
    );

Map<String, dynamic> _$AnalyticsReportToJson(AnalyticsReport instance) =>
    <String, dynamic>{
      'analytics_id': instance.analyticsId,
      'overview': instance.overview,
      'subject_analysis': instance.subjectAnalysis,
      'topic_analysis': instance.topicAnalysis,
      'ai_insights': instance.aiInsights,
      'priority_topics': instance.priorityTopics,
      'visualization_data': instance.visualizationData,
      'metadata': instance.metadata,
      'generated_at': instance.generatedAt,
    };
