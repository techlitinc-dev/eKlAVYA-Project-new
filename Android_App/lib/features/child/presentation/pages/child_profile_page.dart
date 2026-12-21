import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import '../../../../core/design_system/components/empty_state.dart';
import '../../../../core/design_system/components/error_state.dart';
import '../../../../core/design_system/components/glass_button.dart';
import '../../../../core/design_system/components/glass_card.dart';
import '../../../../core/design_system/components/skeleton_loader.dart';
import '../../../../core/design_system/components/status_pill.dart';
import '../../../../core/design_system/glass_background.dart';
import '../../../../core/design_system/tokens/colors.dart';
import '../../../../core/design_system/tokens/elevation.dart';
import '../../../../core/design_system/tokens/shapes.dart';
import '../../../../core/design_system/tokens/spacing.dart';
import '../../../../core/design_system/tokens/typography.dart';
import '../../../../router/routes.dart';
import '../../domain/models/child_profile.dart';
import '../controllers/child_profiles_controller.dart';
import '../providers/child_providers.dart';
import '../widgets/child_form_fields.dart';

/// Parent detail, edit, unlink/delete, and link-entry screen for a child
/// (`/parent/children/:childId`).
class ChildProfilePage extends ConsumerStatefulWidget {
  const ChildProfilePage({
    super.key,
    required this.childId,
  });

  final String childId;

  @override
  ConsumerState<ChildProfilePage> createState() => _ChildProfilePageState();
}

class _ChildProfilePageState extends ConsumerState<ChildProfilePage> {
  final _nameController = TextEditingController();
  final _ageController = TextEditingController();
  ChildGradeOption? _selectedGrade;
  ChildLevelOption? _selectedLevel;
  bool _isEditing = false;
  Map<String, String> _localErrors = const <String, String>{};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final state = ref.read(childProfilesControllerProvider);
      if (state.children.isEmpty && !state.isLoading) {
        unawaited(
          ref.read(childProfilesControllerProvider.notifier).loadChildren(),
        );
      }
    });
  }

  @override
  void dispose() {
    _nameController.dispose();
    _ageController.dispose();
    super.dispose();
  }

  ChildProfile? _findChild(List<ChildProfile> children) {
    for (final child in children) {
      if (child.childId == widget.childId) return child;
    }
    return null;
  }

  void _enterEditMode(ChildProfile child) {
    _nameController.text = child.name;
    _ageController.text = child.age.toString();
    setState(() {
      _selectedGrade =
          ChildGradeOption.fromValue(child.grade) ?? ChildGradeOption.class11;
      _selectedLevel = ChildLevelOption.fromWireValue(child.currentLevel) ??
          ChildLevelOption.intermediate;
      _localErrors = const <String, String>{};
      _isEditing = true;
    });
  }

  Future<void> _saveEdit() async {
    final parsedAge = int.tryParse(_ageController.text.trim());
    final errors = <String, String>{};
    final nameErr = ChildProfilesValidators.validateName(_nameController.text);
    if (nameErr != null) errors['name'] = nameErr;
    final ageErr = ChildProfilesValidators.validateAge(parsedAge);
    if (ageErr != null) errors['age'] = ageErr;
    final gradeErr = ChildProfilesValidators.validateGrade(_selectedGrade);
    if (gradeErr != null) errors['grade'] = gradeErr;
    final levelErr = ChildProfilesValidators.validateLevel(_selectedLevel);
    if (levelErr != null) errors['level'] = levelErr;

    if (errors.isNotEmpty) {
      setState(() => _localErrors = errors);
      return;
    }

    final controller = ref.read(childProfilesControllerProvider.notifier);
    final updated = await controller.updateChild(
      childId: widget.childId,
      name: _nameController.text,
      age: parsedAge,
      grade: _selectedGrade,
      level: _selectedLevel,
    );

    if (!mounted || updated == null) return;
    setState(() => _isEditing = false);
    unawaited(controller.refresh());
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('${updated.name} profile updated')),
    );
  }

  Future<void> _confirmRemove(ChildProfile child, {required bool unlink}) async {
    final actionLabel = unlink ? 'Unlink' : 'Delete';
    final confirmed = await showDeleteChildConfirmDialog(
      context,
      child: child,
      actionLabel: actionLabel,
    );
    if (!confirmed || !mounted) return;

    final controller = ref.read(childProfilesControllerProvider.notifier);
    final ok = unlink
        ? await controller.unlinkChild(childId: child.childId, confirmed: true)
        : await controller.deleteChild(childId: child.childId, confirmed: true);

    if (!mounted || !ok) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          unlink
              ? '${child.name} unlinked from your account'
              : '${child.name} profile deleted',
        ),
      ),
    );
    unawaited(controller.refresh());

    final router = GoRouter.maybeOf(context);
    if (router != null) {
      if (router.canPop()) {
        router.pop();
      } else {
        router.go(AppRoutes.parentChildren);
      }
    } else {
      Navigator.of(context).maybePop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(childProfilesControllerProvider);
    final controller = ref.read(childProfilesControllerProvider.notifier);
    final child = _findChild(state.children);

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: Text(child?.name ?? 'Child Profile'),
        backgroundColor: Colors.transparent,
        elevation: 0,
        actions: [
          if (child != null && !_isEditing)
            IconButton(
              key: const Key('child_profile_edit_button'),
              icon: const Icon(Icons.edit_rounded),
              tooltip: 'Edit Profile',
              onPressed: () => _enterEditMode(child),
            ),
        ],
      ),
      body: GlassBackground(
        child: SafeArea(
          child: _buildBody(context, state, controller, child),
        ),
      ),
    );
  }

  Widget _buildBody(
    BuildContext context,
    ChildProfilesState state,
    ChildProfilesController controller,
    ChildProfile? child,
  ) {
    if (state.isLoading && child == null) {
      return const Padding(
        padding: EdgeInsets.all(EklavyaSpacing.s5),
        child: Column(
          children: [
            SkeletonLoader(width: double.infinity, height: 140),
            SizedBox(height: EklavyaSpacing.s4),
            SkeletonLoader(width: double.infinity, height: 160),
          ],
        ),
      );
    }

    if (child == null) {
      return EmptyState(
        icon: Icons.person_search_rounded,
        title: 'Child Profile Not Found',
        message: 'This child profile may have been deleted or unlinked.',
        actionLabel: 'Back to Children',
        onAction: () {
          final router = GoRouter.maybeOf(context);
          if (router != null) {
            router.go(AppRoutes.parentChildren);
          } else {
            Navigator.of(context).maybePop();
          }
        },
      );
    }

    final mergedErrors = <String, String>{
      ..._localErrors,
      ...state.fieldErrors,
    };

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
        EklavyaSpacing.s5,
        EklavyaSpacing.s5,
        EklavyaSpacing.s5,
        EklavyaSpacing.s12,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (state.error != null) ...[
                ErrorState(
                  title: 'Operation Failed',
                  message: state.error!.message,
                ),
                const SizedBox(height: EklavyaSpacing.s4),
              ],
              GlassCard(
                variant: GlassCardVariant.strong,
                padding: const EdgeInsets.all(EklavyaSpacing.s5),
                child: _isEditing
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Text(
                            'Edit Child Profile',
                            style: EklavyaTypography.h2,
                          ),
                          const SizedBox(height: EklavyaSpacing.s4),
                          ChildCoreFormFields(
                            nameController: _nameController,
                            ageController: _ageController,
                            selectedGrade: _selectedGrade,
                            selectedLevel: _selectedLevel,
                            enabled: !state.isMutating,
                            nameError: mergedErrors['name'],
                            ageError: mergedErrors['age'],
                            gradeError: mergedErrors['grade'],
                            levelError: mergedErrors['level'],
                            onGradeChanged: (g) =>
                                setState(() => _selectedGrade = g),
                            onLevelChanged: (l) =>
                                setState(() => _selectedLevel = l),
                          ),
                          const SizedBox(height: EklavyaSpacing.s5),
                          GlassButton(
                            key: const Key('save_child_edit_button'),
                            text: 'Save Changes',
                            variant: GlassButtonVariant.primary,
                            fullWidth: true,
                            isLoading: state.isMutating,
                            onPressed: state.isMutating ? null : _saveEdit,
                          ),
                          const SizedBox(height: EklavyaSpacing.s2),
                          GlassButton(
                            text: 'Cancel',
                            variant: GlassButtonVariant.ghost,
                            fullWidth: true,
                            onPressed: state.isMutating
                                ? null
                                : () => setState(() => _isEditing = false),
                          ),
                        ],
                      )
                    : _buildViewCard(child),
              ),
              const SizedBox(height: EklavyaSpacing.s4),
              // Reset Credentials section — blocked-by-backend honest notice (GAP/F009)
              GlassCard(
                padding: const EdgeInsets.all(EklavyaSpacing.s4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Reset Student Credentials',
                            style: EklavyaTypography.h3,
                          ),
                        ),
                        StatusPill(
                          label: 'Unavailable',
                          type: StatusPillType.warning,
                        ),
                      ],
                    ),
                    const SizedBox(height: EklavyaSpacing.s2),
                    Text(
                      'Parent-initiated credential reset is not available from the backend yet.',
                      style: EklavyaTypography.bodySmall.copyWith(
                        color: EklavyaColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: EklavyaSpacing.s3),
                    const GlassButton(
                      key: Key('reset_credentials_disabled_button'),
                      text: 'Reset Password (Unavailable)',
                      variant: GlassButtonVariant.secondary,
                      fullWidth: true,
                      enabled: false,
                      onPressed: null,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: EklavyaSpacing.s4),
              GlassButton(
                key: const Key('link_existing_entry_button'),
                text: 'Link Another Existing Student',
                variant: GlassButtonVariant.secondary,
                icon: Icons.link_rounded,
                fullWidth: true,
                onPressed: () {
                  final router = GoRouter.maybeOf(context);
                  if (router != null) {
                    router.push(AppRoutes.parentChildrenLink);
                  }
                },
              ),
              const SizedBox(height: EklavyaSpacing.s3),
              Row(
                children: [
                  Expanded(
                    child: GlassButton(
                      key: const Key('unlink_child_button'),
                      text: 'Unlink Student',
                      variant: GlassButtonVariant.ghost,
                      fullWidth: true,
                      isLoading: state.isMutating,
                      onPressed: state.isMutating
                          ? null
                          : () => _confirmRemove(child, unlink: true),
                    ),
                  ),
                  const SizedBox(width: EklavyaSpacing.s3),
                  Expanded(
                    child: GlassButton(
                      key: const Key('delete_child_button'),
                      text: 'Delete Profile',
                      variant: GlassButtonVariant.danger,
                      fullWidth: true,
                      isLoading: state.isMutating,
                      onPressed: state.isMutating
                          ? null
                          : () => _confirmRemove(child, unlink: false),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildViewCard(ChildProfile child) {
    final gradeLabel =
        ChildGradeOption.fromValue(child.grade)?.label ?? 'Class ${child.grade}';
    final levelLabel =
        ChildLevelOption.fromWireValue(child.currentLevel)?.label ??
            child.currentLevel;
    final examLabel = ChildExamOption.fromWireValue(child.exam).label;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Container(
              width: 56,
              height: 56,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: EklavyaColors.ctaGradient,
                boxShadow: EklavyaElevation.glowPurpleShadow,
              ),
              child: Text(
                child.initial,
                style: EklavyaTypography.h2.copyWith(color: EklavyaColors.pearl),
              ),
            ),
            const SizedBox(width: EklavyaSpacing.s4),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(child.name, style: EklavyaTypography.h2),
                  const SizedBox(height: EklavyaSpacing.s1),
                  Text(
                    '@${child.username}',
                    style: EklavyaTypography.bodySmall.copyWith(
                      color: EklavyaColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const StatusPill(label: 'Linked', type: StatusPillType.success),
          ],
        ),
        const SizedBox(height: EklavyaSpacing.s5),
        _ProfileFieldRow(label: 'Grade / Class', value: gradeLabel),
        _ProfileFieldRow(label: 'Age', value: '${child.age} years'),
        _ProfileFieldRow(label: 'Preparation Level', value: levelLabel),
        _ProfileFieldRow(label: 'Target Exam', value: examLabel),
        if (child.email != null && child.email!.isNotEmpty)
          _ProfileFieldRow(label: 'Email', value: child.email!),
      ],
    );
  }
}

class _ProfileFieldRow extends StatelessWidget {
  const _ProfileFieldRow({
    required this.label,
    required this.value,
  });

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: EklavyaSpacing.s2),
      padding: const EdgeInsets.symmetric(
        horizontal: EklavyaSpacing.s3,
        vertical: EklavyaSpacing.s2,
      ),
      decoration: const BoxDecoration(
        color: EklavyaColors.glassSurface,
        borderRadius: EklavyaShapes.borderRadiusS,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: EklavyaTypography.bodySmall.copyWith(
              color: EklavyaColors.textSecondary,
            ),
          ),
          const SizedBox(width: EklavyaSpacing.s3),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              overflow: TextOverflow.ellipsis,
              style: EklavyaTypography.bodySmall.copyWith(
                fontWeight: FontWeight.w600,
                color: EklavyaColors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
