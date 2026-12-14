import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/design_system/components/error_state.dart';
import '../../../../core/design_system/components/glass_button.dart';
import '../../../../core/design_system/components/glass_card.dart';
import '../../../../core/design_system/components/skeleton_loader.dart';
import '../../../../core/design_system/components/status_pill.dart';
import '../../../../core/design_system/glass_background.dart';
import '../../../../core/design_system/tokens/colors.dart';
import '../../../../core/design_system/tokens/spacing.dart';
import '../../../../core/design_system/tokens/typography.dart';
import '../../data/dtos/payment_dtos.dart';
import '../providers/payment_providers.dart';

/// Subscription plans comparison + Razorpay checkout (Phase 17 / FR-J10-3/4).
class SubscriptionPage extends ConsumerWidget {
  const SubscriptionPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(paymentControllerProvider);
    final controller = ref.read(paymentControllerProvider.notifier);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Subscription & Billing'),
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      body: GlassBackground(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(EklavyaSpacing.space4),
            children: [
              Text(
                'Choose Your Plan',
                style: EklavyaTypography.h1.copyWith(
                  color: EklavyaColors.textPrimary,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: EklavyaSpacing.space2),
              Text(
                'Premium unlocks unlimited Hermes turns, weekly AI reports, and score prediction.',
                style: EklavyaTypography.bodySmall
                    .copyWith(color: EklavyaColors.textSecondary),
              ),
              const SizedBox(height: EklavyaSpacing.space4),

              if (state.isLoadingPlans)
                const Padding(
                  padding: EdgeInsets.all(EklavyaSpacing.space4),
                  child: SkeletonLoader(height: 140, width: double.infinity),
                )
              else if (state.plansError != null)
                ErrorState(
                  title: 'Could not load plans',
                  message: state.plansError!,
                  onRetry: controller.loadPlans,
                )
              else
                for (final plan in state.plans)
                  Padding(
                    padding:
                        const EdgeInsets.only(bottom: EklavyaSpacing.space3),
                    child: _PlanCard(
                      plan: plan,
                      isCheckingOut: state.checkoutPlanId == plan.planId,
                      onUpgrade: () => controller.upgrade(plan),
                    ),
                  ),

              if (state.checkoutMessage != null) ...[
                GlassCard(
                  borderColor: state.isPremiumUnlocked
                      ? EklavyaColors.success
                      : EklavyaColors.warning.withAlpha(0x88),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          state.checkoutMessage!,
                          style: EklavyaTypography.bodySmall.copyWith(
                            color: state.isPremiumUnlocked
                                ? EklavyaColors.success
                                : EklavyaColors.textPrimary,
                          ),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded, size: 16),
                        onPressed: controller.clearCheckoutMessage,
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _PlanCard extends StatelessWidget {
  const _PlanCard({
    required this.plan,
    required this.isCheckingOut,
    required this.onUpgrade,
  });

  final PaymentPlanDto plan;
  final bool isCheckingOut;
  final VoidCallback onUpgrade;

  @override
  Widget build(BuildContext context) {
    final isFree = plan.pricePaise == 0;
    final isYearly = plan.planId.contains('yearly');
    return GlassCard(
      borderColor: isYearly
          ? EklavyaColors.warning.withAlpha(0x88)
          : EklavyaColors.glassBorder,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  plan.name,
                  style: EklavyaTypography.h2.copyWith(
                    color: EklavyaColors.textPrimary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              if (isYearly)
                const StatusPill(label: 'BEST VALUE', type: StatusPillType.warning),
            ],
          ),
          const SizedBox(height: EklavyaSpacing.space2),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                isFree ? 'Free' : '₹${plan.priceInr}',
                style: EklavyaTypography.h1.copyWith(
                  color: EklavyaColors.primaryVariant,
                  fontWeight: FontWeight.bold,
                ),
              ),
              if (!isFree)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4, left: 4),
                  child: Text(
                    '/ ${plan.durationDays} days',
                    style: EklavyaTypography.caption
                        .copyWith(color: EklavyaColors.textSecondary),
                  ),
                ),
            ],
          ),
          if (plan.description != null && plan.description!.isNotEmpty) ...[
            const SizedBox(height: EklavyaSpacing.space1),
            Text(
              plan.description!,
              style: EklavyaTypography.bodySmall
                  .copyWith(color: EklavyaColors.textSecondary),
            ),
          ],
          const SizedBox(height: EklavyaSpacing.space3),
          for (final f in plan.features.take(6))
            Padding(
              padding: const EdgeInsets.only(bottom: EklavyaSpacing.space1),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.check_circle_rounded,
                      size: 14, color: EklavyaColors.success),
                  const SizedBox(width: EklavyaSpacing.space2),
                  Expanded(
                    child: Text(
                      f,
                      style: EklavyaTypography.bodySmall
                          .copyWith(color: EklavyaColors.textPrimary),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: EklavyaSpacing.space3),
          GlassButton(
            text: isFree
                ? 'Current Free Plan'
                : isCheckingOut
                    ? 'Processing…'
                    : 'Upgrade via Razorpay',
            variant: isFree
                ? GlassButtonVariant.ghost
                : GlassButtonVariant.primary,
            fullWidth: true,
            isLoading: isCheckingOut,
            onPressed: isFree || isCheckingOut ? null : onUpgrade,
          ),
        ],
      ),
    );
  }
}
