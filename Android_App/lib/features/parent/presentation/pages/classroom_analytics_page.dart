import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/design_system/components/empty_state.dart';
import '../../../../core/network/api_result.dart';
import '../../../../core/design_system/components/error_state.dart';
import '../../../../core/design_system/components/glass_card.dart';
import '../../../../core/design_system/components/glass_text_field.dart';
import '../../../../core/design_system/components/skeleton_loader.dart';
import '../../../../core/design_system/components/status_pill.dart';
import '../../../../core/design_system/glass_background.dart';
import '../../../../core/design_system/tokens/colors.dart';
import '../../../../core/design_system/tokens/spacing.dart';
import '../../../../core/design_system/tokens/typography.dart';
import '../../data/datasources/parent_assignments_remote_data_source.dart';
import '../providers/parent_assignments_providers.dart';

/// Classroom analytics for a homework assignment (Phase 17 / FR-J8-3).
class ClassroomAnalyticsPage extends ConsumerStatefulWidget {
  const ClassroomAnalyticsPage({super.key, this.initialCode});

  final String? initialCode;

  @override
  ConsumerState<ClassroomAnalyticsPage> createState() =>
      _ClassroomAnalyticsPageState();
}

class _ClassroomAnalyticsPageState
    extends ConsumerState<ClassroomAnalyticsPage> {
  final _codeController = TextEditingController();
  bool _loading = false;
  String? _error;
  ClassroomAnalyticsDto? _analytics;

  @override
  void initState() {
    super.initState();
    if (widget.initialCode != null && widget.initialCode!.isNotEmpty) {
      _codeController.text = widget.initialCode!;
      WidgetsBinding.instance.addPostFrameCallback((_) => _load());
    }
  }

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final code = _codeController.text.trim().toUpperCase();
    if (code.length != 6) {
      setState(() => _error = 'Enter the 6-character join code.');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    final result =
        await ref.read(parentAssignmentsRepositoryProvider).getAnalysis(code);
    if (!mounted) return;
    setState(() => _loading = false);
    switch (result) {
      case ApiSuccess(:final data):
        setState(() => _analytics = data);
      case ApiFailure(:final error):
        setState(() => _error = error.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final a = _analytics;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Classroom Analytics'),
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      body: GlassBackground(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(EklavyaSpacing.space4),
            children: [
              Row(
                children: [
                  Expanded(
                    child: GlassTextField(
                      controller: _codeController,
                      label: 'Join code',
                      hint: 'ABC123',
                      onSubmitted: (_) => _load(),
                    ),
                  ),
                  const SizedBox(width: EklavyaSpacing.space2),
                  StatusPill(
                    label: _loading ? '…' : 'Inspect',
                    type: StatusPillType.info,
                  ),
                ],
              ),
              const SizedBox(height: EklavyaSpacing.space3),
              if (_loading)
                const SkeletonLoader(height: 140, width: double.infinity)
              else if (_error != null)
                ErrorState(
                  title: 'Could not load analytics',
                  message: _error!,
                  onRetry: _load,
                )
              else if (a == null)
                const EmptyState(
                  title: 'No assignment loaded',
                  message: 'Enter a join code to inspect classroom performance.',
                )
              else ...[
                Text(
                  a.title,
                  style: EklavyaTypography.h1.copyWith(
                    color: EklavyaColors.textPrimary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: EklavyaSpacing.space2),
                // Class average bar
                GlassCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Class Average',
                            style: EklavyaTypography.bodySmall.copyWith(
                              color: EklavyaColors.textPrimary,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            '${a.averageScore.toStringAsFixed(1)} • highest ${a.highestScore.toStringAsFixed(0)} • ${a.totalSubmissions} submissions',
                            style: EklavyaTypography.caption
                                .copyWith(color: EklavyaColors.textSecondary),
                          ),
                        ],
                      ),
                      const SizedBox(height: EklavyaSpacing.space2),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: a.highestScore > 0
                              ? (a.averageScore / a.highestScore)
                                  .clamp(0.0, 1.0)
                              : 0,
                          minHeight: 10,
                          backgroundColor: EklavyaColors.glassSurface,
                          valueColor: const AlwaysStoppedAnimation(
                              EklavyaColors.primaryVariant),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: EklavyaSpacing.space3),

                // Leaderboard
                Text(
                  'Leaderboard',
                  style: EklavyaTypography.h2.copyWith(
                    color: EklavyaColors.textPrimary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: EklavyaSpacing.space2),
                if (a.leaderboard.isEmpty)
                  Text(
                    'No submissions yet.',
                    style: EklavyaTypography.bodySmall
                        .copyWith(color: EklavyaColors.textSecondary),
                  )
                else
                  for (final row in a.leaderboard)
                    Padding(
                      padding:
                          const EdgeInsets.only(bottom: EklavyaSpacing.space2),
                      child: GlassCard(
                        padding: const EdgeInsets.all(EklavyaSpacing.space2),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 32,
                              child: Text(
                                '#${row.rank}',
                                style: EklavyaTypography.bodySmall.copyWith(
                                  color: EklavyaColors.textSecondary,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            Expanded(
                              child: Text(
                                row.studentId,
                                style: EklavyaTypography.bodySmall.copyWith(
                                  color: EklavyaColors.textPrimary,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            Text(
                              '${row.score.toStringAsFixed(0)} / ${row.totalMarks} • ${row.timeTakenSeconds}s',
                              style: EklavyaTypography.caption
                                  .copyWith(color: EklavyaColors.textSecondary),
                            ),
                          ],
                        ),
                      ),
                    ),
                const SizedBox(height: EklavyaSpacing.space3),

                // Question error rates
                Text(
                  'Question-Level Error Rates',
                  style: EklavyaTypography.h2.copyWith(
                    color: EklavyaColors.textPrimary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: EklavyaSpacing.space2),
                for (final q in a.questionErrorRates)
                  Padding(
                    padding:
                        const EdgeInsets.only(bottom: EklavyaSpacing.space2),
                    child: GlassCard(
                      padding: const EdgeInsets.all(EklavyaSpacing.space2),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${q.topic.isEmpty ? q.questionId : q.topic} — ${q.incorrectOrSkippedCount} missed',
                              style: EklavyaTypography.bodySmall.copyWith(
                                color: EklavyaColors.textPrimary,
                              ),
                            ),
                          ),
                          StatusPill(
                            label: '${q.errorRatePercentage.toStringAsFixed(0)}% error',
                            type: q.errorRatePercentage >= 50
                                ? StatusPillType.error
                                : q.errorRatePercentage > 0
                                    ? StatusPillType.warning
                                    : StatusPillType.success,
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
