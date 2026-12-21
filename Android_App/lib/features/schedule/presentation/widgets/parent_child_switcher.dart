import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/design_system/components/glass_card.dart';
import '../../../../core/design_system/tokens/colors.dart';
import '../../../../core/design_system/tokens/spacing.dart';
import '../../../../core/design_system/tokens/typography.dart';
import '../providers/schedule_providers.dart';

/// Shared multi-child switcher displayed on Parent schedule screens when more than
/// one linked child exists (Task 8.4).
class ParentChildSwitcher extends ConsumerWidget {
  const ParentChildSwitcher({
    super.key,
    required this.selectedChildId,
    required this.onSelectChild,
  });

  final String selectedChildId;
  final ValueChanged<String> onSelectChild;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final childrenAsync = ref.watch(parentLinkedChildrenProvider);
    final children = childrenAsync.asData?.value ?? const <Map<String, dynamic>>[];
    if (children.length <= 1) {
      return const SizedBox.shrink();
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: EklavyaSpacing.space3),
      child: GlassCard(
        key: const Key('schedule_parent_child_selector'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Student',
              style: EklavyaTypography.caption.copyWith(
                color: EklavyaColors.textSecondary,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: EklavyaSpacing.space2),
            Wrap(
              spacing: EklavyaSpacing.space2,
              runSpacing: EklavyaSpacing.space2,
              children: [
                for (final child in children)
                  Builder(
                    builder: (context) {
                      final id =
                          (child['child_id'] ?? child['student_id'] ?? '').toString();
                      final name = child['name']?.toString().trim();
                      final label = (name != null && name.isNotEmpty) ? name : id;
                      final isSelected = id == selectedChildId;
                      return ChoiceChip(
                        key: ValueKey<String>('schedule_child_chip_$id'),
                        label: Text(label),
                        selected: isSelected,
                        selectedColor: EklavyaColors.primary.withAlpha(0x38),
                        onSelected: (_) {
                          if (id.isNotEmpty && id != selectedChildId) {
                            onSelectChild(id);
                          }
                        },
                      );
                    },
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
