import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/design_system/components/empty_state.dart';
import '../../../../core/design_system/components/error_state.dart';
import '../../../../core/design_system/components/glass_card.dart';
import '../../../../core/design_system/components/skeleton_loader.dart';
import '../../../../core/design_system/components/status_pill.dart';
import '../../../../core/design_system/glass_background.dart';
import '../../../../core/design_system/tokens/colors.dart';
import '../../../../core/design_system/tokens/spacing.dart';
import '../../../../core/design_system/tokens/typography.dart';
import '../../../../core/session/session_providers.dart';
import '../../../../router/routes.dart';
import '../../data/dto/analytics_dtos.dart';
import '../providers/analytics_providers.dart';
import '../widgets/analytics_report_viewer.dart';

/// Child Results screen presenting either a detailed report or history list (§6.2 & §6.3).
class ChildResultsPage extends ConsumerWidget {
  const ChildResultsPage({
    super.key,
    this.analyticsId,
  });

  final String? analyticsId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final effectiveId = analyticsId ?? '';

    return Scaffold(
      appBar: AppBar(
        title: Text(effectiveId.isNotEmpty ? 'Test Report' : 'My Results'),
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go(AppRoutes.childDashboard);
            }
          },
        ),
      ),
      body: GlassBackground(
        child: SafeArea(
          child: effectiveId.isNotEmpty
              ? _ReportDetailSection(analyticsId: effectiveId)
              : const _StudentHistorySection(),
        ),
      ),
    );
  }
}

/// Detail view for a specific report by [analyticsId].
class _ReportDetailSection extends ConsumerWidget {
  const _ReportDetailSection({required this.analyticsId});

  final String analyticsId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reportAsync = ref.watch(analyticsReportProvider(analyticsId));

    return reportAsync.when(
      loading: () => const Padding(
        padding: EdgeInsets.all(EklavyaSpacing.space4),
        child: Column(
          children: [
            SkeletonLoader(height: 200, borderRadius: 16),
            SizedBox(height: EklavyaSpacing.space4),
            SkeletonLoader(height: 120, borderRadius: 16),
            SizedBox(height: EklavyaSpacing.space4),
            SkeletonLoader(height: 120, borderRadius: 16),
          ],
        ),
      ),
      error: (err, stack) => Center(
        child: Padding(
          padding: const EdgeInsets.all(EklavyaSpacing.space6),
          child: ErrorState(
            title: 'Analysis not found',
            message: err.toString().replaceFirst('Exception: ', ''),
            onRetry: () => ref.refresh(analyticsReportProvider(analyticsId)),
          ),
        ),
      ),
      data: (report) => AnalyticsReportViewer(report: report),
    );
  }
}

/// History list view of analytics reports for the current child.
class _StudentHistorySection extends ConsumerWidget {
  const _StudentHistorySection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionManagerProvider);
    final childId = session.currentSession?.actorId ?? '';

    if (childId.isEmpty) {
      return const Center(
        child: EmptyState(
          title: 'Not signed in',
          message: 'Please sign in to view your test results.',
        ),
      );
    }

    final historyAsync = ref.watch(studentAnalyticsHistoryProvider(childId));

    return historyAsync.when(
      loading: () => const Padding(
        padding: EdgeInsets.all(EklavyaSpacing.space4),
        child: Column(
          children: [
            SkeletonLoader(height: 80, borderRadius: 12),
            SizedBox(height: EklavyaSpacing.space3),
            SkeletonLoader(height: 80, borderRadius: 12),
            SizedBox(height: EklavyaSpacing.space3),
            SkeletonLoader(height: 80, borderRadius: 12),
          ],
        ),
      ),
      error: (err, stack) => Center(
        child: Padding(
          padding: const EdgeInsets.all(EklavyaSpacing.space6),
          child: ErrorState(
            title: 'Unable to load results',
            message: err.toString().replaceFirst('Exception: ', ''),
            onRetry: () => ref.refresh(studentAnalyticsHistoryProvider(childId)),
          ),
        ),
      ),
      data: (reports) {
        if (reports.isEmpty) {
          return const Center(
            child: EmptyState(
              title: 'No analyses yet',
              message: 'Complete a test to view your AI performance analysis.',
            ),
          );
        }

        return ListView.separated(
          padding: const EdgeInsets.all(EklavyaSpacing.space4),
          itemCount: reports.length,
          separatorBuilder: (context, index) =>
              const SizedBox(height: EklavyaSpacing.space3),
          itemBuilder: (context, index) {
            final report = reports[index];
            return _ReportHistoryCard(
              report: report,
              onTap: () {
                final id = report.analyticsId;
                if (id != null && id.isNotEmpty) {
                  context.push(AppRoutes.childResultsDetailPath(id));
                }
              },
            );
          },
        );
      },
    );
  }
}

class _ReportHistoryCard extends StatelessWidget {
  const _ReportHistoryCard({
    required this.report,
    required this.onTap,
  });

  final AnalyticsReport report;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final overview = report.overview;
    final generatedAt = DateTime.tryParse(report.generatedAt ?? '');
    final dateStr = generatedAt != null
        ? '${generatedAt.toLocal().day}/${generatedAt.toLocal().month}/${generatedAt.toLocal().year}'
        : 'Recent';

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: GlassCard(
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(EklavyaSpacing.space3),
              decoration: BoxDecoration(
                color: EklavyaColors.primary.withAlpha(0x1F),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                Icons.analytics_rounded,
                color: EklavyaColors.primaryVariant,
                size: 28,
              ),
            ),
            const SizedBox(width: EklavyaSpacing.space3),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    overview.examType,
                    style: EklavyaTypography.body.copyWith(
                      fontWeight: FontWeight.bold,
                      color: EklavyaColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Score: ${overview.totalScore}/${overview.maxScore} • $dateStr',
                    style: EklavyaTypography.caption.copyWith(
                      color: EklavyaColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  '${overview.percentage.toStringAsFixed(1)}%',
                  style: EklavyaTypography.h2.copyWith(
                    color: EklavyaColors.primaryVariant,
                    fontSize: 18,
                  ),
                ),
                const SizedBox(height: 2),
                const StatusPill(
                  status: EklavyaStatus.completed,
                  label: 'Analyzed',
                ),
              ],
            ),
            const SizedBox(width: 4),
            const Icon(
              Icons.chevron_right_rounded,
              color: EklavyaColors.textSecondary,
            ),
          ],
        ),
      ),
    );
  }
}
