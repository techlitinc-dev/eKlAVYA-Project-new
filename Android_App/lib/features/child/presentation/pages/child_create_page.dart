import 'dart:async';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import '../../../../core/design_system/components/error_state.dart';
import '../../../../core/design_system/components/glass_button.dart';
import '../../../../core/design_system/components/glass_card.dart';
import '../../../../core/design_system/components/glass_chip.dart';
import '../../../../core/design_system/components/glass_dialog.dart';
import '../../../../core/design_system/components/glass_text_field.dart';
import '../../../../core/design_system/glass_background.dart';
import '../../../../core/design_system/tokens/colors.dart';
import '../../../../core/design_system/tokens/shapes.dart';
import '../../../../core/design_system/tokens/spacing.dart';
import '../../../../core/design_system/tokens/typography.dart';
import '../../../../router/routes.dart';
import '../../domain/models/child_profile.dart';
import '../controllers/child_profiles_controller.dart';
import '../providers/child_providers.dart';
import '../widgets/child_form_fields.dart';

/// Parent screen to create a new student account (`/parent/children/create`),
/// showing one-time generated credentials in a [GlassDialog] before leaving.
class ChildCreatePage extends ConsumerStatefulWidget {
  const ChildCreatePage({super.key});

  @override
  ConsumerState<ChildCreatePage> createState() => _ChildCreatePageState();
}

class _ChildCreatePageState extends ConsumerState<ChildCreatePage> {
  final _nameController = TextEditingController();
  final _ageController = TextEditingController(text: '16');
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  ChildGradeOption? _selectedGrade = ChildGradeOption.class11;
  ChildLevelOption? _selectedLevel = ChildLevelOption.intermediate;
  ChildExamOption _selectedExam = ChildExamOption.jee;
  bool _obscurePassword = true;
  bool _didAttemptSubmit = false;
  Map<String, String> _localErrors = const <String, String>{};

  @override
  void dispose() {
    _nameController.dispose();
    _ageController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _revalidateIfSubmitted() {
    if (!_didAttemptSubmit) return;
    setState(() {
      _localErrors = ChildProfilesValidators.validateCreateForm(
        name: _nameController.text,
        age: int.tryParse(_ageController.text.trim()),
        grade: _selectedGrade,
        level: _selectedLevel,
        email: _emailController.text,
        password: _passwordController.text,
      );
    });
  }

  Future<void> _submit() async {
    final parsedAge = int.tryParse(_ageController.text.trim());
    final errors = ChildProfilesValidators.validateCreateForm(
      name: _nameController.text,
      age: parsedAge,
      grade: _selectedGrade,
      level: _selectedLevel,
      email: _emailController.text,
      password: _passwordController.text,
    );

    setState(() {
      _didAttemptSubmit = true;
      _localErrors = errors;
    });

    if (errors.isNotEmpty) return;

    final controller = ref.read(childProfilesControllerProvider.notifier);
    final result = await controller.createChild(
      name: _nameController.text,
      age: parsedAge,
      grade: _selectedGrade,
      level: _selectedLevel,
      exam: _selectedExam,
      email: _emailController.text,
      password: _passwordController.text,
    );

    if (!mounted || result == null) return;

    await _showCredentialsDialog(result);
    if (!mounted) return;

    controller.clearCreatedCredentials();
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

  Future<void> _showCredentialsDialog(CreateChildResult credentials) {
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return GlassDialog(
          title: 'Save Student Credentials',
          content:
              'These credentials are shown once. Share them with ${credentials.profile.name} before continuing.',
          confirmLabel: 'I saved these',
          onConfirm: () => Navigator.of(dialogContext).pop(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _CredentialCopyTile(
                key: const Key('copy_username_tile'),
                label: 'Username',
                value: credentials.username,
              ),
              const SizedBox(height: EklavyaSpacing.s3),
              _CredentialCopyTile(
                key: const Key('copy_password_tile'),
                label: 'Temporary Password',
                value: credentials.temporaryPassword,
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(childProfilesControllerProvider);
    final mergedErrors = <String, String>{
      ..._localErrors,
      ...state.fieldErrors,
    };

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: const Text('Add Child'),
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      body: GlassBackground(
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                EklavyaSpacing.s5,
                EklavyaSpacing.s4,
                EklavyaSpacing.s5,
                EklavyaSpacing.s12,
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: GlassCard(
                  variant: GlassCardVariant.strong,
                  padding: const EdgeInsets.all(EklavyaSpacing.s6),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'Create Student Profile',
                        style: EklavyaTypography.h2,
                      ),
                      const SizedBox(height: EklavyaSpacing.s1),
                      Text(
                        'Set up your child’s academic profile and login credentials.',
                        style: EklavyaTypography.bodySmall.copyWith(
                          color: EklavyaColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: EklavyaSpacing.s5),
                      if (state.error != null) ...[
                        ErrorState(
                          title: 'Could Not Create Profile',
                          message: state.error!.message,
                        ),
                        const SizedBox(height: EklavyaSpacing.s4),
                      ],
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
                        onNameChanged: (_) => _revalidateIfSubmitted(),
                        onAgeChanged: (_) => _revalidateIfSubmitted(),
                        onGradeChanged: (grade) {
                          setState(() => _selectedGrade = grade);
                          _revalidateIfSubmitted();
                        },
                        onLevelChanged: (level) {
                          setState(() => _selectedLevel = level);
                          _revalidateIfSubmitted();
                        },
                      ),
                      const SizedBox(height: EklavyaSpacing.s4),
                      Text(
                        'Target Exam',
                        style: EklavyaTypography.bodySmall.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: EklavyaSpacing.s2),
                      Wrap(
                        spacing: EklavyaSpacing.s2,
                        runSpacing: EklavyaSpacing.s2,
                        children: ChildExamOption.values.map((option) {
                          return GlassChip(
                            key: Key('exam_chip_${option.wireValue}'),
                            label: option.label,
                            selected: _selectedExam == option,
                            enabled: !state.isMutating,
                            onSelected: !state.isMutating
                                ? (_) => setState(() => _selectedExam = option)
                                : null,
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: EklavyaSpacing.s4),
                      GlassTextField(
                        key: const Key('child_email_field'),
                        controller: _emailController,
                        label: 'Student Email ID',
                        hint: 'e.g. aarav@example.com',
                        prefixIcon: Icons.email_outlined,
                        keyboardType: TextInputType.emailAddress,
                        isEnabled: !state.isMutating,
                        errorText: mergedErrors['email'],
                        onChanged: (_) => _revalidateIfSubmitted(),
                        textInputAction: TextInputAction.next,
                      ),
                      const SizedBox(height: EklavyaSpacing.s4),
                      GlassTextField(
                        key: const Key('child_password_field'),
                        controller: _passwordController,
                        label: 'Student Password',
                        hint: 'Min 8 chars, letter + number',
                        prefixIcon: Icons.lock_outline_rounded,
                        obscureText: _obscurePassword,
                        isEnabled: !state.isMutating,
                        errorText: mergedErrors['password'],
                        onChanged: (_) => _revalidateIfSubmitted(),
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) => _submit(),
                        suffixIcon: IconButton(
                          icon: Icon(
                            _obscurePassword
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                          ),
                          onPressed: () {
                            setState(
                              () => _obscurePassword = !_obscurePassword,
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: EklavyaSpacing.s6),
                      GlassButton(
                        key: const Key('create_child_submit_button'),
                        text: 'Create Child Profile',
                        variant: GlassButtonVariant.primary,
                        fullWidth: true,
                        isLoading: state.isMutating,
                        onPressed: state.isMutating ? null : _submit,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CredentialCopyTile extends StatelessWidget {
  const _CredentialCopyTile({
    super.key,
    required this.label,
    required this.value,
  });

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: EklavyaSpacing.s3,
        vertical: EklavyaSpacing.s2,
      ),
      decoration: BoxDecoration(
        color: EklavyaColors.glassSurface,
        borderRadius: EklavyaShapes.borderRadiusS,
        border: Border.all(color: EklavyaColors.glassBorder),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: EklavyaTypography.caption.copyWith(
                    color: EklavyaColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 2),
                SelectableText(
                  value,
                  style: EklavyaTypography.bodySmall.copyWith(
                    fontWeight: FontWeight.w700,
                    color: EklavyaColors.textPrimary,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Copy $label',
            icon: const Icon(
              Icons.copy_rounded,
              size: 18,
              color: EklavyaColors.primaryStrong,
            ),
            onPressed: () {
              unawaited(Clipboard.setData(ClipboardData(text: value)));
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('$label copied')),
              );
            },
          ),
        ],
      ),
    );
  }
}
