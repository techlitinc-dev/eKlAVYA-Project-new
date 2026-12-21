import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/design_system/components/empty_state.dart';
import '../../../../core/design_system/components/error_state.dart';
import '../../../../core/design_system/components/glass_button.dart';
import '../../../../core/design_system/components/glass_card.dart';
import '../../../../core/design_system/components/skeleton_loader.dart';
import '../../../../core/design_system/components/status_pill.dart';
import '../../../../core/design_system/glass_background.dart';
import '../../../../core/design_system/tokens/colors.dart';
import '../../../../core/design_system/tokens/spacing.dart';
import '../../../../core/design_system/tokens/typography.dart';
import '../../../../core/network/api_error.dart';
import '../../../../core/session/session_providers.dart';
import '../../../../router/routes.dart';
import '../../data/dto/analytics_dtos.dart';
import '../../domain/models/normalized_report.dart';
import '../providers/analytics_providers.dart';
import '../widgets/analytics_report_viewer.dart';

/// Child Results screen presenting either a normalized diagnostic/custom report
/// detail view (Task 7.3) or the student's analytics history list.
class ChildResultsPage extends ConsumerWidget {
  const ChildResultsPage({
    super.key,
    this.analyticsId,
    this.initialReportPayload,
  });

  final String? analyticsId;
  final Map<String, dynamic>? initialReportPayload;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final effectiveId = analyticsId ?? '';
    final hasDetail = effectiveId.isNotEmpty || initialReportPayload != null;

    return Scaffold(
      appBar: AppBar(
        title: Text(hasDetail ? 'Test Report' : 'My Results'),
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
          child: hasDetail
              ? _ReportDetailSection(
                  analyticsId: effectiveId,
                  initialReportPayload: initialReportPayload,
                )
              : const _StudentHistorySection(),
        ),
      ),
    );
  }
}

/// Detail view handling both diagnostic and custom-test payloads plus post-test action loop.
class _ReportDetailSection extends ConsumerWidget {
  const _ReportDetailSection({
    required this.analyticsId,
    this.initialReportPayload,
  });

  final String analyticsId;
  final Map<String, dynamic>? initialReportPayload;

  Widget _buildDetailWithActions(
    BuildContext context,
    NormalizedAnalyticsReport normalized, {
    Future<void> Function()? onRefresh,
  }) {
    final report = normalized.report;
    final weakTopic = _firstWeakTopic(report);

    return AnalyticsReportViewer(
      report: report,
      normalizedReport: normalized,
      onRefresh: onRefresh,
      footerWidget: _PostTestActionsCard(
        report: report,
        weakTopic: weakTopic,
        onViewScheduleImpact: () => context.go(AppRoutes.childSchedule),
        onPracticeWeakTopics: () {
          final uri = weakTopic != null && weakTopic.isNotEmpty
              ? Uri(
                  path: AppRoutes.childPyq,
                  queryParameters: <String, String>{'topic': weakTopic},
                ).toString()
              : AppRoutes.childPyq;
          context.go(uri);
        },
        onShareToParent: () async {
          final id = report.analyticsId ?? analyticsId;
          final deepLink = AppRoutes.parentResultsDetailPath(id);
          final summary = 'eKlAVYA Test Report (${report.overview.examType}): '
              '${report.overview.totalScore}/${report.overview.maxScore} '
              '(${report.overview.percentage.toStringAsFixed(1)}%). '
              'View details: $deepLink';
          await Clipboard.setData(ClipboardData(text: summary));
          if (!context.mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Summary & parent link copied'),
            ),
          );
        },
      ),
    );
  }

  String? _firstWeakTopic(AnalyticsReport report) {
    if (report.priorityTopics.isNotEmpty) {
      return report.priorityTopics.first.topic;
    }
    if (report.topicAnalysis.isNotEmpty) {
      final sorted = List<TopicAnalysis>.from(report.topicAnalysis)
        ..sort((a, b) => a.accuracy.compareTo(b.accuracy));
      return sorted.first.topic;
    }
    return null;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (initialReportPayload != null) {
      final normalized =
          NormalizedAnalyticsReport.fromAnyJson(initialReportPayload!);
      return _buildDetailWithActions(context, normalized);
    }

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
      error: (err, stack) {
        final apiErr = err is ApiError ? err : null;
        final message = apiErr != null
            ? apiErr.message
            : err.toString().replaceFirst('Exception: ', '');
        final isNotFound = (apiErr?.isNotFound ?? false) ||
            apiErr?.code == 'NOT_FOUND' ||
            message.toLowerCase().contains('not found') ||
            message.contains('404');
        if (isNotFound) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(EklavyaSpacing.space6),
              child: EmptyState(
                icon: Icons.find_in_page_outlined,
                title: 'Analysis not found or expired',
                message:
                    'This analytics report may have expired or is still unavailable. You can regenerate it from your test page.',
                actionLabel: 'Go to Tests',
                onAction: () => context.go(AppRoutes.childTestList),
              ),
            ),
          );
        }
        return Center(
          child: Padding(
            padding: const EdgeInsets.all(EklavyaSpacing.space6),
            child: ErrorState(
              title: 'Unable to load analysis',
              message: message,
              onRetry: () => ref.invalidate(analyticsReportProvider(analyticsId)),
            ),
          ),
        );
      },
      data: (report) {
        final normalized = NormalizedAnalyticsReport.fromAnalyticsReport(report);
        return _buildDetailWithActions(
          context,
          normalized,
          onRefresh: () async {
            ref.invalidate(analyticsReportProvider(analyticsId));
            await ref.read(analyticsReportProvider(analyticsId).future);
          },
        );
      },
    );
  }
}

class _PostTestActionsCard extends StatelessWidget {
  const _PostTestActionsCard({
    required this.report,
    required this.weakTopic,
    required this.onViewScheduleImpact,
    required this.onPracticeWeakTopics,
    required this.onShareToParent,
  });

  final AnalyticsReport report;
  final String? weakTopic;
  final VoidCallback onViewScheduleImpact;
  final VoidCallback onPracticeWeakTopics;
  final Future<void> Function() onShareToParent;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      key: const Key('child_results_actions_card'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Next Steps',
            style: EklavyaTypography.h2.copyWith(
              color: EklavyaColors.textPrimary,
            ),
          ),
          const SizedBox(height: EklavyaSpacing.space3),
          GlassButton(
            key: const Key('action_practice_weak_topics'),
            label: weakTopic != null && weakTopic!.isNotEmpty
                ? 'Practice Weak Topics ($weakTopic)'
                : 'Practice weak topics',
            variant: GlassButtonVariant.primary,
            onPressed: onPracticeWeakTopics,
          ),
          const SizedBox(height: EklavyaSpacing.space2),
          GlassButton(
            key: const Key('action_view_schedule_impact'),
            label: 'View schedule impact',
            variant: GlassButtonVariant.secondary,
            onPressed: onViewScheduleImpact,
          ),
          const SizedBox(height: EklavyaSpacing.space2),
          GlassButton(
            key: const Key('action_share_to_parent'),
            label: 'Share to parent',
            variant: GlassButtonVariant.secondary,
            onPressed: () => unawaited(onShareToParent()),
          ),
        ],
      ),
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
      error: (err, stack) {
        final message = err is ApiError
            ? err.message
            : err.toString().replaceFirst('Exception: ', '');
        return Center(
          child: Padding(
            padding: const EdgeInsets.all(EklavyaSpacing.space6),
            child: ErrorState(
              title: 'Unable to load results',
              message: message,
              onRetry: () =>
                  ref.invalidate(studentAnalyticsHistoryProvider(childId)),
            ),
          ),
        );
      },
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
