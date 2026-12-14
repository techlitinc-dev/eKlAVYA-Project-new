import 'package:material_ui/material_ui.dart';

import '../../../../core/design_system/tokens/colors.dart';
import '../../../../core/design_system/tokens/spacing.dart';
import '../../../../core/design_system/tokens/typography.dart';

enum DayFilterType {
  all,
  revision,
  practice,
  buffer,
}

/// Filter bar providing category chips for Schedule Day types (Phase 11 text.md §5.2).
class DayFilterBar extends StatelessWidget {
  const DayFilterBar({
    super.key,
    required this.selectedFilter,
    required this.onFilterSelected,
    this.revisionCount = 0,
    this.practiceCount = 0,
    this.bufferCount = 0,
  });

  final DayFilterType selectedFilter;
  final ValueChanged<DayFilterType> onFilterSelected;
  final int revisionCount;
  final int practiceCount;
  final int bufferCount;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: EklavyaSpacing.space4),
      child: Row(
        children: [
          _buildChip('All', DayFilterType.all),
          const SizedBox(width: EklavyaSpacing.space2),
          _buildChip('Revision ($revisionCount)', DayFilterType.revision),
          const SizedBox(width: EklavyaSpacing.space2),
          _buildChip('Practice ($practiceCount)', DayFilterType.practice),
          const SizedBox(width: EklavyaSpacing.space2),
          _buildChip('Buffer ($bufferCount)', DayFilterType.buffer),
        ],
      ),
    );
  }

  Widget _buildChip(String label, DayFilterType filter) {
    final isSelected = selectedFilter == filter;
    return Semantics(
      button: true,
      selected: isSelected,
      label: 'Filter $label',
      child: ChoiceChip(
        label: Text(
          label,
          style: EklavyaTypography.caption.copyWith(
            color: isSelected ? Colors.black : EklavyaColors.textPrimary,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
          ),
        ),
        selected: isSelected,
        selectedColor: EklavyaColors.primaryVariant,
        backgroundColor: EklavyaColors.glassSurface.withValues(alpha: 0.6),
        side: BorderSide(
          color: isSelected ? EklavyaColors.primaryVariant : EklavyaColors.glassBorder,
        ),
        onSelected: (_) => onFilterSelected(filter),
      ),
    );
  }
}
