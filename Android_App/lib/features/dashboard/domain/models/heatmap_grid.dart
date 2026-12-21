import 'package:material_ui/material_ui.dart';

/// 5-level emerald scale matching the web consistency heatmap tokens.
const List<Color> kHeatmapEmeraldScale = <Color>[
  Color(0x146D45C6), // Level 0: inactive tinted glass cell
  Color(0xFFA7F3D0), // Level 1: low activity (emerald-200)
  Color(0xFF34D399), // Level 2: moderate activity (emerald-400)
  Color(0xFF10B981), // Level 3: target met (emerald-500)
  Color(0xFF047857), // Level 4: high streak (emerald-700)
];

/// Immutable `(column, row)` coordinates in a GitHub-style calendar grid.
///
/// `column` is the zero-based week index (`0..5` left-to-right).
/// `row` is the zero-based weekday (`0 = Monday .. 6 = Sunday` top-to-bottom).
@immutable
class HeatmapCellPosition {
  const HeatmapCellPosition({
    required this.column,
    required this.row,
  });

  final int column;
  final int row;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is HeatmapCellPosition &&
          runtimeType == other.runtimeType &&
          column == other.column &&
          row == other.row;

  @override
  int get hashCode => Object.hash(column, row);

  @override
  String toString() => 'HeatmapCellPosition(column: $column, row: $row)';
}

/// Computes the GitHub-style `(column, row)` cell coordinates for [date] within
/// the calendar month of [monthStart].
HeatmapCellPosition heatmapCellPosition(DateTime date, DateTime monthStart) {
  final normalizedStart = DateTime(monthStart.year, monthStart.month, 1);
  final normalizedDate = DateTime(date.year, date.month, date.day);
  final firstWeekdayOffset = normalizedStart.weekday - DateTime.monday;
  final dayOffset = normalizedDate.difference(normalizedStart).inDays;
  final slot = firstWeekdayOffset + dayOffset;
  return HeatmapCellPosition(
    column: slot ~/ 7,
    row: slot % 7,
  );
}

/// Computes the total number of week columns required to render [year]/[month].
int heatmapWeekColumns(int year, int month) {
  final firstDay = DateTime(year, month, 1);
  final offset = firstDay.weekday - DateTime.monday;
  final totalDays = daysInCalendarMonth(year, month);
  return (offset + totalDays + 6) ~/ 7;
}

/// Returns the number of days in [year]/[month].
int daysInCalendarMonth(int year, int month) {
  return DateTime(year, month + 1, 0).day;
}

/// Returns the last 3 `YYYY-MM` month keys in chronological order (`[m-2, m-1, m]`).
List<String> recentThreeMonthKeys([DateTime? anchor]) {
  final now = anchor ?? DateTime.now();
  return List<String>.generate(3, (index) {
    final target = DateTime(now.year, now.month - (2 - index), 1);
    final mm = target.month.toString().padLeft(2, '0');
    return '${target.year}-$mm';
  });
}

/// Parses a `YYYY-MM` month string into the first day of that month.
DateTime? parseMonthKey(String monthKey) {
  final parts = monthKey.split('-');
  if (parts.length != 2) return null;
  final year = int.tryParse(parts[0]);
  final month = int.tryParse(parts[1]);
  if (year == null || month == null || month < 1 || month > 12) return null;
  return DateTime(year, month, 1);
}
