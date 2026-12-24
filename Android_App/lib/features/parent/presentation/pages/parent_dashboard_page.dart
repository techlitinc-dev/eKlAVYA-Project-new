import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/design_system/components/empty_state.dart';
import '../../../../core/design_system/components/error_state.dart';
import '../../../../core/design_system/components/glass_button.dart';
import '../../../../core/design_system/components/glass_card.dart';
import '../../../../core/design_system/components/skeleton_loader.dart';
import '../../../../core/design_system/components/status_pill.dart';
import '../../../../core/design_system/glass_background.dart';
import '../../../../core/design_system/tokens/design_tokens.dart';
import '../../../../core/design_system/components/glass_dialog.dart';
import '../../../../core/design_system/components/glass_text_field.dart';
import '../../../../core/design_system/tokens/colors.dart';
import '../../../../core/network/api_result.dart';
import '../../../../core/utils/text_formatter.dart';
import '../../../../router/routes.dart';
import '../controllers/parent_dashboard_controller.dart';

/// Parent Dashboard Page implementing Phase 05 text.md §7.6.
class ParentDashboardPage extends ConsumerWidget {
  const ParentDashboardPage({super.key});

  StatusPillType _statusToType(String? status) {
    if (status == null) return StatusPillType.neutral;
    final s = status.toLowerCase();
    if (s == 'ahead') return StatusPillType.success;
    if (s == 'behind') return StatusPillType.error;
    return StatusPillType.info;
  }

  String _formatStatusLabel(String? status) {
    if (status == null) return 'On Track';
    return EklavyaTextFormatter.formatStatus(status);
  }

  String _resolveAspirantLabel(ParentDashboardUiState state) {
    final activeId = state.childId;
    if (activeId != null) {
      for (final c in state.children) {
        final cid = (c['child_id'] ?? c['student_id'] ?? '').toString();
        if (cid == activeId) {
          final rawExam = (c['target_exam'] ?? c['exam_type'] ?? '').toString().trim();
          if (rawExam.isNotEmpty) {
            final formatted = EklavyaTextFormatter.formatExam(rawExam, fallback: '');
            if (formatted.isNotEmpty) {
              return '$formatted Aspirant';
            }
          }
        }
      }
    }
    return 'JEE / NEET Aspirant';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(parentDashboardControllerProvider);
    final controller = ref.read(parentDashboardControllerProvider.notifier);
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Parent Dashboard'),
        backgroundColor: Colors.transparent,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.assignment_rounded),
            tooltip: 'Homework & Codes',
            onPressed: () => context.push(AppRoutes.parentHomeworkBuilder),
          ),
          IconButton(
            icon: const Icon(Icons.workspace_premium_rounded),
            tooltip: 'Subscription',
            onPressed: () => context.push(AppRoutes.parentSubscription),
          ),
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Refresh',
            onPressed: controller.loadDashboard,
          ),
          IconButton(
            icon: const Icon(Icons.settings_rounded),
            tooltip: 'Settings',
            onPressed: () => context.go(AppRoutes.parentSettings),
          ),
        ],
      ),
      body: GlassBackground(
        child: SafeArea(
          child: RefreshIndicator(
            onRefresh: controller.loadDashboard,
            child: state.loading
                ? _buildLoadingSkeleton()
                : SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.symmetric(
                      horizontal: DesignTokens.spacing16,
                      vertical: DesignTokens.spacing16,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Offline notice banner per text.md §12
                        if (state.isOffline) ...[
                          Container(
                            padding: const EdgeInsets.all(DesignTokens.spacing12),
                            decoration: BoxDecoration(
                              color: DesignTokens.warningAmber.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(DesignTokens.radius12),
                              border: Border.all(
                                color: DesignTokens.warningAmber.withValues(alpha: 0.4),
                              ),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.wifi_off_rounded,
                                  color: DesignTokens.warningAmber,
                                  size: 20,
                                ),
                                const SizedBox(width: DesignTokens.spacing8),
                                Expanded(
                                  child: Text(
                                    "You're offline — showing last loaded data.",
                                    style: textTheme.bodySmall?.copyWith(
                                      color: DesignTokens.warningAmber,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                                TextButton(
                                  onPressed: controller.loadDashboard,
                                  child: const Text('Retry'),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: DesignTokens.spacing16),
                        ],

                        // Error State banner if non-offline error
                        if (state.error != null && !state.isOffline) ...[
                          ErrorState(
                            title: 'Dashboard Error',
                            message: state.error!,
                            onRetry: controller.loadDashboard,
                          ),
                          const SizedBox(height: DesignTokens.spacing16),
                        ],

                        // Multi-Child Switcher & Add Child Bar
                        _buildChildSwitcher(context, ref, state, controller),

                        // Phase 17 (FR-J10-1): Attention Flags — high-priority
                        // action cards from /api/hermes/parent/overview.
                        if (state.childId != null &&
                            state.attentionFlags.isNotEmpty) ...[
                          for (final flag in state.attentionFlags)
                            _AttentionFlagCard(
                              flag: flag,
                              lockedTopic: state.lockedTopics.isNotEmpty
                                  ? state.lockedTopics.first
                                  : null,
                            ),
                          const SizedBox(height: DesignTokens.spacing8),
                        ],

                        // Phase 17 (FR-J10-2): Bilingual Daily Summary.
                        if (state.childId != null)
                          _DailySummaryCard(state: state, controller: controller),

                        // No Child State banner
                        if (state.childId == null && state.children.isEmpty) ...[
                          GlassCard(
                            padding: const EdgeInsets.all(DesignTokens.spacing24),
                            child: Column(
                              children: [
                                const Icon(
                                  Icons.child_care_rounded,
                                  size: 56,
                                  color: DesignTokens.electricCyan,
                                ),
                                const SizedBox(height: DesignTokens.spacing16),
                                Text(
                                  'No Child Profile Linked',
                                  style: textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.bold,
                                    color: DesignTokens.textPrimaryDark,
                                  ),
                                ),
                                const SizedBox(height: DesignTokens.spacing8),
                                Text(
                                  'Set up your child’s academic profile to begin tracking JEE/NEET study progress.',
                                  style: textTheme.bodySmall?.copyWith(
                                    color: DesignTokens.textSecondaryDark,
                                  ),
                                  textAlign: TextAlign.center,
                                ),
                                const SizedBox(height: DesignTokens.spacing20),
                                GlassButton(
                                  text: 'Add / Link Child Profile',
                                  variant: GlassButtonVariant.primary,
                                  icon: Icons.add_rounded,
                                  onPressed: () {
                                    _showAddChildDialog(context, ref);
                                  },
                                ),
                              ],
                            ),
                          ),
                        ] else ...[
                          // Card 1: Header / Schedule Status Card
                          GlassCard(
                            padding: const EdgeInsets.all(DesignTokens.spacing20),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            state.childName ?? 'Student',
                                            style: textTheme.titleLarge?.copyWith(
                                              fontWeight: FontWeight.bold,
                                              color: DesignTokens.textPrimaryDark,
                                            ),
                                          ),
                                          const SizedBox(height: DesignTokens.spacing4),
                                          Text(
                                            _resolveAspirantLabel(state),
                                            style: textTheme.bodySmall?.copyWith(
                                              color: DesignTokens.textSecondaryDark,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Row(
                                      children: [
                                        StatusPill(
                                          label: _formatStatusLabel(state.scheduleStatus),
                                          type: _statusToType(state.scheduleStatus),
                                        ),
                                        const SizedBox(width: DesignTokens.spacing8),
                                        IconButton(
                                          icon: const Icon(
                                            Icons.arrow_forward_ios_rounded,
                                            size: 16,
                                            color: DesignTokens.electricCyan,
                                          ),
                                          tooltip: 'View Child Profile',
                                          onPressed: () {
                                            context.go(AppRoutes.parentChildProfile);
                                          },
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                                const SizedBox(height: DesignTokens.spacing16),
                                if (state.daysUntilExam != null)
                                  Row(
                                    children: [
                                      const Icon(
                                        Icons.calendar_today_rounded,
                                        size: 16,
                                        color: DesignTokens.electricCyan,
                                      ),
                                      const SizedBox(width: DesignTokens.spacing8),
                                      Text(
                                        '${state.daysUntilExam} days until exam',
                                        style: textTheme.bodyMedium?.copyWith(
                                          fontWeight: FontWeight.w600,
                                          color: DesignTokens.electricCyan,
                                        ),
                                      ),
                                    ],
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(height: DesignTokens.spacing16),

                          // Card 2: Progress & Activity Metrics Row
                          Row(
                            children: [
                              Expanded(
                                child: _buildMetricTile(
                                  context: context,
                                  title: 'Progress',
                                  value: state.overallProgress != null
                                      ? '${state.overallProgress!.toStringAsFixed(1)}%'
                                      : '--',
                                  icon: Icons.pie_chart_outline_rounded,
                                ),
                              ),
                              const SizedBox(width: DesignTokens.spacing12),
                              Expanded(
                                child: _buildMetricTile(
                                  context: context,
                                  title: 'Streak',
                                  value: state.currentStreak != null
                                      ? '${state.currentStreak} Days'
                                      : '0 Days',
                                  icon: Icons.local_fire_department_rounded,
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
                                  title: 'Studied Today',
                                  value: state.hoursToday != null
                                      ? '${state.hoursToday!.toStringAsFixed(1)} hrs'
                                      : '0.0 hrs',
                                  icon: Icons.hourglass_top_rounded,
                                ),
                              ),
                              const SizedBox(width: DesignTokens.spacing12),
                              Expanded(
                                child: _buildMetricTile(
                                  context: context,
                                  title: 'This Week',
                                  value: state.hoursWeek != null
                                      ? '${state.hoursWeek!.toStringAsFixed(1)} hrs'
                                      : '0.0 hrs',
                                  icon: Icons.date_range_rounded,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: DesignTokens.spacing16),

                          // Card 3: Recent Test Score
                          GlassCard(
                            padding: const EdgeInsets.all(DesignTokens.spacing16),
                            child: Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(DesignTokens.spacing12),
                                  decoration: BoxDecoration(
                                    color: DesignTokens.primaryTeal.withValues(alpha: 0.2),
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(
                                    Icons.analytics_rounded,
                                    color: DesignTokens.primaryTeal,
                                    size: 24,
                                  ),
                                ),
                                const SizedBox(width: DesignTokens.spacing16),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Recent Diagnostic Score',
                                        style: textTheme.bodySmall?.copyWith(
                                          color: DesignTokens.textSecondaryDark,
                                        ),
                                      ),
                                      const SizedBox(height: DesignTokens.spacing4),
                                      Text(
                                        state.recentTestScore != null
                                            ? '${state.recentTestScore!.toStringAsFixed(1)}%'
                                            : 'No tests taken yet.',
                                        style: textTheme.titleMedium?.copyWith(
                                          fontWeight: FontWeight.bold,
                                          color: DesignTokens.textPrimaryDark,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: DesignTokens.spacing16),

                          // Card 4: Weak Areas Card (Gap #6 genuine empty handling)
                          GlassCard(
                            padding: const EdgeInsets.all(DesignTokens.spacing16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    const Icon(
                                      Icons.warning_amber_rounded,
                                      size: 20,
                                      color: DesignTokens.warningAmber,
                                    ),
                                    const SizedBox(width: DesignTokens.spacing8),
                                    Text(
                                      'Weak Areas',
                                      style: textTheme.titleMedium?.copyWith(
                                        fontWeight: FontWeight.bold,
                                        color: DesignTokens.textPrimaryDark,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: DesignTokens.spacing12),
                                if (state.weakAreas.isEmpty)
                                  const EmptyState(
                                    title: 'No Weak Areas',
                                    message: 'No weak areas reported yet.',
                                    icon: Icons.check_circle_outline_rounded,
                                  )
                                else
                                  ...state.weakAreas.map((item) {
                                    final subject = item['subject'] ?? 'Subject';
                                    final topic = item['topic'] ?? '';
                                    final accuracy = item['accuracy'] ?? '';
                                    return Padding(
                                      padding: const EdgeInsets.only(
                                        bottom: DesignTokens.spacing8,
                                      ),
                                      child: Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              '$subject${topic.isNotEmpty ? ' - $topic' : ''}',
                                              style: textTheme.bodyMedium?.copyWith(
                                                color: DesignTokens.textPrimaryDark,
                                              ),
                                            ),
                                          ),
                                          if (accuracy.isNotEmpty)
                                            StatusPill(
                                              label: accuracy,
                                              type: StatusPillType.warning,
                                            ),
                                        ],
                                      ),
                                    );
                                  }),
                              ],
                            ),
                          ),
                          const SizedBox(height: DesignTokens.spacing16),

                          // Card 5: Upcoming Tasks Card
                          GlassCard(
                            padding: const EdgeInsets.all(DesignTokens.spacing16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    const Icon(
                                      Icons.task_alt_rounded,
                                      size: 20,
                                      color: DesignTokens.electricCyan,
                                    ),
                                    const SizedBox(width: DesignTokens.spacing8),
                                    Text(
                                      'Upcoming Tasks',
                                      style: textTheme.titleMedium?.copyWith(
                                        fontWeight: FontWeight.bold,
                                        color: DesignTokens.textPrimaryDark,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: DesignTokens.spacing12),
                                if (state.upcomingTasks.isEmpty)
                                  const EmptyState(
                                    title: 'No Upcoming Tasks',
                                    message: 'No upcoming tasks scheduled.',
                                    icon: Icons.done_all_rounded,
                                  )
                                else
                                  ...state.upcomingTasks.map((task) {
                                    final date = task['date'] ?? '';
                                    final topic = task['topic'] ?? 'Study session';
                                    final duration = task['duration'] ?? '';
                                    return Padding(
                                      padding: const EdgeInsets.only(
                                        bottom: DesignTokens.spacing8,
                                      ),
                                      child: Row(
                                        children: [
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  topic,
                                                  style: textTheme.bodyMedium?.copyWith(
                                                    color: DesignTokens.textPrimaryDark,
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                                ),
                                                if (date.isNotEmpty)
                                                  Text(
                                                    date,
                                                    style: textTheme.bodySmall?.copyWith(
                                                      color: DesignTokens.textSecondaryDark,
                                                    ),
                                                  ),
                                              ],
                                            ),
                                          ),
                                          if (duration.isNotEmpty)
                                            Text(
                                              duration,
                                              style: textTheme.bodySmall?.copyWith(
                                                color: DesignTokens.electricCyan,
                                              ),
                                            ),
                                        ],
                                      ),
                                    );
                                  }),
                              ],
                            ),
                          ),
                          const SizedBox(height: DesignTokens.spacing20),

                          // Action Buttons / CTAs
                          Row(
                            children: [
                              Expanded(
                                child: GlassButton(
                                  text: 'Schedule Test',
                                  variant: GlassButtonVariant.primary,
                                  icon: Icons.calendar_month_rounded,
                                  onPressed: () {
                                    context.go(
                                      AppRoutes.parentScheduleTestPath(state.childId),
                                    );
                                  },
                                ),
                              ),
                              const SizedBox(width: DesignTokens.spacing12),
                              Expanded(
                                child: GlassButton(
                                  text: 'View Results',
                                  variant: GlassButtonVariant.secondary,
                                  icon: Icons.insights_rounded,
                                  onPressed: () {
                                    final cid = state.childId;
                                    context.go(
                                      cid != null && cid.isNotEmpty
                                          ? AppRoutes.parentResultsChildPath(
                                              cid,
                                            )
                                          : AppRoutes.parentResults,
                                    );
                                  },
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: DesignTokens.spacing12),

                          // Quick link to Weekly Report & Goals
                          Row(
                            children: [
                              Expanded(
                                child: GlassButton(
                                  text: 'Weekly Report',
                                  variant: GlassButtonVariant.ghost,
                                  icon: Icons.assessment_outlined,
                                  onPressed: () {
                                    context.go(
                                      AppRoutes.parentReportsPath(state.childId!),
                                    );
                                  },
                                ),
                              ),
                              const SizedBox(width: DesignTokens.spacing12),
                              Expanded(
                                child: GlassButton(
                                  text: 'Goals',
                                  variant: GlassButtonVariant.ghost,
                                  icon: Icons.flag_outlined,
                                  onPressed: () {
                                    context.go(
                                      AppRoutes.parentGoalsPath(state.childId!),
                                    );
                                  },
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: DesignTokens.spacing12),
                          Row(
                            children: [
                              Expanded(
                                child: GlassButton(
                                  key: const Key('parent_dashboard_study_plan_tile'),
                                  text: 'Study Plan',
                                  variant: GlassButtonVariant.ghost,
                                  icon: Icons.menu_book_rounded,
                                  onPressed: () {
                                    context.push(
                                      AppRoutes.parentSchedulePath(state.childId!),
                                    );
                                  },
                                ),
                              ),
                              const SizedBox(width: DesignTokens.spacing12),
                              Expanded(
                                child: GlassButton(
                                  key: const Key('parent_dashboard_children_tile'),
                                  text: 'Children',
                                  variant: GlassButtonVariant.ghost,
                                  icon: Icons.family_restroom_rounded,
                                  onPressed: () {
                                    context.go(AppRoutes.parentChildren);
                                  },
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: DesignTokens.spacing24),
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
              Icon(icon, size: 18, color: DesignTokens.electricCyan),
            ],
          ),
          const SizedBox(height: DesignTokens.spacing8),
          Text(
            value,
            style: textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.bold,
              color: DesignTokens.textPrimaryDark,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLoadingSkeleton() {
    return const SingleChildScrollView(
      padding: EdgeInsets.all(DesignTokens.spacing16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SkeletonLoader(width: double.infinity, height: 120),
          SizedBox(height: DesignTokens.spacing16),
          Row(
            children: [
              Expanded(child: SkeletonLoader(width: double.infinity, height: 80)),
              SizedBox(width: DesignTokens.spacing12),
              Expanded(child: SkeletonLoader(width: double.infinity, height: 80)),
            ],
          ),
          SizedBox(height: DesignTokens.spacing12),
          Row(
            children: [
              Expanded(child: SkeletonLoader(width: double.infinity, height: 80)),
              SizedBox(width: DesignTokens.spacing12),
              Expanded(child: SkeletonLoader(width: double.infinity, height: 80)),
            ],
          ),
          SizedBox(height: DesignTokens.spacing16),
          SkeletonLoader(width: double.infinity, height: 100),
          SizedBox(height: DesignTokens.spacing16),
          SkeletonLoader(width: double.infinity, height: 120),
        ],
      ),
    );
  }

  Widget _buildChildSwitcher(
    BuildContext context,
    WidgetRef ref,
    ParentDashboardUiState state,
    ParentDashboardController controller,
  ) {
    final children = state.children;
    final activeId = state.activeChildId;

    return Container(
      margin: const EdgeInsets.only(bottom: DesignTokens.spacing16),
      padding: const EdgeInsets.all(DesignTokens.spacing12),
      decoration: BoxDecoration(
        color: EklavyaColors.glassSurface,
        borderRadius: BorderRadius.circular(DesignTokens.radius16),
        border: Border.all(
          color: EklavyaColors.glassBorder,
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.school_rounded,
                    size: 16,
                    color: DesignTokens.electricCyan,
                  ),
                  const SizedBox(width: DesignTokens.spacing8),
                  Text(
                    'Linked Students (${children.length})',
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                          color: DesignTokens.textSecondaryDark,
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                ],
              ),
              Row(
                children: [
                  if (activeId != null && children.isNotEmpty)
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        foregroundColor: const Color(0xFFFF7675),
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      ),
                      icon: const Icon(Icons.person_remove_rounded, size: 14),
                      label: const Text('Unlink', style: TextStyle(fontSize: 12)),
                      onPressed: () {
                        final child = children.firstWhere(
                          (c) => (c['child_id'] ?? c['student_id']) == activeId,
                          orElse: () => children.first,
                        );
                        _showUnlinkConfirmation(context, ref, child);
                      },
                    ),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: EklavyaColors.primaryStrong,
                      foregroundColor: Colors.white,
                      visualDensity: VisualDensity.compact,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(DesignTokens.radius8),
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    ),
                    icon: const Icon(Icons.add_rounded, size: 16),
                    label: const Text(
                      'Add Child',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                    ),
                    onPressed: () => _showAddChildDialog(context, ref),
                  ),
                ],
              ),
            ],
          ),
          if (children.isNotEmpty) ...[
            const SizedBox(height: DesignTokens.spacing8),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: children.map((c) {
                  final cId = (c['child_id'] ?? c['student_id']) as String?;
                  final isSelected = cId == activeId;
                  final name = c['name'] as String? ?? 'Student';
                  final grade = c['grade'] ?? 11;
                  final exam = c['target_exam'] as String? ?? 'JEE';

                  return Padding(
                    padding: const EdgeInsets.only(right: DesignTokens.spacing8),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(DesignTokens.radius12),
                      onTap: () {
                        if (cId != null && !isSelected) {
                          controller.selectChild(cId);
                        }
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: DesignTokens.spacing12,
                          vertical: DesignTokens.spacing24,
                        ),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? EklavyaColors.pressedOverlay
                              : EklavyaColors.glassSurface,
                          borderRadius: BorderRadius.circular(DesignTokens.radius12),
                          border: Border.all(
                            color: isSelected
                                ? EklavyaColors.primaryStrong
                                : EklavyaColors.glassBorder,
                            width: isSelected ? 1.5 : 1,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              isSelected ? Icons.check_circle_rounded : Icons.person_outline_rounded,
                              size: 14,
                              color: isSelected
                                  ? EklavyaColors.primaryStrong
                                  : DesignTokens.textSecondaryDark,
                            ),
                            const SizedBox(width: DesignTokens.spacing24),
                            Text(
                              name,
                              style: TextStyle(
                                color: isSelected
                                    ? EklavyaColors.textPrimary
                                    : DesignTokens.textSecondaryDark,
                                fontWeight:
                                    isSelected ? FontWeight.bold : FontWeight.normal,
                                fontSize: 12,
                              ),
                            ),
                            const SizedBox(width: DesignTokens.spacing24),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                              decoration: BoxDecoration(
                                color: isSelected
                                    ? EklavyaColors.pressedOverlay
                                    : EklavyaColors.glassSurfaceStrong,
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                'Class $grade • $exam',
                                style: TextStyle(
                                  fontSize: 10,
                                  color: isSelected
                                      ? EklavyaColors.primaryStrong
                                      : DesignTokens.textSecondaryDark,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
          ],
        ],
      ),
    );
  }

  void _showAddChildDialog(BuildContext context, WidgetRef ref) {
    showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (dialogCtx) => AddChildModalDialog(ref: ref),
    );
  }

  void _showUnlinkConfirmation(
    BuildContext context,
    WidgetRef ref,
    Map<String, dynamic> child,
  ) {
    final childId = (child['child_id'] ?? child['student_id']) as String?;
    final childName = child['name'] as String? ?? 'this student';
    if (childId == null) return;

    showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (dialogCtx) {
        return GlassDialog(
          title: 'Unlink Student ($childName)',
          content:
              'Are you sure you want to unlink this student from your account? The student\'s account and academic data will not be deleted.',
          confirmLabel: 'Unlink Student',
          dismissLabel: 'Cancel',
          isDestructive: true,
          onConfirm: () async {
            Navigator.of(dialogCtx).pop();
            final controller = ref.read(parentDashboardControllerProvider.notifier);
            final res = await controller.unlinkChild(childId);
            if (context.mounted) {
              if (res is ApiSuccess) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Unlinked $childName from your parent account.'),
                    backgroundColor: EklavyaColors.success,
                  ),
                );
              } else if (res is ApiFailure<Map<String, dynamic>>) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(res.error.message),
                    backgroundColor: EklavyaColors.error,
                  ),
                );
              }
            }
          },
        );
      },
    );
  }
}

class AddChildModalDialog extends StatefulWidget {
  const AddChildModalDialog({super.key, required this.ref});
  final WidgetRef ref;

  @override
  State<AddChildModalDialog> createState() => _AddChildModalDialogState();
}

class _AddChildModalDialogState extends State<AddChildModalDialog> {
  int _activeTab = 0; // 0: Create New, 1: Link Existing

  // Option A Form
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  int _selectedGrade = 12;
  String _selectedExam = 'JEE';
  bool _obscurePassword = true;
  bool _isCreating = false;
  String? _createError;
  String? _createSuccess;

  // Option B Form
  final _linkEmailController = TextEditingController();
  final _otpController = TextEditingController();
  int _linkStep = 0; // 0: Request, 1: Verify
  bool _isLinking = false;
  String? _linkError;
  String? _linkSuccess;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _linkEmailController.dispose();
    _otpController.dispose();
    super.dispose();
  }

  Future<void> _handleCreateStudent() async {
    final name = _nameController.text.trim();
    final email = _emailController.text.trim().toLowerCase();
    final password = _passwordController.text;

    if (name.isEmpty) {
      setState(() => _createError = 'Full name is required');
      return;
    }
    if (email.isEmpty || !RegExp(r'^[^@]+@[^@]+\.[^@]+$').hasMatch(email)) {
      setState(() => _createError = 'A valid student email address is required');
      return;
    }
    if (password.length < 8) {
      setState(() => _createError = 'Password must be at least 8 characters');
      return;
    }

    setState(() {
      _isCreating = true;
      _createError = null;
      _createSuccess = null;
    });

    final controller = widget.ref.read(parentDashboardControllerProvider.notifier);
    final result = await controller.createStudentAccount({
      'name': name,
      'email': email,
      'password': password,
      'grade': _selectedGrade,
      'target_exam': _selectedExam,
    });

    if (!mounted) return;

    if (result is ApiSuccess<Map<String, dynamic>>) {
      setState(() {
        _isCreating = false;
        _createSuccess = 'Student account created and linked successfully!';
      });
      Future.delayed(const Duration(milliseconds: 1000), () {
        if (mounted) Navigator.of(context).pop();
      });
    } else if (result is ApiFailure<Map<String, dynamic>>) {
      setState(() {
        _isCreating = false;
        _createError = result.error.message;
      });
    }
  }

  Future<void> _handleRequestOtp() async {
    final email = _linkEmailController.text.trim().toLowerCase();
    if (email.isEmpty || !RegExp(r'^[^@]+@[^@]+\.[^@]+$').hasMatch(email)) {
      setState(() => _linkError = 'A valid registered student email is required');
      return;
    }

    setState(() {
      _isLinking = true;
      _linkError = null;
      _linkSuccess = null;
    });

    final controller = widget.ref.read(parentDashboardControllerProvider.notifier);
    final result = await controller.requestStudentLinkOtp(email);

    if (!mounted) return;

    if (result is ApiSuccess<Map<String, dynamic>>) {
      setState(() {
        _isLinking = false;
        _linkStep = 1;
        _linkSuccess = result.data['message'] as String? ?? 'Verification OTP sent to student email!';
      });
    } else if (result is ApiFailure<Map<String, dynamic>>) {
      setState(() {
        _isLinking = false;
        _linkError = result.error.message;
      });
    }
  }

  Future<void> _handleVerifyOtp() async {
    final email = _linkEmailController.text.trim().toLowerCase();
    final otp = _otpController.text.trim();

    if (otp.length != 6) {
      setState(() => _linkError = 'Please enter a valid 6-digit OTP code');
      return;
    }

    setState(() {
      _isLinking = true;
      _linkError = null;
      _linkSuccess = null;
    });

    final controller = widget.ref.read(parentDashboardControllerProvider.notifier);
    final result = await controller.verifyStudentLinkOtp(email, otp);

    if (!mounted) return;

    if (result is ApiSuccess<Map<String, dynamic>>) {
      setState(() {
        _isLinking = false;
        _linkSuccess = result.data['message'] as String? ?? 'Student account linked successfully!';
      });
      Future.delayed(const Duration(milliseconds: 1000), () {
        if (mounted) Navigator.of(context).pop();
      });
    } else if (result is ApiFailure<Map<String, dynamic>>) {
      setState(() {
        _isLinking = false;
        _linkError = result.error.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: Container(
        constraints: const BoxConstraints(maxWidth: 500),
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: EklavyaColors.glassFallbackSolid,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: EklavyaColors.glassBorder, width: 1.5),
          boxShadow: const [
            BoxShadow(
              color: EklavyaColors.shadow,
              blurRadius: 24,
              offset: Offset(0, 12),
            ),
          ],
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: EklavyaColors.pressedOverlay,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(Icons.person_add_rounded, color: EklavyaColors.primaryStrong, size: 20),
                      ),
                      const SizedBox(width: 10),
                      const Text(
                        'Add Student Profile',
                        style: TextStyle(
                          color: EklavyaColors.textPrimary,
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, color: EklavyaColors.textSecondary, size: 20),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              // Option Selector Tabs
              Container(
                decoration: BoxDecoration(
                  color: EklavyaColors.glassSurface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: EklavyaColors.glassBorder),
                ),
                padding: const EdgeInsets.all(3),
                child: Row(
                  children: [
                    Expanded(
                      child: InkWell(
                        borderRadius: BorderRadius.circular(9),
                        onTap: () => setState(() => _activeTab = 0),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          decoration: BoxDecoration(
                            color: _activeTab == 0 ? EklavyaColors.primaryStrong : Colors.transparent,
                            borderRadius: BorderRadius.circular(9),
                          ),
                          child: Center(
                            child: Text(
                              'Option A: Create New',
                              style: TextStyle(
                                color: _activeTab == 0 ? EklavyaColors.pearl : EklavyaColors.textSecondary,
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: InkWell(
                        borderRadius: BorderRadius.circular(9),
                        onTap: () => setState(() => _activeTab = 1),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          decoration: BoxDecoration(
                            color: _activeTab == 1 ? EklavyaColors.primaryStrong : Colors.transparent,
                            borderRadius: BorderRadius.circular(9),
                          ),
                          child: Center(
                            child: Text(
                              'Option B: Link Existing',
                              style: TextStyle(
                                color: _activeTab == 1 ? EklavyaColors.pearl : EklavyaColors.textSecondary,
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              if (_activeTab == 0) ...[
                // Option A: Create New Student
                if (_createError != null) ...[
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0x28D63031),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0x60D63031)),
                    ),
                    child: Text(
                      _createError!,
                      style: const TextStyle(color: Color(0xFFFF7675), fontSize: 12),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                if (_createSuccess != null) ...[
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0x2800B894),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0x6000B894)),
                    ),
                    child: Text(
                      _createSuccess!,
                      style: const TextStyle(color: Color(0xFF55EFC4), fontSize: 12),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                GlassTextField(
                  label: 'Student Full Name',
                  hintText: 'e.g. Rohan Sharma',
                  controller: _nameController,
                  prefixIcon: const Icon(Icons.badge_outlined),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Class / Grade', style: TextStyle(color: EklavyaColors.textSecondary, fontSize: 12, fontWeight: FontWeight.w600)),
                          const SizedBox(height: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            decoration: BoxDecoration(
                              color: EklavyaColors.glassSurfaceStrong,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: EklavyaColors.glassBorder),
                            ),
                            child: DropdownButtonHideUnderline(
                              child: DropdownButton<int>(
                                value: _selectedGrade,
                                isExpanded: true,
                                dropdownColor: EklavyaColors.glassFallbackSolid,
                                style: const TextStyle(color: EklavyaColors.textPrimary, fontSize: 13),
                                items: const [
                                  DropdownMenuItem(value: 9, child: Text('Class 9')),
                                  DropdownMenuItem(value: 10, child: Text('Class 10')),
                                  DropdownMenuItem(value: 11, child: Text('Class 11')),
                                  DropdownMenuItem(value: 12, child: Text('Class 12')),
                                  DropdownMenuItem(value: 13, child: Text('Dropper')),
                                ],
                                onChanged: (val) {
                                  if (val != null) setState(() => _selectedGrade = val);
                                },
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Target Exam', style: TextStyle(color: EklavyaColors.textSecondary, fontSize: 12, fontWeight: FontWeight.w600)),
                          const SizedBox(height: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            decoration: BoxDecoration(
                              color: EklavyaColors.glassSurfaceStrong,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: EklavyaColors.glassBorder),
                            ),
                            child: DropdownButtonHideUnderline(
                              child: DropdownButton<String>(
                                value: _selectedExam,
                                isExpanded: true,
                                dropdownColor: EklavyaColors.glassFallbackSolid,
                                style: const TextStyle(color: EklavyaColors.textPrimary, fontSize: 13),
                                items: const [
                                  DropdownMenuItem(value: 'JEE', child: Text('JEE Main / Adv')),
                                  DropdownMenuItem(value: 'NEET', child: Text('NEET UG')),
                                  DropdownMenuItem(value: 'CET', child: Text('State CET')),
                                  DropdownMenuItem(value: 'Foundation', child: Text('Foundation')),
                                ],
                                onChanged: (val) {
                                  if (val != null) setState(() => _selectedExam = val);
                                },
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                GlassTextField(
                  label: 'Student Email Address',
                  hintText: 'e.g. rohan.sharma@eklavya.ai',
                  controller: _emailController,
                  prefixIcon: const Icon(Icons.email_outlined),
                ),
                const SizedBox(height: 12),
                GlassTextField(
                  label: 'Student Password',
                  hintText: 'Minimum 8 characters with letter & number',
                  controller: _passwordController,
                  obscureText: _obscurePassword,
                  prefixIcon: const Icon(Icons.lock_outline_rounded),
                  suffixIcon: IconButton(
                    icon: Icon(
                      _obscurePassword ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                      color: EklavyaColors.textSecondary,
                      size: 18,
                    ),
                    onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                  ),
                ),
                const SizedBox(height: 16),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: EklavyaColors.primaryStrong,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: _isCreating ? null : _handleCreateStudent,
                  child: _isCreating
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : const Text('Create Student Account →', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                ),
              ] else ...[
                // Option B: Link Existing Student
                if (_linkError != null) ...[
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0x28D63031),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0x60D63031)),
                    ),
                    child: Text(
                      _linkError!,
                      style: const TextStyle(color: Color(0xFFFF7675), fontSize: 12),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                if (_linkSuccess != null) ...[
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0x2800B894),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0x6000B894)),
                    ),
                    child: Text(
                      _linkSuccess!,
                      style: const TextStyle(color: Color(0xFF55EFC4), fontSize: 12),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                GlassTextField(
                  label: 'Registered Student Email',
                  hintText: 'Enter student email already in system',
                  controller: _linkEmailController,
                  prefixIcon: const Icon(Icons.email_outlined),
                ),
                const SizedBox(height: 12),
                if (_linkStep == 0) ...[
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: EklavyaColors.primaryStrong,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: _isLinking ? null : _handleRequestOtp,
                    child: _isLinking
                        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : const Text('Send Verification Code →', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                  ),
                ] else ...[
                  GlassTextField(
                    label: '6-Digit Verification Code',
                    hintText: 'e.g. 431640',
                    controller: _otpController,
                    prefixIcon: const Icon(Icons.key_rounded),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: EklavyaColors.success,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 13),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          onPressed: _isLinking ? null : _handleVerifyOtp,
                          child: _isLinking
                              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                              : const Text('Verify & Link Student', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                        ),
                      ),
                      const SizedBox(width: 8),
                      TextButton(
                        onPressed: _isLinking ? null : _handleRequestOtp,
                        child: const Text('Resend', style: TextStyle(color: EklavyaColors.primaryStrong, fontSize: 12)),
                      ),
                    ],
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Phase 17: Attention Flags & Daily Summary widgets ───────────────────────

/// High-priority attention-flag card (FR-J10-1).
class _AttentionFlagCard extends StatelessWidget {
  const _AttentionFlagCard({required this.flag, this.lockedTopic});

  final String flag;
  final String? lockedTopic;

  @override
  Widget build(BuildContext context) {
    final (icon, title, message, color) = switch (flag) {
      'concept_wall_active' => (
          Icons.psychology_alt_rounded,
          'Concept Wall Active${lockedTopic != null ? ': $lockedTopic' : ''}',
          'Hermes detected a foundational gap. A Socratic remediation session unlocks dependent topics.',
          DesignTokens.warning,
        ),
      'streak_at_risk' => (
          Icons.local_fire_department_rounded,
          'Streak At Risk',
          'Today\'s Daily Dose is not complete yet — the consistency streak resets tonight.',
          DesignTokens.error,
        ),
      'inactive_48h' => (
          Icons.bedtime_rounded,
          'Inactive for 48+ Hours',
          'No study activity in two days. A gentle check-in usually re-engages students quickly.',
          DesignTokens.error,
        ),
      _ => (
          Icons.warning_amber_rounded,
          'Attention Needed',
          'An attention flag was raised for your child.',
          DesignTokens.warning,
        ),
    };

    return Padding(
      padding: const EdgeInsets.only(bottom: DesignTokens.spacing8),
      child: GlassCard(
        padding: const EdgeInsets.all(DesignTokens.spacing16),
        borderColor: color,
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(DesignTokens.spacing8),
              decoration: BoxDecoration(
                color: color.withAlpha(0x22),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: color, size: 22),
            ),
            const SizedBox(width: DesignTokens.spacing12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: DesignTokens.textPrimaryDark,
                        ),
                  ),
                  const SizedBox(height: DesignTokens.spacing4),
                  Text(
                    message,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: DesignTokens.textSecondaryDark,
                        ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Bilingual daily summary generator + reader (FR-J10-2).
class _DailySummaryCard extends StatelessWidget {
  const _DailySummaryCard({required this.state, required this.controller});

  final ParentDashboardUiState state;
  final ParentDashboardController controller;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: DesignTokens.spacing8),
      child: GlassCard(
        padding: const EdgeInsets.all(DesignTokens.spacing16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.psychology_rounded,
                    color: DesignTokens.electricCyan, size: 20),
                const SizedBox(width: DesignTokens.spacing8),
                Expanded(
                  child: Text(
                    'Daily Parent Briefing',
                    style: textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: DesignTokens.textPrimaryDark,
                    ),
                  ),
                ),
                if (state.summaryLanguage != null)
                  StatusPill(
                    label: state.summaryLanguage!.toUpperCase(),
                    type: StatusPillType.info,
                  ),
              ],
            ),
            const SizedBox(height: DesignTokens.spacing8),
            if (state.dailySummary != null) ...[
              Text(
                state.dailySummary!,
                style: textTheme.bodySmall?.copyWith(color: DesignTokens.textPrimaryDark),
              ),
              if (state.summaryDate != null) ...[
                const SizedBox(height: DesignTokens.spacing4),
                Text(
                  'Generated for ${state.summaryDate}',
                  style: textTheme.bodySmall?.copyWith(color: DesignTokens.textSecondaryDark),
                ),
              ],
              const SizedBox(height: DesignTokens.spacing8),
            ] else
              Padding(
                padding: const EdgeInsets.only(bottom: DesignTokens.spacing8),
                child: Text(
                  'No summary generated today yet.',
                  style: textTheme.bodySmall?.copyWith(color: DesignTokens.textSecondaryDark),
                ),
              ),
            if (state.summaryError != null)
              Padding(
                padding: const EdgeInsets.only(bottom: DesignTokens.spacing8),
                child: Text(
                  state.summaryError!,
                  style: textTheme.bodySmall?.copyWith(color: DesignTokens.error),
                ),
              ),
            GlassButton(
              text: state.isGeneratingSummary
                  ? 'Generating…'
                  : 'Generate Today\'s Summary',
              variant: GlassButtonVariant.secondary,
              icon: Icons.summarize_rounded,
              isLoading: state.isGeneratingSummary,
              onPressed: state.isGeneratingSummary
                  ? null
                  : controller.generateDailySummary,
            ),
          ],
        ),
      ),
    );
  }
}
