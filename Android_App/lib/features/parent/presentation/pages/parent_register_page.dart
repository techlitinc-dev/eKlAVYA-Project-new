import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/design_system/components/error_state.dart';
import '../../../../core/design_system/components/glass_button.dart';
import '../../../../core/design_system/components/glass_card.dart';
import '../../../../core/design_system/components/glass_text_field.dart';
import '../../../../core/design_system/glass_background.dart';
import '../../../../core/design_system/tokens/design_tokens.dart';
import '../../../../core/network/api_result.dart';
import '../../../../router/routes.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../data/dto/parent_dtos.dart';
import '../providers/parent_providers.dart';

/// Form state for parent registration.
class ParentRegisterState {
  const ParentRegisterState({
    this.name = '',
    this.email = '',
    this.phone = '+919876543210',
    this.password = '',
    this.repeatPassword = '',
    this.nameError,
    this.emailError,
    this.phoneError,
    this.passwordError,
    this.repeatPasswordError,
    this.includeChild = false,
    this.childName = '',
    this.childGrade = 12,
    this.childExam = 'JEE_MAIN',
    this.childUsername = '',
    this.childPassword = '',
    this.childNameError,
    this.childUsernameError,
    this.childPasswordError,
    this.isSubmitting = false,
    this.errorMessage,
  });

  final String name;
  final String email;
  final String phone;
  final String password;
  final String repeatPassword;

  final String? nameError;
  final String? emailError;
  final String? phoneError;
  final String? passwordError;
  final String? repeatPasswordError;

  // Add Child option fields
  final bool includeChild;
  final String childName;
  final int childGrade;
  final String childExam;
  final String childUsername;
  final String childPassword;
  final String? childNameError;
  final String? childUsernameError;
  final String? childPasswordError;

  final bool isSubmitting;
  final String? errorMessage;

  bool get isValid =>
      nameError == null &&
      emailError == null &&
      phoneError == null &&
      passwordError == null &&
      repeatPasswordError == null &&
      name.isNotEmpty &&
      email.isNotEmpty &&
      phone.isNotEmpty &&
      password.isNotEmpty &&
      repeatPassword.isNotEmpty &&
      (!includeChild ||
          (childNameError == null &&
              childUsernameError == null &&
              childPasswordError == null &&
              childName.isNotEmpty &&
              childUsername.isNotEmpty &&
              childPassword.isNotEmpty));

  ParentRegisterState copyWith({
    String? name,
    String? email,
    String? phone,
    String? password,
    String? repeatPassword,
    String? Function()? nameError,
    String? Function()? emailError,
    String? Function()? phoneError,
    String? Function()? passwordError,
    String? Function()? repeatPasswordError,
    bool? includeChild,
    String? childName,
    int? childGrade,
    String? childExam,
    String? childUsername,
    String? childPassword,
    String? Function()? childNameError,
    String? Function()? childUsernameError,
    String? Function()? childPasswordError,
    bool? isSubmitting,
    String? Function()? errorMessage,
  }) {
    return ParentRegisterState(
      name: name ?? this.name,
      email: email ?? this.email,
      phone: phone ?? this.phone,
      password: password ?? this.password,
      repeatPassword: repeatPassword ?? this.repeatPassword,
      nameError: nameError != null ? nameError() : this.nameError,
      emailError: emailError != null ? emailError() : this.emailError,
      phoneError: phoneError != null ? phoneError() : this.phoneError,
      passwordError: passwordError != null ? passwordError() : this.passwordError,
      repeatPasswordError:
          repeatPasswordError != null ? repeatPasswordError() : this.repeatPasswordError,
      includeChild: includeChild ?? this.includeChild,
      childName: childName ?? this.childName,
      childGrade: childGrade ?? this.childGrade,
      childExam: childExam ?? this.childExam,
      childUsername: childUsername ?? this.childUsername,
      childPassword: childPassword ?? this.childPassword,
      childNameError: childNameError != null ? childNameError() : this.childNameError,
      childUsernameError:
          childUsernameError != null ? childUsernameError() : this.childUsernameError,
      childPasswordError:
          childPasswordError != null ? childPasswordError() : this.childPasswordError,
      isSubmitting: isSubmitting ?? this.isSubmitting,
      errorMessage: errorMessage != null ? errorMessage() : this.errorMessage,
    );
  }
}

/// Controller for parent registration flow.
class ParentRegisterController extends StateNotifier<ParentRegisterState> {
  ParentRegisterController(this._repository) : super(const ParentRegisterState());

  final dynamic _repository;

  static final RegExp _emailRegExp =
      RegExp(r'^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$');
  static final RegExp _phoneRegExp = RegExp(r'^\+91[6-9]\d{9}$');
  static final RegExp _letterRegExp = RegExp(r'[A-Za-z]');
  static final RegExp _digitRegExp = RegExp(r'\d');

  void onNameChanged(String value) {
    String? error;
    if (value.trim().length < 2 || value.trim().length > 100) {
      error = 'Full name must be between 2 and 100 characters.';
    }
    state = state.copyWith(name: value, nameError: () => error, errorMessage: () => null);
  }

  void onEmailChanged(String value) {
    String? error;
    if (!_emailRegExp.hasMatch(value.trim())) {
      error = 'Please enter a valid email address.';
    }
    state = state.copyWith(email: value.trim(), emailError: () => error, errorMessage: () => null);
  }

  void onPhoneChanged(String value) {
    String? error;
    if (!_phoneRegExp.hasMatch(value.trim())) {
      error = 'Please enter a valid Indian mobile number (+91 followed by 10 digits starting 6-9).';
    }
    state = state.copyWith(phone: value.trim(), phoneError: () => error, errorMessage: () => null);
  }

  void onPasswordChanged(String value) {
    String? error;
    if (value.length < 8) {
      error = 'Password must be at least 8 characters long.';
    } else if (!_letterRegExp.hasMatch(value) || !_digitRegExp.hasMatch(value)) {
      error = 'Password must contain at least one letter and one number.';
    }
    state = state.copyWith(
      password: value,
      passwordError: () => error,
      repeatPasswordError: () =>
          state.repeatPassword.isNotEmpty && value != state.repeatPassword
              ? 'Passwords do not match.'
              : null,
      errorMessage: () => null,
    );
  }

  void onRepeatPasswordChanged(String value) {
    String? error;
    if (value != state.password) {
      error = 'Passwords do not match.';
    }
    state = state.copyWith(
      repeatPassword: value,
      repeatPasswordError: () => error,
      errorMessage: () => null,
    );
  }

  void toggleIncludeChild(bool value) {
    state = state.copyWith(includeChild: value);
  }

  void onChildNameChanged(String value) {
    String? error;
    if (state.includeChild && (value.trim().length < 2 || value.trim().length > 100)) {
      error = "Child's full name must be between 2 and 100 characters.";
    }
    state = state.copyWith(childName: value, childNameError: () => error);
  }

  void onChildGradeChanged(int grade) {
    state = state.copyWith(childGrade: grade);
  }

  void onChildExamChanged(String exam) {
    state = state.copyWith(childExam: exam);
  }

  void onChildUsernameChanged(String value) {
    String? error;
    if (state.includeChild && (value.trim().length < 3 || value.trim().length > 30)) {
      error = 'Username must be between 3 and 30 characters.';
    }
    state = state.copyWith(childUsername: value.trim(), childUsernameError: () => error);
  }

  void onChildPasswordChanged(String value) {
    String? error;
    if (state.includeChild && value.length < 8) {
      error = 'Child password must be at least 8 characters.';
    }
    state = state.copyWith(childPassword: value, childPasswordError: () => error);
  }

  Future<bool> submit() async {
    // Validate all fields
    onNameChanged(state.name);
    onEmailChanged(state.email);
    onPhoneChanged(state.phone);
    onPasswordChanged(state.password);
    onRepeatPasswordChanged(state.repeatPassword);

    if (state.includeChild) {
      onChildNameChanged(state.childName);
      onChildUsernameChanged(state.childUsername);
      onChildPasswordChanged(state.childPassword);
    }

    if (!state.isValid) return false;

    state = state.copyWith(isSubmitting: true, errorMessage: () => null);

    final req = SimpleRegisterRequest(
      name: state.name.trim(),
      emailAddress: state.email.trim(),
      password: state.password,
      repeatPassword: state.repeatPassword,
      mobileNumber: state.phone.trim(),
    );

    final result = await _repository.registerSimple(req);

    if (result is ApiSuccess<AuthResponse>) {
      state = state.copyWith(isSubmitting: false);
      return true;
    } else if (result is ApiFailure<AuthResponse>) {
      state = state.copyWith(
        isSubmitting: false,
        errorMessage: () => result.error.message,
      );
      return false;
    }

    state = state.copyWith(isSubmitting: false);
    return false;
  }
}

final parentRegisterControllerProvider =
    StateNotifierProvider.autoDispose<ParentRegisterController, ParentRegisterState>((ref) {
  final repo = ref.watch(parentRepositoryProvider);
  return ParentRegisterController(repo);
});

/// Parent Registration Page specified in Phase 05 text.md §7.2.
class ParentRegisterPage extends ConsumerWidget {
  const ParentRegisterPage({super.key});

  /// Registration does not issue a session — authenticate with the same
  /// credentials and land in the Phase 09 onboarding wizard (preferences →
  /// child profile → exam selection). Falls back to email verification when
  /// the auto-login cannot establish a session.
  Future<void> _finishRegistration(
    BuildContext context,
    WidgetRef ref,
    ParentRegisterState state,
    ParentRegisterController controller,
  ) async {
    final success = await controller.submit();
    if (!success || !context.mounted) return;

    final loginResult = await ref
        .read(sessionRepositoryProvider)
        .loginWithEmail(state.email, state.password);
    if (!context.mounted) return;

    if (loginResult is ApiSuccess) {
      context.go(AppRoutes.onboardingPreferences);
    } else {
      context.go(
        '${AppRoutes.parentVerifyEmail}?email=${Uri.encodeComponent(state.email)}',
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(parentRegisterControllerProvider);
    final controller = ref.read(parentRegisterControllerProvider.notifier);
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Parent Registration'),
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      body: GlassBackground(
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(
                horizontal: DesignTokens.spacing24,
                vertical: DesignTokens.spacing16,
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: GlassCard(
                  padding: const EdgeInsets.all(DesignTokens.spacing24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Create Parent Account',
                        style: textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: DesignTokens.textPrimaryDark,
                        ),
                      ),
                      const SizedBox(height: DesignTokens.spacing4),
                      Text(
                        'Track and guide your child’s JEE/NEET journey.',
                        style: textTheme.bodySmall?.copyWith(
                          color: DesignTokens.textSecondaryDark,
                        ),
                      ),
                      const SizedBox(height: DesignTokens.spacing24),

                      // Error Banner if present
                      if (state.errorMessage != null) ...[
                        ErrorState(
                          title: 'Registration Failed',
                          message: state.errorMessage!,
                        ),
                        const SizedBox(height: DesignTokens.spacing16),
                      ],

                      // Full Name
                      GlassTextField(
                        label: 'Full Name',
                        hint: 'e.g. Rajesh Sharma',
                        prefixIcon: Icons.person_outline_rounded,
                        errorText: state.nameError,
                        onChanged: controller.onNameChanged,
                        textInputAction: TextInputAction.next,
                      ),
                      const SizedBox(height: DesignTokens.spacing16),

                      // Email Address
                      GlassTextField(
                        label: 'Email Address',
                        hint: 'e.g. rajesh@example.com',
                        prefixIcon: Icons.email_outlined,
                        keyboardType: TextInputType.emailAddress,
                        errorText: state.emailError,
                        onChanged: controller.onEmailChanged,
                        textInputAction: TextInputAction.next,
                      ),
                      const SizedBox(height: DesignTokens.spacing16),

                      // Mobile Number (+91)
                      GlassTextField(
                        label: 'Mobile Number (+91)',
                        hint: '+919876543210',
                        prefixIcon: Icons.phone_outlined,
                        keyboardType: TextInputType.phone,
                        errorText: state.phoneError,
                        onChanged: controller.onPhoneChanged,
                        textInputAction: TextInputAction.next,
                      ),
                      const SizedBox(height: DesignTokens.spacing16),

                      // Password
                      GlassTextField(
                        label: 'Password',
                        hint: 'At least 8 characters (letters & numbers)',
                        prefixIcon: Icons.lock_outline_rounded,
                        obscureText: true,
                        errorText: state.passwordError,
                        onChanged: controller.onPasswordChanged,
                        textInputAction: TextInputAction.next,
                      ),
                      const SizedBox(height: DesignTokens.spacing16),

                      // Repeat Password
                      GlassTextField(
                        label: 'Confirm Password',
                        hint: 'Re-enter your password',
                        prefixIcon: Icons.lock_reset_rounded,
                        obscureText: true,
                        errorText: state.repeatPasswordError,
                        onChanged: controller.onRepeatPasswordChanged,
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) => _finishRegistration(context, ref, state, controller),
                      ),
                      const SizedBox(height: DesignTokens.spacing20),

                      // Add Child Option Card
                      Container(
                        padding: const EdgeInsets.all(DesignTokens.spacing16),
                        decoration: BoxDecoration(
                          color: DesignTokens.primaryTeal.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(DesignTokens.radius16),
                          border: Border.all(
                            color: DesignTokens.primaryTeal.withValues(alpha: 0.3),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Row(
                                  children: [
                                    const Icon(
                                      Icons.person_add_alt_1_rounded,
                                      color: DesignTokens.electricCyan,
                                      size: 20,
                                    ),
                                    const SizedBox(width: DesignTokens.spacing8),
                                    Text(
                                      'Add Child Profile',
                                      style: textTheme.titleSmall?.copyWith(
                                        fontWeight: FontWeight.bold,
                                        color: DesignTokens.textPrimaryDark,
                                      ),
                                    ),
                                  ],
                                ),
                                Switch.adaptive(
                                  value: state.includeChild,
                                  onChanged: controller.toggleIncludeChild,
                                  activeThumbColor: DesignTokens.electricCyan,
                                ),
                              ],
                            ),
                            if (state.includeChild) ...[
                              const SizedBox(height: DesignTokens.spacing12),
                              Text(
                                'Provide your child’s academic details to link their profile immediately.',
                                style: textTheme.bodySmall?.copyWith(
                                  color: DesignTokens.textSecondaryDark,
                                ),
                              ),
                              const SizedBox(height: DesignTokens.spacing12),
                              GlassTextField(
                                label: "Child's Full Name",
                                hint: 'e.g. Aarav Sharma',
                                prefixIcon: Icons.badge_outlined,
                                errorText: state.childNameError,
                                onChanged: controller.onChildNameChanged,
                                textInputAction: TextInputAction.next,
                              ),
                              const SizedBox(height: DesignTokens.spacing12),
                              GlassTextField(
                                label: 'Student Username',
                                hint: 'e.g. aarav_jee',
                                prefixIcon: Icons.alternate_email_rounded,
                                errorText: state.childUsernameError,
                                onChanged: controller.onChildUsernameChanged,
                                textInputAction: TextInputAction.next,
                              ),
                              const SizedBox(height: DesignTokens.spacing12),
                              GlassTextField(
                                label: 'Student Password',
                                hint: 'Min. 8 characters',
                                prefixIcon: Icons.lock_outline_rounded,
                                obscureText: true,
                                errorText: state.childPasswordError,
                                onChanged: controller.onChildPasswordChanged,
                                textInputAction: TextInputAction.done,
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: DesignTokens.spacing24),

                      // Submit Button
                      GlassButton(
                        text: state.includeChild
                            ? 'Create Account & Link Child'
                            : 'Create Account',
                        variant: GlassButtonVariant.primary,
                        fullWidth: true,
                        isLoading: state.isSubmitting,
                        onPressed: state.isSubmitting
                            ? null
                            : () => _finishRegistration(context, ref, state, controller),
                      ),
                      const SizedBox(height: DesignTokens.spacing16),

                      // Login Link
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            'Already have an account? ',
                            style: textTheme.bodySmall?.copyWith(
                              color: DesignTokens.textSecondaryDark,
                            ),
                          ),
                          TextButton(
                            onPressed: () => context.go(AppRoutes.parentLogin),
                            child: const Text('Log In'),
                          ),
                        ],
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
