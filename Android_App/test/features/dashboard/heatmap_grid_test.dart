import 'package:eklavya_app/features/dashboard/domain/models/heatmap_grid.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('heatmap_grid cell math', () {
    test('maps dates to GitHub-style (column, row) coordinates', () {
      // Dec 1, 2026 is Tuesday (weekday = 2 -> offset = 1 from Monday).
      final monthStart = DateTime(2026, 12, 1);

      expect(
        heatmapCellPosition(DateTime(2026, 12, 1), monthStart),
        const HeatmapCellPosition(column: 0, row: 1),
      );
      expect(
        heatmapCellPosition(DateTime(2026, 12, 6), monthStart),
        const HeatmapCellPosition(column: 0, row: 6), // Sunday row 6
      );
      expect(
        heatmapCellPosition(DateTime(2026, 12, 7), monthStart),
        const HeatmapCellPosition(column: 1, row: 0), // Monday week 1
      );
      expect(
        heatmapCellPosition(DateTime(2026, 12, 31), monthStart),
        const HeatmapCellPosition(column: 4, row: 3), // Thursday week 4
      );
      expect(heatmapWeekColumns(2026, 12), 5);
    });

    test('computes 6-column months & leap-year February correctly', () {
      // Aug 2026 starts on Saturday (offset = 5, 31 days -> 36 slots -> 6 cols)
      expect(heatmapWeekColumns(2026, 8), 6);
      expect(daysInCalendarMonth(2024, 2), 29);
      expect(daysInCalendarMonth(2026, 2), 28);
    });

    test('recentThreeMonthKeys handles year rollover', () {
      expect(
        recentThreeMonthKeys(DateTime(2026, 1, 15)),
        ['2025-11', '2025-12', '2026-01'],
      );
      expect(
        recentThreeMonthKeys(DateTime(2026, 12, 18)),
        ['2026-10', '2026-11', '2026-12'],
      );
    });
  });
}
