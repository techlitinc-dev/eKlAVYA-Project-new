import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/design_system/components/glass_card.dart';
import '../../../../core/design_system/glass_background.dart';
import '../../../../core/design_system/tokens/colors.dart';
import '../../../../core/design_system/tokens/spacing.dart';
import '../../../../core/design_system/tokens/typography.dart';
import '../../../../router/routes.dart';

/// Homework Builder — RETIRED (GAP-015, Phase 3).
///
/// Assignment creation is SuperAdmin-only by approved product policy. The
/// parent "builder" flow that used to call `/api/assignment/teacher/create`
/// could only ever fail with 403 for parent accounts, so the builder was
/// removed. Parents join assignments with the codes shared by their school
/// coordinator (SuperAdmin) and view their linked child's submissions and
/// classroom analytics here.
class HomeworkBuilderPage extends ConsumerWidget {
  const HomeworkBuilderPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Homework & Codes'),
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      body: GlassBackground(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(EklavyaSpacing.space4),
            children: [
              GlassCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.info_outline,
                      color: EklavyaColors.primaryVariant,
                      size: 28,
                    ),
                    const SizedBox(height: EklavyaSpacing.space3),
                    const Text('Assignment creation has moved', style: EklavyaTypography.h1),
                    const SizedBox(height: EklavyaSpacing.space2),
                    Text(
                      'Homework assignments are created by your school coordinator '
                      '(platform administrator) and shared as a 6-character join code. '
                      'Parent accounts cannot create assignments.',
                      style: EklavyaTypography.body
                          .copyWith(color: EklavyaColors.textSecondary),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: EklavyaSpacing.space4),
              GlassCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('What you can do here', style: EklavyaTypography.h2),
                    const SizedBox(height: EklavyaSpacing.space2),
                    _bullet('Open "Homework & Codes" and enter the join code shared by your coordinator.'),
                    _bullet('View your linked child\'s submission status and scores.'),
                    _bullet('Open classroom analytics for any assignment code you have.'),
                  ],
                ),
              ),
              const SizedBox(height: EklavyaSpacing.space4),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () => context.push(AppRoutes.parentClassroomAnalytics),
                  icon: const Icon(Icons.insights_rounded),
                  label: const Text('Open classroom analytics'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _bullet(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: EklavyaSpacing.space2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.circle, size: 6, color: EklavyaColors.secondary),
          const SizedBox(width: EklavyaSpacing.space2),
          Expanded(
            child: Text(
              text,
              style: EklavyaTypography.body
                  .copyWith(color: EklavyaColors.textSecondary),
            ),
          ),
        ],
      ),
    );
  }
}
