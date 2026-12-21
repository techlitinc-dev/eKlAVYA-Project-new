import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import '../../../../core/design_system/components/empty_state.dart';
import '../../../../core/design_system/components/error_state.dart';
import '../../../../core/design_system/components/glass_button.dart';
import '../../../../core/design_system/components/glass_card.dart';
import '../../../../core/design_system/components/glass_chip.dart';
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

/// Parent-portal screen listing all linked children (`/parent/children`).
class ChildrenListPage extends ConsumerStatefulWidget {
  const ChildrenListPage({super.key});

  @override
  ConsumerState<ChildrenListPage> createState() => _ChildrenListPageState();
}

class _ChildrenListPageState extends ConsumerState<ChildrenListPage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final state = ref.read(childProfilesControllerProvider);
      if (state.children.isEmpty && !state.isLoading) {
        unawaited(ref.read(childProfilesControllerProvider.notifier).loadChildren());
      }
    });
  }

  void _navigateToCreate() {
    if (GoRouter.maybeOf(context) != null) {
      context.push(AppRoutes.parentChildrenCreate);
    }
  }

  void _navigateToLink() {
    if (GoRouter.maybeOf(context) != null) {
      context.push(AppRoutes.parentChildrenLink);
    }
  }

  void _navigateToProfile(ChildProfile child) {
    if (GoRouter.maybeOf(context) != null) {
      context.push(AppRoutes.parentChildDetailPath(child.childId));
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(childProfilesControllerProvider);
    final controller = ref.read(childProfilesControllerProvider.notifier);

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: const Text('Children'),
        backgroundColor: Colors.transparent,
        elevation: 0,
        actions: [
          TextButton.icon(
            onPressed: _navigateToLink,
            icon: const Icon(Icons.link_rounded, size: 18),
            label: const Text('Link Existing'),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('add_child_fab'),
        onPressed: _navigateToCreate,
        backgroundColor: EklavyaColors.primaryStrong,
        foregroundColor: EklavyaColors.pearl,
        icon: const Icon(Icons.person_add_alt_1_rounded),
        label: const Text('Add Child'),
      ),
      body: GlassBackground(
        child: SafeArea(
          child: RefreshIndicator(
            onRefresh: controller.refresh,
            child: _buildBody(context, state, controller),
          ),
        ),
      ),
    );
  }

  Widget _buildBody(
    BuildContext context,
    ChildProfilesState state,
    ChildProfilesController controller,
  ) {
    if (state.isLoading && state.children.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(EklavyaSpacing.s5),
        children: const [
          SkeletonLoader(width: double.infinity, height: 108),
          SizedBox(height: EklavyaSpacing.s4),
          SkeletonLoader(width: double.infinity, height: 108),
        ],
      );
    }

    if (state.error != null && state.children.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(EklavyaSpacing.s5),
        children: [
          ErrorState(
            title: 'Could Not Load Children',
            message: state.error!.message,
            onRetry: controller.loadChildren,
          ),
        ],
      );
    }

    if (state.children.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(EklavyaSpacing.s5),
        children: [
          EmptyState(
            icon: Icons.family_restroom_rounded,
            title: 'No Children Linked Yet',
            message:
                'Add a child profile or link an existing student account to start tracking progress.',
            actionLabel: 'Add Child',
            onAction: _navigateToCreate,
          ),
          const SizedBox(height: EklavyaSpacing.s3),
          Center(
            child: GlassButton(
              text: 'Link Existing Student',
              variant: GlassButtonVariant.secondary,
              icon: Icons.link_rounded,
              onPressed: _navigateToLink,
            ),
          ),
        ],
      );
    }

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(
        EklavyaSpacing.s5,
        EklavyaSpacing.s4,
        EklavyaSpacing.s5,
        EklavyaSpacing.s12 + EklavyaSpacing.s6,
      ),
      children: [
        if (state.error != null) ...[
          ErrorState(
            title: 'Action Failed',
            message: state.error!.message,
            onRetry: controller.refresh,
          ),
          const SizedBox(height: EklavyaSpacing.s4),
        ],
        ...state.children.map(
          (child) => Padding(
            padding: const EdgeInsets.only(bottom: EklavyaSpacing.s4),
            child: _ChildSummaryCard(
              child: child,
              onTap: () => _navigateToProfile(child),
            ),
          ),
        ),
      ],
    );
  }
}

class _ChildSummaryCard extends StatelessWidget {
  const _ChildSummaryCard({
    required this.child,
    required this.onTap,
  });

  final ChildProfile child;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final gradeLabel =
        ChildGradeOption.fromValue(child.grade)?.label ?? 'Class ${child.grade}';
    final examLabel = ChildExamOption.fromWireValue(child.exam).shortLabel;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        key: Key('child_card_${child.childId}'),
        borderRadius: EklavyaShapes.borderRadiusL,
        onTap: onTap,
        child: GlassCard(
          padding: const EdgeInsets.all(EklavyaSpacing.s4),
          child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 52,
            height: 52,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: EklavyaColors.ctaGradient,
              border: Border.all(
                color: EklavyaColors.glassHighlight,
                width: 1.5,
              ),
              boxShadow: EklavyaElevation.glowPurpleShadow,
            ),
            child: Text(
              child.initial,
              style: EklavyaTypography.h3.copyWith(
                color: EklavyaColors.pearl,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: EklavyaSpacing.s4),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        child.name,
                        style: EklavyaTypography.h3,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: EklavyaSpacing.s2),
                    const StatusPill(
                      label: 'Linked',
                      type: StatusPillType.success,
                    ),
                  ],
                ),
                const SizedBox(height: EklavyaSpacing.s1),
                Text(
                  '@${child.username}',
                  style: EklavyaTypography.caption.copyWith(
                    color: EklavyaColors.textSecondary,
                  ),
                ),
                const SizedBox(height: EklavyaSpacing.s3),
                Wrap(
                  spacing: EklavyaSpacing.s2,
                  runSpacing: EklavyaSpacing.s2,
                  children: [
                    GlassChip(label: gradeLabel, enabled: false),
                    GlassChip(label: examLabel, enabled: false),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: EklavyaSpacing.s2),
          const Icon(
            Icons.chevron_right_rounded,
            color: EklavyaColors.textSecondary,
          ),
        ],
      ),
        ),
      ),
    );
  }
}
