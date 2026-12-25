import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import '../../../../core/design_system/components/error_state.dart';
import '../../../../core/design_system/components/glass_button.dart';
import '../../../../core/design_system/components/glass_card.dart';
import '../../../../core/design_system/components/glass_text_field.dart';
import '../../../../core/design_system/glass_background.dart';
import '../../../../core/design_system/tokens/colors.dart';
import '../../../../core/design_system/tokens/shapes.dart';
import '../../../../core/design_system/tokens/spacing.dart';
import '../../../../core/design_system/tokens/typography.dart';
import '../../../../core/network/api_error.dart';
import '../../../../core/network/api_result.dart';
import '../../../../router/routes.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../../auth/presentation/widgets/auth_debug_banner.dart';
import '../../data/dto/parent_dtos.dart';
import '../providers/parent_providers.dart';

/// Form state for parent registration.
class ParentRegisterState {
  const ParentRegisterState({
    this.name = '',
    this.email = '',
    this.phone = '',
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

  // Optional immediate child setup fields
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
      name.trim().isNotEmpty &&
      email.trim().isNotEmpty &&
      phone.trim().isNotEmpty &&
      password.isNotEmpty &&
      repeatPassword.isNotEmpty &&
      (!includeChild ||
          (childNameError == null &&
              childUsernameError == null &&
              childPasswordError == null &&
              childName.trim().isNotEmpty &&
              childUsername.trim().isNotEmpty &&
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
      repeatPasswordError: repeatPasswordError != null
          ? repeatPasswordError()
          : this.repeatPasswordError,
      includeChild: includeChild ?? this.includeChild,
      childName: childName ?? this.childName,
      childGrade: childGrade ?? this.childGrade,
      childExam: childExam ?? this.childExam,
      childUsername: childUsername ?? this.childUsername,
      childPassword: childPassword ?? this.childPassword,
      childNameError:
          childNameError != null ? childNameError() : this.childNameError,
      childUsernameError: childUsernameError != null
          ? childUsernameError()
          : this.childUsernameError,
      childPasswordError: childPasswordError != null
          ? childPasswordError()
          : this.childPasswordError,
      isSubmitting: isSubmitting ?? this.isSubmitting,
      errorMessage: errorMessage != null ? errorMessage() : this.errorMessage,
    );
  }
}

/// Controller for parent registration flow with web-parity validation & 422 mapping.
class ParentRegisterController extends StateNotifier<ParentRegisterState> {
  ParentRegisterController(this._repository) : super(const ParentRegisterState());

  final dynamic _repository;

  static final RegExp _emailRegExp =
      RegExp(r'^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$');
  static final RegExp _phoneRegExp = RegExp(r'^(\+91)?[6-9]\d{9}$');
  static final RegExp _letterRegExp = RegExp(r'[A-Za-z]');
  static final RegExp _digitRegExp = RegExp(r'\d');

  /// Normalizes a valid Indian 10-digit mobile number to `+91XXXXXXXXXX`.
  static String normalizeIndianMobile(String raw) {
    final trimmed = raw.trim().replaceAll(RegExp(r'[\s-]'), '');
    if (RegExp(r'^[6-9]\d{9}$').hasMatch(trimmed)) {
      return '+91$trimmed';
    }
    return trimmed;
  }

  void onNameChanged(String value) {
    String? error;
    final trimmed = value.trim();
    if (trimmed.length < 2 || trimmed.length > 100) {
      error = 'Full name must be between 2 and 100 characters.';
    }
    state = state.copyWith(
      name: value,
      nameError: () => error,
      errorMessage: () => null,
    );
  }

  void onEmailChanged(String value) {
    final trimmed = value.trim();
    String? error;
    if (!_emailRegExp.hasMatch(trimmed)) {
      error = 'Please enter a valid email address.';
    }
    state = state.copyWith(
      email: trimmed,
      emailError: () => error,
      errorMessage: () => null,
    );
  }

  void onPhoneChanged(String value) {
    final normalized = value.trim().replaceAll(RegExp(r'[\s-]'), '');
    String? error;
    if (!_phoneRegExp.hasMatch(normalized)) {
      error =
          'Enter a valid 10-digit Indian mobile number (starts with 6, 7, 8 or 9).';
    }
    state = state.copyWith(
      phone: normalized,
      phoneError: () => error,
      errorMessage: () => null,
    );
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
    if (state.includeChild &&
        (value.trim().length < 2 || value.trim().length > 100)) {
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
    if (state.includeChild &&
        (value.trim().length < 3 || value.trim().length > 30)) {
      error = 'Username must be between 3 and 30 characters.';
    }
    state = state.copyWith(
      childUsername: value.trim(),
      childUsernameError: () => error,
    );
  }

  void onChildPasswordChanged(String value) {
    String? error;
    if (state.includeChild && value.length < 8) {
      error = 'Child password must be at least 8 characters.';
    }
    state = state.copyWith(
      childPassword: value,
      childPasswordError: () => error,
    );
  }

  Future<bool> submit() async {
    if (state.isSubmitting) return false;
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
      emailAddress: state.email.trim().toLowerCase(),
      password: state.password,
      repeatPassword: state.repeatPassword,
      mobileNumber: normalizeIndianMobile(state.phone),
    );

    final result = await _repository.registerSimple(req);
    if (!mounted) return false;

    if (result is ApiSuccess<AuthResponse>) {
      state = state.copyWith(isSubmitting: false);
      return true;
    } else if (result is ApiFailure<AuthResponse>) {
      final apiError = result.error;
      final fields = _extractServerFieldErrors(apiError);
      state = state.copyWith(
        isSubmitting: false,
        nameError: fields['name'] != null ? () => fields['name'] : null,
        emailError: fields['email'] != null ? () => fields['email'] : null,
        phoneError: fields['phone'] != null ? () => fields['phone'] : null,
        passwordError:
            fields['password'] != null ? () => fields['password'] : null,
        repeatPasswordError: fields['repeat_password'] != null
            ? () => fields['repeat_password']
            : null,
        errorMessage: () => apiError.message,
      );
      return false;
    }

    state = state.copyWith(isSubmitting: false);
    return false;
  }

  static Map<String, String> _extractServerFieldErrors(ApiError error) {
    final mapped = <String, String>{};
    final details = error.details;
    if (details is List) {
      for (final item in details) {
        if (item is Map) {
          final loc = item['loc'];
          final msg = item['msg']?.toString();
          if (loc is List && loc.isNotEmpty && msg != null && msg.isNotEmpty) {
            final key = _canonicalFieldKey(loc.last.toString());
            if (key != null) {
              mapped[key] = msg;
            }
          }
        }
      }
    } else if (details is Map) {
      for (final entry in details.entries) {
        final key = _canonicalFieldKey(entry.key.toString());
        final val = entry.value?.toString();
        if (key != null && val != null && val.isNotEmpty) {
          mapped[key] = val;
        }
      }
    }

    // Surface uniqueness conflicts under email if no explicit field error exists.
    if (!mapped.containsKey('email') &&
        (error.httpStatus == 409 ||
            error.message.toLowerCase().contains('already exists'))) {
      mapped['email'] = error.message;
    }

    return mapped;
  }

  static String? _canonicalFieldKey(String rawKey) {
    return switch (rawKey.trim().toLowerCase()) {
      'name' || 'full_name' => 'name',
      'email' || 'email_address' => 'email',
      'phone' || 'mobile' || 'mobile_number' => 'phone',
      'password' => 'password',
      'repeat_password' || 'confirm_password' => 'repeat_password',
      _ => null,
    };
  }
}

final parentRegisterControllerProvider = StateNotifierProvider.autoDispose<
    ParentRegisterController, ParentRegisterState>((ref) {
  final repo = ref.watch(parentRepositoryProvider);
  return ParentRegisterController(repo);
});

/// Parent Registration Page matching web `LandingAndAuth` validation & step flow.
class ParentRegisterPage extends ConsumerStatefulWidget {
  const ParentRegisterPage({super.key});

  @override
  ConsumerState<ParentRegisterPage> createState() => _ParentRegisterPageState();
}

class _ParentRegisterPageState extends ConsumerState<ParentRegisterPage> {
  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;
  bool _isFinishing = false;

  Future<void> _finishRegistration(
    ParentRegisterState state,
    ParentRegisterController controller,
  ) async {
    if (_isFinishing) return;
    _isFinishing = true;
    try {
      final success = await controller.submit();
      if (!success || !mounted) return;

      // Best-effort silent login so verification & child creation routes carry a Bearer token.
      String? parentId;
      try {
        final loginResult = await ref
            .read(sessionRepositoryProvider)
            .loginWithEmail(state.email, state.password);
        parentId = loginResult.dataOrNull?.actorId;
      } catch (_) {
        // Proceed to verification step cleanly; user can confirm/login afterwards.
      }
      if (!mounted) return;

      if (state.includeChild && parentId != null && parentId.isNotEmpty) {
        final rawIdent = state.childUsername.trim();
        final childEmail = rawIdent.contains('@')
            ? rawIdent.toLowerCase()
            : '${rawIdent.toLowerCase()}@student.eklavya.app';
        final childRes =
            await ref.read(parentRepositoryProvider).createStudentAccount(
          parentId,
          {
            'name': state.childName.trim(),
            'email': childEmail,
            'password': state.childPassword,
            'grade': state.childGrade,
            'target_exam': state.childExam,
          },
        );
        if (!mounted) return;
        if (childRes is ApiFailure<Map<String, dynamic>>) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Account created, but linking child failed: ${childRes.error.message}',
              ),
              backgroundColor: EklavyaColors.error,
            ),
          );
        }
      }

      final phone = ParentRegisterController.normalizeIndianMobile(state.phone);
      context.go(
        Uri(
          path: AppRoutes.parentVerifyEmail,
          queryParameters: {
            'email': state.email,
            if (phone.isNotEmpty) 'phone': phone,
          },
        ).toString(),
      );
    } finally {
      _isFinishing = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(parentRegisterControllerProvider);
    final controller = ref.read(parentRegisterControllerProvider.notifier);

    return Scaffold(
      backgroundColor: Colors.transparent,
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
                horizontal: EklavyaSpacing.s6,
                vertical: EklavyaSpacing.s4,
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const AuthDebugBanner(),
                    GlassCard(
                      variant: GlassCardVariant.strong,
                      padding: const EdgeInsets.all(EklavyaSpacing.s6),
                      child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'Create Parent Account',
                        style: EklavyaTypography.h2,
                      ),
                      const SizedBox(height: EklavyaSpacing.s1),
                      Text(
                        'Track and guide your child’s JEE/NEET journey.',
                        style: EklavyaTypography.bodySmall.copyWith(
                          color: EklavyaColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: EklavyaSpacing.s6),

                      if (state.errorMessage != null) ...[
                        ErrorState(
                          title: 'Registration Failed',
                          message: state.errorMessage!,
                          onRetry: state.isSubmitting
                              ? null
                              : () => _finishRegistration(state, controller),
                        ),
                        const SizedBox(height: EklavyaSpacing.s4),
                      ],

                      GlassTextField(
                        label: 'Full Name',
                        hint: 'e.g. Rajesh Sharma',
                        prefixIcon: Icons.person_outline_rounded,
                        errorText: state.nameError,
                        onChanged: controller.onNameChanged,
                        textInputAction: TextInputAction.next,
                      ),
                      const SizedBox(height: EklavyaSpacing.s4),

                      GlassTextField(
                        label: 'Email Address',
                        hint: 'e.g. rajesh@example.com',
                        prefixIcon: Icons.email_outlined,
                        keyboardType: TextInputType.emailAddress,
                        errorText: state.emailError,
                        onChanged: controller.onEmailChanged,
                        textInputAction: TextInputAction.next,
                      ),
                      const SizedBox(height: EklavyaSpacing.s4),

                      GlassTextField(
                        label: 'Mobile Number (+91)',
                        hint: '10-digit mobile (e.g. 9876543210)',
                        prefixIcon: Icons.phone_outlined,
                        keyboardType: TextInputType.phone,
                        errorText: state.phoneError,
                        onChanged: controller.onPhoneChanged,
                        textInputAction: TextInputAction.next,
                      ),
                      const SizedBox(height: EklavyaSpacing.s4),

                      GlassTextField(
                        label: 'Password',
                        hint: 'At least 8 characters (letters & numbers)',
                        prefixIcon: Icons.lock_outline_rounded,
                        obscureText: _obscurePassword,
                        suffixIcon: IconButton(
                          icon: Icon(
                            _obscurePassword
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                            size: 20,
                            color: EklavyaColors.textSecondary,
                          ),
                          onPressed: () => setState(
                            () => _obscurePassword = !_obscurePassword,
                          ),
                        ),
                        errorText: state.passwordError,
                        onChanged: controller.onPasswordChanged,
                        textInputAction: TextInputAction.next,
                      ),
                      const SizedBox(height: EklavyaSpacing.s4),

                      GlassTextField(
                        label: 'Confirm Password',
                        hint: 'Re-enter your password',
                        prefixIcon: Icons.lock_reset_rounded,
                        obscureText: _obscureConfirmPassword,
                        suffixIcon: IconButton(
                          icon: Icon(
                            _obscureConfirmPassword
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                            size: 20,
                            color: EklavyaColors.textSecondary,
                          ),
                          onPressed: () => setState(
                            () => _obscureConfirmPassword =
                                !_obscureConfirmPassword,
                          ),
                        ),
                        errorText: state.repeatPasswordError,
                        onChanged: controller.onRepeatPasswordChanged,
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) =>
                            _finishRegistration(state, controller),
                      ),
                      const SizedBox(height: EklavyaSpacing.s5),

                      Container(
                        padding: const EdgeInsets.all(EklavyaSpacing.s4),
                        decoration: BoxDecoration(
                          color: EklavyaColors.primary.withValues(alpha: 0.08),
                          borderRadius: EklavyaShapes.borderRadiusM,
                          border: Border.all(
                            color: EklavyaColors.glassBorder,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Row(
                                    children: [
                                      const Icon(
                                        Icons.person_add_alt_1_rounded,
                                        color: EklavyaColors.primaryStrong,
                                        size: 20,
                                      ),
                                      const SizedBox(width: EklavyaSpacing.s2),
                                      Flexible(
                                        child: Text(
                                          'Add Child Profile',
                                          style: EklavyaTypography.bodySmall
                                              .copyWith(
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Switch.adaptive(
                                  value: state.includeChild,
                                  onChanged: controller.toggleIncludeChild,
                                  activeThumbColor: EklavyaColors.primaryMid,
                                ),
                              ],
                            ),
                            if (state.includeChild) ...[
                              const SizedBox(height: EklavyaSpacing.s3),
                              Text(
                                'Provide your child’s academic details to link their profile immediately.',
                                style: EklavyaTypography.caption.copyWith(
                                  color: EklavyaColors.textSecondary,
                                ),
                              ),
                              const SizedBox(height: EklavyaSpacing.s3),
                              GlassTextField(
                                label: "Child's Full Name",
                                hint: 'e.g. Aarav Sharma',
                                prefixIcon: Icons.badge_outlined,
                                errorText: state.childNameError,
                                onChanged: controller.onChildNameChanged,
                                textInputAction: TextInputAction.next,
                              ),
                              const SizedBox(height: EklavyaSpacing.s3),
                              GlassTextField(
                                label: 'Student Username',
                                hint: 'e.g. aarav_jee',
                                prefixIcon: Icons.alternate_email_rounded,
                                errorText: state.childUsernameError,
                                onChanged: controller.onChildUsernameChanged,
                                textInputAction: TextInputAction.next,
                              ),
                              const SizedBox(height: EklavyaSpacing.s3),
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
                      const SizedBox(height: EklavyaSpacing.s6),

                      GlassButton(
                        text: state.includeChild
                            ? 'Create Account & Link Child'
                            : 'Create Account',
                        variant: GlassButtonVariant.primary,
                        fullWidth: true,
                        isLoading: state.isSubmitting,
                        onPressed: state.isSubmitting
                            ? null
                            : () => _finishRegistration(state, controller),
                      ),
                      const SizedBox(height: EklavyaSpacing.s4),

                      Wrap(
                        alignment: WrapAlignment.center,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            'Already have an account? ',
                            style: EklavyaTypography.bodySmall.copyWith(
                              color: EklavyaColors.textSecondary,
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
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
