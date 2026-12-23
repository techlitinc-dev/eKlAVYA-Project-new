import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/design_system/components/empty_state.dart';
import '../../../../core/design_system/components/error_state.dart';
import '../../../../core/design_system/components/glass_button.dart';
import '../../../../core/design_system/components/glass_card.dart';
import '../../../../core/design_system/components/glass_chip.dart';
import '../../../../core/design_system/components/glass_text_field.dart';
import '../../../../core/design_system/components/skeleton_loader.dart';
import '../../../../core/design_system/components/status_pill.dart';
import '../../../../core/design_system/glass_background.dart';
import '../../../../core/design_system/tokens/colors.dart';
import '../../../../core/design_system/tokens/spacing.dart';
import '../../../../core/design_system/tokens/typography.dart';
import '../../data/datasources/tools_remote_data_source.dart';
import '../../data/dtos/tools_dtos.dart';
import '../controllers/tools_controller.dart';
import '../providers/tools_providers.dart';

/// Exam Utilities — OMR Grader, Rank Predictor, College Cutoffs (Phase 16 / J9).
class ExamToolsPage extends ConsumerWidget {
  const ExamToolsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(toolsControllerProvider);
    final controller = ref.read(toolsControllerProvider.notifier);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Exam Utilities'),
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      body: GlassBackground(
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                    horizontal: EklavyaSpacing.space4,
                    vertical: EklavyaSpacing.space2),
                child: SegmentedButton<int>(
                  segments: const [
                    ButtonSegment(
                        value: 0,
                        icon: Icon(Icons.document_scanner_rounded),
                        label: Text('OMR Grader')),
                    ButtonSegment(
                        value: 1,
                        icon: Icon(Icons.trending_up_rounded),
                        label: Text('Rank Predictor')),
                    ButtonSegment(
                        value: 2,
                        icon: Icon(Icons.account_balance_rounded),
                        label: Text('Cutoffs')),
                  ],
                  selected: {state.activeTab},
                  onSelectionChanged: (s) => controller.onTabChanged(s.first),
                ),
              ),
              Expanded(
                child: switch (state.activeTab) {
                  0 => _OmrTab(state: state, controller: controller),
                  1 => _PredictorTab(state: state, controller: controller),
                  _ => _CutoffsTab(state: state, controller: controller),
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Tab 1: OMR Grader ───────────────────────────────────────────────────────

class _OmrTab extends ConsumerWidget {
  const _OmrTab({required this.state, required this.controller});

  final ToolsState state;
  final ToolsController controller;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ListView(
      padding: const EdgeInsets.all(EklavyaSpacing.space4),
      children: [
        GlassCard(
          key: const Key('omr_backend_notice'),
          padding: const EdgeInsets.all(EklavyaSpacing.space3),
          child: Row(
            children: [
              const Icon(
                Icons.info_outline_rounded,
                size: 18,
                color: EklavyaColors.warning,
              ),
              const SizedBox(width: EklavyaSpacing.space2),
              Expanded(
                child: Text(
                  'OMR Scanner backend endpoint pending — live evaluation is unavailable until /api/ai-hub/omr/evaluate is mounted.',
                  style: EklavyaTypography.caption.copyWith(
                    color: EklavyaColors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: EklavyaSpacing.space3),
        Wrap(
          spacing: EklavyaSpacing.space2,
          runSpacing: EklavyaSpacing.space2,
          children: [
            for (final t in kOmrTemplates)
              GlassChip(
                label: t.label,
                isSelected: state.omrTemplate == t.value,
                onSelected: (_) => controller.onOmrTemplateChanged(t.value),
              ),
          ],
        ),
        const SizedBox(height: EklavyaSpacing.space3),
        GlassButton(
          text: state.omrImagePath == null
              ? 'Upload OMR Sheet Photo'
              : 'Change Sheet Photo',
          variant: GlassButtonVariant.secondary,
          icon: Icons.upload_file_rounded,
          onPressed: controller.pickOmrImage,
        ),
        if (state.omrImagePath != null) ...[
          const SizedBox(height: EklavyaSpacing.space2),
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.file(
              File(state.omrImagePath!),
              height: 140,
              fit: BoxFit.cover,
              errorBuilder: (context, error, stack) => Container(
                height: 140,
                color: EklavyaColors.glassSurface,
                alignment: Alignment.center,
                child: Text(
                  'Preview unavailable',
                  style: EklavyaTypography.bodySmall
                      .copyWith(color: EklavyaColors.textSecondary),
                ),
              ),
            ),
          ),
        ],
        const SizedBox(height: EklavyaSpacing.space3),
        GlassTextField(
          label: 'Detected bubbles (Q:Option pairs)',
          hint: '1:A, 2:C, 3:B…',
          onChanged: controller.onOmrDetectedAnswersChanged,
        ),
        const SizedBox(height: EklavyaSpacing.space3),
        GlassButton(
          text: state.isEvaluatingOmr ? 'Grading…' : 'Grade OMR Sheet (+4/−1)',
          variant: GlassButtonVariant.primary,
          fullWidth: true,
          icon: Icons.fact_check_rounded,
          isLoading: state.isEvaluatingOmr,
          onPressed: state.isEvaluatingOmr ? null : controller.evaluateOmr,
        ),
        if (state.omrError != null) ...[
          const SizedBox(height: EklavyaSpacing.space3),
          ErrorState(
            title: 'Grading failed',
            message: state.omrError!,
            onRetry: controller.evaluateOmr,
          ),
        ],
        if (state.omrResult != null) ...[
          const SizedBox(height: EklavyaSpacing.space3),
          GlassCard(
            borderColor: EklavyaColors.warning.withAlpha(0x88),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'OMR Score: ${state.omrResult!.marksCalculated} / ${state.omrResult!.maxMarks}',
                  style: EklavyaTypography.h2.copyWith(
                    color: EklavyaColors.textPrimary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: EklavyaSpacing.space2),
                Text(
                  'Attempted ${state.omrResult!.totalAttempted} / ${state.omrResult!.totalBubblesDetected} bubbles • Correct ${state.omrResult!.correctCount} • Wrong ${state.omrResult!.incorrectCount} • Confidence ${(state.omrResult!.confidenceScore * 100).toStringAsFixed(0)}%',
                  style: EklavyaTypography.bodySmall
                      .copyWith(color: EklavyaColors.textSecondary),
                ),
                const SizedBox(height: EklavyaSpacing.space2),
                GlassButton(
                  text: 'Use These Marks in Rank Predictor →',
                  variant: GlassButtonVariant.secondary,
                  onPressed: controller.useOmrMarksInPredictor,
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

// ─── Tab 2: Rank Predictor ───────────────────────────────────────────────────

class _PredictorTab extends ConsumerWidget {
  const _PredictorTab({required this.state, required this.controller});

  final ToolsState state;
  final ToolsController controller;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = state.prediction;
    return ListView(
      padding: const EdgeInsets.all(EklavyaSpacing.space4),
      children: [
        Wrap(
          spacing: EklavyaSpacing.space2,
          runSpacing: EklavyaSpacing.space2,
          children: [
            for (final e in kPredictorExams)
              GlassChip(
                label: e.label,
                isSelected: state.predictorExam == e.value,
                onSelected: (_) => controller.onPredictorExamChanged(e.value),
              ),
          ],
        ),
        const SizedBox(height: EklavyaSpacing.space3),
        Row(
          children: [
            Expanded(
              child: GlassTextField(
                label: 'Raw marks',
                hint: '245',
                keyboardType: TextInputType.number,
                onChanged: (v) =>
                    controller.onRawMarksChanged(double.tryParse(v) ?? state.rawMarks),
              ),
            ),
            const SizedBox(width: EklavyaSpacing.space2),
            Expanded(
              child: GlassTextField(
                label: 'Max marks',
                hint: '300',
                keyboardType: TextInputType.number,
                onChanged: (v) =>
                    controller.onMaxMarksChanged(double.tryParse(v) ?? state.maxMarks),
              ),
            ),
          ],
        ),
        const SizedBox(height: EklavyaSpacing.space3),
        Wrap(
          spacing: EklavyaSpacing.space2,
          runSpacing: EklavyaSpacing.space2,
          children: [
            for (final c in kPredictorCategories)
              GlassChip(
                label: c,
                isSelected: state.category == c,
                onSelected: (_) => controller.onCategoryChanged(c),
              ),
          ],
        ),
        const SizedBox(height: EklavyaSpacing.space2),
        Wrap(
          spacing: EklavyaSpacing.space2,
          runSpacing: EklavyaSpacing.space2,
          children: [
            for (final d in kShiftDifficulties)
              GlassChip(
                label: d.label,
                isSelected: state.shiftDifficulty == d.value,
                onSelected: (_) => controller.onShiftDifficultyChanged(d.value),
              ),
          ],
        ),
        const SizedBox(height: EklavyaSpacing.space3),
        GlassButton(
          text: state.isPredicting ? 'Predicting…' : 'Predict All-India Rank',
          variant: GlassButtonVariant.primary,
          fullWidth: true,
          icon: Icons.insights_rounded,
          isLoading: state.isPredicting,
          onPressed: state.isPredicting ? null : controller.predict,
        ),
        if (state.predictionError != null) ...[
          const SizedBox(height: EklavyaSpacing.space3),
          ErrorState(
            title: 'Prediction failed',
            message: state.predictionError!,
            onRetry: controller.predict,
          ),
        ],
        if (p != null) ...[
          const SizedBox(height: EklavyaSpacing.space3),
          GlassCard(
            borderColor: EklavyaColors.primaryVariant.withAlpha(0x88),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _metric('Percentile',
                          p.predictedPercentile.toStringAsFixed(2)),
                    ),
                    Expanded(
                      child: _metric('AIR', '#${p.predictedAir}'),
                    ),
                    Expanded(
                      child: _metric(
                          '${p.category} rank', '#${p.categoryRank}'),
                    ),
                  ],
                ),
                const SizedBox(height: EklavyaSpacing.space2),
                Wrap(
                  spacing: EklavyaSpacing.space2,
                  runSpacing: EklavyaSpacing.space1,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    StatusPill(
                      key: const Key('predictor_confidence_badge'),
                      label:
                          'AI Estimate • ${(p.confidenceScore * 100).toStringAsFixed(0)}% confidence',
                      type: StatusPillType.info,
                    ),
                    Text(
                      'AIR band: #${p.airRangeMin} – #${p.airRangeMax}',
                      style: EklavyaTypography.caption
                          .copyWith(color: EklavyaColors.textSecondary),
                    ),
                  ],
                ),
                const SizedBox(height: EklavyaSpacing.space3),
                GlassButton(
                  key: const Key('explore_colleges_btn'),
                  text: 'Explore colleges at this rank',
                  variant: GlassButtonVariant.secondary,
                  fullWidth: true,
                  icon: Icons.account_balance_rounded,
                  onPressed: () => controller.onTabChanged(2),
                ),
              ],
            ),
          ),
          if (p.historicalTrend.isNotEmpty) ...[
            const SizedBox(height: EklavyaSpacing.space3),
            GlassCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '2-Year Historical Trend (same marks)',
                    style: EklavyaTypography.h2.copyWith(
                      color: EklavyaColors.textPrimary,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: EklavyaSpacing.space2),
                  SizedBox(
                    height: 120,
                    child: TrendBarChart(points: p.historicalTrend),
                  ),
                ],
              ),
            ),
          ],
          if (p.eligibleColleges.isNotEmpty) ...[
            const SizedBox(height: EklavyaSpacing.space3),
            Text(
              'Top Eligible Institutes',
              style: EklavyaTypography.h2.copyWith(
                color: EklavyaColors.textPrimary,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: EklavyaSpacing.space2),
            for (final c in p.eligibleColleges)
              Padding(
                padding: const EdgeInsets.only(bottom: EklavyaSpacing.space2),
                child: GlassCard(
                  padding: const EdgeInsets.all(EklavyaSpacing.space3),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              c.institute,
                              style: EklavyaTypography.bodySmall.copyWith(
                                color: EklavyaColors.textPrimary,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Text(
                              c.branch,
                              style: EklavyaTypography.caption
                                  .copyWith(color: EklavyaColors.textSecondary),
                            ),
                          ],
                        ),
                      ),
                      StatusPill(
                        label: 'Closing #${c.closingRank}',
                        type: StatusPillType.success,
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ],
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
}

/// Simple 2-year trend bar chart (task.md 16.5 — CustomPaint, no fl_chart).
class TrendBarChart extends StatelessWidget {
  const TrendBarChart({super.key, required this.points});

  final List<TrendPointDto> points;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _TrendPainter(points),
      size: Size.infinite,
    );
  }
}

class _TrendPainter extends CustomPainter {
  _TrendPainter(this.points);

  final List<TrendPointDto> points;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty) return;
    final maxP = points.map((p) => p.percentile).fold<double>(0, (a, b) => a > b ? a : b);
    final barWidth = size.width / (points.length * 2);
    final paint = Paint()..color = const Color(0xFF38BDF8);
    final textPainter = TextPainter(textDirection: TextDirection.ltr);

    for (var i = 0; i < points.length; i++) {
      final p = points[i];
      final h = maxP > 0 ? (p.percentile / maxP) * (size.height - 30) : 0.0;
      final x = i * 2 * barWidth + barWidth / 2;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, size.height - 14 - h, barWidth, h),
          const Radius.circular(4),
        ),
        paint,
      );
      textPainter.text = TextSpan(
        text: '${p.year}\n${p.percentile.toStringAsFixed(1)}%ile',
        style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 10),
      );
      textPainter.layout();
      textPainter.paint(
        canvas,
        Offset(x + barWidth / 2 - textPainter.width / 2, size.height - 12),
      );
    }
  }

  @override
  bool shouldRepaint(_TrendPainter oldDelegate) => oldDelegate.points != points;
}

// ─── Tab 3: College Cutoffs ──────────────────────────────────────────────────

class _CutoffsTab extends ConsumerStatefulWidget {
  const _CutoffsTab({required this.state, required this.controller});

  final ToolsState state;
  final ToolsController controller;

  @override
  ConsumerState<_CutoffsTab> createState() => _CutoffsTabState();
}

class _CutoffsTabState extends ConsumerState<_CutoffsTab> {
  String _search = '';

  static const _exams = [
    (value: '', label: 'All Institutes'),
    (value: 'jee_advanced', label: 'IITs'),
    (value: 'jee_main', label: 'NITs / IIITs'),
    (value: 'neet', label: 'Medical'),
    (value: 'mht_cet', label: 'MHT-CET'),
  ];

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final controller = widget.controller;
    final query = _search.trim().toLowerCase();
    final filteredColleges = query.isEmpty
        ? state.colleges
        : state.colleges.where((c) {
            if (c.name.toLowerCase().contains(query) ||
                c.city.toLowerCase().contains(query)) {
              return true;
            }
            return c.branches
                .any((b) => b.branchName.toLowerCase().contains(query));
          }).toList();

    return ListView(
      padding: const EdgeInsets.all(EklavyaSpacing.space4),
      children: [
        Wrap(
          spacing: EklavyaSpacing.space2,
          runSpacing: EklavyaSpacing.space2,
          children: [
            for (final e in _exams)
              GlassChip(
                label: e.label,
                isSelected: state.cutoffExam == e.value,
                onSelected: (_) => controller.onCutoffExamChanged(e.value),
              ),
          ],
        ),
        const SizedBox(height: EklavyaSpacing.space2),
        GlassTextField(
          key: const Key('cutoff_search_input'),
          label: 'Search institute or branch',
          hint: 'e.g. IIT Bombay, CSE',
          onChanged: (v) => setState(() => _search = v),
        ),
        const SizedBox(height: EklavyaSpacing.space2),
        const Row(
          children: [
            StatusPill(
              key: Key('cutoff_year_label'),
              label: 'Cutoff Data: 2025 JoSAA / MCC',
              type: StatusPillType.neutral,
            ),
          ],
        ),
        const SizedBox(height: EklavyaSpacing.space2),
        Text(
          state.prediction != null
              ? 'Eligibility computed for your predicted AIR #${state.prediction!.predictedAir} (${state.category})'
              : 'Run the Rank Predictor first to see Eligible / Out-of-Range flags (${state.category}).',
          style: EklavyaTypography.caption
              .copyWith(color: EklavyaColors.textSecondary),
        ),
        const SizedBox(height: EklavyaSpacing.space3),
        if (state.isLoadingCutoffs)
          const Padding(
            padding: EdgeInsets.all(EklavyaSpacing.space4),
            child: SkeletonLoader(height: 96, width: double.infinity),
          )
        else if (state.cutoffsError != null)
          ErrorState(
            title: 'Could not load cutoffs',
            message: state.cutoffsError!,
            onRetry: controller.loadCutoffs,
          )
        else if (filteredColleges.isEmpty)
          const EmptyState(
            title: 'No institutes found',
            message: 'Try another institute filter.',
          )
        else
          for (final c in filteredColleges)
            Padding(
              padding: const EdgeInsets.only(bottom: EklavyaSpacing.space3),
              child: GlassCard(
                padding: const EdgeInsets.all(EklavyaSpacing.space3),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            c.name,
                            style: EklavyaTypography.body.copyWith(
                              color: EklavyaColors.textPrimary,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        StatusPill(
                          label: 'NIRF #${c.nirfRank}',
                          type: StatusPillType.info,
                        ),
                      ],
                    ),
                    Text(
                      '${c.city}, ${c.state}',
                      style: EklavyaTypography.caption
                          .copyWith(color: EklavyaColors.textSecondary),
                    ),
                    const SizedBox(height: EklavyaSpacing.space2),
                    for (final b in c.branches)
                      Padding(
                        padding:
                            const EdgeInsets.only(bottom: EklavyaSpacing.space1),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                '${b.branchName} (${b.seats} seats) — closing #${b.cutoffForCategory}',
                                style: EklavyaTypography.bodySmall.copyWith(
                                  color: EklavyaColors.textPrimary,
                                ),
                              ),
                            ),
                            StatusPill(
                              label: b.isEligible ? 'Eligible' : 'Out of Range',
                              type: b.isEligible
                                  ? StatusPillType.success
                                  : StatusPillType.neutral,
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
      ],
    );
  }
}
