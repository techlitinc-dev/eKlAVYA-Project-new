import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import '../../../../core/design_system/glass_background.dart';
import '../../../../core/design_system/tokens/spacing.dart';
import '../../../../router/routes.dart';
import '../providers/dashboard_providers.dart';
import '../widgets/dashboard_sections.dart';

/// Phase 06 Student Dashboard page (`/child/dashboard`) displaying the 7
/// parity sections with per-section loading, empty, and retry states (`GAP-043`).
class ChildDashboardPage extends ConsumerWidget {
  const ChildDashboardPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(dashboardControllerProvider);
    final controller = ref.read(dashboardControllerProvider.notifier);

    void pushRoute(String route) {
      final router = GoRouter.maybeOf(context);
      if (router != null) {
        unawaited(router.push(route));
      }
    }

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: const Text('Student Dashboard'),
        backgroundColor: Colors.transparent,
        elevation: 0,
        actions: [
          IconButton(
            key: const Key('child_dashboard_refresh_button'),
            tooltip: 'Refresh Dashboard',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: controller.loadDashboard,
          ),
          IconButton(
            key: const Key('child_dashboard_settings_button'),
            tooltip: 'Settings',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => pushRoute(AppRoutes.childSettings),
          ),
        ],
      ),
      body: GlassBackground(
        child: SafeArea(
          child: RefreshIndicator(
            onRefresh: controller.loadDashboard,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(
                EklavyaSpacing.s4,
                EklavyaSpacing.s3,
                EklavyaSpacing.s4,
                EklavyaSpacing.s8,
              ),
              children: [
                // 1. Header: Greeting + Exam Countdown Ring
                DashboardHeaderCountdownCard(
                  greetingName: state.greetingName,
                  isLoading: state.isLoadingToday,
                  today: state.today,
                  errorMessage: state.todayError?.message,
                  onRetry: controller.retryToday,
                ),
                const SizedBox(height: EklavyaSpacing.s4),

                // 2. Concept Wall Banner (shown when a topic is locked)
                if (state.conceptWallActive) ...[
                  DashboardConceptWallBanner(
                    topicName: state.conceptWallTopic,
                    onResolve: () => pushRoute(AppRoutes.childMentor),
                  ),
                  const SizedBox(height: EklavyaSpacing.s4),
                ],

                // 3. Assigned Diagnostic Tests
                DashboardAssignedTestsSection(
                  isLoading: state.isLoadingTests,
                  tests: state.tests,
                  errorMessage: state.testsError?.message,
                  onRetry: controller.retryTests,
                  onTapTest: (test) => pushRoute(
                    AppRoutes.childTestInstructionsPath(test.testId),
                  ),
                ),
                const SizedBox(height: EklavyaSpacing.s4),

                // 4. Daily Dose Sprint Card
                DashboardDailyDoseSection(
                  isLoading: state.isLoadingDose,
                  dose: state.dose,
                  answeredCount: state.doseAnswers.length,
                  doseResult: state.doseResult,
                  errorMessage: state.doseError?.message,
                  onRetry: controller.retryDose,
                  onOpenSprint: () => unawaited(
                    showDashboardDailyDoseSheet(context),
                  ),
                ),
                const SizedBox(height: EklavyaSpacing.s4),

                // 5. Consistency Heatmap (3-month GitHub-style grid + pager)
                DashboardHeatmapSection(
                  isLoading: state.isLoadingHeatmap,
                  months: state.heatmapMonths,
                  selectedMonthIndex: state.selectedHeatmapMonthIndex,
                  onSelectMonth: controller.selectHeatmapMonth,
                  errorMessage: state.heatmapError?.message,
                  onRetry: controller.retryHeatmap,
                ),
                const SizedBox(height: EklavyaSpacing.s4),

                // 6. Weekly League + Top-3 Podium
                DashboardLeagueSection(
                  isLoading: state.isLoadingLeague,
                  league: state.league,
                  errorMessage: state.leagueError?.message,
                  onRetry: controller.retryLeague,
                ),
                const SizedBox(height: EklavyaSpacing.s4),

                // 7. Quick Links
                DashboardQuickLinksSection(
                  onNavigate: pushRoute,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
