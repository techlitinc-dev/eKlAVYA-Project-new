import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/design_system/components/error_state.dart';
import '../../../../core/design_system/components/glass_card.dart';
import '../../../../core/design_system/components/glass_progress.dart';
import '../../../../core/design_system/components/latex_renderer.dart';
import '../../../../core/design_system/components/skeleton_loader.dart';
import '../../../../core/design_system/components/status_pill.dart';
import '../../../../core/design_system/glass_background.dart';
import '../../../../core/design_system/tokens/colors.dart';
import '../../../../core/design_system/tokens/spacing.dart';
import '../../../../core/design_system/tokens/typography.dart';
import '../controllers/ctg_controller.dart';
import '../providers/custom_test_providers.dart';

/// Post-test diagnostic report card with topper comparison (task.md 13.7).
///
/// Loads GET `/api/custom-test/analysis/{testId}` on open.
class CustomTestReportCardPage extends ConsumerStatefulWidget {
  const CustomTestReportCardPage({super.key, required this.testId});

  final String testId;

  @override
  ConsumerState<CustomTestReportCardPage> createState() =>
      _CustomTestReportCardPageState();
}

class _CustomTestReportCardPageState
    extends ConsumerState<CustomTestReportCardPage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(ctgControllerProvider.notifier).loadAnalysis(widget.testId);
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(ctgControllerProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Diagnostic Report Card'),
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      body: GlassBackground(
        child: SafeArea(
          child: state.isLoadingAnalysis
              ? const Padding(
                  padding: EdgeInsets.all(EklavyaSpacing.space4),
                  child: Column(
                    children: [
                      SkeletonLoader(height: 120, width: double.infinity),
                      SizedBox(height: EklavyaSpacing.space3),
                      SkeletonLoader(height: 120, width: double.infinity),
                    ],
                  ),
                )
              : state.analysisError != null && state.analysis == null
                  ? ErrorState(
                      title: 'Could not load analysis',
                      message: state.analysisError!,
                      onRetry: () => ref
                          .read(ctgControllerProvider.notifier)
                          .loadAnalysis(widget.testId),
                    )
                  : _ReportBody(state: state),
        ),
      ),
    );
  }
}

class _ReportBody extends ConsumerWidget {
  const _ReportBody({required this.state});

  final CtgState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final a = state.analysis;
    if (a == null) {
      return const EmptyStateFallback();
    }
    final maxBreakdown = a.subjectBreakdown.values
        .map((v) => (v['marks'] ?? 0) + (v['incorrect'] ?? 0) * 0)
        .fold<double>(0, (x, y) => x > y ? x : y);

    return ListView(
      padding: const EdgeInsets.all(EklavyaSpacing.space4),
      children: [
        Text(
          a.testTitle,
          style: EklavyaTypography.h1.copyWith(
            color: EklavyaColors.textPrimary,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: EklavyaSpacing.space3),

        // Headline score card
        GlassCard(
          borderColor: EklavyaColors.primaryVariant.withAlpha(0x66),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: _metric('Score', '${a.studentScore.toStringAsFixed(0)} / ${a.totalMarks}'),
                  ),
                  Expanded(
                    child: _metric('Accuracy', '${a.accuracy.toStringAsFixed(1)}%'),
                  ),
                  Expanded(
                    child: _metric('Percentile', a.percentile.toStringAsFixed(2)),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: EklavyaSpacing.space3),

        // Topper comparison
        GlassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Topper Comparison',
                style: EklavyaTypography.h2.copyWith(
                  color: EklavyaColors.textPrimary,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: EklavyaSpacing.space2),
              _compareRow('You', a.studentScore, a.totalMarks.toDouble(),
                  EklavyaColors.primaryVariant),
              _compareRow('Topper', a.topperScore, a.totalMarks.toDouble(),
                  EklavyaColors.warning),
              _compareRow('Class average', a.averageScore,
                  a.totalMarks.toDouble(), EklavyaColors.success),
            ],
          ),
        ),
        const SizedBox(height: EklavyaSpacing.space3),

        // Subject breakdown
        if (a.subjectBreakdown.isNotEmpty)
          GlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Subject-wise Breakdown',
                  style: EklavyaTypography.h2.copyWith(
                    color: EklavyaColors.textPrimary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: EklavyaSpacing.space2),
                for (final e in a.subjectBreakdown.entries)
                  Padding(
                    padding:
                        const EdgeInsets.only(bottom: EklavyaSpacing.space2),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              e.key,
                              style: EklavyaTypography.bodySmall.copyWith(
                                color: EklavyaColors.textPrimary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              '${(e.value['marks'] ?? 0).toStringAsFixed(0)} marks • ${(e.value['correct'] ?? 0).toInt()}✓ / ${(e.value['incorrect'] ?? 0).toInt()}✗',
                              style: EklavyaTypography.caption.copyWith(
                                color: EklavyaColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                        GlassProgress(
                          value: maxBreakdown > 0
                              ? ((e.value['marks'] ?? 0) / maxBreakdown)
                                  .clamp(0.0, 1.0)
                              : 0,
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        const SizedBox(height: EklavyaSpacing.space3),

        // Weak topics
        GlassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Top Weak Topics',
                style: EklavyaTypography.h2.copyWith(
                  color: EklavyaColors.textPrimary,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: EklavyaSpacing.space2),
              if (a.weakTopics.isEmpty)
                Text(
                  'No weak topics detected — strong attempt!',
                  style: EklavyaTypography.bodySmall
                      .copyWith(color: EklavyaColors.textSecondary),
                )
              else
                Wrap(
                  spacing: EklavyaSpacing.space2,
                  runSpacing: EklavyaSpacing.space2,
                  children: [
                    for (final t in a.weakTopics.take(3))
                      StatusPill(label: t, type: StatusPillType.error),
                  ],
                ),
            ],
          ),
        ),
        const SizedBox(height: EklavyaSpacing.space3),

        // Per-question review
        Text(
          'Question-by-Question Review',
          style: EklavyaTypography.h2.copyWith(
            color: EklavyaColors.textPrimary,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: EklavyaSpacing.space2),
        for (var i = 0; i < a.questionDetails.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: EklavyaSpacing.space2),
            child: GlassCard(
              padding: const EdgeInsets.all(EklavyaSpacing.space3),
              borderColor: a.questionDetails[i].status == 'correct'
                  ? EklavyaColors.success
                  : EklavyaColors.error.withAlpha(0x88),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        'Q${i + 1}',
                        style: EklavyaTypography.bodySmall.copyWith(
                          color: EklavyaColors.primaryVariant,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(width: EklavyaSpacing.space2),
                      StatusPill(
                        label:
                            '${a.questionDetails[i].status.toUpperCase()} • ${a.questionDetails[i].marks} marks',
                        type: a.questionDetails[i].status == 'correct'
                            ? StatusPillType.success
                            : StatusPillType.error,
                      ),
                      const Spacer(),
                      if (a.questionDetails[i].correctOption != null)
                        Text(
                          'Key: ${a.questionDetails[i].correctOption}',
                          style: EklavyaTypography.caption
                              .copyWith(color: EklavyaColors.textSecondary),
                        ),
                    ],
                  ),
                  if (a.questionDetails[i].solutionHtml.isNotEmpty) ...[
                    const SizedBox(height: EklavyaSpacing.space2),
                    LatexRenderer(
                      content: a.questionDetails[i].solutionHtml,
                      style: EklavyaTypography.bodySmall
                          .copyWith(color: EklavyaColors.textSecondary),
                    ),
                  ],
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _metric(String label, String value) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: EklavyaTypography.caption
                .copyWith(color: EklavyaColors.textSecondary),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: EklavyaTypography.h2.copyWith(
              color: EklavyaColors.textPrimary,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      );

  Widget _compareRow(String label, double value, double max, Color color) =>
      Padding(
        padding: const EdgeInsets.only(bottom: EklavyaSpacing.space2),
        child: Row(
          children: [
            SizedBox(
              width: 110,
              child: Text(
                label,
                style: EklavyaTypography.bodySmall
                    .copyWith(color: EklavyaColors.textPrimary),
              ),
            ),
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: max > 0 ? (value / max).clamp(0.0, 1.0) : 0,
                  minHeight: 10,
                  backgroundColor: EklavyaColors.glassSurface,
                  valueColor: AlwaysStoppedAnimation(color),
                ),
              ),
            ),
            const SizedBox(width: EklavyaSpacing.space2),
            Text(
              value.toStringAsFixed(0),
              style: EklavyaTypography.bodySmall
                  .copyWith(color: EklavyaColors.textPrimary),
            ),
          ],
        ),
      );
}

class EmptyStateFallback extends StatelessWidget {
  const EmptyStateFallback({super.key});

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Text('No analysis available for this test yet.'),
    );
  }
}
