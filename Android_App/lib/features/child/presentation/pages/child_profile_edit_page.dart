import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/design_system/components/error_state.dart';
import '../../../../core/design_system/components/glass_button.dart';
import '../../../../core/design_system/components/glass_card.dart';
import '../../../../core/design_system/components/glass_chip.dart';
import '../../../../core/design_system/components/glass_text_field.dart';
import '../../../../core/design_system/glass_background.dart';
import '../../../../core/design_system/tokens/colors.dart';
import '../../../../core/design_system/tokens/spacing.dart';
import '../../../../core/design_system/tokens/typography.dart';
import '../../data/dto/child_profile_dtos.dart';
import '../controllers/child_profile_edit_controller.dart';

/// Screen for editing mutable child profile fields per Phase 06 text.md §10.3.
/// Strictly updates name, age, grade, and currentLevel via PUT (E3).
/// Username and password reset are non-editable.
class ChildProfileEditPage extends ConsumerStatefulWidget {
  const ChildProfileEditPage({
    super.key,
    required this.profile,
  });

  final ChildProfileResponse profile;

  @override
  ConsumerState<ChildProfileEditPage> createState() => _ChildProfileEditPageState();
}

class _ChildProfileEditPageState extends ConsumerState<ChildProfileEditPage> {
  late final TextEditingController _nameController;
  late final TextEditingController _ageController;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.profile.name);
    _ageController = TextEditingController(text: widget.profile.age.toString());
  }

  @override
  void dispose() {
    _nameController.dispose();
    _ageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(childProfileEditControllerProvider(widget.profile));
    final controller =
        ref.read(childProfileEditControllerProvider(widget.profile).notifier);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Edit Child Profile'),
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          tooltip: 'Back',
          onPressed: () => Navigator.of(context).pop(false),
        ),
      ),
      body: GlassBackground(
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(
              horizontal: EklavyaSpacing.space4,
              vertical: EklavyaSpacing.space4,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (state.errorMessage != null) ...[
                  ErrorState(
                    title: 'Update Failed',
                    message: state.errorMessage!,
                  ),
                  const SizedBox(height: EklavyaSpacing.space4),
                ],

                // Academic & Personal Details Card
                GlassCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Student Details',
                        style: EklavyaTypography.h2.copyWith(
                          color: EklavyaColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: EklavyaSpacing.space4),
                      GlassTextField(
                        key: const Key('edit_name_field'),
                        label: 'Full Name',
                        controller: _nameController,
                        errorText: state.nameError,
                        prefixIcon: const Icon(Icons.person_outline_rounded),
                        onChanged: controller.onNameChanged,
                      ),
                      const SizedBox(height: EklavyaSpacing.space3),
                      GlassTextField(
                        key: const Key('edit_age_field'),
                        label: 'Age',
                        hintText: '14 - 19',
                        controller: _ageController,
                        keyboardType: TextInputType.number,
                        errorText: state.ageError,
                        prefixIcon: const Icon(Icons.cake_outlined),
                        onChanged: controller.onAgeChanged,
                      ),
                      const SizedBox(height: EklavyaSpacing.space4),
                      Text(
                        'Class / Grade',
                        style: EklavyaTypography.bodySmall.copyWith(
                          color: EklavyaColors.textPrimary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: EklavyaSpacing.space2),
                      Wrap(
                        spacing: EklavyaSpacing.space2,
                        children: [9, 10, 11, 12].map((g) {
                          final isSelected = state.grade == g;
                          return GlassChip(
                            key: Key('edit_grade_chip_$g'),
                            label: 'Class $g',
                            isSelected: isSelected,
                            onSelected: (_) => controller.onGradeChanged(g),
                          );
                        }).toList(),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: EklavyaSpacing.space4),

                // Current Academic Level Card
                GlassCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Academic Level',
                        style: EklavyaTypography.h2.copyWith(
                          color: EklavyaColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: EklavyaSpacing.space4),
                      _EditLevelTile(
                        title: 'Beginner',
                        description: 'Foundations & basics',
                        selected: state.currentLevel == 'beginner',
                        onTap: () => controller.onLevelChanged('beginner'),
                      ),
                      const SizedBox(height: EklavyaSpacing.space2),
                      _EditLevelTile(
                        title: 'Intermediate',
                        description: 'Core concepts & regular practice',
                        selected: state.currentLevel == 'intermediate',
                        onTap: () => controller.onLevelChanged('intermediate'),
                      ),
                      const SizedBox(height: EklavyaSpacing.space2),
                      _EditLevelTile(
                        title: 'Advanced',
                        description: 'Top rank problem solving',
                        selected: state.currentLevel == 'advanced',
                        onTap: () => controller.onLevelChanged('advanced'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: EklavyaSpacing.space4),

                // Read-only Account Information Card
                GlassCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Account Information',
                        style: EklavyaTypography.h2.copyWith(
                          color: EklavyaColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: EklavyaSpacing.space4),
                      GlassTextField(
                        key: const Key('edit_username_field_readonly'),
                        label: 'Username (Read-only)',
                        hintText: widget.profile.username,
                        controller: TextEditingController(text: widget.profile.username),
                        isEnabled: false,
                        prefixIcon: const Icon(Icons.alternate_email_rounded),
                      ),
                      const SizedBox(height: EklavyaSpacing.space2),
                      Text(
                        'Student username cannot be modified once created.',
                        style: EklavyaTypography.caption.copyWith(
                          color: EklavyaColors.textDisabled,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: EklavyaSpacing.space6),

                // Save Action Button
                GlassButton(
                  key: const Key('edit_save_button'),
                  text: 'Save Changes',
                  variant: GlassButtonVariant.primary,
                  icon: Icons.save_rounded,
                  isLoading: state.isSaving,
                  onPressed: state.isSaving
                      ? null
                      : () async {
                          final updated = await controller.save();
                          if (updated != null && context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Child profile updated successfully.'),
                                behavior: SnackBarBehavior.floating,
                              ),
                            );
                            Navigator.of(context).pop(true);
                          }
                        },
                ),
                const SizedBox(height: EklavyaSpacing.space4),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _EditLevelTile extends StatelessWidget {
  const _EditLevelTile({
    required this.title,
    required this.description,
    required this.selected,
    required this.onTap,
  });

  final String title;
  final String description;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: '$title academic level',
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(EklavyaSpacing.space3),
          decoration: BoxDecoration(
            color: selected
                ? EklavyaColors.primary.withAlpha(0x28)
                : EklavyaColors.glassSurface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected ? EklavyaColors.primary : EklavyaColors.glassBorder,
              width: selected ? 1.5 : 1.0,
            ),
          ),
          child: Row(
            children: [
              Icon(
                selected
                    ? Icons.radio_button_checked_rounded
                    : Icons.radio_button_off_rounded,
                color: selected ? EklavyaColors.primary : EklavyaColors.textSecondary,
              ),
              const SizedBox(width: EklavyaSpacing.space3),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: EklavyaTypography.body.copyWith(
                        fontWeight: FontWeight.bold,
                        color: EklavyaColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: EklavyaSpacing.space1),
                    Text(
                      description,
                      style: EklavyaTypography.bodySmall.copyWith(
                        color: EklavyaColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
