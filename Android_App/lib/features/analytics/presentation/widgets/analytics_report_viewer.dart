import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/design_system/tokens/spacing.dart';
import '../../data/dto/analytics_dtos.dart';
import '../providers/analytics_providers.dart';
import 'ai_insights_card.dart';
import 'overview_card.dart';
import 'priority_topics_list.dart';
import 'subject_analysis_card.dart';
import 'topic_analysis_table.dart';

/// Comprehensive report detail viewer component (§6.2).
/// Used by both Child and Parent results pages.
class AnalyticsReportViewer extends ConsumerWidget {
  const AnalyticsReportViewer({
    super.key,
    required this.report,
    this.isOffline = false,
  });

  final AnalyticsReport report;
  final bool isOffline;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final analyticsId = report.analyticsId ?? '';

    // Fetch optional insights if not already in the report
    final insightsAsync = analyticsId.isNotEmpty && report.aiInsights == null
        ? ref.watch(reportInsightsProvider(analyticsId))
        : null;

    final effectiveInsights = report.aiInsights ?? insightsAsync?.asData?.value;

    // Fetch optional HIGH weak topics
    final weakTopicsAsync = analyticsId.isNotEmpty
        ? ref.watch(reportWeakTopicsProvider(analyticsId))
        : null;

    final weakTopics = weakTopicsAsync?.asData?.value ?? const [];

    final generatedAt = DateTime.tryParse(report.generatedAt ?? '');

    return SingleChildScrollView(
      padding: const EdgeInsets.all(EklavyaSpacing.space4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 1. Overview Card
          OverviewCard(
            overview: report.overview,
            generatedAt: generatedAt,
          ),
          const SizedBox(height: EklavyaSpacing.space4),

          // 2. Subject Analyses
          for (final subject in report.subjectAnalysis) ...[
            SubjectAnalysisCard(subject: subject),
            const SizedBox(height: EklavyaSpacing.space4),
          ],

          // 3. Granular Topic Analysis Table
          if (report.topicAnalysis.isNotEmpty) ...[
            TopicAnalysisTable(topics: report.topicAnalysis),
            const SizedBox(height: EklavyaSpacing.space4),
          ],

          // 4. AI Insights Card
          if (effectiveInsights != null) ...[
            AiInsightsCard(insights: effectiveInsights),
            const SizedBox(height: EklavyaSpacing.space4),
          ],

          // 5. High Priority Focus Areas & Weak Topics
          PriorityTopicsList(
            weakTopics: weakTopics,
            fallbackPriorityTopics: report.priorityTopics,
          ),
        ],
      ),
    );
  }
}
