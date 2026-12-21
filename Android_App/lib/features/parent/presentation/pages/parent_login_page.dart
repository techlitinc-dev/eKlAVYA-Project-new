import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import '../../../../core/design_system/components/error_state.dart';
import '../../../../core/design_system/components/glass_button.dart';
import '../../../../core/design_system/components/glass_card.dart';
import '../../../../core/design_system/components/glass_text_field.dart';
import '../../../../core/design_system/components/status_pill.dart';
import '../../../../core/design_system/glass_background.dart';
import '../../../../core/design_system/tokens/colors.dart';
import '../../../../core/design_system/tokens/spacing.dart';
import '../../../../core/design_system/tokens/typography.dart';
import '../../../../core/network/api_result.dart';
import '../../../../core/session/session.dart';
import '../../../../router/routes.dart';
import '../../../auth/presentation/controllers/cooldown_ticker.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../../auth/presentation/widgets/auth_debug_banner.dart';

/// State for parent login screen.
class ParentLoginState {
  const ParentLoginState({
    this.email = '',
    this.password = '',
    this.emailError,
    this.passwordError,
    this.isSubmitting = false,
    this.errorMessage,
    this.cooldownSeconds = 0,
    this.isMaintenanceMode = false,
    this.maintenanceMessage,
    this.isLoggedIn = false,
  });

  final String email;
  final String password;
  final String? emailError;
  final String? passwordError;
  final bool isSubmitting;
  final String? errorMessage;
  final int cooldownSeconds;
  final bool isMaintenanceMode;
  final String? maintenanceMessage;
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
    int? cooldownSeconds,
    bool? isMaintenanceMode,
    String? Function()? maintenanceMessage,
    bool? isLoggedIn,
  }) {
    return ParentLoginState(
      email: email ?? this.email,
      password: password ?? this.password,
      emailError: emailError != null ? emailError() : this.emailError,
      passwordError:
          passwordError != null ? passwordError() : this.passwordError,
      isSubmitting: isSubmitting ?? this.isSubmitting,
      errorMessage: errorMessage != null ? errorMessage() : this.errorMessage,
      cooldownSeconds: cooldownSeconds ?? this.cooldownSeconds,
      isMaintenanceMode: isMaintenanceMode ?? this.isMaintenanceMode,
      maintenanceMessage: maintenanceMessage != null
          ? maintenanceMessage()
          : this.maintenanceMessage,
      isLoggedIn: isLoggedIn ?? this.isLoggedIn,
    );
  }
}

/// Controller for parent login screen handling 401/429/MAINTENANCE_MODE states.
class ParentLoginController extends StateNotifier<ParentLoginState> {
  ParentLoginController(this._sessionRepository)
      : _ticker = CooldownTicker(),
        super(const ParentLoginState());

  final dynamic _sessionRepository;
  final CooldownTicker _ticker;

  static final RegExp _emailRegExp =
      RegExp(r'^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$');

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

  void onPasswordChanged(String value) {
    String? error;
    if (value.isEmpty) {
      error = 'Password cannot be empty.';
    }
    state = state.copyWith(
      password: value,
      passwordError: () => error,
      errorMessage: () => null,
    );
  }

  void exitMaintenanceMode() {
    state = state.copyWith(
      isMaintenanceMode: false,
      maintenanceMessage: () => null,
      errorMessage: () => null,
    );
  }

  Future<bool> login() async {
    onEmailChanged(state.email);
    onPasswordChanged(state.password);

    if (!state.isValid || state.cooldownSeconds > 0 || state.isSubmitting) {
      return false;
    }

    state = state.copyWith(
      isSubmitting: true,
      errorMessage: () => null,
      isMaintenanceMode: false,
      maintenanceMessage: () => null,
    );

    final result =
        await _sessionRepository.loginWithEmail(state.email, state.password);

    if (result is ApiSuccess<Session>) {
      _ticker.stop();
      state = state.copyWith(
        isSubmitting: false,
        isLoggedIn: true,
        cooldownSeconds: 0,
      );
      return true;
    } else if (result is ApiFailure<Session>) {
      final apiError = result.error;
      if (apiError.isMaintenanceMode) {
        _ticker.stop();
        state = state.copyWith(
          isSubmitting: false,
          isMaintenanceMode: true,
          maintenanceMessage: () => apiError.message,
          errorMessage: () => null,
        );
        return false;
      }

      if (apiError.isRateLimited) {
        final retryAfter = apiError.retryAfterSeconds ?? 30;
        state = state.copyWith(
          isSubmitting: false,
          cooldownSeconds: retryAfter,
          errorMessage: () =>
              'Too many login attempts. Try again in ${retryAfter}s.',
        );
        _ticker.start(retryAfter, (remaining) {
          if (!mounted) return;
          state = state.copyWith(
            cooldownSeconds: remaining,
            errorMessage: () => remaining > 0
                ? 'Too many login attempts. Try again in ${remaining}s.'
                : null,
          );
        });
        return false;
      }

      // 401 always shows a generic non-enumerating error message.
      final displayMessage = apiError.httpStatus == 401
          ? 'Invalid credentials. Please check your email and password.'
          : apiError.message;

      state = state.copyWith(
        isSubmitting: false,
        errorMessage: () => displayMessage,
      );
      return false;
    }

    state = state.copyWith(isSubmitting: false);
    return false;
  }

  @override
  void dispose() {
    _ticker.stop();
    super.dispose();
  }
}

final parentLoginControllerProvider = StateNotifierProvider.autoDispose<
    ParentLoginController, ParentLoginState>((ref) {
  final sessionRepo = ref.watch(sessionRepositoryProvider);
  return ParentLoginController(sessionRepo);
});

/// Parent Login Page matching web login validation, 429 cooldown, and maintenance mode.
class ParentLoginPage extends ConsumerStatefulWidget {
  const ParentLoginPage({super.key});

  @override
  ConsumerState<ParentLoginPage> createState() => _ParentLoginPageState();
}

class _ParentLoginPageState extends ConsumerState<ParentLoginPage> {
  bool _obscurePassword = true;

  Future<void> _handleLogin(ParentLoginController controller) async {
    final ok = await controller.login();
    if (ok && mounted) {
      context.go(AppRoutes.parentDashboard);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(parentLoginControllerProvider);
    final controller = ref.read(parentLoginControllerProvider.notifier);

    if (state.isMaintenanceMode) {
      return Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          title: const Text('Parent Login'),
          backgroundColor: Colors.transparent,
          elevation: 0,
        ),
        body: GlassBackground(
          child: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(EklavyaSpacing.s6),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 440),
                  child: GlassCard(
                    variant: GlassCardVariant.strong,
                    padding: const EdgeInsets.all(EklavyaSpacing.s6),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const StatusPill(
                          label: 'Maintenance Mode',
                          type: StatusPillType.warning,
                        ),
                        const SizedBox(height: EklavyaSpacing.s5),
                        const Icon(
                          Icons.engineering_rounded,
                          size: 56,
                          color: EklavyaColors.warning,
                        ),
                        const SizedBox(height: EklavyaSpacing.s4),
                        const Text(
                          'Scheduled Maintenance',
                          style: EklavyaTypography.h2,
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: EklavyaSpacing.s2),
                        Text(
                          state.maintenanceMessage ??
                              'eKlAVYA is temporarily unavailable for scheduled maintenance. Please check back shortly.',
                          style: EklavyaTypography.bodySmall.copyWith(
                            color: EklavyaColors.textSecondary,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: EklavyaSpacing.s6),
                        GlassButton(
                          text: 'Try Again',
                          variant: GlassButtonVariant.primary,
                          fullWidth: true,
                          onPressed: controller.exitMaintenanceMode,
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

    return Scaffold(
      backgroundColor: Colors.transparent,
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
                horizontal: EklavyaSpacing.s6,
                vertical: EklavyaSpacing.s4,
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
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
                        'Welcome Back',
                        style: EklavyaTypography.h2,
                      ),
                      const SizedBox(height: EklavyaSpacing.s1),
                      Text(
                        'Log in to view your child’s preparation progress.',
                        style: EklavyaTypography.bodySmall.copyWith(
                          color: EklavyaColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: EklavyaSpacing.s6),

                      if (state.errorMessage != null) ...[
                        ErrorState(
                          title: 'Login Failed',
                          message: state.errorMessage!,
                        ),
                        const SizedBox(height: EklavyaSpacing.s4),
                      ],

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
                        label: 'Password',
                        hint: 'Your password',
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
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) => _handleLogin(controller),
                      ),
                      const SizedBox(height: EklavyaSpacing.s2),

                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          onPressed: () =>
                              context.go(AppRoutes.parentForgotPassword),
                          child: const Text('Forgot password?'),
                        ),
                      ),
                      const SizedBox(height: EklavyaSpacing.s4),

                      GlassButton(
                        text: state.cooldownSeconds > 0
                            ? 'Wait ${state.cooldownSeconds}s'
                            : 'Log In',
                        variant: GlassButtonVariant.primary,
                        fullWidth: true,
                        isLoading: state.isSubmitting,
                        onPressed:
                            state.isSubmitting || state.cooldownSeconds > 0
                                ? null
                                : () => _handleLogin(controller),
                      ),
                      const SizedBox(height: EklavyaSpacing.s4),

                      Wrap(
                        alignment: WrapAlignment.center,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            "Don't have an account? ",
                            style: EklavyaTypography.bodySmall.copyWith(
                              color: EklavyaColors.textSecondary,
                            ),
                          ),
                          TextButton(
                            onPressed: () =>
                                context.go(AppRoutes.parentRegister),
                            child: const Text('Create account'),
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
