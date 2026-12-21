import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/design_system/components/glass_card.dart';
import '../../../../core/design_system/components/latex_renderer.dart';
import '../../../../core/design_system/tokens/colors.dart';
import '../../../../core/design_system/tokens/shapes.dart';
import '../../../../core/design_system/tokens/spacing.dart';
import '../../../../core/design_system/tokens/typography.dart';
import '../../data/dto/analytics_dtos.dart';
import '../../domain/models/normalized_report.dart';
import '../providers/analytics_providers.dart';
import 'ai_insights_card.dart';
import 'overview_card.dart';
import 'priority_topics_list.dart';
import 'subject_analysis_card.dart';
import 'time_analysis_card.dart';
import 'topic_analysis_table.dart';

/// Reusable report detail viewer shared by Student and Parent results pages.
///
/// Normalized over both diagnostic (`AnalyticsReport`) and custom-test report
/// schemas (headline, overview, subjects, time analysis, topic table, AI
/// insights, priority focus areas, plus dynamic `sections[]` with `bars`,
/// `table`, and `bullets`). Conditionally skips missing/empty sections cleanly
/// (`GAP-043`) and supports pull-to-refresh + `Last updated` parity.
class AnalyticsReportViewer extends ConsumerWidget {
  const AnalyticsReportViewer({
    super.key,
    required this.report,
    this.normalizedReport,
    this.headline,
    this.extraSections = const <NormalizedReportSection>[],
    this.isOffline = false,
    this.onRefresh,
    this.footerWidget,
  });

  final AnalyticsReport report;
  final NormalizedAnalyticsReport? normalizedReport;
  final String? headline;
  final List<NormalizedReportSection> extraSections;
  final bool isOffline;
  final Future<void> Function()? onRefresh;
  final Widget? footerWidget;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final normalized = normalizedReport ??
        NormalizedAnalyticsReport.fromAnalyticsReport(report);
    final effectiveReport = normalized.report;
    final analyticsId = effectiveReport.analyticsId ?? '';

    final insightsAsync =
        analyticsId.isNotEmpty && effectiveReport.aiInsights == null
            ? ref.watch(reportInsightsProvider(analyticsId))
            : null;
    final effectiveInsights =
        effectiveReport.aiInsights ?? insightsAsync?.asData?.value;

    final weakTopicsAsync = analyticsId.isNotEmpty
        ? ref.watch(reportWeakTopicsProvider(analyticsId))
        : null;
    final weakTopics = weakTopicsAsync?.asData?.value ?? const <PriorityTopic>[];

    final weakChipNames = <String>{
      for (final w in weakTopics) w.topic,
      for (final p in effectiveReport.priorityTopics)
        if (p.priority.toUpperCase() == 'HIGH') p.topic,
    }.where((t) => t.trim().isNotEmpty).toList(growable: false);

    final generatedAt = DateTime.tryParse(effectiveReport.generatedAt ?? '');
    final effectiveHeadline = headline ?? normalized.headline;
    final allSections = <NormalizedReportSection>[
      ...normalized.sections,
      ...extraSections,
    ].where((s) => !s.isEmpty).toList(growable: false);

    final scrollContent = SingleChildScrollView(
      physics: onRefresh != null
          ? const AlwaysScrollableScrollPhysics()
          : null,
      padding: const EdgeInsets.all(EklavyaSpacing.space4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (effectiveHeadline != null && effectiveHeadline.isNotEmpty) ...[
            GlassCard(
              key: const Key('analytics_viewer_headline_card'),
              child: Text(
                effectiveHeadline,
                style: EklavyaTypography.h2.copyWith(
                  color: EklavyaColors.textPrimary,
                ),
              ),
            ),
            const SizedBox(height: EklavyaSpacing.space3),
          ],

          if (generatedAt != null)
            Padding(
              padding: const EdgeInsets.only(bottom: EklavyaSpacing.space2),
              child: Text(
                'Last updated: ${generatedAt.toLocal().toString().split('.')[0]}',
                key: const Key('analytics_last_updated_label'),
                textAlign: TextAlign.right,
                style: EklavyaTypography.caption.copyWith(
                  color: EklavyaColors.textSecondary,
                  fontSize: 11,
                ),
              ),
            ),

          // 1. Hero Overview Card
          OverviewCard(
            overview: effectiveReport.overview,
            generatedAt: generatedAt,
            reportTypeLabel: normalized.type.displayLabel,
          ),
          const SizedBox(height: EklavyaSpacing.space4),

          // 2. Subject Breakdown (horizontal lavender bars)
          for (final subject in effectiveReport.subjectAnalysis) ...[
            SubjectAnalysisCard(subject: subject),
            const SizedBox(height: EklavyaSpacing.space4),
          ],

          // 3. Time Analysis
          if (normalized.timeAnalysis.hasAnyMetric) ...[
            TimeAnalysisCard(timeAnalysis: normalized.timeAnalysis),
            const SizedBox(height: EklavyaSpacing.space4),
          ],

          // 4. Granular Topic Table
          if (effectiveReport.topicAnalysis.isNotEmpty) ...[
            TopicAnalysisTable(topics: effectiveReport.topicAnalysis),
            const SizedBox(height: EklavyaSpacing.space4),
          ],

          // 5. AI Insights + LaTeX Formulas + Weak Topics Chips
          if (effectiveInsights != null || weakChipNames.isNotEmpty) ...[
            AiInsightsCard(
              insights: effectiveInsights,
              weakTopicChips: weakChipNames,
            ),
            const SizedBox(height: EklavyaSpacing.space4),
          ],

          // 6. High Priority Focus Areas & Weak Topics
          PriorityTopicsList(
            weakTopics: weakTopics,
            fallbackPriorityTopics: effectiveReport.priorityTopics,
          ),

          // 7. Normalized dynamic sections (`bars`, `table`, `bullets`)
          for (final section in allSections) ...[
            const SizedBox(height: EklavyaSpacing.space4),
            _DynamicSectionCard(section: section),
          ],

          if (footerWidget != null) ...[
            const SizedBox(height: EklavyaSpacing.space4),
            footerWidget!,
          ],
        ],
      ),
    );

    if (onRefresh == null) return scrollContent;

    return RefreshIndicator(
      onRefresh: onRefresh!,
      child: scrollContent,
    );
  }
}

class _DynamicSectionCard extends StatelessWidget {
  const _DynamicSectionCard({required this.section});

  final NormalizedReportSection section;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            section.title,
            style: EklavyaTypography.h2.copyWith(
              color: EklavyaColors.textPrimary,
            ),
          ),
          const SizedBox(height: EklavyaSpacing.space3),
          switch (section.kind) {
            NormalizedSectionKind.bars => _BarsBlock(bars: section.bars),
            NormalizedSectionKind.table => _TableBlock(
                columns: section.columns,
                rows: section.rows,
              ),
            NormalizedSectionKind.bullets => _BulletsBlock(
                bullets: section.bullets,
              ),
          },
        ],
      ),
    );
  }
}

class _BarsBlock extends StatelessWidget {
  const _BarsBlock({required this.bars});

  final List<NormalizedSectionBarItem> bars;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final bar in bars) ...[
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  bar.label,
                  style: EklavyaTypography.body.copyWith(
                    color: EklavyaColors.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Text(
                bar.suffix ?? bar.value.toStringAsFixed(1),
                style: EklavyaTypography.caption.copyWith(
                  color: EklavyaColors.primaryStrong,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(EklavyaShapes.radiusS),
            child: LinearProgressIndicator(
              value: (bar.value / bar.maxValue).clamp(0.0, 1.0),
              minHeight: 8,
              backgroundColor: EklavyaColors.softPink,
              valueColor: const AlwaysStoppedAnimation<Color>(
                EklavyaColors.primaryStrong,
              ),
            ),
          ),
          const SizedBox(height: EklavyaSpacing.space3),
        ],
      ],
    );
  }
}

class _TableBlock extends StatelessWidget {
  const _TableBlock({required this.columns, required this.rows});

  final List<String> columns;
  final List<List<String>> rows;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (columns.isNotEmpty) ...[
          Row(
            children: [
              for (final col in columns)
                Expanded(
                  child: Text(
                    col,
                    style: EklavyaTypography.caption.copyWith(
                      color: EklavyaColors.textSecondary,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
            ],
          ),
          const Divider(color: EklavyaColors.glassBorder),
        ],
        for (final row in rows) ...[
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              children: [
                for (final cell in row)
                  Expanded(
                    child: Text(
                      cell,
                      style: EklavyaTypography.body.copyWith(
                        color: EklavyaColors.textPrimary,
                        fontSize: 13,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _BulletsBlock extends StatelessWidget {
  const _BulletsBlock({required this.bullets});

  final List<String> bullets;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final bullet in bullets)
          Padding(
            padding: const EdgeInsets.only(bottom: EklavyaSpacing.space2),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 6),
                  child: Icon(
                    Icons.circle,
                    size: 6,
                    color: EklavyaColors.primaryStrong,
                  ),
                ),
                const SizedBox(width: EklavyaSpacing.space2),
                Expanded(
                  child: LatexRenderer(
                    content: bullet,
                    style: EklavyaTypography.body.copyWith(
                      color: EklavyaColors.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
