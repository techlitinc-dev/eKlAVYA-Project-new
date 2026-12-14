import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/design_system/components/error_state.dart';
import '../../../../core/design_system/components/glass_button.dart';
import '../../../../core/design_system/components/glass_card.dart';
import '../../../../core/design_system/components/glass_chip.dart';
import '../../../../core/design_system/glass_background.dart';
import '../../../../core/design_system/tokens/design_tokens.dart';
import '../../../../router/routes.dart';
import '../controllers/onboarding_controller.dart';
import '../providers/onboarding_providers.dart';

/// Step 1 of the Phase 09 parent onboarding wizard — language & notification
/// preferences (task.md 9.2).
///
/// Language options are limited to the backend contract
/// (`PreferencesRequest.language`: en/hi/mr). The full 11-language selector
/// belongs to the Hermes mentor screen (FR-J3-2), not this step.
class OnboardingPreferencesPage extends ConsumerStatefulWidget {
  const OnboardingPreferencesPage({super.key});

  @override
  ConsumerState<OnboardingPreferencesPage> createState() =>
      _OnboardingPreferencesPageState();
}

class _OnboardingPreferencesPageState
    extends ConsumerState<OnboardingPreferencesPage> {
  static const _languages = [
    ('en', 'English'),
    ('hi', 'हिंदी (Hindi)'),
    ('mr', 'मराठी (Marathi)'),
  ];

  static const _involvementLevels = [
    ('high', 'Highly involved'),
    ('medium', 'Moderately involved'),
    ('low', 'Hands-off'),
  ];

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(onboardingControllerProvider);
    final controller = ref.read(onboardingControllerProvider.notifier);
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Parent Onboarding • Step 1 of 3'),
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      body: GlassBackground(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(DesignTokens.spacing16),
            children: [
              Text(
                'Language & Notifications',
                style: textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: DesignTokens.textPrimaryDark,
                ),
              ),
              const SizedBox(height: DesignTokens.spacing8),
              Text(
                'Choose how Mentor AI should communicate with you. These preferences drive bilingual daily summaries and alerts.',
                style: textTheme.bodySmall?.copyWith(
                  color: DesignTokens.textSecondaryDark,
                ),
              ),
              const SizedBox(height: DesignTokens.spacing24),

              // Language picker (GlassChip rows)
              GlassCard(
                padding: const EdgeInsets.all(DesignTokens.spacing16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Preferred Language',
                      style: textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: DesignTokens.textPrimaryDark,
                      ),
                    ),
                    const SizedBox(height: DesignTokens.spacing12),
                    Wrap(
                      spacing: DesignTokens.spacing8,
                      runSpacing: DesignTokens.spacing8,
                      children: [
                        for (final (code, label) in _languages)
                          GlassChip(
                            label: label,
                            isSelected: state.language == code,
                            onSelected: (_) => controller.onLanguageChanged(code),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: DesignTokens.spacing16),

              // Notification toggles
              GlassCard(
                padding: const EdgeInsets.all(DesignTokens.spacing16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Notification Preferences',
                      style: textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: DesignTokens.textPrimaryDark,
                      ),
                    ),
                    const SizedBox(height: DesignTokens.spacing8),
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Email notifications'),
                      subtitle: const Text('Daily summaries & weekly reports'),
                      value: state.emailNotifications,
                      onChanged: controller.onEmailNotificationsChanged,
                    ),
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('SMS notifications'),
                      subtitle: const Text('Important alerts via text message'),
                      value: state.smsNotifications,
                      onChanged: controller.onSmsNotificationsChanged,
                    ),
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Push notifications'),
                      subtitle: const Text('Concept Wall & streak alerts in-app'),
                      value: state.pushNotifications,
                      onChanged: controller.onPushNotificationsChanged,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: DesignTokens.spacing16),

              // Teaching involvement (required by the backend contract)
              GlassCard(
                padding: const EdgeInsets.all(DesignTokens.spacing16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Teaching Involvement',
                      style: textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: DesignTokens.textPrimaryDark,
                      ),
                    ),
                    const SizedBox(height: DesignTokens.spacing12),
                    Wrap(
                      spacing: DesignTokens.spacing8,
                      runSpacing: DesignTokens.spacing8,
                      children: [
                        for (final (level, label) in _involvementLevels)
                          GlassChip(
                            label: label,
                            isSelected: state.teachingInvolvement == level,
                            onSelected: (_) =>
                                controller.onTeachingInvolvementChanged(level),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: DesignTokens.spacing24),

              if (state.stepError != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: DesignTokens.spacing12),
                  child: ErrorState(
                    title: 'Could not save preferences',
                    message: state.stepError!,
                    onRetry: () => _submit(controller),
                  ),
                ),

              GlassButton(
                text: 'Continue — Create Child Profile',
                variant: GlassButtonVariant.primary,
                fullWidth: true,
                isLoading: state.isSubmittingStep,
                onPressed: state.isSubmittingStep ? null : () => _submit(controller),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _submit(OnboardingController controller) async {
    final ok = await controller.submitPreferences();
    if (ok && mounted) {
      // Step 2 reuses the existing ChildProfileCreatePage; after success it
      // routes back here via the `next=onboarding_exam` query parameter.
      context.go(AppRoutes.parentChildProfileCreateWithNext);
    }
  }
}
