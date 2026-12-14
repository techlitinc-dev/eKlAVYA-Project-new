import 'package:material_ui/material_ui.dart';

import '../../../../core/design_system/tokens/colors.dart';
import '../../../../core/design_system/tokens/spacing.dart';
import '../../../../core/design_system/tokens/typography.dart';
import '../../data/dto/schedule_dtos.dart';

/// Horizontal strip showing 7 schedule days at a time with completion indicators
/// (Phase 11 text.md §5.2 & §6).
class WeekStripView extends StatelessWidget {
  const WeekStripView({
    super.key,
    required this.days,
    required this.selectedDayNumber,
    required this.onDaySelected,
  });

  final List<ScheduleDay> days;
  final int selectedDayNumber;
  final ValueChanged<int> onDaySelected;

  @override
  Widget build(BuildContext context) {
    if (days.isEmpty) return const SizedBox.shrink();

    return SizedBox(
      height: 76,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: EklavyaSpacing.space4),
        itemCount: days.length,
        separatorBuilder: (_, _) => const SizedBox(width: EklavyaSpacing.space2),
        itemBuilder: (context, index) {
          final day = days[index];
          final isSelected = day.dayNumber == selectedDayNumber;
          final isCompleted = day.completed || day.completionPercentage >= 100.0;

          // Parse day name and short date
          String dayName = 'D${day.dayNumber}';
          String dateLabel = '';
          try {
            final parsed = DateTime.parse(day.scheduleDate);
            final weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
            dayName = weekdays[parsed.weekday - 1];
            dateLabel = '${parsed.day}';
          } catch (_) {
            dateLabel = '${day.dayNumber}';
          }

          final semanticsLabel =
              'Day ${day.dayNumber}, $dayName $dateLabel, ${day.topics.length} topics, ${isCompleted ? "completed" : "pending"}';

          return Semantics(
            button: true,
            selected: isSelected,
            label: semanticsLabel,
            child: InkWell(
              onTap: () => onDaySelected(day.dayNumber),
              borderRadius: BorderRadius.circular(12),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: 54,
                padding: const EdgeInsets.symmetric(vertical: EklavyaSpacing.space2),
                decoration: BoxDecoration(
                  color: isSelected
                      ? EklavyaColors.primaryVariant.withValues(alpha: 0.2)
                      : EklavyaColors.glassSurface.withValues(alpha: 0.4),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: isSelected
                        ? EklavyaColors.primaryVariant
                        : (isCompleted
                            ? EklavyaColors.success.withValues(alpha: 0.5)
                            : EklavyaColors.glassBorder),
                    width: isSelected ? 2 : 1,
                  ),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      dayName,
                      style: EklavyaTypography.caption.copyWith(
                        color: isSelected
                            ? EklavyaColors.primaryVariant
                            : EklavyaColors.textSecondary,
                        fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      dateLabel,
                      style: EklavyaTypography.body.copyWith(
                        fontWeight: FontWeight.bold,
                        color: isSelected ? EklavyaColors.textPrimary : EklavyaColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    if (isCompleted)
                      const Icon(
                        Icons.check_circle,
                        size: 14,
                        color: EklavyaColors.success,
                      )
                    else
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: isSelected
                              ? EklavyaColors.primaryVariant
                              : EklavyaColors.textDisabled,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
