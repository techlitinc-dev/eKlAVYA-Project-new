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
import '../../../../core/session/session.dart';
import '../../../../router/routes.dart';
import '../../../auth/presentation/providers/auth_providers.dart';

/// State for parent login screen.
class ParentLoginState {
  const ParentLoginState({
    this.email = '',
    this.password = '',
    this.emailError,
    this.passwordError,
    this.isSubmitting = false,
    this.errorMessage,
    this.isLoggedIn = false,
  });

  final String email;
  final String password;
  final String? emailError;
  final String? passwordError;
  final bool isSubmitting;
  final String? errorMessage;
  final bool isLoggedIn;

  bool get isValid =>
      emailError == null &&
      passwordError == null &&
      email.isNotEmpty &&
      password.isNotEmpty;

  ParentLoginState copyWith({
    String? email,
    String? password,
    String? Function()? emailError,
    String? Function()? passwordError,
    bool? isSubmitting,
    String? Function()? errorMessage,
    bool? isLoggedIn,
  }) {
    return ParentLoginState(
      email: email ?? this.email,
      password: password ?? this.password,
      emailError: emailError != null ? emailError() : this.emailError,
      passwordError: passwordError != null ? passwordError() : this.passwordError,
      isSubmitting: isSubmitting ?? this.isSubmitting,
      errorMessage: errorMessage != null ? errorMessage() : this.errorMessage,
      isLoggedIn: isLoggedIn ?? this.isLoggedIn,
    );
  }
}

/// Controller for parent login screen.
class ParentLoginController extends StateNotifier<ParentLoginState> {
  ParentLoginController(this._sessionRepository) : super(const ParentLoginState());

  final dynamic _sessionRepository;

  static final RegExp _emailRegExp =
      RegExp(r'^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$');

  void onEmailChanged(String value) {
    String? error;
    if (!_emailRegExp.hasMatch(value.trim())) {
      error = 'Please enter a valid email address.';
    }
    state = state.copyWith(email: value.trim(), emailError: () => error, errorMessage: () => null);
  }

  void onPasswordChanged(String value) {
    String? error;
    if (value.isEmpty) {
      error = 'Password cannot be empty.';
    }
    state = state.copyWith(password: value, passwordError: () => error, errorMessage: () => null);
  }

  Future<bool> login() async {
    onEmailChanged(state.email);
    onPasswordChanged(state.password);

    if (!state.isValid) return false;

    state = state.copyWith(isSubmitting: true, errorMessage: () => null);
    final result = await _sessionRepository.loginWithEmail(state.email, state.password);

    if (result is ApiSuccess<Session>) {
      state = state.copyWith(isSubmitting: false, isLoggedIn: true);
      return true;
    } else if (result is ApiFailure<Session>) {
      // User-visible string per text.md §4: 401 -> "Incorrect email or password."
      final displayMessage = result.error.httpStatus == 401
          ? 'Incorrect email or password.'
          : result.error.message;

      state = state.copyWith(
        isSubmitting: false,
        errorMessage: () => displayMessage,
      );
      return false;
    }

    state = state.copyWith(isSubmitting: false);
    return false;
  }
}

final parentLoginControllerProvider =
    StateNotifierProvider.autoDispose<ParentLoginController, ParentLoginState>((ref) {
  final sessionRepo = ref.watch(sessionRepositoryProvider);
  return ParentLoginController(sessionRepo);
});

/// Parent Login Page specified in Phase 05 text.md §7.4.
class ParentLoginPage extends ConsumerWidget {
  const ParentLoginPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(parentLoginControllerProvider);
    final controller = ref.read(parentLoginControllerProvider.notifier);
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Parent Login'),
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
                constraints: const BoxConstraints(maxWidth: 440),
                child: GlassCard(
                  padding: const EdgeInsets.all(DesignTokens.spacing24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Welcome Back',
                        style: textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: DesignTokens.textPrimaryDark,
                        ),
                      ),
                      const SizedBox(height: DesignTokens.spacing4),
                      Text(
                        'Log in to view your child’s preparation progress.',
                        style: textTheme.bodySmall?.copyWith(
                          color: DesignTokens.textSecondaryDark,
                        ),
                      ),
                      const SizedBox(height: DesignTokens.spacing24),

                      // Error Banner
                      if (state.errorMessage != null) ...[
                        ErrorState(
                          title: 'Login Failed',
                          message: state.errorMessage!,
                        ),
                        const SizedBox(height: DesignTokens.spacing16),
                      ],

                      // Email Field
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

                      // Password Field
                      GlassTextField(
                        label: 'Password',
                        hint: 'Your password',
                        prefixIcon: Icons.lock_outline_rounded,
                        obscureText: true,
                        errorText: state.passwordError,
                        onChanged: controller.onPasswordChanged,
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) async {
                          final ok = await controller.login();
                          if (ok && context.mounted) {
                            context.go(AppRoutes.parentDashboard);
                          }
                        },
                      ),
                      const SizedBox(height: DesignTokens.spacing8),

                      // Forgot Password Link (Gap #3)
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          onPressed: () => context.go(AppRoutes.parentForgotPassword),
                          child: const Text('Forgot password?'),
                        ),
                      ),
                      const SizedBox(height: DesignTokens.spacing16),

                      // Log In Button
                      GlassButton(
                        text: 'Log In',
                        variant: GlassButtonVariant.primary,
                        fullWidth: true,
                        isLoading: state.isSubmitting,
                        onPressed: state.isSubmitting
                            ? null
                            : () async {
                                final ok = await controller.login();
                                if (ok && context.mounted) {
                                  context.go(AppRoutes.parentDashboard);
                                }
                              },
                      ),
                      const SizedBox(height: DesignTokens.spacing16),

                      // Registration Link
                      Wrap(
                        alignment: WrapAlignment.center,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            "Don't have an account? ",
                            style: textTheme.bodySmall?.copyWith(
                              color: DesignTokens.textSecondaryDark,
                            ),
                          ),
                          TextButton(
                            onPressed: () => context.go(AppRoutes.parentRegister),
                            child: const Text('Sign Up'),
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
