import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/config/app_config.dart';
import '../../../../core/motion/haptics.dart';
import '../../../../core/design_system/components/glass_button.dart';
import '../../../../core/design_system/components/glass_dialog.dart';
import '../../../../core/design_system/components/skeleton_loader.dart';
import '../../../../core/design_system/components/status_pill.dart';
import '../../../../core/design_system/tokens/colors.dart';
import '../../../../core/design_system/tokens/design_tokens.dart';
import '../../../../core/design_system/tokens/elevation.dart';
import '../../../../core/network/api_result.dart';
import '../../../../core/session/session_manager.dart';
import '../../../../core/session/session_providers.dart';
import '../../../../core/session/session_scope.dart';
import '../../../../router/routes.dart';
import '../../../auth/data/dto/auth_dtos.dart';
import '../../../auth/domain/repositories/session_repository.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../data/dto/parent_dtos.dart';
import '../../domain/repositories/onboarding_repository.dart';
import '../../domain/repositories/parent_repository.dart';
import '../providers/parent_providers.dart';

/// State for the parent settings page per text.md §7.9.
class ParentSettingsUiState {
  const ParentSettingsUiState({
    this.loading = true,
    this.displayName,
    this.email,
    this.phone,
    this.parentId,
    this.childId,
    this.missedDaysAlert = true,
    this.dailySummary = false,
    this.testCompletion = true,
    this.scheduleMilestones = true,
    this.weeklyReport = true,
    this.lowPerformanceAlert = true,
    this.achievementNotifications = true,
    this.emailNotifications = true,
    this.pushNotifications = false,
    this.savingSettings = false,
    this.settingsError,
    this.isLoggingOut = false,
    this.error,
  });

  final bool loading;
  final String? displayName;
  final String? email;
  final String? phone;
  final String? parentId;
  final String? childId;

  // 9 notification toggles matching backend NotificationSettings
  final bool missedDaysAlert;
  final bool dailySummary;
  final bool testCompletion;
  final bool scheduleMilestones;
  final bool weeklyReport;
  final bool lowPerformanceAlert;
  final bool achievementNotifications;
  final bool emailNotifications;
  final bool pushNotifications;

  final bool savingSettings;
  final String? settingsError;
  final bool isLoggingOut;
  final String? error;

  ParentSettingsUiState copyWith({
    bool? loading,
    String? Function()? displayName,
    String? Function()? email,
    String? Function()? phone,
    String? Function()? parentId,
    String? Function()? childId,
    bool? missedDaysAlert,
    bool? dailySummary,
    bool? testCompletion,
    bool? scheduleMilestones,
    bool? weeklyReport,
    bool? lowPerformanceAlert,
    bool? achievementNotifications,
    bool? emailNotifications,
    bool? pushNotifications,
    bool? savingSettings,
    String? Function()? settingsError,
    bool? isLoggingOut,
    String? Function()? error,
  }) {
    return ParentSettingsUiState(
      loading: loading ?? this.loading,
      displayName: displayName != null ? displayName() : this.displayName,
      email: email != null ? email() : this.email,
      phone: phone != null ? phone() : this.phone,
      parentId: parentId != null ? parentId() : this.parentId,
      childId: childId != null ? childId() : this.childId,
      missedDaysAlert: missedDaysAlert ?? this.missedDaysAlert,
      dailySummary: dailySummary ?? this.dailySummary,
      testCompletion: testCompletion ?? this.testCompletion,
      scheduleMilestones: scheduleMilestones ?? this.scheduleMilestones,
      weeklyReport: weeklyReport ?? this.weeklyReport,
      lowPerformanceAlert: lowPerformanceAlert ?? this.lowPerformanceAlert,
      achievementNotifications:
          achievementNotifications ?? this.achievementNotifications,
      emailNotifications: emailNotifications ?? this.emailNotifications,
      pushNotifications: pushNotifications ?? this.pushNotifications,
      savingSettings: savingSettings ?? this.savingSettings,
      settingsError: settingsError != null ? settingsError() : this.settingsError,
      isLoggingOut: isLoggingOut ?? this.isLoggingOut,
      error: error != null ? error() : this.error,
    );
  }
}

/// Controller managing ParentSettings state, profile restoration, and notification toggles.
class ParentSettingsController extends StateNotifier<ParentSettingsUiState> {
  ParentSettingsController({
    this.role = Role.parent,
    required SessionRepository sessionRepo,
    required ParentRepository parentRepo,
    required OnboardingRepository onboardingRepo,
    required SessionManager sessionManager,
  })  : _sessionRepo = sessionRepo,
        _parentRepo = parentRepo,
        _onboardingRepo = onboardingRepo,
        _sessionManager = sessionManager,
        super(const ParentSettingsUiState()) {
    loadSettings();
  }

  final Role role;
  final SessionRepository _sessionRepo;
  final ParentRepository _parentRepo;
  final OnboardingRepository _onboardingRepo;
  final SessionManager _sessionManager;

  Future<void> loadSettings() async {
    state = state.copyWith(loading: true, error: () => null, settingsError: () => null);

    final scopedSession = await _sessionManager.getSession(role);
    final session = scopedSession ??
        (_sessionManager.currentSession?.role == role
            ? _sessionManager.currentSession
            : null);
    final actorId = session?.actorId;

    if (actorId == null || actorId.isEmpty) {
      state = state.copyWith(
        loading: false,
        error: () => role == Role.child
            ? 'Student session not found. Please log in again.'
            : 'Parent session not found. Please log in again.',
      );
      return;
    }

    if (role == Role.child) {
      String? displayName = session?.displayName;
      String? email = session?.email;

      final profileResult = await _sessionRepo.restoreProfile(Role.child);
      if (profileResult is ApiSuccess<dynamic> &&
          profileResult.data is ChildProfileResponse) {
        final c = profileResult.data as ChildProfileResponse;
        displayName = c.name ?? displayName;
        email = c.username ?? email;
      }

      state = state.copyWith(
        loading: false,
        childId: () => actorId,
        displayName: () => displayName,
        email: () => email,
      );
      return;
    }

    final parentId = actorId;
    state = state.copyWith(parentId: () => parentId);

    // Fetch parent profile via /api/auth/me
    String? displayName;
    String? email;
    String? phone;

    final profileResult = await _sessionRepo.restoreProfile(Role.parent);
    if (profileResult is ApiSuccess<dynamic>) {
      final p = profileResult.data;
      if (p is ParentProfileResponse) {
        displayName = p.name;
        email = p.effectiveEmail;
        phone = p.effectivePhone;
      }
    }

    // Resolve child ID for weekly reports link
    String? resolvedChildId;
    final childResult = await _onboardingRepo.getChild(parentId);
    if (childResult is ApiSuccess<ChildProfileResponse>) {
      resolvedChildId = childResult.data.childId ?? childResult.data.studentId;
    }

    // Fetch notification settings
    final settingsResult = await _parentRepo.getNotificationSettings(parentId);
    if (settingsResult is ApiSuccess<NotificationSettings>) {
      final s = settingsResult.data;
      state = state.copyWith(
        loading: false,
        displayName: () => displayName ?? session?.displayName,
        email: () => email,
        phone: () => phone,
        childId: () => resolvedChildId,
        missedDaysAlert: s.missedDaysAlert,
        dailySummary: s.dailySummary,
        testCompletion: s.testCompletion,
        scheduleMilestones: s.scheduleMilestones,
        weeklyReport: s.weeklyReport,
        lowPerformanceAlert: s.lowPerformanceAlert,
        achievementNotifications: s.achievementNotifications,
        emailNotifications: s.emailNotifications,
        pushNotifications: s.pushNotifications,
      );
    } else if (settingsResult is ApiFailure<NotificationSettings>) {
      // Backend may return 404/defaults or error
      state = state.copyWith(
        loading: false,
        displayName: () => displayName ?? session?.displayName,
        email: () => email,
        phone: () => phone,
        childId: () => resolvedChildId,
        error: () => settingsResult.error.message,
      );
    } else {
      state = state.copyWith(
        loading: false,
        displayName: () => displayName ?? session?.displayName,
        email: () => email,
        phone: () => phone,
        childId: () => resolvedChildId,
      );
    }
  }

  Future<void> toggleSetting(String key, bool newValue) async {
    final parentId = state.parentId;
    if (parentId == null) return;

    // Save old state for rollback on error
    final oldMissedDays = state.missedDaysAlert;
    final oldDailySummary = state.dailySummary;
    final oldTestCompletion = state.testCompletion;
    final oldScheduleMilestones = state.scheduleMilestones;
    final oldWeeklyReport = state.weeklyReport;
    final oldLowPerformance = state.lowPerformanceAlert;
    final oldAchievement = state.achievementNotifications;
    final oldEmail = state.emailNotifications;
    final oldPush = state.pushNotifications;

    // Optimistically update
    state = state.copyWith(
      savingSettings: true,
      settingsError: () => null,
      missedDaysAlert: key == 'missedDaysAlert' ? newValue : null,
      dailySummary: key == 'dailySummary' ? newValue : null,
      testCompletion: key == 'testCompletion' ? newValue : null,
      scheduleMilestones: key == 'scheduleMilestones' ? newValue : null,
      weeklyReport: key == 'weeklyReport' ? newValue : null,
      lowPerformanceAlert: key == 'lowPerformanceAlert' ? newValue : null,
      achievementNotifications: key == 'achievementNotifications' ? newValue : null,
      emailNotifications: key == 'emailNotifications' ? newValue : null,
      pushNotifications: key == 'pushNotifications' ? newValue : null,
    );

    final req = NotificationSettings(
      parentId: parentId,
      missedDaysAlert: state.missedDaysAlert,
      dailySummary: state.dailySummary,
      testCompletion: state.testCompletion,
      scheduleMilestones: state.scheduleMilestones,
      weeklyReport: state.weeklyReport,
      lowPerformanceAlert: state.lowPerformanceAlert,
      achievementNotifications: state.achievementNotifications,
      emailNotifications: state.emailNotifications,
      pushNotifications: state.pushNotifications,
    );

    final result = await _parentRepo.updateNotificationSettings(req);

    if (result is ApiSuccess<NotificationSettings>) {
      state = state.copyWith(savingSettings: false);
    } else if (result is ApiFailure<NotificationSettings>) {
      // Revert optimistic update
      state = state.copyWith(
        savingSettings: false,
        settingsError: () => result.error.message,
        missedDaysAlert: oldMissedDays,
        dailySummary: oldDailySummary,
        testCompletion: oldTestCompletion,
        scheduleMilestones: oldScheduleMilestones,
        weeklyReport: oldWeeklyReport,
        lowPerformanceAlert: oldLowPerformance,
        achievementNotifications: oldAchievement,
        emailNotifications: oldEmail,
        pushNotifications: oldPush,
      );
    }
  }

  Future<void> logout() async {
    state = state.copyWith(isLoggingOut: true);
    await _sessionRepo.logout(role);
    state = state.copyWith(isLoggingOut: false);
  }
}

final parentSettingsControllerProvider =
    StateNotifierProvider<ParentSettingsController, ParentSettingsUiState>((ref) {
  ref.watch(
    sessionChangesProvider.select(
      (async) => async.asData?.value?.role == Role.parent
          ? async.asData?.value?.actorId
          : null,
    ),
  );
  final sessionRepo = ref.watch(sessionRepositoryProvider);
  final parentRepo = ref.watch(parentRepositoryProvider);
  final onboardingRepo = ref.watch(onboardingRepositoryProvider);
  final sessionManager = ref.watch(sessionManagerProvider);

  return ParentSettingsController(
    role: Role.parent,
    sessionRepo: sessionRepo,
    parentRepo: parentRepo,
    onboardingRepo: onboardingRepo,
    sessionManager: sessionManager,
  );
});

final childSettingsControllerProvider = StateNotifierProvider.autoDispose<
    ParentSettingsController, ParentSettingsUiState>((ref) {
  final sessionRepo = ref.watch(sessionRepositoryProvider);
  final parentRepo = ref.watch(parentRepositoryProvider);
  final onboardingRepo = ref.watch(onboardingRepositoryProvider);
  final sessionManager = ref.watch(sessionManagerProvider);

  return ParentSettingsController(
    role: Role.child,
    sessionRepo: sessionRepo,
    parentRepo: parentRepo,
    onboardingRepo: onboardingRepo,
    sessionManager: sessionManager,
  );
});

/// Shared settings page for `/parent/settings` ([Role.parent]) and
/// `/child/settings` ([Role.child]) per Phase 05 Task 5.6.
class ParentSettingsPage extends ConsumerWidget {
  const ParentSettingsPage({
    super.key,
    this.role = Role.parent,
  });

  final Role role;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = role == Role.child
        ? childSettingsControllerProvider
        : parentSettingsControllerProvider;
    final state = ref.watch(provider);
    final controller = ref.read(provider.notifier);
    final appConfig = ref.watch(appConfigProvider);

    // Listen for toggle errors to show toast
    ref.listen<ParentSettingsUiState>(provider, (prev, next) {
      if (next.settingsError != null && next.settingsError != prev?.settingsError) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(next.settingsError!),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    });

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: Text(
          role == Role.child ? 'Student Settings' : 'Parent Settings',
          style: const TextStyle(
            color: Colors.black,
            fontWeight: FontWeight.w700,
          ),
        ),
        backgroundColor: EklavyaColors.pearl,
        foregroundColor: Colors.black,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded, color: Colors.black),
            tooltip: 'Refresh',
            onPressed: state.loading ? null : controller.loadSettings,
          ),
        ],
      ),
      body: SafeArea(
          child: state.loading
              ? const Padding(
                  padding: EdgeInsets.all(DesignTokens.spacing16),
                  child: Column(
                    children: [
                      SkeletonLoader(height: 140, borderRadius: 16),
                      SizedBox(height: DesignTokens.spacing16),
                      SkeletonLoader(height: 280, borderRadius: 16),
                      SizedBox(height: DesignTokens.spacing16),
                      SkeletonLoader(height: 120, borderRadius: 16),
                    ],
                  ),
                )
              : RefreshIndicator(
                  onRefresh: controller.loadSettings,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(DesignTokens.spacing16),
                    children: [
                      // Profile Card
                      _ProfileCard(
                        role: role,
                        displayName: state.displayName,
                        email: state.email,
                        phone: state.phone,
                      ),
                      const SizedBox(height: DesignTokens.spacing20),

                      if (role == Role.parent) ...[
                        // Notification Preferences
                        _NotificationPreferencesCard(
                          state: state,
                          onToggle: controller.toggleSetting,
                        ),
                        const SizedBox(height: DesignTokens.spacing20),

                        // Navigation Actions
                        _QuickActionsCard(
                          childId: state.childId,
                        ),
                        const SizedBox(height: DesignTokens.spacing20),
                      ] else ...[
                        const _StudentDeviceSwitchingCard(),
                        const SizedBox(height: DesignTokens.spacing20),
                      ],

                      // Haptics / Vibration Toggle (Task 14.2)
                      _SolidSettingsCard(
                        padding: const EdgeInsets.symmetric(
                          horizontal: DesignTokens.spacing12,
                          vertical: DesignTokens.spacing4,
                        ),
                        child: SwitchListTile(
                          key: const Key('settings_vibration_switch'),
                          title: const Text(
                            'Vibration',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                              color: Colors.black,
                            ),
                          ),
                          subtitle: const Text(
                            'Haptic feedback on palette, chip, and submit taps',
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.black54,
                            ),
                          ),
                          value: ref.watch(vibrationEnabledProvider),
                          onChanged: (v) => ref
                              .read(vibrationEnabledProvider.notifier)
                              .setEnabled(v),
                        ),
                      ),
                      const SizedBox(height: DesignTokens.spacing20),

                      // Sign Out Button
                      GlassButton(
                        key: const Key('settings_sign_out_button'),
                        label: 'Sign Out',
                        kind: GlassButtonKind.danger,
                        icon: Icons.logout_rounded,
                        isLoading: state.isLoggingOut,
                        isFullWidth: true,
                        onPressed: state.isLoggingOut
                            ? null
                            : () => _confirmLogout(context, controller),
                      ),
                      const SizedBox(height: DesignTokens.spacing16),

                      _EnvironmentFooterCard(appConfig: appConfig),
                      const SizedBox(height: DesignTokens.spacing24),
                    ],
                  ),
                ),
      ),
    );
  }

  Future<void> _confirmLogout(
    BuildContext context,
    ParentSettingsController controller,
  ) async {
    final targetLabel = role == Role.child ? 'student' : 'parent';
    final confirmed = await showGlassDialog<bool>(
      context: context,
      title: 'Sign Out',
      content:
          'Are you sure you want to sign out of your $targetLabel account?',
      confirmLabel: 'Sign Out',
      isDestructive: true,
      dismissLabel: 'Cancel',
    );

    if (confirmed == true && context.mounted) {
      await controller.logout();
      if (context.mounted) {
        context.go(
          role == Role.child ? AppRoutes.loginChild : AppRoutes.parentLogin,
        );
      }
    }
  }
}

class _SolidSettingsCard extends StatelessWidget {
  const _SolidSettingsCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(DesignTokens.spacing16),
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(20);
    return Container(
      decoration: BoxDecoration(
        borderRadius: radius,
        border: Border.all(color: EklavyaColors.glassBorder, width: 1),
        boxShadow: EklavyaElevation.smShadow,
      ),
      child: Material(
        color: EklavyaColors.pearl,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: padding,
          child: child,
        ),
      ),
    );
  }
}

class _ProfileCard extends StatelessWidget {
  const _ProfileCard({
    required this.role,
    this.displayName,
    this.email,
    this.phone,
  });

  final Role role;
  final String? displayName;
  final String? email;
  final String? phone;

  @override
  Widget build(BuildContext context) {
    final isStudent = role == Role.child;
    final name = displayName ?? (isStudent ? 'Student Account' : 'Parent Account');

    return _SolidSettingsCard(
      child: Row(
        children: [
          CircleAvatar(
            radius: 30,
            backgroundColor: EklavyaColors.primary.withAlpha(0x33),
            child: Text(
              name.isNotEmpty ? name[0].toUpperCase() : (isStudent ? 'S' : 'P'),
              style: const TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
                color: EklavyaColors.primary,
              ),
            ),
          ),
          const SizedBox(width: DesignTokens.spacing16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        name,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: Colors.black,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 8),
                    StatusPill(
                      status: EklavyaStatus.info,
                      label: isStudent ? 'Student' : 'Parent',
                    ),
                  ],
                ),
                if (email != null && email!.isNotEmpty) ...[
                  const SizedBox(height: DesignTokens.spacing4),
                  Row(
                    children: [
                      const Icon(Icons.email_outlined, size: 14, color: Colors.black87),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          email!,
                          style: const TextStyle(color: Colors.black87, fontSize: 13),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ],
                if (phone != null && phone!.isNotEmpty) ...[
                  const SizedBox(height: DesignTokens.spacing4),
                  Row(
                    children: [
                      const Icon(Icons.phone_outlined, size: 14, color: Colors.black87),
                      const SizedBox(width: 6),
                      Text(
                        phone!,
                        style: const TextStyle(color: Colors.black87, fontSize: 13),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _NotificationPreferencesCard extends StatelessWidget {
  const _NotificationPreferencesCard({
    required this.state,
    required this.onToggle,
  });

  final ParentSettingsUiState state;
  final void Function(String key, bool value) onToggle;

  @override
  Widget build(BuildContext context) {
    return _SolidSettingsCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.notifications_active_outlined,
                  color: EklavyaColors.primary),
              const SizedBox(width: DesignTokens.spacing8),
              const Expanded(
                child: Text(
                  'Notification Preferences',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Colors.black,
                  ),
                ),
              ),
              if (state.savingSettings) ...[
                const SizedBox(width: DesignTokens.spacing8),
                const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ],
            ],
          ),
          const SizedBox(height: DesignTokens.spacing4),
          const Text(
            'Configure real-time alerts and report deliveries.',
            style: TextStyle(fontSize: 12, color: Colors.black54),
          ),
          const Divider(color: EklavyaColors.glassBorder, height: 24),
          _ToggleItem(
            label: 'Missed Study Days Alert',
            subtitle: 'Notify when child misses a scheduled study session',
            value: state.missedDaysAlert,
            onChanged: (v) => onToggle('missedDaysAlert', v),
          ),
          _ToggleItem(
            label: 'Daily Summary',
            subtitle: 'Receive daily overview of study activity',
            value: state.dailySummary,
            onChanged: (v) => onToggle('dailySummary', v),
          ),
          _ToggleItem(
            label: 'Test Completion',
            subtitle: 'Immediate alert when child finishes a test',
            value: state.testCompletion,
            onChanged: (v) => onToggle('testCompletion', v),
          ),
          _ToggleItem(
            label: 'Schedule Milestones',
            subtitle: 'Alerts when study targets and milestones are met',
            value: state.scheduleMilestones,
            onChanged: (v) => onToggle('scheduleMilestones', v),
          ),
          _ToggleItem(
            label: 'Weekly Report Alert',
            subtitle: 'Notification when new weekly report is generated',
            value: state.weeklyReport,
            onChanged: (v) => onToggle('weeklyReport', v),
          ),
          _ToggleItem(
            label: 'Low Performance Alert',
            subtitle: 'Notify when test score or topic accuracy is low',
            value: state.lowPerformanceAlert,
            onChanged: (v) => onToggle('lowPerformanceAlert', v),
          ),
          _ToggleItem(
            label: 'Achievement Notifications',
            subtitle: 'Badges, streaks, and milestone achievements',
            value: state.achievementNotifications,
            onChanged: (v) => onToggle('achievementNotifications', v),
          ),
          const Divider(color: EklavyaColors.glassBorder, height: 16),
          _ToggleItem(
            label: 'Email Notifications',
            subtitle: 'Send alerts to your registered email address',
            value: state.emailNotifications,
            onChanged: (v) => onToggle('emailNotifications', v),
          ),
          // GAP-051: push notifications are out of scope — the control is
          // disabled and labeled honestly instead of pretending to save.
          _ToggleItem(
            label: 'Push Notifications',
            subtitle: 'Not available on this platform yet — use email notifications',
            value: state.pushNotifications,
            enabled: false,
            onChanged: (v) => onToggle('pushNotifications', v),
          ),
        ],
      ),
    );
  }
}

class _ToggleItem extends StatelessWidget {
  const _ToggleItem({
    required this.label,
    required this.subtitle,
    required this.value,
    required this.onChanged,
    this.enabled = true,
  });

  final String label;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: DesignTokens.spacing4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: enabled ? Colors.black : Colors.black38,
                  ),
                ),
                Text(
                  subtitle,
                  style: const TextStyle(
                    fontSize: 12,
                    color: Colors.black54,
                  ),
                ),
              ],
            ),
          ),
          Switch.adaptive(
            value: value,
            activeTrackColor: EklavyaColors.primary,
            onChanged: enabled ? onChanged : null,
          ),
        ],
      ),
    );
  }
}

class _QuickActionsCard extends StatelessWidget {
  const _QuickActionsCard({this.childId});

  final String? childId;

  @override
  Widget build(BuildContext context) {
    return _SolidSettingsCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Quick Actions',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: Colors.black,
            ),
          ),
          const SizedBox(height: DesignTokens.spacing12),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: EklavyaColors.primaryStrong.withAlpha(0x26),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(Icons.workspace_premium_rounded,
                  color: EklavyaColors.primaryStrong),
            ),
            title: const Text('Subscription & Billing',
                style: TextStyle(color: Colors.black)),
            subtitle: const Text(
              'Manage plans, upgrade to Premium, and view invoices',
              style: TextStyle(color: Colors.black54, fontSize: 12),
            ),
            trailing:
                const Icon(Icons.chevron_right_rounded, color: Colors.black87),
            onTap: () => context.push(AppRoutes.parentSubscription),
          ),
          const Divider(color: EklavyaColors.glassBorder, height: 16),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: EklavyaColors.secondary.withAlpha(0x33),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(Icons.bar_chart_rounded, color: EklavyaColors.secondary),
            ),
            title: const Text('Weekly Progress Report', style: TextStyle(color: Colors.black)),
            subtitle: const Text(
              'View detailed weekly performance and subject breakdowns',
              style: TextStyle(color: Colors.black54, fontSize: 12),
            ),
            trailing: const Icon(Icons.chevron_right_rounded, color: Colors.black87),
            onTap: () {
              if (childId != null && childId!.isNotEmpty) {
                context.push(AppRoutes.parentReportsPath(childId!));
              } else {
                context.push(AppRoutes.parentReports);
              }
            },
          ),
          const Divider(color: EklavyaColors.glassBorder, height: 16),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.blueAccent.withAlpha(0x33),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(Icons.swap_horiz_rounded, color: Colors.blueAccent),
            ),
            title: const Text('Switch to Child Mode', style: TextStyle(color: Colors.black)),
            subtitle: const Text(
              'Switch to child student login (isolated sessions)',
              style: TextStyle(color: Colors.black54, fontSize: 12),
            ),
            trailing: const Icon(Icons.chevron_right_rounded, color: Colors.black87),
            onTap: () {
              context.push(AppRoutes.loginChild);
            },
          ),
        ],
      ),
    );
  }
}

class _StudentDeviceSwitchingCard extends StatelessWidget {
  const _StudentDeviceSwitchingCard();

  @override
  Widget build(BuildContext context) {
    return _SolidSettingsCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.group_outlined, color: EklavyaColors.primary),
              SizedBox(width: DesignTokens.spacing8),
              Text(
                'Device Sessions',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: Colors.black,
                ),
              ),
            ],
          ),
          const SizedBox(height: DesignTokens.spacing8),
          const Text(
            'Multiple children on one device use isolated sessions. To switch students, sign out here first and sign in with another student account.',
            style: TextStyle(fontSize: 12, color: Colors.black87),
          ),
          const Divider(color: EklavyaColors.glassBorder, height: 24),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.family_restroom_rounded,
                color: EklavyaColors.primary),
            title: const Text('Switch to Parent Mode',
                style: TextStyle(color: Colors.black)),
            subtitle: const Text(
              'Open parent login without disturbing your student session',
              style: TextStyle(color: Colors.black54, fontSize: 12),
            ),
            trailing:
                const Icon(Icons.chevron_right_rounded, color: Colors.black87),
            onTap: () => context.push(AppRoutes.parentLogin),
          ),
        ],
      ),
    );
  }
}

class _EnvironmentFooterCard extends StatelessWidget {
  const _EnvironmentFooterCard({required this.appConfig});

  final AppConfig appConfig;

  String get _buildMode {
    if (kReleaseMode || appConfig.isRelease) return 'release';
    if (kProfileMode) return 'profile';
    return 'debug';
  }

  @override
  Widget build(BuildContext context) {
    return _SolidSettingsCard(
      key: const Key('settings_env_footer'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'App & Environment',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: Colors.black,
            ),
          ),
          const SizedBox(height: DesignTokens.spacing4),
          const Text(
            'eKlAVYA Android v1.0.0+1',
            style: TextStyle(fontSize: 12, color: Colors.black87),
          ),
          const SizedBox(height: DesignTokens.spacing4),
          Text(
            'Mode: $_buildMode • API: ${appConfig.baseUrl}',
            style: const TextStyle(fontSize: 12, color: Colors.black54),
          ),
        ],
      ),
    );
  }
}
