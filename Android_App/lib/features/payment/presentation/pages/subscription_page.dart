import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/design_system/components/empty_state.dart';
import '../../../../core/design_system/components/error_state.dart';
import '../../../../core/design_system/components/glass_button.dart';
import '../../../../core/design_system/components/glass_card.dart';
import '../../../../core/design_system/components/glass_dialog.dart';
import '../../../../core/design_system/components/skeleton_loader.dart';
import '../../../../core/design_system/components/status_pill.dart';
import '../../../../core/design_system/glass_background.dart';
import '../../../../core/design_system/tokens/colors.dart';
import '../../../../core/design_system/tokens/spacing.dart';
import '../../../../core/design_system/tokens/typography.dart';
import '../../data/dtos/payment_dtos.dart';
import '../controllers/payment_controller.dart';
import '../providers/payment_providers.dart';
import '../widgets/razorpay_checkout_sheet.dart';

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

              if (state.subscriptionStatus != null) ...[
                _CurrentPlanCard(
                  status: state.subscriptionStatus!,
                  isCancelling: state.isCancelling,
                  onCancel: () => _confirmCancel(context, controller),
                ),
                const SizedBox(height: EklavyaSpacing.space4),
              ],

              if (!state.checkoutEnabled) ...[
                GlassCard(
                  key: const Key('payment_checkout_disabled_notice'),
                  borderColor: EklavyaColors.warning.withAlpha(0x88),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.info_outline_rounded,
                        size: 18,
                        color: EklavyaColors.warning,
                      ),
                      const SizedBox(width: EklavyaSpacing.space2),
                      Expanded(
                        child: Text(
                          'Online Razorpay checkout is currently disabled on the server. Contact your administrator to configure Razorpay keys.',
                          style: EklavyaTypography.bodySmall.copyWith(
                            color: EklavyaColors.textPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: EklavyaSpacing.space4),
              ],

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
                      onUpgrade: plan.pricePaise > 0 && !state.checkoutEnabled
                          ? null
                          : () {
                              if (plan.pricePaise == 0) {
                                controller.upgrade(plan);
                              } else {
                                showRazorpayCheckoutSheet(context, plan: plan);
                              }
                            },
                    ),
                  ),

              if (state.checkoutMessage != null &&
                  state.stage == PaymentFlowStage.idle) ...[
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
                const SizedBox(height: EklavyaSpacing.space4),
              ],

              Text(
                'Transaction History',
                style: EklavyaTypography.h2.copyWith(
                  color: EklavyaColors.textPrimary,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: EklavyaSpacing.space2),
              if (state.isLoadingTransactions)
                const SkeletonLoader(height: 72, width: double.infinity)
              else if (state.transactions.isEmpty)
                const EmptyState(
                  title: 'No transactions yet',
                  message: 'Your subscription payments and invoices will appear here.',
                )
              else
                for (final tx in state.transactions)
                  Padding(
                    padding:
                        const EdgeInsets.only(bottom: EklavyaSpacing.space2),
                    child: _TransactionRow(tx: tx),
                  ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _confirmCancel(
    BuildContext context,
    PaymentController controller,
  ) async {
    final confirmed = await showGlassDialog<bool>(
      context: context,
      title: 'Cancel Subscription?',
      content:
          'You will retain access until the end of the current billing period. Do you want to cancel?',
      confirmLabel: 'Cancel Subscription',
      dismissLabel: 'Keep Plan',
      isDestructive: true,
    );
    if (confirmed == true) {
      await controller.cancelSubscription();
    }
  }
}

class _CurrentPlanCard extends StatelessWidget {
  const _CurrentPlanCard({
    required this.status,
    required this.isCancelling,
    required this.onCancel,
  });

  final SubscriptionStatusDto status;
  final bool isCancelling;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final isPremium = status.isPremium;
    return GlassCard(
      key: const Key('billing_current_plan_card'),
      borderColor: isPremium
          ? EklavyaColors.success.withAlpha(0x88)
          : EklavyaColors.glassBorder,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Current Plan: ${status.plan.replaceAll('_', ' ').toUpperCase()}',
                  style: EklavyaTypography.body.copyWith(
                    fontWeight: FontWeight.bold,
                    color: EklavyaColors.textPrimary,
                  ),
                ),
              ),
              StatusPill(
                key: const Key('billing_plan_status_pill'),
                label: status.status.toUpperCase(),
                type: status.isActive
                    ? StatusPillType.success
                    : StatusPillType.warning,
              ),
            ],
          ),
          const SizedBox(height: EklavyaSpacing.space1),
          if (status.renewsAt != null && status.renewsAt!.isNotEmpty)
            Text(
              status.cancelAtPeriodEnd
                  ? 'Ends on: ${status.renewsAt}'
                  : 'Renews on: ${status.renewsAt}',
              style: EklavyaTypography.caption.copyWith(
                color: EklavyaColors.textSecondary,
              ),
            )
          else if (!isPremium)
            Text(
              'Free tier • Hermes turns today: 0 / 5',
              style: EklavyaTypography.caption.copyWith(
                color: EklavyaColors.textSecondary,
              ),
            ),
          if (status.premiumFeatures.isNotEmpty) ...[
            const SizedBox(height: EklavyaSpacing.space2),
            Wrap(
              spacing: EklavyaSpacing.space1,
              runSpacing: EklavyaSpacing.space1,
              children: [
                for (final f in status.premiumFeatures)
                  StatusPill(
                    label: f.replaceAll('_', ' '),
                    type: StatusPillType.neutral,
                  ),
              ],
            ),
          ],
          if (isPremium && !status.cancelAtPeriodEnd) ...[
            const SizedBox(height: EklavyaSpacing.space3),
            GlassButton(
              key: const Key('billing_cancel_btn'),
              text: isCancelling ? 'Cancelling…' : 'Cancel subscription',
              variant: GlassButtonVariant.ghost,
              isLoading: isCancelling,
              onPressed: isCancelling ? null : onCancel,
            ),
          ],
        ],
      ),
    );
  }
}

class _TransactionRow extends StatelessWidget {
  const _TransactionRow({required this.tx});

  final PaymentTransactionDto tx;

  @override
  Widget build(BuildContext context) {
    final pillType = switch (tx.status.toLowerCase()) {
      'completed' || 'captured' || 'success' => StatusPillType.success,
      'failed' => StatusPillType.error,
      _ => StatusPillType.warning,
    };
    return GlassCard(
      key: Key('billing_tx_${tx.transactionId}'),
      padding: const EdgeInsets.all(EklavyaSpacing.space3),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${tx.planId.replaceAll('_', ' ')} • ₹${tx.amountInr}',
                  style: EklavyaTypography.bodySmall.copyWith(
                    fontWeight: FontWeight.bold,
                    color: EklavyaColors.textPrimary,
                  ),
                ),
                Text(
                  '${tx.createdAt} • ${tx.transactionId}',
                  style: EklavyaTypography.caption.copyWith(
                    color: EklavyaColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          StatusPill(label: tx.status.toUpperCase(), type: pillType),
        ],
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
  final VoidCallback? onUpgrade;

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
              if (plan.discountPercentage > 0) ...[
                const SizedBox(width: EklavyaSpacing.space1),
                StatusPill(
                  label: 'Save ${plan.discountPercentage.round()}%',
                  type: StatusPillType.success,
                ),
              ],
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
