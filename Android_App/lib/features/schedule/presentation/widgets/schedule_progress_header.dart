import 'package:material_ui/material_ui.dart';

import '../../../../core/design_system/components/glass_card.dart';
import '../../../../core/design_system/tokens/colors.dart';
import '../../../../core/design_system/tokens/spacing.dart';
import '../../../../core/design_system/tokens/typography.dart';
import '../../data/dto/schedule_dtos.dart';

/// Progress summary header showing completion ring, days completed, streak, and exam countdown
/// (Phase 11 text.md §5.2).
class ScheduleProgressHeader extends StatelessWidget {
  const ScheduleProgressHeader({
    super.key,
    required this.schedule,
    this.summary,
  });

  final Schedule schedule;
  final ProgressSummary? summary;

  @override
  Widget build(BuildContext context) {
    // Derive metrics: preference to summary, fallback to local schedule fields
    final totalDays = summary?.totalDays ?? (schedule.totalDays > 0 ? schedule.totalDays : schedule.days.length);
    final completedDays = summary?.daysCompleted ??
        schedule.days.where((d) => d.completed || d.completionPercentage >= 100.0).length;
    final percentage = (summary != null && summary!.completionPercentage > 0.0)
        ? summary!.completionPercentage
        : (totalDays > 0 ? (completedDays / totalDays) * 100.0 : 0.0);

    final streak = summary?.currentStudyStreak ?? 0;
    final daysUntilExam = summary != null && summary!.daysUntilExam > 0
        ? summary!.daysUntilExam
        : _calculateDaysUntilExam(schedule.examDate);

    return Semantics(
      label: 'Study progress ${percentage.toStringAsFixed(1)} percent, $completedDays of $totalDays days completed',
      child: GlassCard(
        child: Column(
          children: [
            Row(
              children: [
                // Circular Progress Ring
                SizedBox(
                  width: 72,
                  height: 72,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      CircularProgressIndicator(
                        value: (percentage / 100.0).clamp(0.0, 1.0),
                        strokeWidth: 6,
                        backgroundColor: EklavyaColors.glassSurface,
                        valueColor: const AlwaysStoppedAnimation<Color>(
                          EklavyaColors.primaryVariant,
                        ),
                      ),
                      Text(
                        '${percentage.toStringAsFixed(0)}%',
                        style: EklavyaTypography.h2.copyWith(
                          color: EklavyaColors.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: EklavyaSpacing.space4),
                // Days Completed & Exam info
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Days Completed',
                        style: EklavyaTypography.caption.copyWith(
                          color: EklavyaColors.textSecondary,
                        ),
                      ),
                      Text(
                        '$completedDays / $totalDays Days',
                        style: EklavyaTypography.h2,
                      ),
                      const SizedBox(height: EklavyaSpacing.space1),
                      Text(
                        'Target Exam: ${schedule.examType}',
                        style: EklavyaTypography.caption.copyWith(
                          color: EklavyaColors.secondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const Divider(height: EklavyaSpacing.space4, color: EklavyaColors.glassBorder),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _buildStatItem(
                  icon: Icons.local_fire_department,
                  iconColor: Colors.orangeAccent,
                  label: 'Study Streak',
                  value: '$streak Days',
                ),
                _buildStatItem(
                  icon: Icons.hourglass_bottom,
                  iconColor: EklavyaColors.primaryVariant,
                  label: 'Exam In',
                  value: daysUntilExam != null ? '$daysUntilExam Days' : 'Soon',
                ),
                _buildStatItem(
                  icon: Icons.access_time,
                  iconColor: EklavyaColors.secondary,
                  label: 'Daily Target',
                  value: '${schedule.dailyStudyHours.toStringAsFixed(1)} hrs',
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatItem({
    required IconData icon,
    required Color iconColor,
    required String label,
    required String value,
  }) {
    return Column(
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: iconColor),
            const SizedBox(width: EklavyaSpacing.space1),
            Text(
              value,
              style: EklavyaTypography.body.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
        Text(
          label,
          style: EklavyaTypography.caption.copyWith(
            color: EklavyaColors.textSecondary,
          ),
        ),
      ],
    );
  }

  int? _calculateDaysUntilExam(String examDateStr) {
    try {
      final examDate = DateTime.parse(examDateStr);
      final now = DateTime.now();
      final diff = examDate.difference(DateTime(now.year, now.month, now.day)).inDays;
      return diff >= 0 ? diff : 0;
    } catch (_) {
      return null;
    }
  }
}
