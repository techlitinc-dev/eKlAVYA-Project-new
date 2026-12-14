import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/design_system/components/glass_button.dart';
import '../../../../core/design_system/components/glass_card.dart';
import '../../../../core/design_system/components/status_pill.dart';
import '../../../../core/design_system/glass_background.dart';
import '../../../../core/design_system/tokens/colors.dart';
import '../../../../core/design_system/tokens/spacing.dart';
import '../../../../core/design_system/tokens/typography.dart';
import '../../../../router/routes.dart';
import '../../data/dto/exam_dtos.dart';

/// Response-driven scheduling confirmation screen per Phase 08 text.md §9.1.
class ScheduleSuccessPage extends StatelessWidget {
  const ScheduleSuccessPage({
    super.key,
    required this.response,
  });

  final ExamSelectionResponse response;

  String _formatDate(String isoString) {
    try {
      final date = DateTime.parse(isoString);
      const months = [
        'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
        'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
      ];
      return '${date.day} ${months[date.month - 1]} ${date.year}';
    } catch (_) {
      return isoString;
    }
  }

  @override
  Widget build(BuildContext context) {
    final formattedDate = _formatDate(response.examDate);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Test Scheduled'),
        backgroundColor: Colors.transparent,
        elevation: 0,
        automaticallyImplyLeading: false,
      ),
      body: GlassBackground(
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(EklavyaSpacing.space4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: EklavyaSpacing.space4),

                // Success Icon
                Center(
                  child: Container(
                    padding: const EdgeInsets.all(EklavyaSpacing.space4),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: EklavyaColors.success.withValues(alpha: 0.15),
                      border: Border.all(
                        color: EklavyaColors.success.withValues(alpha: 0.4),
                        width: 2,
                      ),
                    ),
                    child: const Icon(
                      Icons.check_circle_rounded,
                      size: 64,
                      color: EklavyaColors.success,
                    ),
                  ),
                ),
                const SizedBox(height: EklavyaSpacing.space4),

                // Primary Success Message (Contract requirement: "Your child can take this test from <scheduled_date>")
                Semantics(
                  header: true,
                  label: 'Your child can take this test from $formattedDate',
                  child: Text(
                    'Your child can take this test from $formattedDate',
                    textAlign: TextAlign.center,
                    style: EklavyaTypography.h2.copyWith(
                      color: EklavyaColors.textPrimary,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(height: EklavyaSpacing.space2),

                // Secondary Details Line (Contract requirement: "180 minutes · 200 questions")
                Text(
                  '180 minutes · 200 questions',
                  textAlign: TextAlign.center,
                  style: EklavyaTypography.body.copyWith(
                    color: EklavyaColors.textSecondary,
                  ),
                ),
                const SizedBox(height: EklavyaSpacing.space4),

                // Diagnostic Test Details Card
                GlassCard(
                  padding: const EdgeInsets.all(EklavyaSpacing.space4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Diagnostic Test ID',
                            style: EklavyaTypography.bodySmall.copyWith(
                              color: EklavyaColors.textSecondary,
                            ),
                          ),
                          const StatusPill(
                            label: 'Scheduled',
                            type: StatusPillType.info,
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Expanded(
                            child: Semantics(
                              label: 'Test ID ${response.diagnosticTestId}',
                              child: Text(
                                response.diagnosticTestId,
                                style: EklavyaTypography.body.copyWith(
                                  fontFamily: 'monospace',
                                  fontWeight: FontWeight.bold,
                                  color: EklavyaColors.secondary,
                                ),
                              ),
                            ),
                          ),
                          IconButton(
                            icon: const Icon(
                              Icons.copy_rounded,
                              size: 18,
                              color: EklavyaColors.textSecondary,
                            ),
                            tooltip: 'Copy ID',
                            onPressed: () {
                              Clipboard.setData(
                                ClipboardData(text: response.diagnosticTestId),
                              );
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('Test ID copied to clipboard'),
                                  duration: Duration(seconds: 2),
                                ),
                              );
                            },
                          ),
                        ],
                      ),
                      const Divider(color: EklavyaColors.glassBorder, height: 24),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Exam Track:',
                            style: EklavyaTypography.body.copyWith(
                              color: EklavyaColors.textSecondary,
                            ),
                          ),
                          Text(
                            response.examType,
                            style: EklavyaTypography.body.copyWith(
                              fontWeight: FontWeight.bold,
                              color: EklavyaColors.textPrimary,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Days Until Exam:',
                            style: EklavyaTypography.body.copyWith(
                              color: EklavyaColors.textSecondary,
                            ),
                          ),
                          Text(
                            '${response.daysUntilExam} days',
                            style: EklavyaTypography.body.copyWith(
                              fontWeight: FontWeight.bold,
                              color: EklavyaColors.secondary,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: EklavyaSpacing.space6),

                // Action 1: View Tests Tracker
                GlassButton(
                  text: 'View tests',
                  variant: GlassButtonVariant.primary,
                  icon: Icons.list_alt_rounded,
                  onPressed: () {
                    if (GoRouter.maybeOf(context) != null) {
                      context.go(
                        AppRoutes.parentScheduledTrackerPath(response.childId),
                      );
                    }
                  },
                ),
                const SizedBox(height: EklavyaSpacing.space2),

                // Action 2: Done -> Return to Dashboard
                GlassButton(
                  text: 'Done',
                  variant: GlassButtonVariant.secondary,
                  onPressed: () {
                    if (GoRouter.maybeOf(context) != null) {
                      context.go(AppRoutes.parentDashboard);
                    }
                  },
                ),
                const SizedBox(height: EklavyaSpacing.space4),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
