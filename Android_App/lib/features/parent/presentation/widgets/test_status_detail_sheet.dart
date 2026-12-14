import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/design_system/components/glass_button.dart';
import '../../../../core/design_system/components/glass_card.dart';
import '../../../../core/design_system/components/status_pill.dart';
import '../../../../core/design_system/tokens/colors.dart';
import '../../../../core/design_system/tokens/spacing.dart';
import '../../../../core/design_system/tokens/typography.dart';
import '../../../../router/routes.dart';
import '../../../child/data/dto/child_home_dtos.dart';

/// Modal bottom sheet displaying detailed metadata and actions for a selected test (Phase 08 text.md §9.2).
class TestStatusDetailSheet extends StatelessWidget {
  const TestStatusDetailSheet({
    super.key,
    required this.test,
  });

  final TestMetadata test;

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
    final isCompleted = test.normalizedStatus == 'completed';
    final isUpcoming = test.normalizedStatus == 'scheduled' ||
        test.normalizedStatus == 'pending' ||
        test.normalizedStatus == 'in_progress';

    return Container(
      padding: const EdgeInsets.all(EklavyaSpacing.space4),
      decoration: const BoxDecoration(
        color: EklavyaColors.glassBgGradientMid,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Grab handle
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: EklavyaSpacing.space3),
                  decoration: BoxDecoration(
                    color: EklavyaColors.glassBorder,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),

              // Header: Exam Type & Status
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      '${test.examType} Diagnostic Test',
                      style: EklavyaTypography.h2.copyWith(
                        color: EklavyaColors.textPrimary,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const SizedBox(width: EklavyaSpacing.space2),
                  StatusPill(
                    label: _formatStatusLabel(test.status),
                    type: _resolvePillType(test.status),
                  ),
                ],
              ),
              const SizedBox(height: EklavyaSpacing.space3),

              // Details Card
              GlassCard(
                padding: const EdgeInsets.all(EklavyaSpacing.space3),
                child: Column(
                  children: [
                    _buildRow(
                      label: 'Test ID',
                      value: test.testId,
                      canCopy: true,
                      context: context,
                    ),
                    const Divider(color: EklavyaColors.glassBorder, height: 16),
                    _buildRow(label: 'Exam Track', value: test.examType),
                    if (test.generationDate != null) ...[
                      const Divider(color: EklavyaColors.glassBorder, height: 16),
                      _buildRow(
                        label: 'Scheduled',
                        value: test.generationDate!,
                      ),
                    ],
                    if (test.startDate != null) ...[
                      const Divider(color: EklavyaColors.glassBorder, height: 16),
                      _buildRow(label: 'Started At', value: test.startDate!),
                    ],
                    if (test.submissionDate != null) ...[
                      const Divider(color: EklavyaColors.glassBorder, height: 16),
                      _buildRow(
                        label: 'Submitted At',
                        value: test.submissionDate!,
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: EklavyaSpacing.space3),

              // How the child starts explainer for scheduled/pending
              if (isUpcoming) ...[
                GlassCard(
                  padding: const EdgeInsets.all(EklavyaSpacing.space3),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(
                            Icons.school_rounded,
                            size: 18,
                            color: EklavyaColors.secondary,
                          ),
                          const SizedBox(width: EklavyaSpacing.space2),
                          Expanded(
                            child: Text(
                              'How the child starts this test',
                              style: EklavyaTypography.body.copyWith(
                                fontWeight: FontWeight.bold,
                                color: EklavyaColors.textPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Your student logs in using their student credentials on the Child Dashboard. '
                        'Under "Upcoming Tests", tapping this test begins the diagnostic session.',
                        style: EklavyaTypography.bodySmall.copyWith(
                          color: EklavyaColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: EklavyaSpacing.space3),
              ],

              // Actions
              if (isCompleted)
                GlassButton(
                  text: 'View results',
                  variant: GlassButtonVariant.primary,
                  icon: Icons.insights_rounded,
                  onPressed: () {
                    Navigator.of(context).pop();
                    if (GoRouter.maybeOf(context) != null) {
                      context.go(AppRoutes.parentResultsPath(test.testId));
                    }
                  },
                ),

              const SizedBox(height: EklavyaSpacing.space2),

              // Close action
              GlassButton(
                text: 'Close',
                variant: GlassButtonVariant.ghost,
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRow({
    required String label,
    required String value,
    bool canCopy = false,
    BuildContext? context,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: EklavyaTypography.bodySmall.copyWith(
            color: EklavyaColors.textSecondary,
          ),
        ),
        const SizedBox(width: EklavyaSpacing.space2),
        Flexible(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  value,
                  overflow: TextOverflow.ellipsis,
                  style: EklavyaTypography.body.copyWith(
                    fontWeight: FontWeight.w600,
                    color: EklavyaColors.textPrimary,
                  ),
                ),
              ),
              if (canCopy && context != null) ...[
                const SizedBox(width: 4),
                GestureDetector(
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: value));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Copied to clipboard'),
                        duration: Duration(seconds: 1),
                      ),
                    );
                  },
                  child: const Icon(
                    Icons.copy_rounded,
                    size: 14,
                    color: EklavyaColors.textSecondary,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
