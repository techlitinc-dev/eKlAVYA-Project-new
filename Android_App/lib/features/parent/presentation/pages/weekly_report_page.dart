import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import '../../../../core/design_system/components/empty_state.dart';
import '../../../../core/design_system/components/error_state.dart';
import '../../../../core/design_system/components/glass_card.dart';
import '../../../../core/design_system/components/skeleton_loader.dart';
import '../../../../core/design_system/components/status_pill.dart';
import '../../../../core/design_system/glass_background.dart';
import '../../../../core/design_system/tokens/design_tokens.dart';
import '../../../../core/network/api_result.dart';
import '../../data/dto/parent_dtos.dart';
import '../controllers/parent_dashboard_controller.dart';
import '../providers/parent_providers.dart';

/// State for the weekly report screen.
class WeeklyReportState {
  const WeeklyReportState({
    required this.childId,
    this.weekStart,
    this.report,
    this.isLoading = false,
    this.isOffline = false,
    this.errorMessage,
  });

  final String childId;
  final String? weekStart;
  final WeeklyReport? report;
  final bool isLoading;
  final bool isOffline;
  final String? errorMessage;

  WeeklyReportState copyWith({
    String? childId,
    String? Function()? weekStart,
    WeeklyReport? Function()? report,
    bool? isLoading,
    bool? isOffline,
    String? Function()? errorMessage,
  }) {
    return WeeklyReportState(
      childId: childId ?? this.childId,
      weekStart: weekStart != null ? weekStart() : this.weekStart,
      report: report != null ? report() : this.report,
      isLoading: isLoading ?? this.isLoading,
      isOffline: isOffline ?? this.isOffline,
      errorMessage: errorMessage != null ? errorMessage() : this.errorMessage,
    );
  }
}

/// Controller for weekly report.
class WeeklyReportController extends StateNotifier<WeeklyReportState> {
  WeeklyReportController({
    required String childId,
    required dynamic repository,
  })  : _repository = repository,
        super(WeeklyReportState(childId: childId)) {
    loadReport();
  }

  final dynamic _repository;

  Future<void> loadReport({String? weekStart}) async {
    if (state.childId.isEmpty) {
      state = state.copyWith(isLoading: false, errorMessage: () => null);
      return;
    }
    state = state.copyWith(isLoading: true, errorMessage: () => null);

    final targetWeek = weekStart ?? state.weekStart;
    final result = await _repository.getWeeklyReport(state.childId, weekStart: targetWeek);
    if (!mounted) return;

    if (result is ApiSuccess<WeeklyReport>) {
      state = state.copyWith(
        isLoading: false,
        weekStart: () => result.data.weekStart,
        report: () => result.data,
        isOffline: false,
      );
    } else if (result is ApiFailure<WeeklyReport>) {
      state = state.copyWith(
        isLoading: false,
        isOffline: result.error.code == 'NETWORK_UNAVAILABLE',
        errorMessage: () => result.error.message,
      );
    }
  }

  void previousWeek() {
    if (state.report == null) return;
    try {
      final current = DateTime.parse(state.report!.weekStart);
      final prev = current.subtract(const Duration(days: 7));
      final dateStr =
          '${prev.year.toString().padLeft(4, '0')}-${prev.month.toString().padLeft(2, '0')}-${prev.day.toString().padLeft(2, '0')}';
      loadReport(weekStart: dateStr);
    } catch (_) {}
  }

  void nextWeek() {
    if (state.report == null) return;
    try {
      final current = DateTime.parse(state.report!.weekStart);
      final next = current.add(const Duration(days: 7));
      final dateStr =
          '${next.year.toString().padLeft(4, '0')}-${next.month.toString().padLeft(2, '0')}-${next.day.toString().padLeft(2, '0')}';
      loadReport(weekStart: dateStr);
    } catch (_) {}
  }
}

final weeklyReportControllerProvider = StateNotifierProvider.autoDispose
    .family<WeeklyReportController, WeeklyReportState, String>((ref, childId) {
  final repo = ref.watch(parentRepositoryProvider);
  return WeeklyReportController(childId: childId, repository: repo);
});

/// Weekly Report Page specified in Phase 05 text.md §7.7.
class WeeklyReportPage extends ConsumerWidget {
  const WeeklyReportPage({super.key, required this.childId});

  final String childId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final effectiveChildId = childId.isNotEmpty
        ? childId
        : (ref.watch(parentDashboardControllerProvider).childId ?? '');
    if (effectiveChildId.isEmpty) {
      return Scaffold(
        appBar: AppBar(
          title: const Text('Weekly Progress Report'),
          backgroundColor: Colors.transparent,
          elevation: 0,
        ),
        body: const GlassBackground(
          child: SafeArea(
            child: Center(
              child: Padding(
                padding: EdgeInsets.all(DesignTokens.spacing16),
                child: EmptyState(
                  title: 'No Child Profile',
                  message: 'Add a child profile first to view weekly progress reports.',
                ),
              ),
            ),
          ),
        ),
      );
    }

    final state = ref.watch(weeklyReportControllerProvider(effectiveChildId));
    final controller =
        ref.read(weeklyReportControllerProvider(effectiveChildId).notifier);
    final textTheme = Theme.of(context).textTheme;
    final report = state.report;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Weekly Progress Report'),
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      body: GlassBackground(
        child: SafeArea(
          child: RefreshIndicator(
            onRefresh: controller.loadReport,
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(DesignTokens.spacing16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Week Selector Card
                  GlassCard(
                    padding: const EdgeInsets.symmetric(
                      horizontal: DesignTokens.spacing12,
                      vertical: DesignTokens.spacing8,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        IconButton(
                          icon: const Icon(Icons.chevron_left_rounded),
                          tooltip: 'Previous Week',
                          onPressed: controller.previousWeek,
                        ),
                        Column(
                          children: [
                            Text(
                              report != null
                                  ? '${report.weekStart}  to  ${report.weekEnd}'
                                  : 'Current Week',
                              style: textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.bold,
                                color: DesignTokens.textPrimaryDark,
                              ),
                            ),
                            Text(
                              '7-Day Study Window',
                              style: textTheme.bodySmall?.copyWith(
                                color: DesignTokens.textSecondaryDark,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                        IconButton(
                          icon: const Icon(Icons.chevron_right_rounded),
                          tooltip: 'Next Week',
                          onPressed: controller.nextWeek,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: DesignTokens.spacing16),

                  // Offline / Error banner
                  if (state.errorMessage != null) ...[
                    ErrorState(
                      title: 'Report Unavailable',
                      message: state.errorMessage!,
                      onRetry: controller.loadReport,
                    ),
                    const SizedBox(height: DesignTokens.spacing16),
                  ],

                  if (state.isLoading)
                    _buildLoadingSkeleton()
                  else if (report != null) ...[
                    // Metrics Grid
                    Row(
                      children: [
                        Expanded(
                          child: _buildMetricTile(
                            context: context,
                            title: 'Total Hours',
                            value: report.totalHoursStudied != null
                                ? '${report.totalHoursStudied!.toStringAsFixed(1)} hrs'
                                : '0.0 hrs',
                            subtitle: report.previousWeekHours != null
                                ? 'Prev: ${report.previousWeekHours!.toStringAsFixed(1)} hrs'
                                : null,
                            icon: Icons.timer_outlined,
                          ),
                        ),
                        const SizedBox(width: DesignTokens.spacing12),
                        Expanded(
                          child: _buildMetricTile(
                            context: context,
                            title: 'Topics Done',
                            value: '${report.topicsCompleted ?? 0}',
                            subtitle: 'Target progress',
                            icon: Icons.check_circle_outline_rounded,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: DesignTokens.spacing12),
                    Row(
                      children: [
                        Expanded(
                          child: _buildMetricTile(
                            context: context,
                            title: 'Tests Taken',
                            value: '${report.testsTaken ?? 0}',
                            subtitle: 'Diagnostics & Quizzes',
                            icon: Icons.assignment_outlined,
                          ),
                        ),
                        const SizedBox(width: DesignTokens.spacing12),
                        Expanded(
                          child: _buildMetricTile(
                            context: context,
                            title: 'Average Score',
                            value: report.averageTestScore != null
                                ? '${report.averageTestScore!.toStringAsFixed(1)}%'
                                : '--',
                            subtitle: report.attendanceRate != null
                                ? 'Attendance: ${report.attendanceRate!.toStringAsFixed(0)}%'
                                : null,
                            icon: Icons.analytics_outlined,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: DesignTokens.spacing16),

                    // Subject Breakdown Card
                    GlassCard(
                      padding: const EdgeInsets.all(DesignTokens.spacing16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Subject Breakdown',
                            style: textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                              color: DesignTokens.textPrimaryDark,
                            ),
                          ),
                          const SizedBox(height: DesignTokens.spacing12),
                          if (report.subjectBreakdown == null || report.subjectBreakdown!.isEmpty)
                            const EmptyState(
                              title: 'No Breakdown Data',
                              message: 'No subject hours recorded for this week.',
                              icon: Icons.menu_book_rounded,
                            )
                          else
                            ...report.subjectBreakdown!.entries.map((entry) {
                              final subject = entry.key;
                              final details = entry.value;
                              final hours = (details is Map && details['hours'] != null)
                                  ? '${details['hours']} hrs'
                                  : '';
                              final score = (details is Map && details['score'] != null)
                                  ? 'Score: ${details['score']}%'
                                  : '';

                              return Padding(
                                padding: const EdgeInsets.only(bottom: DesignTokens.spacing8),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      subject,
                                      style: textTheme.bodyMedium?.copyWith(
                                        color: DesignTokens.textPrimaryDark,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    Row(
                                      children: [
                                        if (hours.isNotEmpty)
                                          Text(
                                            hours,
                                            style: textTheme.bodySmall?.copyWith(
                                              color: DesignTokens.electricCyan,
                                            ),
                                          ),
                                        if (hours.isNotEmpty && score.isNotEmpty)
                                          const Text('  •  '),
                                        if (score.isNotEmpty)
                                          Text(
                                            score,
                                            style: textTheme.bodySmall?.copyWith(
                                              color: DesignTokens.textSecondaryDark,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ],
                                ),
                              );
                            }),
                        ],
                      ),
                    ),
                    const SizedBox(height: DesignTokens.spacing16),

                    // Achievements Card
                    GlassCard(
                      padding: const EdgeInsets.all(DesignTokens.spacing16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.emoji_events_outlined,
                                  size: 20, color: DesignTokens.electricCyan),
                              const SizedBox(width: DesignTokens.spacing8),
                              Text(
                                'Achievements',
                                style: textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: DesignTokens.textPrimaryDark,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: DesignTokens.spacing12),
                          if (report.achievements.isEmpty)
                            const EmptyState(
                              title: 'No Achievements Yet',
                              message: 'Complete study sessions to earn weekly badges.',
                              icon: Icons.star_border_rounded,
                            )
                          else
                            ...report.achievements.map((achievement) {
                              return Padding(
                                padding: const EdgeInsets.only(bottom: DesignTokens.spacing8),
                                child: Row(
                                  children: [
                                    const StatusPill(
                                      label: 'Earned',
                                      type: StatusPillType.success,
                                    ),
                                    const SizedBox(width: DesignTokens.spacing8),
                                    Expanded(
                                      child: Text(
                                        achievement,
                                        style: textTheme.bodyMedium?.copyWith(
                                          color: DesignTokens.textPrimaryDark,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            }),
                        ],
                      ),
                    ),
                    const SizedBox(height: DesignTokens.spacing16),

                    // Areas of Concern Card
                    GlassCard(
                      padding: const EdgeInsets.all(DesignTokens.spacing16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.info_outline_rounded,
                                  size: 20, color: DesignTokens.warningAmber),
                              const SizedBox(width: DesignTokens.spacing8),
                              Text(
                                'Areas of Concern',
                                style: textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: DesignTokens.textPrimaryDark,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: DesignTokens.spacing12),
                          if (report.areasOfConcern.isEmpty)
                            const EmptyState(
                              title: 'All Good!',
                              message: 'No areas of concern flagged this week.',
                              icon: Icons.verified_rounded,
                            )
                          else
                            ...report.areasOfConcern.map((concern) {
                              return Padding(
                                padding: const EdgeInsets.only(bottom: DesignTokens.spacing8),
                                child: Row(
                                  children: [
                                    const StatusPill(
                                      label: 'Concern',
                                      type: StatusPillType.warning,
                                    ),
                                    const SizedBox(width: DesignTokens.spacing8),
                                    Expanded(
                                      child: Text(
                                        concern,
                                        style: textTheme.bodyMedium?.copyWith(
                                          color: DesignTokens.textPrimaryDark,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            }),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMetricTile({
    required BuildContext context,
    required String title,
    required String value,
    String? subtitle,
    required IconData icon,
  }) {
    final textTheme = Theme.of(context).textTheme;

    return GlassCard(
      padding: const EdgeInsets.all(DesignTokens.spacing16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                title,
                style: textTheme.bodySmall?.copyWith(
                  color: DesignTokens.textSecondaryDark,
                ),
              ),
              Icon(icon, size: 16, color: DesignTokens.electricCyan),
            ],
          ),
          const SizedBox(height: DesignTokens.spacing8),
          Text(
            value,
            style: textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.bold,
              color: DesignTokens.textPrimaryDark,
            ),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: DesignTokens.spacing4),
            Text(
              subtitle,
              style: textTheme.bodySmall?.copyWith(
                color: DesignTokens.textSecondaryDark,
                fontSize: 11,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildLoadingSkeleton() {
    return const Column(
      children: [
        Row(
          children: [
            Expanded(child: SkeletonLoader(width: double.infinity, height: 90)),
            SizedBox(width: DesignTokens.spacing12),
            Expanded(child: SkeletonLoader(width: double.infinity, height: 90)),
          ],
        ),
        SizedBox(height: DesignTokens.spacing12),
        Row(
          children: [
            Expanded(child: SkeletonLoader(width: double.infinity, height: 90)),
            SizedBox(width: DesignTokens.spacing12),
            Expanded(child: SkeletonLoader(width: double.infinity, height: 90)),
          ],
        ),
        SizedBox(height: DesignTokens.spacing16),
        SkeletonLoader(width: double.infinity, height: 120),
        SizedBox(height: DesignTokens.spacing16),
        SkeletonLoader(width: double.infinity, height: 100),
      ],
    );
  }
}
