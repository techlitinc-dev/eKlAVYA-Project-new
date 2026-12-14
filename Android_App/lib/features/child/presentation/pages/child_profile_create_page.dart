import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/design_system/components/error_state.dart';
import '../../../../core/design_system/components/glass_button.dart';
import '../../../../core/design_system/components/glass_card.dart';
import '../../../../core/design_system/components/glass_chip.dart';
import '../../../../core/design_system/components/glass_text_field.dart';
import '../../../../core/design_system/glass_background.dart';
import '../../../../core/design_system/tokens/colors.dart';
import '../../../../core/design_system/tokens/spacing.dart';
import '../../../../core/design_system/tokens/typography.dart';
import '../../../../router/routes.dart';
import '../../../parent/presentation/controllers/parent_dashboard_controller.dart';
import '../controllers/child_profile_create_controller.dart';

/// Single-scroll Flutter page for child profile creation and one-time credentials reveal
/// per Phase 06 text.md §10.1–§10.2.
class ChildProfileCreatePage extends ConsumerStatefulWidget {
  const ChildProfileCreatePage({super.key});

  @override
  ConsumerState<ChildProfileCreatePage> createState() =>
      _ChildProfileCreatePageState();
}

class _ChildProfileCreatePageState extends ConsumerState<ChildProfileCreatePage> {
  final _nameController = TextEditingController();
  final _ageController = TextEditingController(text: '16');
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _obscurePassword = true;

  @override
  void dispose() {
    _nameController.dispose();
    _ageController.dispose();
    _usernameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _onLevelSelected(String level) {
    ref.read(childProfileCreateControllerProvider.notifier).onLevelChanged(level);
  }

  void _onGradeSelected(int grade) {
    ref.read(childProfileCreateControllerProvider.notifier).onGradeChanged(grade);
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(childProfileCreateControllerProvider);
    final controller = ref.read(childProfileCreateControllerProvider.notifier);

    // Phase 09 wizard integration: when reached via
    // `?next=onboarding_exam`, a successful creation continues to exam
    // selection instead of the parent dashboard (task.md 9.3). Guarded with
    // maybeOf so widget tests without a GoRouter keep working.
    final router = GoRouter.maybeOf(context);
    final query =
        router == null ? const <String, String>{} : GoRouterState.of(context).uri.queryParameters;
    final continueToWizard = query['next'] == 'onboarding_exam';
    void finishFlow() {
      controller.clearCredentials();
      if (continueToWizard) {
        final createdChildId = state.createdProfile?.childId ?? '';
        context.go(
          '${AppRoutes.onboardingExamSelect}?child_id=${Uri.encodeComponent(createdChildId)}',
        );
      } else {
        context.go(AppRoutes.parentDashboard);
      }
    }

    // If successfully created, display the dedicated credentials-reveal step
    if (state.isSuccess && state.createdProfile != null) {
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) {
            finishFlow();
          }
        },
        child: Scaffold(
          appBar: AppBar(
            title: const Text('Account Created'),
            backgroundColor: Colors.transparent,
            elevation: 0,
            automaticallyImplyLeading: false,
          ),
          body: GlassBackground(
            child: SafeArea(
              child: _CredentialsRevealStep(
                username: state.createdProfile!.username,
                password: state.createdPassword ?? '',
                onDone: finishFlow,
              ),
            ),
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text("Set Up Child's Profile"),
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          tooltip: 'Back to Dashboard',
          onPressed: () {
            controller.clearCredentials();
            context.pop();
          },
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
                // One-child rule conflict navigational card (text.md §2.2)
                if (state.isOneChildConflict) ...[
                  GlassCard(
                    borderColor: EklavyaColors.warning.withAlpha(0x80),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(
                              Icons.info_outline_rounded,
                              color: EklavyaColors.warning,
                              size: 24,
                            ),
                            const SizedBox(width: EklavyaSpacing.space2),
                            Expanded(
                              child: Text(
                                'Child Profile Already Exists',
                                style: EklavyaTypography.h2.copyWith(
                                  color: EklavyaColors.warning,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: EklavyaSpacing.space2),
                        Text(
                          'You already have a child profile linked to this account. You can manage or delete the existing profile to set up a new one.',
                          style: EklavyaTypography.bodySmall.copyWith(
                            color: EklavyaColors.textSecondary,
                          ),
                        ),
                        const SizedBox(height: EklavyaSpacing.space4),
                        GlassButton(
                          text: 'View Existing Child Profile',
                          variant: GlassButtonVariant.secondary,
                          icon: Icons.person_rounded,
                          onPressed: () {
                            context.go(AppRoutes.parentChildProfile);
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: EklavyaSpacing.space4),
                ],

                // Generic Error Banner
                if (state.errorMessage != null) ...[
                  ErrorState(
                    title: 'Unable to Create Profile',
                    message: state.errorMessage!,
                  ),
                  const SizedBox(height: EklavyaSpacing.space4),
                ],

                // Section 1: Child Details
                GlassCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Child Details',
                        style: EklavyaTypography.h2.copyWith(
                          color: EklavyaColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: EklavyaSpacing.space1),
                      Text(
                        'Basic information to customize JEE / NEET preparation.',
                        style: EklavyaTypography.bodySmall.copyWith(
                          color: EklavyaColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: EklavyaSpacing.space4),
                      GlassTextField(
                        key: const Key('child_name_field'),
                        label: 'Full Name',
                        hintText: 'e.g. Aarav Sharma',
                        controller: _nameController,
                        errorText: state.nameError,
                        prefixIcon: const Icon(Icons.person_outline_rounded),
                        onChanged: controller.onNameChanged,
                      ),
                      const SizedBox(height: EklavyaSpacing.space3),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: GlassTextField(
                              key: const Key('child_age_field'),
                              label: 'Age',
                              hintText: '14 - 19',
                              controller: _ageController,
                              keyboardType: TextInputType.number,
                              errorText: state.ageError,
                              prefixIcon: const Icon(Icons.cake_outlined),
                              onChanged: controller.onAgeChanged,
                            ),
                          ),
                        ],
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
                        runSpacing: EklavyaSpacing.space2,
                        children: [9, 10, 11, 12].map((g) {
                          final isSelected = state.grade == g;
                          return GlassChip(
                            key: Key('grade_chip_$g'),
                            label: 'Class $g',
                            isSelected: isSelected,
                            onSelected: (_) => _onGradeSelected(g),
                          );
                        }).toList(),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: EklavyaSpacing.space4),

                // Section 2: Current Academic Level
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
                      const SizedBox(height: EklavyaSpacing.space1),
                      Text(
                        'Select the student’s current preparation foundation level.',
                        style: EklavyaTypography.bodySmall.copyWith(
                          color: EklavyaColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: EklavyaSpacing.space4),
                      _LevelSelectionTile(
                        key: const Key('level_beginner'),
                        level: 'beginner',
                        title: 'Beginner',
                        description: 'Building foundational concepts and exam syllabus basics.',
                        selected: state.currentLevel == 'beginner',
                        onTap: () => _onLevelSelected('beginner'),
                      ),
                      const SizedBox(height: EklavyaSpacing.space2),
                      _LevelSelectionTile(
                        key: const Key('level_intermediate'),
                        level: 'intermediate',
                        title: 'Intermediate',
                        description: 'Solid conceptual understanding with regular problem solving.',
                        selected: state.currentLevel == 'intermediate',
                        onTap: () => _onLevelSelected('intermediate'),
                      ),
                      const SizedBox(height: EklavyaSpacing.space2),
                      _LevelSelectionTile(
                        key: const Key('level_advanced'),
                        level: 'advanced',
                        title: 'Advanced',
                        description: 'Deep problem-solving mastery targeting top competitive ranks.',
                        selected: state.currentLevel == 'advanced',
                        onTap: () => _onLevelSelected('advanced'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: EklavyaSpacing.space4),

                // Section 3: Child Login Credentials
                GlassCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Student Login Credentials',
                        style: EklavyaTypography.h2.copyWith(
                          color: EklavyaColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: EklavyaSpacing.space1),
                      Text(
                        'These are the username and password your child will use to log in. You will see them once more after the profile is created.',
                        style: EklavyaTypography.bodySmall.copyWith(
                          color: EklavyaColors.primaryVariant,
                        ),
                      ),
                      const SizedBox(height: EklavyaSpacing.space4),
                      GlassTextField(
                        key: const Key('child_username_field'),
                        label: 'Username',
                        hintText: '3–30 chars (e.g. aarav_jee26)',
                        controller: _usernameController,
                        errorText: state.usernameError,
                        prefixIcon: const Icon(Icons.alternate_email_rounded),
                        onChanged: controller.onUsernameChanged,
                      ),
                      const SizedBox(height: EklavyaSpacing.space3),
                      GlassTextField(
                        key: const Key('child_password_field'),
                        label: 'Password',
                        hintText: '8–50 chars with ≥1 letter and ≥1 digit',
                        controller: _passwordController,
                        obscureText: _obscurePassword,
                        errorText: state.passwordError,
                        prefixIcon: const Icon(Icons.lock_outline_rounded),
                        suffixIcon: IconButton(
                          icon: Icon(
                            _obscurePassword
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                            color: EklavyaColors.textSecondary,
                          ),
                          tooltip: _obscurePassword ? 'Show password' : 'Hide password',
                          onPressed: () {
                            setState(() {
                              _obscurePassword = !_obscurePassword;
                            });
                          },
                        ),
                        onChanged: controller.onPasswordChanged,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: EklavyaSpacing.space6),

                // Submit Action
                GlassButton(
                  key: const Key('child_submit_button'),
                  text: 'Create Child Profile',
                  icon: Icons.check_rounded,
                  variant: GlassButtonVariant.primary,
                  isLoading: state.isSubmitting,
                  onPressed: state.isSubmitting
                      ? null
                      : () async {
                          final success = await controller.submit();
                          if (success && mounted) {
                            unawaited(
                              ref
                                  .read(parentDashboardControllerProvider.notifier)
                                  .loadDashboard(),
                            );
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

/// Interactive selection card for academic levels.
class _LevelSelectionTile extends StatelessWidget {
  const _LevelSelectionTile({
    super.key,
    required this.level,
    required this.title,
    required this.description,
    required this.selected,
    required this.onTap,
  });

  final String level;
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
              color: selected
                  ? EklavyaColors.primary
                  : EklavyaColors.glassBorder,
              width: selected ? 1.5 : 1.0,
            ),
          ),
          child: Row(
            children: [
              Icon(
                selected
                    ? Icons.radio_button_checked_rounded
                    : Icons.radio_button_off_rounded,
                color: selected
                    ? EklavyaColors.primary
                    : EklavyaColors.textSecondary,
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

/// One-time credentials reveal step per Phase 06 text.md §10.2.
/// Displays username and entered password in memory only with copy and share affordances.
class _CredentialsRevealStep extends StatelessWidget {
  const _CredentialsRevealStep({
    required this.username,
    required this.password,
    required this.onDone,
  });

  final String username;
  final String password;
  final VoidCallback onDone;

  void _copyToClipboard(BuildContext context, String text, String label) {
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('$label copied to clipboard (sensitive data)'),
        duration: const Duration(seconds: 3),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _shareCredentials(BuildContext context) {
    final credentialsText =
        'eKlavya Student Login:\nUsername: $username\nPassword: $password\n\nLog in at the eKlavya App.';
    Clipboard.setData(ClipboardData(text: credentialsText));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Login credentials copied to share. Please store securely!'),
        duration: Duration(seconds: 4),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(
        horizontal: EklavyaSpacing.space4,
        vertical: EklavyaSpacing.space6,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Success badge
          Center(
            child: Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: EklavyaColors.success.withAlpha(0x30),
                border: Border.all(color: EklavyaColors.success, width: 2),
              ),
              child: const Icon(
                Icons.check_rounded,
                color: EklavyaColors.success,
                size: 40,
              ),
            ),
          ),
          const SizedBox(height: EklavyaSpacing.space4),
          Text(
            'Child Profile Created!',
            style: EklavyaTypography.h2.copyWith(
              color: EklavyaColors.textPrimary,
              fontWeight: FontWeight.bold,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: EklavyaSpacing.space2),
          Text(
            'The student login account has been successfully generated.',
            style: EklavyaTypography.body.copyWith(
              color: EklavyaColors.textSecondary,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: EklavyaSpacing.space6),

          // Sensitive credentials card
          GlassCard(
            borderColor: EklavyaColors.warning.withAlpha(0x80),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Warning Line per text.md §10.2
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.warning_amber_rounded,
                      color: EklavyaColors.warning,
                      size: 22,
                    ),
                    const SizedBox(width: EklavyaSpacing.space2),
                    Expanded(
                      child: Text(
                        'This is the only time the password is shown. Save it now.',
                        style: EklavyaTypography.body.copyWith(
                          color: EklavyaColors.warning,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: EklavyaSpacing.space4),

                // Username Display Row
                Text(
                  'Username',
                  style: EklavyaTypography.bodySmall.copyWith(
                    color: EklavyaColors.textSecondary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: EklavyaSpacing.space1),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: EklavyaSpacing.space3,
                    vertical: EklavyaSpacing.space2,
                  ),
                  decoration: BoxDecoration(
                    color: EklavyaColors.glassSurfaceStrong,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: EklavyaColors.glassBorder),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: SelectableText(
                          username,
                          style: EklavyaTypography.h2.copyWith(
                            color: EklavyaColors.primaryVariant,
                          ),
                        ),
                      ),
                      IconButton(
                        key: const Key('copy_username_button'),
                        icon: const Icon(Icons.copy_rounded, size: 20),
                        tooltip: 'Copy username',
                        color: EklavyaColors.primaryVariant,
                        onPressed: () => _copyToClipboard(context, username, 'Username'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: EklavyaSpacing.space4),

                // Password Display Row
                Text(
                  'Password',
                  style: EklavyaTypography.bodySmall.copyWith(
                    color: EklavyaColors.textSecondary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: EklavyaSpacing.space1),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: EklavyaSpacing.space3,
                    vertical: EklavyaSpacing.space2,
                  ),
                  decoration: BoxDecoration(
                    color: EklavyaColors.glassSurfaceStrong,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: EklavyaColors.glassBorder),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: SelectableText(
                          password,
                          style: EklavyaTypography.h2.copyWith(
                            color: EklavyaColors.primaryVariant,
                          ),
                        ),
                      ),
                      IconButton(
                        key: const Key('copy_password_button'),
                        icon: const Icon(Icons.copy_rounded, size: 20),
                        tooltip: 'Copy password',
                        color: EklavyaColors.primaryVariant,
                        onPressed: () => _copyToClipboard(context, password, 'Password'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: EklavyaSpacing.space4),

                // Share Affordance Button
                Center(
                  child: OutlinedButton.icon(
                    key: const Key('share_credentials_button'),
                    icon: const Icon(Icons.share_rounded, size: 18),
                    label: const Text('Share Credentials'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: EklavyaColors.primaryVariant,
                      side: const BorderSide(color: EklavyaColors.primaryVariant),
                    ),
                    onPressed: () => _shareCredentials(context),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: EklavyaSpacing.space6),

          // Primary Exit Action per text.md §10.2
          GlassButton(
            key: const Key('credentials_saved_button'),
            text: "I've saved these",
            variant: GlassButtonVariant.primary,
            icon: Icons.check_circle_outline_rounded,
            onPressed: onDone,
          ),
        ],
      ),
    );
  }
}
