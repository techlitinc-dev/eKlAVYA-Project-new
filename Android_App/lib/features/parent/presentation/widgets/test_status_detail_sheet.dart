import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/design_system/components/glass_button.dart';
import '../../../../core/design_system/components/glass_card.dart';
import '../../../../core/design_system/components/status_pill.dart';
import '../../../../core/design_system/tokens/colors.dart';
import '../../../../core/design_system/tokens/spacing.dart';
import '../../../../core/design_system/tokens/typography.dart';
import '../../../../core/utils/text_formatter.dart';
import '../../../../router/routes.dart';
import '../../../child/data/dto/child_home_dtos.dart';

/// Modal bottom sheet displaying detailed metadata and actions for a selected test (Phase 08 text.md §9.2).
class TestStatusDetailSheet extends StatefulWidget {
  const TestStatusDetailSheet({
    super.key,
    required this.test,
    this.onReschedule,
  });

  final TestMetadata test;
  final Future<String?> Function(DateTime newDate)? onReschedule;

  @override
  State<TestStatusDetailSheet> createState() => _TestStatusDetailSheetState();
}

class _TestStatusDetailSheetState extends State<TestStatusDetailSheet> {
  bool _isSavingDate = false;

  TestMetadata get test => widget.test;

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
                      '${EklavyaTextFormatter.formatExam(test.examType)} Diagnostic Test',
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
                    _buildRow(
                      label: 'Exam Track',
                      value: EklavyaTextFormatter.formatExam(test.examType),
                    ),
                    if ((test.scheduledDate ?? test.generationDate) != null) ...[
                      const Divider(color: EklavyaColors.glassBorder, height: 16),
                      _buildRow(
                        label: 'Scheduled',
                        value: EklavyaTextFormatter.formatDate(
                          test.scheduledDate ?? test.generationDate,
                          includeTime: true,
                        ),
                      ),
                    ],
                    if (test.startDate != null) ...[
                      const Divider(color: EklavyaColors.glassBorder, height: 16),
                      _buildRow(
                        label: 'Started At',
                        value: EklavyaTextFormatter.formatDate(
                          test.startDate,
                          includeTime: true,
                        ),
                      ),
                    ],
                    if (test.submissionDate != null) ...[
                      const Divider(color: EklavyaColors.glassBorder, height: 16),
                      _buildRow(
                        label: 'Submitted At',
                        value: EklavyaTextFormatter.formatDate(
                          test.submissionDate,
                          includeTime: true,
                        ),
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
              if ((test.normalizedStatus == 'scheduled' ||
                      test.normalizedStatus == 'pending') &&
                  widget.onReschedule != null) ...[
                GlassButton(
                  key: const Key('edit_scheduled_date_btn'),
                  text: _isSavingDate
                      ? 'Updating Schedule…'
                      : 'Edit Scheduled Date & Time',
                  variant: GlassButtonVariant.secondary,
                  icon: Icons.edit_calendar_rounded,
                  isLoading: _isSavingDate,
                  onPressed: _isSavingDate ? null : _pickAndSaveDate,
                ),
                const SizedBox(height: EklavyaSpacing.space2),
              ],
              if (isCompleted)
                GlassButton(
                  text: 'View results',
                  variant: GlassButtonVariant.primary,
                  icon: Icons.insights_rounded,
                  onPressed: () {
                    Navigator.of(context).pop();
                    if (GoRouter.maybeOf(context) != null) {
                      final target = test.studentId.isNotEmpty
                          ? AppRoutes.parentResultsChildPath(test.studentId)
                          : AppRoutes.parentResults;
                      context.go(target);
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

  Future<void> _pickAndSaveDate() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final rawCurrent = test.scheduledDate ?? test.generationDate;
    final parsed = rawCurrent != null ? DateTime.tryParse(rawCurrent)?.toLocal() : null;
    final initial = parsed != null && !parsed.isBefore(today)
        ? DateTime(parsed.year, parsed.month, parsed.day)
        : today.add(const Duration(days: 1));
    final initialTime = parsed != null
        ? TimeOfDay(hour: parsed.hour, minute: parsed.minute)
        : const TimeOfDay(hour: 9, minute: 0);

    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: today,
      lastDate: today.add(const Duration(days: 365)),
    );
    if (picked == null || !mounted) return;

    final pickedTime = await showTimePicker(
      context: context,
      initialTime: initialTime,
    );
    if (pickedTime == null || !mounted) return;

    final combined = DateTime(
      picked.year,
      picked.month,
      picked.day,
      pickedTime.hour,
      pickedTime.minute,
    );

    setState(() => _isSavingDate = true);
    final err = await widget.onReschedule!(combined);
    if (!mounted) return;
    setState(() => _isSavingDate = false);

    if (err == null) {
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Diagnostic test rescheduled to ${EklavyaTextFormatter.formatDate(combined.toIso8601String(), includeTime: true)}',
          ),
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(err)),
      );
    }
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
