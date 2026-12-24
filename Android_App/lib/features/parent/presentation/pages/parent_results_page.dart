import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/design_system/components/empty_state.dart';
import '../../../../core/design_system/components/error_state.dart';
import '../../../../core/design_system/components/glass_card.dart';
import '../../../../core/design_system/components/skeleton_loader.dart';
import '../../../../core/design_system/components/status_pill.dart';
import '../../../../core/design_system/glass_background.dart';
import '../../../../core/design_system/tokens/colors.dart';
import '../../../../core/design_system/tokens/design_tokens.dart';
import '../../../../core/design_system/tokens/shapes.dart';
import '../../../../core/design_system/tokens/spacing.dart';
import '../../../../core/design_system/tokens/typography.dart';
import '../../../../core/network/api_error.dart';
import '../../../../core/network/api_result.dart';
import '../../../../core/session/session_providers.dart';
import '../../../../router/routes.dart';
import '../../../analytics/presentation/providers/analytics_providers.dart';
import '../../../analytics/presentation/widgets/analytics_report_viewer.dart';
import '../../domain/repositories/parent_repository.dart';
import '../providers/parent_providers.dart';

/// State for the parent results entry screen (Task 7.5 / §7.10).
class ParentResultsUiState {
  const ParentResultsUiState({
    required this.childId,
    this.results = const <Map<String, dynamic>>[],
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

/// Controller for parent results loading real analytics per childId.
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
        errorMessage: () => 'Select a child to view test results.',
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
        errorMessage: () =>
            isOffline ? 'No internet connection.' : result.error.message,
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

/// Strictly read-only Parent Results Viewer (Task 7.5):
/// - Supports multi-child switching (switching refetches selected child's history);
/// - Displays history cards with date, type chip, score pill, and status;
/// - Reuses [AnalyticsReportViewer] for detail inspection with zero mutation/retake actions;
/// - Displays a "Discuss with `<child>`" coaching card instead of practice/edit actions.
class ParentResultsPage extends ConsumerStatefulWidget {
  const ParentResultsPage({
    super.key,
    required this.childId,
    this.analyticsId,
  });

  final String childId;
  final String? analyticsId;

  @override
  ConsumerState<ParentResultsPage> createState() => _ParentResultsPageState();
}

class _ParentResultsPageState extends ConsumerState<ParentResultsPage> {
  late String _selectedChildId;
  List<Map<String, dynamic>> _children = const <Map<String, dynamic>>[];

  @override
  void initState() {
    super.initState();
    _selectedChildId = widget.childId;
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadChildren());
  }

  @override
  void didUpdateWidget(covariant ParentResultsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.childId != widget.childId && widget.childId.isNotEmpty) {
      _selectedChildId = widget.childId;
    }
  }

  Future<void> _loadChildren() async {
    if (!mounted) return;
    final parentId = _resolveParentId();
    if (parentId.isEmpty) return;

    final result = await ref.read(parentRepositoryProvider).getChildren(parentId);
    if (!mounted) return;
    if (result is ApiSuccess<List<Map<String, dynamic>>> &&
        result.data.isNotEmpty) {
      setState(() {
        _children = result.data;
        final validIds = _children
            .map((c) => (c['child_id'] ?? c['student_id'] ?? '').toString())
            .where((id) => id.isNotEmpty)
            .toList(growable: false);
        if (_selectedChildId.isEmpty && validIds.isNotEmpty) {
          _selectedChildId = validIds.first;
        }
      });
    }
  }

  String _resolveParentId() {
    try {
      return ref.read(sessionManagerProvider).currentSession?.actorId ?? '';
    } catch (_) {
      return '';
    }
  }

  String? _selectedChildName() {
    if (_children.isEmpty) return null;
    for (final c in _children) {
      final id = (c['child_id'] ?? c['student_id'] ?? '').toString();
      if (id == _selectedChildId) {
        final name = c['name']?.toString().trim();
        if (name != null && name.isNotEmpty) return name;
      }
    }
    return null;
  }

  void _selectChild(String nextChildId) {
    if (nextChildId == _selectedChildId) return;
    setState(() => _selectedChildId = nextChildId);
  }

  @override
  Widget build(BuildContext context) {
    final effectiveAnalyticsId = widget.analyticsId ?? '';

    return Scaffold(
      appBar: AppBar(
        title: const Text('Test & Diagnostic Results'),
        backgroundColor: Colors.transparent,
        elevation: 0,
        actions: [
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: StatusPill(
              status: EklavyaStatus.info,
              label: 'Read-Only',
            ),
          ),
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Refresh',
            onPressed: () {
              if (effectiveAnalyticsId.isNotEmpty) {
                ref.invalidate(analyticsReportProvider(effectiveAnalyticsId));
              } else if (_selectedChildId.isNotEmpty) {
                ref
                    .read(parentResultsControllerProvider(_selectedChildId)
                        .notifier)
                    .loadResults();
              }
            },
          ),
        ],
      ),
      body: GlassBackground(
        child: SafeArea(
          child: effectiveAnalyticsId.isNotEmpty
              ? _ParentReportDetailView(
                  analyticsId: effectiveAnalyticsId,
                  childName: _selectedChildName(),
                )
              : _ParentHistoryListView(
                  childId: _selectedChildId,
                  children: _children,
                  onSelectChild: _selectChild,
                ),
        ),
      ),
    );
  }
}

class _ParentReportDetailView extends ConsumerWidget {
  const _ParentReportDetailView({
    required this.analyticsId,
    this.childName,
  });

  final String analyticsId;
  final String? childName;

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
                    'This report could not be found or has expired. Ask your child to regenerate analytics from their test page.',
                actionLabel: 'Back to Results',
                onAction: () => context.pop(),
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
        final discussTarget =
            (childName != null && childName!.isNotEmpty) ? childName! : 'your child';
        return AnalyticsReportViewer(
          report: report,
          onRefresh: () async {
            ref.invalidate(analyticsReportProvider(analyticsId));
            await ref.read(analyticsReportProvider(analyticsId).future);
          },
          footerWidget: _DiscussWithChildCard(childName: discussTarget),
        );
      },
    );
  }
}

class _DiscussWithChildCard extends StatelessWidget {
  const _DiscussWithChildCard({required this.childName});

  final String childName;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      key: const Key('parent_discuss_with_child_card'),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.forum_outlined,
            color: EklavyaColors.primaryStrong,
          ),
          const SizedBox(width: EklavyaSpacing.space3),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Discuss with $childName',
                  style: EklavyaTypography.h2.copyWith(
                    color: EklavyaColors.textPrimary,
                    fontSize: 16,
                  ),
                ),
                const SizedBox(height: EklavyaSpacing.space1),
                Text(
                  'Review priority focus areas together in an encouraging, low-pressure conversation. Pick 1-2 weak topics to revisit together this week.',
                  style: EklavyaTypography.body.copyWith(
                    color: EklavyaColors.textSecondary,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ParentHistoryListView extends ConsumerWidget {
  const _ParentHistoryListView({
    required this.childId,
    required this.children,
    required this.onSelectChild,
  });

  final String childId;
  final List<Map<String, dynamic>> children;
  final ValueChanged<String> onSelectChild;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(parentResultsControllerProvider(childId));
    final controller =
        ref.read(parentResultsControllerProvider(childId).notifier);

    return RefreshIndicator(
      onRefresh: controller.loadResults,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(DesignTokens.spacing16),
        children: [
          if (children.length > 1) ...[
            _ChildSelectorBar(
              children: children,
              selectedChildId: childId,
              onSelectChild: onSelectChild,
            ),
            const SizedBox(height: DesignTokens.spacing16),
          ],
          if (state.isOffline) ...[
            _OfflineResultsBanner(onRetry: controller.loadResults),
            const SizedBox(height: DesignTokens.spacing16),
          ],
          if (state.isLoading && state.results.isEmpty) ...[
            const SkeletonLoader(height: 120, borderRadius: 16),
            const SizedBox(height: DesignTokens.spacing16),
            const SkeletonLoader(height: 120, borderRadius: 16),
          ] else if (state.errorMessage != null && state.results.isEmpty) ...[
            ErrorState(
              title: state.isOffline ? 'Offline' : 'Unable to load results',
              message: state.errorMessage!,
              onRetry: controller.loadResults,
            ),
          ] else if (state.results.isEmpty) ...[
            const SizedBox(height: DesignTokens.spacing48),
            const EmptyState(
              title: 'No diagnostic test results yet',
              description:
                  'Results will appear here once your child completes diagnostic tests.',
            ),
          ] else ...[
            Padding(
              padding: const EdgeInsets.only(bottom: DesignTokens.spacing12),
              child: Text(
                'Diagnostic Summaries',
                style: EklavyaTypography.h2.copyWith(
                  color: EklavyaColors.textPrimary,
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

class _ChildSelectorBar extends StatelessWidget {
  const _ChildSelectorBar({
    required this.children,
    required this.selectedChildId,
    required this.onSelectChild,
  });

  final List<Map<String, dynamic>> children;
  final String selectedChildId;
  final ValueChanged<String> onSelectChild;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      key: const Key('parent_child_selector'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Viewing Student',
            style: EklavyaTypography.caption.copyWith(
              color: EklavyaColors.textSecondary,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: EklavyaSpacing.space2),
          Wrap(
            spacing: EklavyaSpacing.space2,
            runSpacing: EklavyaSpacing.space2,
            children: [
              for (final child in children)
                Builder(
                  builder: (context) {
                    final id =
                        (child['child_id'] ?? child['student_id'] ?? '')
                            .toString();
                    final name = child['name']?.toString() ?? id;
                    final isSelected = id == selectedChildId;
                    return ChoiceChip(
                      key: ValueKey<String>('child_chip_$id'),
                      label: Text(name),
                      selected: isSelected,
                      selectedColor: EklavyaColors.primary.withAlpha(0x38),
                      onSelected: (_) {
                        if (id.isNotEmpty) {
                          onSelectChild(id);
                        }
                      },
                    );
                  },
                ),
            ],
          ),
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
          const Icon(Icons.wifi_off_rounded, color: EklavyaColors.warning),
          const SizedBox(width: DesignTokens.spacing12),
          Expanded(
            child: Text(
              'You are offline. Showing last cached results.',
              style: EklavyaTypography.body.copyWith(
                color: EklavyaColors.textPrimary,
                fontSize: 13,
              ),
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
    final overviewRaw = analytics['overview'];
    final overview = overviewRaw is Map
        ? Map<String, dynamic>.from(overviewRaw)
        : const <String, dynamic>{};

    final title = analytics['title']?.toString() ??
        analytics['test_name']?.toString() ??
        analytics['exam_type']?.toString() ??
        overview['exam_type']?.toString() ??
        'Diagnostic Test';
    final rawType = analytics['type']?.toString().toLowerCase() ?? '';
    final typeLabel = rawType == 'custom' ? 'Custom' : 'Diagnostic';

    final subject = analytics['subject']?.toString();
    final totalScore = analytics['total_score'] ?? overview['total_score'];
    final maxScore = analytics['max_score'] ?? overview['max_score'];
    final pct = analytics['percentage'] ?? overview['percentage'];
    final String? score;
    if (analytics['score'] != null) {
      score = analytics['score'].toString();
    } else if (totalScore != null && maxScore != null && pct != null) {
      final pctNum = pct is num ? pct.toDouble() : double.tryParse('$pct');
      score = pctNum != null
          ? '$totalScore / $maxScore (${pctNum.toStringAsFixed(1)}%)'
          : '$totalScore / $maxScore';
    } else if (pct != null) {
      final pctNum = pct is num ? pct.toDouble() : double.tryParse('$pct');
      score = pctNum != null ? '${pctNum.toStringAsFixed(1)}%' : '$pct%';
    } else if (totalScore != null) {
      score = totalScore.toString();
    } else {
      score = null;
    }
    final date = analytics['created_at']?.toString() ??
        analytics['generated_at']?.toString() ??
        analytics['date']?.toString() ??
        analytics['completed_at']?.toString() ??
        overview['completed_at']?.toString();
    final statusLabel =
        analytics['status']?.toString().trim().isNotEmpty == true
            ? analytics['status'].toString()
            : 'Completed';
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
                    style: EklavyaTypography.h2.copyWith(
                      color: EklavyaColors.textPrimary,
                      fontSize: 16,
                    ),
                  ),
                ),
                const SizedBox(width: EklavyaSpacing.space2),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: EklavyaColors.primary.withAlpha(0x24),
                    borderRadius:
                        BorderRadius.circular(EklavyaShapes.radiusChip),
                  ),
                  child: Text(
                    typeLabel,
                    style: EklavyaTypography.caption.copyWith(
                      color: EklavyaColors.primaryStrong,
                      fontWeight: FontWeight.w700,
                      fontSize: 11,
                    ),
                  ),
                ),
                const SizedBox(width: EklavyaSpacing.space2),
                StatusPill(
                  status: EklavyaStatus.completed,
                  label: statusLabel,
                ),
              ],
            ),
            if (subject != null && subject.isNotEmpty) ...[
              const SizedBox(height: DesignTokens.spacing4),
              Text(
                'Subject: $subject',
                style: EklavyaTypography.caption.copyWith(
                  color: EklavyaColors.textSecondary,
                  fontSize: 13,
                ),
              ),
            ],
            const SizedBox(height: DesignTokens.spacing8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                if (score != null)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: EklavyaColors.emeraldBg,
                      borderRadius: BorderRadius.circular(EklavyaShapes.radiusS),
                    ),
                    child: Text(
                      'Score: $score',
                      style: EklavyaTypography.caption.copyWith(
                        color: EklavyaColors.emeraldText,
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                    ),
                  )
                else
                  Text(
                    'Score pending',
                    style: EklavyaTypography.caption.copyWith(
                      color: EklavyaColors.textSecondary,
                    ),
                  ),
                if (date != null)
                  Text(
                    date.length > 10 ? date.substring(0, 10) : date,
                    style: EklavyaTypography.caption.copyWith(
                      color: EklavyaColors.textSecondary,
                      fontSize: 12,
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
