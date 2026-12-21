import '../../data/dto/analytics_dtos.dart';

/// Discriminated report shape kind supported across diagnostic and custom tests.
enum ReportShapeType {
  diagnostic('Diagnostic'),
  custom('Custom Test');

  const ReportShapeType(this.displayLabel);
  final String displayLabel;

  static ReportShapeType detect(Map<String, dynamic> raw) {
    final declared = raw['type']?.toString().trim().toLowerCase();
    if (declared == 'custom') return ReportShapeType.custom;
    if (declared == 'diagnostic') return ReportShapeType.diagnostic;

    final inner = raw['data'] is Map
        ? Map<String, dynamic>.from(raw['data'] as Map)
        : raw;
    if (inner.containsKey('studentScore') ||
        inner.containsKey('subjectBreakdown') ||
        inner.containsKey('speedMetrics') ||
        inner.containsKey('questionDetails')) {
      return ReportShapeType.custom;
    }
    return ReportShapeType.diagnostic;
  }
}

/// Time metrics normalized across diagnostic and custom test payloads.
class NormalizedTimeAnalysis {
  const NormalizedTimeAnalysis({
    this.totalTimeSeconds,
    this.avgPerQuestionSeconds,
    this.slowestQuestionLabel,
    this.slowestQuestionSeconds,
  });

  final int? totalTimeSeconds;
  final double? avgPerQuestionSeconds;
  final String? slowestQuestionLabel;
  final int? slowestQuestionSeconds;

  bool get hasAnyMetric =>
      totalTimeSeconds != null ||
      avgPerQuestionSeconds != null ||
      slowestQuestionLabel != null;
}

/// Supported normalized content blocks inside [NormalizedReportSection].
enum NormalizedSectionKind { bars, table, bullets }

/// Single horizontal bar entry for [NormalizedSectionKind.bars].
class NormalizedSectionBarItem {
  const NormalizedSectionBarItem({
    required this.label,
    required this.value,
    this.maxValue = 100.0,
    this.suffix,
  });

  final String label;
  final double value;
  final double maxValue;
  final String? suffix;
}

/// Reusable normalized analytics section (`bars`, `table`, or `bullets`) parsed
/// defensively from backend report `sections[]` payloads (`GAP-043`).
class NormalizedReportSection {
  const NormalizedReportSection({
    required this.kind,
    required this.title,
    this.bars = const <NormalizedSectionBarItem>[],
    this.columns = const <String>[],
    this.rows = const <List<String>>[],
    this.bullets = const <String>[],
  });

  final NormalizedSectionKind kind;
  final String title;
  final List<NormalizedSectionBarItem> bars;
  final List<String> columns;
  final List<List<String>> rows;
  final List<String> bullets;

  bool get isEmpty => switch (kind) {
        NormalizedSectionKind.bars => bars.isEmpty,
        NormalizedSectionKind.table => rows.isEmpty,
        NormalizedSectionKind.bullets => bullets.isEmpty,
      };
}

/// Normalized report adapter unifying diagnostic [AnalyticsReport] payloads
/// and custom-test analysis payloads (`/api/custom-test/analysis/{test_id}`).
class NormalizedAnalyticsReport {
  const NormalizedAnalyticsReport({
    required this.type,
    required this.report,
    required this.timeAnalysis,
    this.testTitle,
    this.headline,
    this.sections = const <NormalizedReportSection>[],
  });

  final ReportShapeType type;
  final AnalyticsReport report;
  final NormalizedTimeAnalysis timeAnalysis;
  final String? testTitle;
  final String? headline;
  final List<NormalizedReportSection> sections;

  factory NormalizedAnalyticsReport.fromAnalyticsReport(
    AnalyticsReport report,
  ) {
    final meta = report.metadata ?? const <String, dynamic>{};
    final detectedType = meta['type']?.toString().toLowerCase() == 'custom'
        ? ReportShapeType.custom
        : ReportShapeType.diagnostic;

    final overview = report.overview;
    final totalSec = overview.timeTaken;
    final attempted = overview.attempted > 0 ? overview.attempted : 1;
    final avgSec = totalSec != null ? totalSec / attempted : null;

    String? slowestLabel;
    int? slowestSec;

    final rawSlowest = meta['slowest_question'];
    if (rawSlowest is Map) {
      final qLabel =
          rawSlowest['label']?.toString() ?? rawSlowest['topic']?.toString();
      final qTime = (rawSlowest['time_seconds'] as num?)?.toInt() ??
          (rawSlowest['timeSpentSeconds'] as num?)?.toInt();
      if (qLabel != null && qLabel.isNotEmpty) {
        slowestLabel = qLabel;
        slowestSec = qTime;
      }
    } else if (meta['question_times'] is List) {
      final times = (meta['question_times'] as List).whereType<Map>();
      Map? maxItem;
      var maxTime = -1;
      for (final item in times) {
        final t = (item['time_seconds'] as num?)?.toInt() ??
            (item['timeSpentSeconds'] as num?)?.toInt() ??
            0;
        if (t > maxTime) {
          maxTime = t;
          maxItem = item;
        }
      }
      if (maxItem != null && maxTime > 0) {
        final qNum = maxItem['question_number'] ?? maxItem['questionNumber'];
        final topic = maxItem['topic']?.toString();
        slowestLabel = qNum != null
            ? (topic != null && topic.isNotEmpty ? 'Q$qNum ($topic)' : 'Q$qNum')
            : (topic ?? 'Slowest question');
        slowestSec = maxTime;
      }
    } else if (report.visualizationData?.timeSpentBySubject != null &&
        report.visualizationData!.timeSpentBySubject!.isNotEmpty) {
      String? maxSubj;
      var maxVal = -1;
      report.visualizationData!.timeSpentBySubject!.forEach((subj, val) {
        final secs = (val as num?)?.toInt() ?? 0;
        if (secs > maxVal) {
          maxVal = secs;
          maxSubj = subj;
        }
      });
      if (maxSubj != null && maxVal > 0) {
        slowestLabel = '$maxSubj section (most time spent)';
        slowestSec = maxVal;
      }
    }

    final headline = meta['headline']?.toString().trim();
    final sections = _parseSections(meta['sections']);

    return NormalizedAnalyticsReport(
      type: detectedType,
      report: report,
      testTitle: meta['test_title']?.toString(),
      headline: (headline != null && headline.isNotEmpty) ? headline : null,
      sections: sections,
      timeAnalysis: NormalizedTimeAnalysis(
        totalTimeSeconds: totalSec,
        avgPerQuestionSeconds: avgSec,
        slowestQuestionLabel: slowestLabel,
        slowestQuestionSeconds: slowestSec,
      ),
    );
  }

  /// Parses either a diagnostic or custom-test JSON payload into a normalized model.
  factory NormalizedAnalyticsReport.fromAnyJson(Map<String, dynamic> raw) {
    final shape = ReportShapeType.detect(raw);
    if (shape == ReportShapeType.diagnostic) {
      return NormalizedAnalyticsReport.fromAnalyticsReport(
        AnalyticsReport.fromJson(raw),
      );
    }
    return NormalizedAnalyticsReport.fromCustomJson(raw);
  }

  /// Converts backend `/api/custom-test/analysis/{test_id}` or custom report
  /// JSON payloads (`type: 'custom'`) into the shared normalized structure.
  factory NormalizedAnalyticsReport.fromCustomJson(Map<String, dynamic> raw) {
    final payload = raw['data'] is Map
        ? Map<String, dynamic>.from(raw['data'] as Map)
        : raw;

    final testId = payload['testId']?.toString() ??
        payload['test_id']?.toString() ??
        '';
    final attemptId = payload['attemptId']?.toString() ??
        payload['analytics_id']?.toString() ??
        testId;
    final title =
        payload['testTitle']?.toString() ?? payload['title']?.toString();
    final studentScore = _numToInt(
      payload['studentScore'] ?? payload['score'] ?? payload['total_score'],
    );
    final totalMarks = _numToInt(
      payload['totalMarks'] ?? payload['maxScore'] ?? payload['max_score'],
    );
    final percentage = totalMarks > 0
        ? (studentScore / totalMarks) * 100.0
        : _numToDouble(payload['percentage']);
    final accuracy = _numToDouble(payload['accuracy']);
    final percentile = payload['percentile'] != null
        ? _numToDouble(payload['percentile'])
        : null;

    final questionDetails =
        (payload['questionDetails'] as List?)?.whereType<Map>().toList() ??
            const <Map>[];
    final speedMetrics = payload['speedMetrics'] is Map
        ? Map<String, dynamic>.from(payload['speedMetrics'] as Map)
        : const <String, dynamic>{};

    var correctCount = 0;
    var incorrectCount = 0;
    var attemptedCount = 0;
    var sumQuestionSeconds = 0;
    String? slowestLabel;
    var slowestSec = -1;

    final topicBuckets = <String, _TopicAccumulator>{};
    for (var i = 0; i < questionDetails.length; i++) {
      final q = questionDetails[i];
      final isCorrect = q['isCorrect'] == true;
      final isAttempted =
          q['isAttempted'] == true ||
          q['status'] == 'correct' ||
          q['status'] == 'incorrect' ||
          q['selectedOption'] != null ||
          isCorrect;
      if (isAttempted) {
        attemptedCount++;
        if (isCorrect) {
          correctCount++;
        } else {
          incorrectCount++;
        }
      }

      final qSec = _numToInt(
        q['timeSpentSeconds'] ?? q['time_spent_seconds'],
      );
      sumQuestionSeconds += qSec;
      if (qSec > slowestSec && qSec > 0) {
        slowestSec = qSec;
        final qNum = q['questionNumber'] ?? q['question_number'] ?? (i + 1);
        final qTopic = q['topic']?.toString();
        slowestLabel = (qTopic != null && qTopic.isNotEmpty)
            ? 'Q$qNum ($qTopic)'
            : 'Q$qNum';
      }

      final topicName = q['topic']?.toString() ?? '';
      if (topicName.isNotEmpty) {
        final subj = q['subject']?.toString() ?? 'General';
        final bucket = topicBuckets.putIfAbsent(
          '$subj::$topicName',
          () => _TopicAccumulator(topic: topicName, subject: subj),
        );
        bucket.total++;
        if (isCorrect) {
          bucket.correct++;
        } else if (isAttempted) {
          bucket.incorrect++;
        }
      }
    }

    final totalQuestions =
        questionDetails.isNotEmpty ? questionDetails.length : _numToInt(payload['totalQuestions']);
    final unattemptedCount =
        (totalQuestions - attemptedCount).clamp(0, totalQuestions);

    final rawSubj = payload['subjectBreakdown'];
    final subjects = <SubjectAnalysis>[];
    if (rawSubj is List) {
      for (final item in rawSubj.whereType<Map>()) {
        final sScore = _numToInt(item['score']);
        final sMax = _numToInt(item['maxMarks'] ?? item['max_score']);
        subjects.add(
          SubjectAnalysis(
            subject: item['subject']?.toString() ?? 'Subject',
            score: sScore,
            maxScore: sMax,
            percentage: sMax > 0
                ? (sScore / sMax) * 100.0
                : _numToDouble(item['percentage']),
            accuracy: _numToDouble(item['accuracy']),
            totalQuestions: _numToInt(item['totalQuestions'] ?? item['total_questions']),
            attempted: _numToInt(item['attempted']),
            correct: _numToInt(item['correct']),
            incorrect: _numToInt(item['incorrect']),
          ),
        );
      }
    } else if (rawSubj is Map) {
      rawSubj.forEach((key, val) {
        if (val is Map) {
          final sScore = _numToInt(val['score']);
          final sMax = _numToInt(val['maxMarks'] ?? val['max_score']);
          subjects.add(
            SubjectAnalysis(
              subject: key.toString(),
              score: sScore,
              maxScore: sMax,
              percentage: sMax > 0
                  ? (sScore / sMax) * 100.0
                  : _numToDouble(val['percentage']),
              accuracy: _numToDouble(val['accuracy']),
              totalQuestions: _numToInt(val['totalQuestions'] ?? val['total_questions']),
              attempted: _numToInt(val['attempted']),
              correct: _numToInt(val['correct']),
              incorrect: _numToInt(val['incorrect']),
            ),
          );
        }
      });
    }

    final weakTopicsList =
        (payload['weakTopics'] as List?)?.map((e) => e.toString()).toList() ??
            const <String>[];
    final strongTopicsList =
        (payload['strongTopics'] as List?)?.map((e) => e.toString()).toList() ??
            const <String>[];

    final topicAnalyses = topicBuckets.values.map((b) {
      final acc = b.total > 0 ? (b.correct / b.total) * 100.0 : 0.0;
      final priority = acc < 50 ? 'HIGH' : (acc < 75 ? 'MEDIUM' : 'LOW');
      return TopicAnalysis(
        topic: b.topic,
        subject: b.subject,
        accuracy: acc,
        totalQuestions: b.total,
        correct: b.correct,
        incorrect: b.incorrect,
        priority: priority,
        estimatedHours: acc < 50 ? 4.0 : 2.0,
        recommendation: acc < 50
            ? 'Revise core concepts and practice timed PYQs in ${b.topic}.'
            : '',
      );
    }).toList();

    for (final weak in weakTopicsList) {
      final exists = topicAnalyses.any(
        (t) => t.topic.toLowerCase() == weak.toLowerCase(),
      );
      if (!exists && weak.isNotEmpty) {
        topicAnalyses.add(
          TopicAnalysis(
            topic: weak,
            subject: 'Weak Focus',
            accuracy: 0.0,
            totalQuestions: 1,
            correct: 0,
            incorrect: 1,
            priority: 'HIGH',
            estimatedHours: 3.0,
            recommendation: 'Prioritize targeted practice in $weak.',
          ),
        );
      }
    }

    final avgPerQ = speedMetrics['averageTimePerQuestionSeconds'] != null
        ? _numToDouble(speedMetrics['averageTimePerQuestionSeconds'])
        : (attemptedCount > 0 && sumQuestionSeconds > 0
            ? sumQuestionSeconds / attemptedCount
            : null);

    final totalSec = _numToInt(payload['timeTakenSeconds'] ?? payload['time_taken']) > 0
        ? _numToInt(payload['timeTakenSeconds'] ?? payload['time_taken'])
        : (sumQuestionSeconds > 0
            ? sumQuestionSeconds
            : (avgPerQ != null && attemptedCount > 0
                ? (avgPerQ * attemptedCount).round()
                : null));

    final aiInsightsMap = payload['ai_insights'];
    final insights = aiInsightsMap is Map
        ? AnalyticsInsights.fromJson(Map<String, dynamic>.from(aiInsightsMap))
        : (weakTopicsList.isNotEmpty || strongTopicsList.isNotEmpty)
            ? AnalyticsInsights(
                strengths: strongTopicsList
                    .map((s) => <String, dynamic>{'topic': s})
                    .toList(),
                weaknesses: weakTopicsList
                    .map((w) => <String, dynamic>{'topic': w})
                    .toList(),
                overallAssessment:
                    payload['overallAssessment']?.toString() ?? '',
                studyStrategy: payload['studyStrategy']?.toString() ?? '',
              )
            : null;

    final priorityTopics = weakTopicsList
        .map(
          (w) => PriorityTopic(
            topic: w,
            subject: 'Custom Practice',
            priority: 'HIGH',
            reason: 'Identified from custom test accuracy breakdown',
            estimatedHours: 3.0,
            currentAccuracy: 0.0,
            targetAccuracy: 80.0,
          ),
        )
        .toList();

    final normalizedReport = AnalyticsReport(
      analyticsId: attemptId,
      overview: AnalyticsOverview(
        testId: testId,
        studentId: payload['studentId']?.toString() ??
            payload['student_id']?.toString() ??
            '',
        examType: title ?? 'CUSTOM_TEST',
        totalScore: studentScore,
        maxScore: totalMarks,
        percentage: percentage,
        percentile: percentile,
        accuracy: accuracy,
        timeTaken: totalSec,
        totalQuestions: totalQuestions,
        attempted: attemptedCount,
        correct: correctCount,
        incorrect: incorrectCount,
        unattempted: unattemptedCount,
      ),
      subjectAnalysis: subjects,
      topicAnalysis: topicAnalyses,
      aiInsights: insights,
      priorityTopics: priorityTopics,
      metadata: <String, dynamic>{
        'type': 'custom',
        'test_title': ?title,
      },
      generatedAt: payload['generated_at']?.toString(),
    );

    final customHeadline = payload['headline']?.toString().trim();
    final customSections = _parseSections(payload['sections']);

    return NormalizedAnalyticsReport(
      type: ReportShapeType.custom,
      report: normalizedReport,
      testTitle: title,
      headline: (customHeadline != null && customHeadline.isNotEmpty)
          ? customHeadline
          : null,
      sections: customSections,
      timeAnalysis: NormalizedTimeAnalysis(
        totalTimeSeconds: totalSec,
        avgPerQuestionSeconds: avgPerQ,
        slowestQuestionLabel: slowestLabel,
        slowestQuestionSeconds: slowestSec > 0 ? slowestSec : null,
      ),
    );
  }

  static List<NormalizedReportSection> _parseSections(dynamic rawSections) {
    if (rawSections is! List) return const <NormalizedReportSection>[];
    final parsed = <NormalizedReportSection>[];
    for (final raw in rawSections) {
      if (raw is! Map) continue;
      final kindRaw = (raw['kind'] ?? raw['type'])?.toString().toLowerCase();
      final title = raw['title']?.toString().trim() ?? '';
      if (title.isEmpty) continue;

      if (kindRaw == 'bars') {
        final rawItems = raw['items'] ?? raw['bars'];
        if (rawItems is! List) continue;
        final bars = <NormalizedSectionBarItem>[];
        for (final item in rawItems.whereType<Map>()) {
          final label = item['label']?.toString().trim() ?? '';
          if (label.isEmpty) continue;
          final val = _numToDouble(item['value']);
          final maxVal = item['max'] != null ? _numToDouble(item['max']) : 100.0;
          bars.add(
            NormalizedSectionBarItem(
              label: label,
              value: val,
              maxValue: maxVal > 0 ? maxVal : 100.0,
              suffix: item['suffix']?.toString(),
            ),
          );
        }
        if (bars.isNotEmpty) {
          parsed.add(
            NormalizedReportSection(
              kind: NormalizedSectionKind.bars,
              title: title,
              bars: bars,
            ),
          );
        }
      } else if (kindRaw == 'table') {
        final colsRaw = raw['columns'];
        final rowsRaw = raw['rows'];
        if (rowsRaw is! List) continue;
        final cols = colsRaw is List
            ? colsRaw.map((e) => e.toString()).toList(growable: false)
            : const <String>[];
        final rows = <List<String>>[];
        for (final r in rowsRaw) {
          if (r is List && r.isNotEmpty) {
            rows.add(r.map((e) => e.toString()).toList(growable: false));
          }
        }
        if (rows.isNotEmpty) {
          parsed.add(
            NormalizedReportSection(
              kind: NormalizedSectionKind.table,
              title: title,
              columns: cols,
              rows: rows,
            ),
          );
        }
      } else if (kindRaw == 'bullets') {
        final itemsRaw = raw['items'] ?? raw['bullets'];
        if (itemsRaw is! List) continue;
        final bullets = itemsRaw
            .map((e) => e?.toString().trim() ?? '')
            .where((s) => s.isNotEmpty)
            .toList(growable: false);
        if (bullets.isNotEmpty) {
          parsed.add(
            NormalizedReportSection(
              kind: NormalizedSectionKind.bullets,
              title: title,
              bullets: bullets,
            ),
          );
        }
      }
    }
    return parsed;
  }

  static int _numToInt(dynamic v) =>
      v is int ? v : (v is num ? v.toInt() : int.tryParse('$v') ?? 0);

  static double _numToDouble(dynamic v) =>
      v is double ? v : (v is num ? v.toDouble() : double.tryParse('$v') ?? 0.0);
}

class _TopicAccumulator {
  _TopicAccumulator({required this.topic, required this.subject});
  final String topic;
  final String subject;
  int total = 0;
  int correct = 0;
  int incorrect = 0;
}
