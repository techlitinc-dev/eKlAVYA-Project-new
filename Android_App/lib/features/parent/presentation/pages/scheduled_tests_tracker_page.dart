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
import '../../../schedule/presentation/widgets/parent_child_switcher.dart';
import '../controllers/parent_dashboard_controller.dart';
import '../controllers/scheduled_tests_tracker_controller.dart';
import '../widgets/test_status_detail_sheet.dart';

/// Screen for tracking scheduled diagnostic tests for a child per Phase 08 text.md §9.2.
class ScheduledTestsTrackerPage extends ConsumerStatefulWidget {
  const ScheduledTestsTrackerPage({
    super.key,
    this.childId,
  });

  final String? childId;

  @override
  ConsumerState<ScheduledTestsTrackerPage> createState() =>
      _ScheduledTestsTrackerPageState();
}

class _ScheduledTestsTrackerPageState
    extends ConsumerState<ScheduledTestsTrackerPage> {
  String? _overrideChildId;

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
    // Resolve child ID from switcher override, route parameter, or parent dashboard state.
    final fallbackChildId = widget.childId != null && widget.childId!.isNotEmpty
        ? widget.childId
        : ref.watch(parentDashboardControllerProvider).childId;
    final effectiveChildId = _overrideChildId ?? fallbackChildId;

    final state = ref.watch(scheduledTestsTrackerControllerProvider(effectiveChildId));
    final controller =
        ref.read(scheduledTestsTrackerControllerProvider(effectiveChildId).notifier);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Scheduled Tests'),
        backgroundColor: Colors.transparent,
        elevation: 0,
        actions: [
          IconButton(
            key: const Key('scheduled_tests_tracker_refresh_button'),
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Refresh Tests',
            onPressed: controller.loadTests,
          ),
        ],
      ),
      body: GlassBackground(
        child: SafeArea(
          child: state.isLoading
              ? const Center(
                  child: CircularProgressIndicator(
                    color: EklavyaColors.secondary,
                  ),
                )
              : state.errorMessage != null
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(EklavyaSpacing.space4),
                        child: ErrorState(
                          message: state.errorMessage!,
                          onRetry: controller.loadTests,
                        ),
                      ),
                    )
                  : state.tests.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(EklavyaSpacing.space4),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const EmptyState(
                                  title: 'No Tests Scheduled Yet',
                                  message:
                                      'No diagnostic tests have been scheduled for this student.',
                                  icon: Icons.event_note_rounded,
                                ),
                                const SizedBox(height: EklavyaSpacing.space4),
                                GlassButton(
                                  text: 'Schedule Diagnostic Test',
                                  variant: GlassButtonVariant.primary,
                                  icon: Icons.add_circle_outline_rounded,
                                  onPressed: () {
                                    if (GoRouter.maybeOf(context) != null) {
                                      context.go(
                                        AppRoutes.parentScheduleTestPath(effectiveChildId),
                                      );
                                    }
                                  },
                                ),
                              ],
                            ),
                          ),
                        )
                      : RefreshIndicator(
                          onRefresh: controller.loadTests,
                          color: EklavyaColors.secondary,
                          child: ListView(
                            padding: const EdgeInsets.all(EklavyaSpacing.space4),
                            children: [
                              ParentChildSwitcher(
                                selectedChildId: effectiveChildId ?? '',
                                onSelectChild: (nextId) =>
                                    setState(() => _overrideChildId = nextId),
                              ),
                              for (final test in state.tests) ...[
                                Padding(
                                  padding: const EdgeInsets.only(
                                      bottom: EklavyaSpacing.space2),
                                  child: Semantics(
                                    button: true,
                                    label:
                                        '${test.examType} test, status ${_formatStatusLabel(test.status)}',
                                    child: GestureDetector(
                                      onTap: () {
                                        showModalBottomSheet(
                                          context: context,
                                          backgroundColor: Colors.transparent,
                                          isScrollControlled: true,
                                          builder: (_) => TestStatusDetailSheet(
                                            test: test,
                                            onReschedule: (newDate) =>
                                                controller.rescheduleTest(
                                              testId: test.testId,
                                              newDate: newDate,
                                            ),
                                          ),
                                        );
                                      },
                                      child: GlassCard(
                                        padding: const EdgeInsets.all(
                                            EklavyaSpacing.space3),
                                        child: Row(
                                          children: [
                                            Container(
                                              padding: const EdgeInsets.all(
                                                  EklavyaSpacing.space2),
                                              decoration: BoxDecoration(
                                                shape: BoxShape.circle,
                                                color: EklavyaColors
                                                    .glassSurfaceStrong,
                                                border: Border.all(
                                                  color: EklavyaColors.secondary
                                                      .withValues(alpha: 0.3),
                                                ),
                                              ),
                                              child: const Icon(
                                                Icons.quiz_outlined,
                                                size: 20,
                                                color: EklavyaColors.secondary,
                                              ),
                                            ),
                                            const SizedBox(
                                                width: EklavyaSpacing.space3),
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    '${test.examType} Diagnostic Test',
                                                    style: EklavyaTypography.body
                                                        .copyWith(
                                                      fontWeight: FontWeight.bold,
                                                      color: EklavyaColors
                                                          .textPrimary,
                                                    ),
                                                  ),
                                                  const SizedBox(height: 4),
                                                  Text(
                                                    'ID: ${test.testId}',
                                                    style: EklavyaTypography
                                                        .bodySmall
                                                        .copyWith(
                                                      fontFamily: 'monospace',
                                                      color: EklavyaColors
                                                          .textSecondary,
                                                    ),
                                                  ),
                                                  if ((test.scheduledDate ??
                                                          test.generationDate) !=
                                                      null) ...[
                                                    const SizedBox(height: 2),
                                                    Text(
                                                      'Scheduled: ${EklavyaTextFormatter.formatDate(test.scheduledDate ?? test.generationDate)}',
                                                      style: EklavyaTypography
                                                          .bodySmall
                                                          .copyWith(
                                                        color: EklavyaColors
                                                            .textSecondary,
                                                      ),
                                                    ),
                                                  ],
                                                ],
                                              ),
                                            ),
                                            const SizedBox(
                                                width: EklavyaSpacing.space2),
                                            StatusPill(
                                              label: _formatStatusLabel(
                                                  test.status),
                                              type: _resolvePillType(
                                                  test.status),
                                            ),
                                            const SizedBox(
                                                width: EklavyaSpacing.space1),
                                            const Icon(
                                              Icons.chevron_right_rounded,
                                              color:
                                                  EklavyaColors.textSecondary,
                                              size: 20,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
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
