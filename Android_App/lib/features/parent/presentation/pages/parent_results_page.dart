import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/design_system/components/empty_state.dart';
import '../../../../core/design_system/components/error_state.dart';
import '../../../../core/design_system/components/glass_button.dart';
import '../../../../core/design_system/components/glass_card.dart';
import '../../../../core/design_system/components/skeleton_loader.dart';
import '../../../../core/design_system/components/status_pill.dart';
import '../../../../core/design_system/glass_background.dart';
import '../../../../core/design_system/tokens/colors.dart';
import '../../../../core/design_system/tokens/design_tokens.dart';
import '../../../../core/design_system/tokens/spacing.dart';
import '../../../../core/network/api_result.dart';
import '../../../../router/routes.dart';
import '../../../analytics/presentation/providers/analytics_providers.dart';
import '../../../analytics/presentation/widgets/analytics_report_viewer.dart';
import '../../domain/repositories/parent_repository.dart';
import '../providers/parent_providers.dart';

/// State for the parent results entry screen per text.md §7.10.
class ParentResultsUiState {
  const ParentResultsUiState({
    required this.childId,
    this.results = const [],
    this.isLoading = false,
    this.isOffline = false,
    this.errorMessage,
  });

  final String childId;
  final List<Map<String, dynamic>> results;
  final bool isLoading;
  final bool isOffline;
  final String? errorMessage;

  ParentResultsUiState copyWith({
    String? childId,
    List<Map<String, dynamic>>? results,
    bool? isLoading,
    bool? isOffline,
    String? Function()? errorMessage,
  }) {
    return ParentResultsUiState(
      childId: childId ?? this.childId,
      results: results ?? this.results,
      isLoading: isLoading ?? this.isLoading,
      isOffline: isOffline ?? this.isOffline,
      errorMessage: errorMessage != null ? errorMessage() : this.errorMessage,
    );
  }
}

/// Controller for parent results loading real analytics per text.md §7.10.
class ParentResultsController extends StateNotifier<ParentResultsUiState> {
  ParentResultsController({
    required String childId,
    required ParentRepository parentRepo,
  })  : _parentRepo = parentRepo,
        super(ParentResultsUiState(childId: childId)) {
    loadResults();
  }

  final ParentRepository _parentRepo;

  Future<void> loadResults() async {
    state = state.copyWith(isLoading: true, errorMessage: () => null);

    if (state.childId.isEmpty) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: () => 'Child ID not provided.',
      );
      return;
    }

    final result = await _parentRepo.getStudentAnalytics(state.childId);

    if (result is ApiSuccess<List<Map<String, dynamic>>>) {
      state = state.copyWith(
        isLoading: false,
        results: result.data,
        isOffline: false,
      );
    } else if (result is ApiFailure<List<Map<String, dynamic>>>) {
      final isOffline = result.error.code == 'NETWORK_UNAVAILABLE';
      state = state.copyWith(
        isLoading: false,
        isOffline: isOffline,
        errorMessage:
            () => isOffline ? 'No internet connection.' : result.error.message,
      );
    }
  }
}

/// Provider family for ParentResultsController keyed by childId.
final parentResultsControllerProvider = StateNotifierProvider.family<
    ParentResultsController, ParentResultsUiState, String>((ref, childId) {
  final repo = ref.watch(parentRepositoryProvider);
  return ParentResultsController(childId: childId, parentRepo: repo);
});

/// Parent Results entry screen specified in Phase 10 §6.2, §6.3, and Phase 05 text.md §7.10.
///
/// Strictly read-only: Parent role never triggers analysis generation (Step 2 & Step 5).
/// Renders student history list or opens detailed analytics reports via shared widgets.
class ParentResultsPage extends ConsumerWidget {
  const ParentResultsPage({
    super.key,
    required this.childId,
    this.analyticsId,
  });

  final String childId;
  final String? analyticsId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final effectiveAnalyticsId = analyticsId ?? '';

    return Scaffold(
      appBar: AppBar(
        title: const Text('Test & Diagnostic Results'),
        backgroundColor: Colors.transparent,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Refresh',
            onPressed: () {
              if (effectiveAnalyticsId.isNotEmpty) {
                ref.invalidate(analyticsReportProvider(effectiveAnalyticsId));
              } else if (childId.isNotEmpty) {
                ref
                    .read(parentResultsControllerProvider(childId).notifier)
                    .loadResults();
              }
            },
          ),
        ],
      ),
      body: GlassBackground(
        child: SafeArea(
          child: effectiveAnalyticsId.isNotEmpty
              ? _ParentReportDetailView(analyticsId: effectiveAnalyticsId)
              : _ParentHistoryListView(childId: childId),
        ),
      ),
    );
  }
}

class _ParentReportDetailView extends ConsumerWidget {
  const _ParentReportDetailView({required this.analyticsId});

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
      data: (report) => Column(
        children: [
          Expanded(child: AnalyticsReportViewer(report: report)),
          Padding(
            padding: const EdgeInsets.all(EklavyaSpacing.space4),
            child: GlassButton(
              label: 'Generate Personalized Study Plan',
              onPressed: () {
                final studentId = report.overview.studentId;
                context.push(
                  '${AppRoutes.scheduleGeneratePath(studentId)}?analyticsId=${report.analyticsId ?? ''}',
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _ParentHistoryListView extends ConsumerWidget {
  const _ParentHistoryListView({required this.childId});

  final String childId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(parentResultsControllerProvider(childId));
    final controller =
        ref.read(parentResultsControllerProvider(childId).notifier);

    if (state.isLoading && state.results.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(DesignTokens.spacing16),
        child: Column(
          children: [
            SkeletonLoader(height: 120, borderRadius: 16),
            SizedBox(height: DesignTokens.spacing16),
            SkeletonLoader(height: 120, borderRadius: 16),
            SizedBox(height: DesignTokens.spacing16),
            SkeletonLoader(height: 120, borderRadius: 16),
          ],
        ),
      );
    }

    if (state.errorMessage != null && state.results.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(DesignTokens.spacing24),
          child: ErrorState(
            title: state.isOffline ? 'Offline' : 'Unable to load results',
            message: state.errorMessage!,
            onRetry: controller.loadResults,
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: controller.loadResults,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(DesignTokens.spacing16),
        children: [
          if (state.isOffline) ...[
            _OfflineResultsBanner(onRetry: controller.loadResults),
            const SizedBox(height: DesignTokens.spacing16),
          ],
          if (state.results.isEmpty) ...[
            const SizedBox(height: DesignTokens.spacing48),
            const EmptyState(
              title: 'No diagnostic test results yet',
              description:
                  'Results will appear here once your child completes diagnostic tests.',
            ),
          ] else ...[
            const Padding(
              padding: EdgeInsets.only(bottom: DesignTokens.spacing12),
              child: Text(
                'Diagnostic Summaries',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
            ),
            for (final item in state.results) ...[
              _AnalyticsSummaryCard(analytics: item),
              const SizedBox(height: DesignTokens.spacing12),
            ],
          ],
        ],
      ),
    );
  }
}

class _OfflineResultsBanner extends StatelessWidget {
  const _OfflineResultsBanner({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      child: Row(
        children: [
          const Icon(Icons.wifi_off_rounded, color: Colors.amber),
          const SizedBox(width: DesignTokens.spacing12),
          const Expanded(
            child: Text(
              'You are offline. Showing last cached results.',
              style: TextStyle(color: Colors.white, fontSize: 13),
            ),
          ),
          TextButton(
            onPressed: onRetry,
            child: const Text('Retry'),
          ),
        ],
      ),
    );
  }
}

class _AnalyticsSummaryCard extends StatelessWidget {
  const _AnalyticsSummaryCard({required this.analytics});

  final Map<String, dynamic> analytics;

  @override
  Widget build(BuildContext context) {
    final title = analytics['title']?.toString() ??
        analytics['test_name']?.toString() ??
        analytics['exam_type']?.toString() ??
        'Diagnostic Test';

    final subject = analytics['subject']?.toString();
    final score = analytics['score']?.toString() ??
        analytics['percentage']?.toString() ??
        analytics['total_score']?.toString();
    final date = analytics['created_at']?.toString() ??
        analytics['date']?.toString() ??
        analytics['completed_at']?.toString();
    final analyticsId = analytics['analytics_id']?.toString() ??
        analytics['id']?.toString();

    return InkWell(
      onTap: analyticsId != null && analyticsId.isNotEmpty
          ? () => context.push(AppRoutes.parentResultsDetailPath(analyticsId))
          : null,
      borderRadius: BorderRadius.circular(16),
      child: GlassCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                ),
                const StatusPill(
                  status: EklavyaStatus.completed,
                  label: 'Completed',
                ),
              ],
            ),
            if (subject != null && subject.isNotEmpty) ...[
              const SizedBox(height: DesignTokens.spacing4),
              Text(
                'Subject: $subject',
                style: const TextStyle(color: Colors.white70, fontSize: 13),
              ),
            ],
            const SizedBox(height: DesignTokens.spacing8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                if (score != null)
                  Text(
                    'Score: $score',
                    style: const TextStyle(
                      color: EklavyaColors.primary,
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  )
                else
                  const Text(
                    'Score pending',
                    style: TextStyle(color: Colors.white54, fontSize: 13),
                  ),
                if (date != null)
                  Text(
                    date.length > 10 ? date.substring(0, 10) : date,
                    style: const TextStyle(color: Colors.white38, fontSize: 12),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
