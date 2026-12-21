import 'package:material_ui/material_ui.dart';
import '../../../../core/design_system/components/glass_chip.dart';
import '../../../../core/design_system/components/glass_text_field.dart';
import '../../../../core/design_system/tokens/colors.dart';
import '../../../../core/design_system/tokens/spacing.dart';
import '../../../../core/design_system/tokens/typography.dart';
import '../../domain/models/child_profile.dart';

/// Shared form fields (`name`, `age`, `grade` enum, `level` enum) reused across
/// both [ChildCreatePage] and the prefilled edit mode in [ChildProfilePage].
class ChildCoreFormFields extends StatelessWidget {
  const ChildCoreFormFields({
    super.key,
    required this.nameController,
    required this.ageController,
    required this.selectedGrade,
    required this.selectedLevel,
    required this.onGradeChanged,
    required this.onLevelChanged,
    this.onNameChanged,
    this.onAgeChanged,
    this.nameError,
    this.ageError,
    this.gradeError,
    this.levelError,
    this.enabled = true,
  });

  final TextEditingController nameController;
  final TextEditingController ageController;
  final ChildGradeOption? selectedGrade;
  final ChildLevelOption? selectedLevel;
  final ValueChanged<ChildGradeOption> onGradeChanged;
  final ValueChanged<ChildLevelOption> onLevelChanged;
  final ValueChanged<String>? onNameChanged;
  final ValueChanged<String>? onAgeChanged;
  final String? nameError;
  final String? ageError;
  final String? gradeError;
  final String? levelError;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GlassTextField(
          key: const Key('child_name_field'),
          controller: nameController,
          label: 'Student Full Name',
          hint: 'e.g. Aarav Sharma',
          prefixIcon: Icons.person_outline_rounded,
          errorText: nameError,
          isEnabled: enabled,
          onChanged: onNameChanged,
          textInputAction: TextInputAction.next,
        ),
        const SizedBox(height: EklavyaSpacing.s4),
        GlassTextField(
          key: const Key('child_age_field'),
          controller: ageController,
          label: 'Age (6–18 years)',
          hint: 'e.g. 16',
          prefixIcon: Icons.cake_outlined,
          keyboardType: TextInputType.number,
          errorText: ageError,
          isEnabled: enabled,
          onChanged: onAgeChanged,
          textInputAction: TextInputAction.next,
        ),
        const SizedBox(height: EklavyaSpacing.s4),
        Text(
          'Grade / Class',
          style: EklavyaTypography.bodySmall.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: EklavyaSpacing.s2),
        Wrap(
          spacing: EklavyaSpacing.s2,
          runSpacing: EklavyaSpacing.s2,
          children: ChildGradeOption.values.map((option) {
            return GlassChip(
              key: Key('grade_chip_${option.value}'),
              label: option.label,
              selected: selectedGrade == option,
              enabled: enabled,
              onSelected: enabled ? (_) => onGradeChanged(option) : null,
            );
          }).toList(),
        ),
        if (gradeError != null) ...[
          const SizedBox(height: EklavyaSpacing.s1),
          Text(
            gradeError!,
            style: EklavyaTypography.caption.copyWith(
              color: EklavyaColors.dangerText,
            ),
          ),
        ],
        const SizedBox(height: EklavyaSpacing.s4),
        Text(
          'Preparation Level',
          style: EklavyaTypography.bodySmall.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: EklavyaSpacing.s2),
        Wrap(
          spacing: EklavyaSpacing.s2,
          runSpacing: EklavyaSpacing.s2,
          children: ChildLevelOption.values.map((option) {
            return GlassChip(
              key: Key('level_chip_${option.wireValue}'),
              label: option.label,
              selected: selectedLevel == option,
              enabled: enabled,
              onSelected: enabled ? (_) => onLevelChanged(option) : null,
            );
          }).toList(),
        ),
        if (levelError != null) ...[
          const SizedBox(height: EklavyaSpacing.s1),
          Text(
            levelError!,
            style: EklavyaTypography.caption.copyWith(
              color: EklavyaColors.dangerText,
            ),
          ),
        ],
      ],
    );
  }
}
