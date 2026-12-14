import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/design_system/components/empty_state.dart';
import '../../../../core/design_system/components/error_state.dart';
import '../../../../core/design_system/components/glass_button.dart';
import '../../../../core/design_system/components/glass_card.dart';
import '../../../../core/design_system/components/status_pill.dart';
import '../../../../core/design_system/glass_background.dart';
import '../../../../core/design_system/tokens/colors.dart';
import '../../../../core/design_system/tokens/spacing.dart';
import '../../../../core/design_system/tokens/typography.dart';
import '../../../../router/routes.dart';
import '../../../parent/presentation/controllers/parent_dashboard_controller.dart';
import '../controllers/child_profile_view_controller.dart';
import '../widgets/child_profile_delete_dialog.dart';
import 'child_profile_edit_page.dart';

/// Screen for viewing child profile details per Phase 06 text.md §10.3.
class ChildProfileViewPage extends ConsumerWidget {
  const ChildProfileViewPage({super.key});

  String _formatTimestamp(String? isoString) {
    if (isoString == null || isoString.isEmpty) return 'N/A';
    try {
      final dt = DateTime.parse(isoString).toLocal();
      return '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year} ${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
    } catch (_) {
      return isoString;
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(childProfileViewControllerProvider);
    final controller = ref.read(childProfileViewControllerProvider.notifier);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Child Profile'),
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          tooltip: 'Back to Dashboard',
          onPressed: () => context.go(AppRoutes.parentDashboard),
        ),
        actions: [
          if (state.profile != null)
            IconButton(
              key: const Key('edit_profile_icon_button'),
              icon: const Icon(Icons.edit_rounded),
              tooltip: 'Edit Profile',
              onPressed: () async {
                final updated = await Navigator.of(context).push<bool>(
                  MaterialPageRoute(
                    builder: (ctx) => ChildProfileEditPage(profile: state.profile!),
                  ),
                );
                if (updated == true) {
                  unawaited(controller.loadProfile());
                  unawaited(
                    ref.read(parentDashboardControllerProvider.notifier).loadDashboard(),
                  );
                }
              },
            ),
        ],
      ),
      body: GlassBackground(
        child: SafeArea(
          child: Builder(
            builder: (context) {
              if (state.isLoading) {
                return const Center(
                  child: CircularProgressIndicator(),
                );
              }

              if (state.isNotFound || state.profile == null) {
                return EmptyState(
                  title: 'No Child Profile Linked',
                  message: 'You have not set up a student profile yet.',
                  actionLabel: 'Create Child Profile',
                  onAction: () => context.go(AppRoutes.parentChildProfileCreate),
                );
              }

              if (state.errorMessage != null) {
                return ErrorState(
                  title: 'Unable to Load Profile',
                  message: state.errorMessage!,
                  onRetry: controller.loadProfile,
                );
              }

              final profile = state.profile!;

              return SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  horizontal: EklavyaSpacing.space4,
                  vertical: EklavyaSpacing.space4,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Main Academic Details Card
                    GlassCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  profile.name,
                                  style: EklavyaTypography.h2.copyWith(
                                    color: EklavyaColors.textPrimary,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              StatusPill(
                                label: profile.currentLevel.toUpperCase(),
                                type: StatusPillType.info,
                              ),
                            ],
                          ),
                          const SizedBox(height: EklavyaSpacing.space4),
                          const Divider(color: EklavyaColors.glassBorder),
                          const SizedBox(height: EklavyaSpacing.space4),
                          _ProfileDetailRow(
                            icon: Icons.school_rounded,
                            label: 'Academic Class',
                            value: 'Class ${profile.grade}',
                          ),
                          const SizedBox(height: EklavyaSpacing.space3),
                          _ProfileDetailRow(
                            icon: Icons.cake_rounded,
                            label: 'Student Age',
                            value: '${profile.age} years',
                          ),
                          const SizedBox(height: EklavyaSpacing.space3),
                          _ProfileDetailRow(
                            icon: Icons.vpn_key_rounded,
                            label: 'Child ID',
                            value: profile.childId,
                          ),
                          const SizedBox(height: EklavyaSpacing.space3),
                          _ProfileDetailRow(
                            icon: Icons.calendar_today_rounded,
                            label: 'Created On',
                            value: _formatTimestamp(profile.createdAt),
                          ),
                          if (profile.updatedAt != null) ...[
                            const SizedBox(height: EklavyaSpacing.space3),
                            _ProfileDetailRow(
                              icon: Icons.update_rounded,
                              label: 'Last Updated',
                              value: _formatTimestamp(profile.updatedAt),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: EklavyaSpacing.space4),

                    // Student Credentials Section (View-only per text.md §10.3)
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
                          const SizedBox(height: EklavyaSpacing.space4),
                          _ProfileDetailRow(
                            icon: Icons.alternate_email_rounded,
                            label: 'Username',
                            value: profile.username,
                          ),
                          const SizedBox(height: EklavyaSpacing.space4),
                          const Divider(color: EklavyaColors.glassBorder),
                          const SizedBox(height: EklavyaSpacing.space4),

                          // Disabled Password Reset Row per Gap #2
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Icon(
                                Icons.lock_clock_rounded,
                                color: EklavyaColors.textDisabled,
                                size: 20,
                              ),
                              const SizedBox(width: EklavyaSpacing.space3),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Reset Password',
                                      style: EklavyaTypography.body.copyWith(
                                        color: EklavyaColors.textDisabled,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    const SizedBox(height: EklavyaSpacing.space1),
                                    Text(
                                      'Coming soon — requires a backend change (gap #2). Password updates are disabled.',
                                      style: EklavyaTypography.caption.copyWith(
                                        color: EklavyaColors.textDisabled,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              OutlinedButton(
                                onPressed: null, // Strictly disabled per Gap #2
                                style: OutlinedButton.styleFrom(
                                  disabledForegroundColor: EklavyaColors.textDisabled,
                                ),
                                child: const Text('Reset'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: EklavyaSpacing.space6),

                    // Edit Profile Button
                    GlassButton(
                      key: const Key('edit_profile_button'),
                      text: 'Edit Profile Details',
                      variant: GlassButtonVariant.primary,
                      icon: Icons.edit_rounded,
                      onPressed: () async {
                        final updated = await Navigator.of(context).push<bool>(
                          MaterialPageRoute(
                            builder: (ctx) => ChildProfileEditPage(profile: profile),
                          ),
                        );
                        if (updated == true) {
                          unawaited(controller.loadProfile());
                          unawaited(
                            ref.read(parentDashboardControllerProvider.notifier).loadDashboard(),
                          );
                        }
                      },
                    ),
                    const SizedBox(height: EklavyaSpacing.space4),

                    // Destructive Delete Profile Action per text.md §10.4
                    GlassButton(
                      key: const Key('delete_profile_button'),
                      text: 'Delete Child Profile',
                      variant: GlassButtonVariant.danger,
                      icon: Icons.delete_outline_rounded,
                      onPressed: () async {
                        final deleted = await ChildProfileDeleteDialog.show(
                          context,
                          childId: profile.childId,
                          childName: profile.name,
                        );

                        if (deleted == true && context.mounted) {
                          controller.clearProfile();
                          unawaited(
                            ref.read(parentDashboardControllerProvider.notifier).loadDashboard(),
                          );
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Child profile deleted successfully.'),
                              behavior: SnackBarBehavior.floating,
                            ),
                          );
                          context.go(AppRoutes.parentDashboard);
                        }
                      },
                    ),
                    const SizedBox(height: EklavyaSpacing.space4),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _ProfileDetailRow extends StatelessWidget {
  const _ProfileDetailRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 20, color: EklavyaColors.primaryVariant),
        const SizedBox(width: EklavyaSpacing.space3),
        Text(
          label,
          style: EklavyaTypography.body.copyWith(
            color: EklavyaColors.textSecondary,
          ),
        ),
        const Spacer(),
        SelectableText(
          value,
          style: EklavyaTypography.body.copyWith(
            color: EklavyaColors.textPrimary,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}
