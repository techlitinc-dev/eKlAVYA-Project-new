import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/design_system/components/glass_bottom_sheet.dart';
import '../../../../core/design_system/components/glass_button.dart';
import '../../../../core/design_system/components/glass_card.dart';
import '../../../../core/design_system/components/status_pill.dart';
import '../../../../core/design_system/tokens/colors.dart';
import '../../../../core/design_system/tokens/spacing.dart';
import '../../../../core/design_system/tokens/typography.dart';

/// Opens the read-only student "Ask parent to upgrade" info sheet (`Task 13.5`).
///
/// Students never initiate payments directly; this sheet renders the usage
/// meter and copyable parent instructions (`/parent/billing`).
Future<void> showStudentUpgradeSheet(
  BuildContext context, {
  required String featureName,
  required int usedCount,
  required int limitCount,
  String? resetLabel,
}) {
  return showGlassBottomSheet<void>(
    context: context,
    title: 'Ask Parent to Upgrade',
    child: StudentUpgradeSheet(
      featureName: featureName,
      usedCount: usedCount,
      limitCount: limitCount,
      resetLabel: resetLabel,
    ),
  );
}

class StudentUpgradeSheet extends StatelessWidget {
  const StudentUpgradeSheet({
    super.key,
    required this.featureName,
    required this.usedCount,
    required this.limitCount,
    this.resetLabel,
  });

  final String featureName;
  final int usedCount;
  final int limitCount;
  final String? resetLabel;

  String get parentActionText =>
      'Hi! I reached my $featureName limit ($usedCount/$limitCount) on eKlAVYA. '
      'Please open Parent Portal -> Billing & Plan (/parent/billing) to upgrade.';

  @override
  Widget build(BuildContext context) {
    final safeLimit = limitCount > 0 ? limitCount : 1;
    final fraction = (usedCount / safeLimit).clamp(0.0, 1.0);
    final exhausted = usedCount >= limitCount && limitCount > 0;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GlassCard(
          key: const Key('student_usage_meter_card'),
          padding: const EdgeInsets.all(EklavyaSpacing.space3),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      featureName,
                      style: EklavyaTypography.body.copyWith(
                        fontWeight: FontWeight.bold,
                        color: EklavyaColors.textPrimary,
                      ),
                    ),
                  ),
                  StatusPill(
                    label: exhausted ? 'LIMIT REACHED' : 'FREE TIER',
                    type: exhausted
                        ? StatusPillType.warning
                        : StatusPillType.info,
                  ),
                ],
              ),
              const SizedBox(height: EklavyaSpacing.space2),
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: LinearProgressIndicator(
                  key: const Key('student_usage_progress'),
                  value: fraction,
                  minHeight: 8,
                  backgroundColor: EklavyaColors.glassSurface,
                  valueColor: AlwaysStoppedAnimation<Color>(
                    exhausted ? EklavyaColors.warning : EklavyaColors.primary,
                  ),
                ),
              ),
              const SizedBox(height: EklavyaSpacing.space1),
              Text(
                '$usedCount / $limitCount used${resetLabel != null ? ' • $resetLabel' : ''}',
                style: EklavyaTypography.caption.copyWith(
                  color: EklavyaColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: EklavyaSpacing.space3),
        GlassCard(
          key: const Key('student_parent_deeplink_card'),
          padding: const EdgeInsets.all(EklavyaSpacing.space3),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Parent-initiated upgrade only',
                style: EklavyaTypography.bodySmall.copyWith(
                  fontWeight: FontWeight.bold,
                  color: EklavyaColors.textPrimary,
                ),
              ),
              const SizedBox(height: EklavyaSpacing.space1),
              Text(
                parentActionText,
                style: EklavyaTypography.caption.copyWith(
                  color: EklavyaColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: EklavyaSpacing.space3),
        GlassButton(
          key: const Key('student_copy_parent_btn'),
          text: 'Copy message for parent',
          variant: GlassButtonVariant.primary,
          fullWidth: true,
          icon: Icons.copy_rounded,
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: parentActionText));
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Copied upgrade instructions for your parent'),
                ),
              );
            }
          },
        ),
      ],
    );
  }
}
