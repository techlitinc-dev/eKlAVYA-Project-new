import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/design_system/components/empty_state.dart';
import '../../../../core/design_system/components/error_state.dart';
import '../../../../core/design_system/components/glass_button.dart';
import '../../../../core/design_system/components/glass_card.dart';
import '../../../../core/design_system/components/status_pill.dart';
import '../../../../core/design_system/glass_background.dart';
import '../../../../core/design_system/tokens/colors.dart';
import '../../../../core/design_system/tokens/spacing.dart';
import '../../../../core/design_system/tokens/typography.dart';
import '../../../../core/utils/text_formatter.dart';
import '../../../../router/routes.dart';
import '../../data/dto/child_home_dtos.dart';
import '../controllers/child_dashboard_controller.dart';
import '../widgets/dashboard_habit_widgets.dart';

/// Screen for child student home dashboard per Phase 07 text.md §10.2.
class ChildDashboardPage extends ConsumerWidget {
  const ChildDashboardPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(childDashboardControllerProvider);
    final controller = ref.read(childDashboardControllerProvider.notifier);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Student Dashboard'),
        backgroundColor: Colors.transparent,
        elevation: 0,
        actions: [
          IconButton(
            key: const Key('child_dashboard_refresh_button'),
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Refresh Dashboard',
            onPressed: controller.loadDashboard,
          ),
          IconButton(
            key: const Key('child_dashboard_logout_button'),
            icon: const Icon(Icons.logout_rounded),
            tooltip: 'Sign Out',
            onPressed: () async {
              await controller.logout();
              if (context.mounted) {
                if (GoRouter.maybeOf(context) != null) {
                  context.go(AppRoutes.parentWelcome);
                }
              }
            },
          ),
        ],
      ),
      body: GlassBackground(
        child: SafeArea(
          child: RefreshIndicator(
            onRefresh: controller.loadDashboard,
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.symmetric(
                horizontal: EklavyaSpacing.space4,
                vertical: EklavyaSpacing.space4,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // 1. Greeting Card
                  GlassCard(
                    child: Row(
                      children: [
                        Container(
                          width: 52,
                          height: 52,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: EklavyaColors.primary.withAlpha(0x28),
                            border: Border.all(color: EklavyaColors.primary),
                          ),
                          child: const Icon(
                            Icons.school_rounded,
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
                                'Hello, ${state.greetingName}!',
                                style: EklavyaTypography.h1.copyWith(
                                  color: EklavyaColors.textPrimary,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: EklavyaSpacing.space1),
                              Text(
                                'Track your JEE / NEET diagnostic tests and study schedule.',
                                style: EklavyaTypography.bodySmall.copyWith(
                                  color: EklavyaColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: EklavyaSpacing.space4),

                  // 2. Exam Countdown (J2-3)
                  if (state.isLoadingToday)
                    const Padding(
                      padding: EdgeInsets.all(EklavyaSpacing.space4),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (state.today != null) ...[
                    ExamCountdownCard(
                      daysUntilExam: state.today!.daysUntilExam,
                      examLabel:
                          'Target: ${state.today!.examScope.isNotEmpty ? EklavyaTextFormatter.formatExam(state.today!.examScope.first) : 'JEE / NEET'} • ${state.today!.chatDailyCap - state.today!.chatTurnsToday} Hermes turns left today',
                    ),
                    const SizedBox(height: EklavyaSpacing.space4),
                  ],

                  // 2b. Upcoming Test Reminder Banner (within 24h)
                  ...() {
                    final now = DateTime.now();
                    final cutoff = now.add(const Duration(hours: 24));
                    final upcomingSoon = state.upcomingTests.where((t) {
                      final raw = t.scheduledDate ?? t.generationDate;
                      final dt = raw != null ? DateTime.tryParse(raw)?.toLocal() : null;
                      return dt != null && !dt.isAfter(cutoff);
                    }).toList();
                    if (upcomingSoon.isEmpty) return const <Widget>[];
                    final nextTest = upcomingSoon.first;
                    final whenText = EklavyaTextFormatter.formatDate(
                      nextTest.scheduledDate ?? nextTest.generationDate,
                      includeTime: true,
                    );
                    return <Widget>[
                      GlassCard(
                        key: const Key('child_upcoming_test_reminder'),
                        borderColor: EklavyaColors.warning.withAlpha(0x99),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.notifications_active_rounded,
                              color: EklavyaColors.warning,
                              size: 24,
                            ),
                            const SizedBox(width: EklavyaSpacing.space3),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Upcoming Test Reminder',
                                    style: EklavyaTypography.body.copyWith(
                                      fontWeight: FontWeight.bold,
                                      color: EklavyaColors.textPrimary,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${EklavyaTextFormatter.formatExam(nextTest.examType)} scheduled for $whenText',
                                    style: EklavyaTypography.caption.copyWith(
                                      color: EklavyaColors.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: EklavyaSpacing.space2),
                            TextButton(
                              onPressed: () => context.push(
                                AppRoutes.childTestInstructionsPath(nextTest.testId),
                              ),
                              child: const Text('Open'),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: EklavyaSpacing.space4),
                    ];
                  }(),

                  // 3. Concept Wall Alert Banner (J2-4)
                  if (state.conceptWallActive) ...[
                    ConceptWallBanner(
                      topicName: state.conceptWallTopic,
                      onResolve: () => context.push(AppRoutes.childMentor),
                    ),
                    const SizedBox(height: EklavyaSpacing.space4),
                  ],

                  // 4. Daily Dose Sprint CTA (J2-5)
                  if (state.isLoadingDose)
                    const Padding(
                      padding: EdgeInsets.all(EklavyaSpacing.space4),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (state.dose != null) ...[
                    DailyDoseCard(
                      dose: state.dose,
                      completed: state.doseCompleted,
                      onStart: () => showDailyDoseSprintSheet(context),
                    ),
                    const SizedBox(height: EklavyaSpacing.space4),
                  ],

                  // 5. Monthly Consistency Heatmap (J2-6)
                  if (state.isLoadingHeatmap)
                    const Padding(
                      padding: EdgeInsets.all(EklavyaSpacing.space4),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (state.heatmap != null) ...[
                    ActivityHeatmap(heatmap: state.heatmap!),
                    const SizedBox(height: EklavyaSpacing.space4),
                  ],

                  // 6. Weekly League Standings (J2-7)
                  if (state.isLoadingLeague)
                    const Padding(
                      padding: EdgeInsets.all(EklavyaSpacing.space4),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (state.league != null) ...[
                    WeeklyLeagueCard(league: state.league!),
                    const SizedBox(height: EklavyaSpacing.space4),
                  ],

                  // 7. AI-Processing / Diagnostic Analysis Card (shown when analytics exist)
                  if (state.hasPendingAnalysis && state.latestTestIdWithResults != null) ...[
                    GlassCard(
                      borderColor: EklavyaColors.primaryVariant.withAlpha(0x99),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(
                                Icons.psychology_rounded,
                                color: EklavyaColors.primaryVariant,
                                size: 22,
                              ),
                              const SizedBox(width: EklavyaSpacing.space2),
                              Expanded(
                                child: Text(
                                  'Diagnostic Analysis Ready',
                                  style: EklavyaTypography.h2.copyWith(
                                    color: EklavyaColors.primaryVariant,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: EklavyaSpacing.space2),
                          Text(
                            'Your diagnostic test evaluation and AI topic insights are available to view.',
                            style: EklavyaTypography.bodySmall.copyWith(
                              color: EklavyaColors.textSecondary,
                            ),
                          ),
                          const SizedBox(height: EklavyaSpacing.space3),
                          GlassButton(
                            key: const Key('view_results_card_button'),
                            text: 'View Test Results',
                            variant: GlassButtonVariant.primary,
                            icon: Icons.insights_rounded,
                            onPressed: () {
                              context.push(
                                AppRoutes.childResultsPath(
                                  state.latestTestIdWithResults!,
                                ),
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: EklavyaSpacing.space4),
                  ],

                  // 8. My Tests Section (C5)
                  Text(
                    'My Diagnostic Tests',
                    style: EklavyaTypography.h2.copyWith(
                      color: EklavyaColors.textPrimary,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: EklavyaSpacing.space2),

                  if (state.isLoadingTests) ...[
                    const Center(
                      child: Padding(
                        padding: EdgeInsets.all(EklavyaSpacing.space4),
                        child: CircularProgressIndicator(),
                      ),
                    ),
                  ] else if (state.testsError != null) ...[
                    // Honest blocked / error state per text.md §5 & §10.3
                    ErrorState(
                      title: 'Unable to Load Diagnostic Tests',
                      message: state.testsError!,
                      onRetry: controller.loadDashboard,
                    ),
                  ] else if (state.tests.isEmpty) ...[
                    // Genuine empty state
                    const EmptyState(
                      title: 'No Tests Yet',
                      message:
                          'Your parent has not scheduled any diagnostic tests yet. Scheduled tests will appear here.',
                    ),
                  ] else ...[
                    // Upcoming Tests Sub-section
                    if (state.upcomingTests.isNotEmpty) ...[
                      Text(
                        'Upcoming / In Progress (${state.upcomingTests.length})',
                        style: EklavyaTypography.bodySmall.copyWith(
                          color: EklavyaColors.textSecondary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: EklavyaSpacing.space2),
                      ...state.upcomingTests.map(
                        (test) => _TestCard(
                          test: test,
                          onTap: () {
                            context.push(
                              AppRoutes.childTestInstructionsPath(test.testId),
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: EklavyaSpacing.space3),
                    ],

                    // Completed Tests Sub-section
                    if (state.completedTests.isNotEmpty) ...[
                      Text(
                        'Completed (${state.completedTests.length})',
                        style: EklavyaTypography.bodySmall.copyWith(
                          color: EklavyaColors.textSecondary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: EklavyaSpacing.space2),
                      ...state.completedTests.map(
                        (test) => _TestCard(
                          test: test,
                          onTap: () {
                            context.push(
                              AppRoutes.childResultsPath(test.testId),
                            );
                          },
                        ),
                      ),
                    ],
                  ],
                  const SizedBox(height: EklavyaSpacing.space6),

                  // 9. My Schedule Section (C7)
                  Text(
                    'My Study Schedule',
                    style: EklavyaTypography.h2.copyWith(
                      color: EklavyaColors.textPrimary,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: EklavyaSpacing.space2),

                  if (state.isLoadingSchedule) ...[
                    const Center(
                      child: Padding(
                        padding: EdgeInsets.all(EklavyaSpacing.space4),
                        child: CircularProgressIndicator(),
                      ),
                    ),
                  ] else if (state.schedule != null) ...[
                    // Real active schedule card
                    GlassCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                EklavyaTextFormatter.formatExam(
                                  state.schedule!.examType,
                                  fallback: 'JEE / NEET Prep',
                                ),
                                style: EklavyaTypography.h2.copyWith(
                                  color: EklavyaColors.textPrimary,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              StatusPill(
                                label: EklavyaTextFormatter.formatStatus(
                                  state.schedule!.status,
                                  fallback: 'Active',
                                ),
                                type: StatusPillType.success,
                              ),
                            ],
                          ),
                          const SizedBox(height: EklavyaSpacing.space3),
                          if (state.schedule!.totalDays != null)
                            Row(
                              children: [
                                const Icon(
                                  Icons.calendar_today_rounded,
                                  size: 16,
                                  color: EklavyaColors.primaryVariant,
                                ),
                                const SizedBox(width: EklavyaSpacing.space2),
                                Text(
                                  '${state.schedule!.totalDays} study days planned',
                                  style: EklavyaTypography.bodySmall.copyWith(
                                    color: EklavyaColors.textPrimary,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          const SizedBox(height: EklavyaSpacing.space4),
                          GlassButton(
                            key: const Key('view_schedule_card_button'),
                            text: 'Open Study Plan',
                            variant: GlassButtonVariant.secondary,
                            icon: Icons.calendar_month_rounded,
                            onPressed: () => context.push(AppRoutes.childSchedule),
                          ),
                        ],
                      ),
                    ),
                  ] else ...[
                    // Genuine empty schedule state (never errors the page)
                    GlassCard(
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(EklavyaSpacing.space3),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: EklavyaColors.glassSurface,
                              border: Border.all(color: EklavyaColors.glassBorder),
                            ),
                            child: const Icon(
                              Icons.event_note_rounded,
                              color: EklavyaColors.textSecondary,
                              size: 24,
                            ),
                          ),
                          const SizedBox(width: EklavyaSpacing.space3),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'No Active Study Plan Yet',
                                  style: EklavyaTypography.body.copyWith(
                                    fontWeight: FontWeight.bold,
                                    color: EklavyaColors.textPrimary,
                                  ),
                                ),
                                const SizedBox(height: EklavyaSpacing.space1),
                                Text(
                                  'Complete your initial diagnostic test to generate your personalized AI study schedule.',
                                  style: EklavyaTypography.caption.copyWith(
                                    color: EklavyaColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: EklavyaSpacing.space6),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Card rendering an individual test metadata item with Phase 03 StatusPill.
class _TestCard extends StatelessWidget {
  const _TestCard({
    required this.test,
    required this.onTap,
  });

  final TestMetadata test;
  final VoidCallback onTap;

  StatusPillType _resolvePillType(String status) {
    return switch (status.toLowerCase().trim()) {
      'completed' => StatusPillType.success,
      'pending' => StatusPillType.warning,
      'scheduled' || 'in_progress' => StatusPillType.info,
      'expired' || 'cancelled' => StatusPillType.error,
      _ => StatusPillType.neutral,
    };
  }

  String _formatStatusLabel(String status) {
    return switch (status.toLowerCase().trim()) {
      'pending' => 'Pending',
      'scheduled' => 'Scheduled',
      'in_progress' => 'In Progress',
      'completed' => 'Completed',
      'expired' => 'Expired',
      'cancelled' => 'Cancelled',
      _ => status,
    };
  }

  @override
  Widget build(BuildContext context) {
    final isTappable = test.isUpcoming || test.isCompleted;

    return Padding(
      padding: const EdgeInsets.only(bottom: EklavyaSpacing.space2),
      child: Semantics(
        button: isTappable,
        label: '${EklavyaTextFormatter.formatExam(test.examType)} test, status ${_formatStatusLabel(test.status)}',
        child: GestureDetector(
          onTap: isTappable ? onTap : null,
          child: GlassCard(
            padding: const EdgeInsets.all(EklavyaSpacing.space3),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        EklavyaTextFormatter.formatExam(test.examType),
                        style: EklavyaTypography.body.copyWith(
                          fontWeight: FontWeight.bold,
                          color: EklavyaColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: EklavyaSpacing.space1),
                      Text(
                        'ID: ${test.testId}',
                        style: EklavyaTypography.caption.copyWith(
                          color: EklavyaColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                StatusPill(
                  label: _formatStatusLabel(test.status),
                  type: _resolvePillType(test.status),
                ),
                if (isTappable) ...[
                  const SizedBox(width: EklavyaSpacing.space2),
                  const Icon(
                    Icons.arrow_forward_ios_rounded,
                    size: 14,
                    color: EklavyaColors.primaryVariant,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
