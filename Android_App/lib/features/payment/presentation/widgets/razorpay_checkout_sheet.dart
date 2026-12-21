import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/design_system/components/glass_bottom_sheet.dart';
import '../../../../core/design_system/components/glass_button.dart';
import '../../../../core/design_system/components/glass_card.dart';
import '../../../../core/design_system/components/status_pill.dart';
import '../../../../core/design_system/tokens/colors.dart';
import '../../../../core/design_system/tokens/spacing.dart';
import '../../../../core/design_system/tokens/typography.dart';
import '../../data/dtos/payment_dtos.dart';
import '../controllers/payment_controller.dart';
import '../providers/payment_providers.dart';

/// Opens the in-page Razorpay checkout sheet (`Task 13.4`).
Future<void> showRazorpayCheckoutSheet(
  BuildContext context, {
  required PaymentPlanDto plan,
}) {
  return showGlassBottomSheet<void>(
    context: context,
    title: 'Checkout • ${plan.name}',
    child: RazorpayCheckoutSheet(plan: plan),
  );
}

/// Stage-aware Razorpay checkout sheet (`Task 13.4`).
///
/// Drives `create-order` -> `razorpay_flutter` -> `POST /api/payment/verify`
/// -> single post-verify subscription status poll (`GAP-010/024/040`).
class RazorpayCheckoutSheet extends ConsumerStatefulWidget {
  const RazorpayCheckoutSheet({super.key, required this.plan});

  final PaymentPlanDto plan;

  @override
  ConsumerState<RazorpayCheckoutSheet> createState() =>
      _RazorpayCheckoutSheetState();
}

class _RazorpayCheckoutSheetState extends ConsumerState<RazorpayCheckoutSheet> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref.read(paymentControllerProvider.notifier).upgrade(widget.plan);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(paymentControllerProvider);
    final controller = ref.read(paymentControllerProvider.notifier);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GlassCard(
          padding: const EdgeInsets.all(EklavyaSpacing.space3),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                widget.plan.name,
                style: EklavyaTypography.body.copyWith(
                  fontWeight: FontWeight.bold,
                  color: EklavyaColors.textPrimary,
                ),
              ),
              Text(
                '₹${widget.plan.priceInr}',
                style: EklavyaTypography.h2.copyWith(
                  fontWeight: FontWeight.bold,
                  color: EklavyaColors.primaryStrong,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: EklavyaSpacing.space4),
        switch (state.stage) {
          PaymentFlowStage.orderCreating ||
          PaymentFlowStage.checkoutOpen ||
          PaymentFlowStage.verifying ||
          PaymentFlowStage.pending =>
            Column(
              key: const Key('checkout_progress_state'),
              children: [
                const CircularProgressIndicator(),
                const SizedBox(height: EklavyaSpacing.space3),
                Text(
                  switch (state.stage) {
                    PaymentFlowStage.orderCreating => 'Creating Razorpay order…',
                    PaymentFlowStage.checkoutOpen => 'Opening Razorpay checkout…',
                    PaymentFlowStage.verifying =>
                      'Verifying payment — this takes a few seconds…',
                    _ =>
                      'Confirming subscription activation — this takes a few seconds…',
                  },
                  textAlign: TextAlign.center,
                  style: EklavyaTypography.bodySmall.copyWith(
                    color: EklavyaColors.textSecondary,
                  ),
                ),
              ],
            ),
          PaymentFlowStage.success => GlassCard(
              key: const Key('checkout_success_card'),
              borderColor: EklavyaColors.success,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const StatusPill(
                    label: 'PAYMENT VERIFIED',
                    type: StatusPillType.success,
                  ),
                  const SizedBox(height: EklavyaSpacing.space2),
                  Text(
                    state.checkoutMessage ??
                        'Premium unlocked! Enjoy unlimited Hermes turns.',
                    style: EklavyaTypography.body.copyWith(
                      color: EklavyaColors.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: EklavyaSpacing.space3),
                  GlassButton(
                    key: const Key('checkout_done_btn'),
                    text: 'Done',
                    variant: GlassButtonVariant.primary,
                    fullWidth: true,
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
          PaymentFlowStage.failure => GlassCard(
              key: const Key('checkout_failure_card'),
              borderColor: EklavyaColors.error,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const StatusPill(
                    label: 'PAYMENT NOT VERIFIED',
                    type: StatusPillType.error,
                  ),
                  const SizedBox(height: EklavyaSpacing.space2),
                  Text(
                    state.checkoutMessage ?? 'Payment could not be completed.',
                    style: EklavyaTypography.bodySmall.copyWith(
                      color: EklavyaColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: EklavyaSpacing.space1),
                  Text(
                    'Need help? Contact support@eklavya.ai',
                    style: EklavyaTypography.caption.copyWith(
                      color: EklavyaColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: EklavyaSpacing.space3),
                  Row(
                    children: [
                      Expanded(
                        child: GlassButton(
                          key: const Key('checkout_retry_btn'),
                          text: 'Retry',
                          variant: GlassButtonVariant.primary,
                          onPressed: () => controller.upgrade(widget.plan),
                        ),
                      ),
                      const SizedBox(width: EklavyaSpacing.space2),
                      GlassButton(
                        text: 'Close',
                        variant: GlassButtonVariant.ghost,
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          _ => Column(
              key: const Key('checkout_cancelled_card'),
              children: [
                Text(
                  state.checkoutMessage ?? 'Checkout cancelled.',
                  style: EklavyaTypography.bodySmall.copyWith(
                    color: EklavyaColors.textSecondary,
                  ),
                ),
                const SizedBox(height: EklavyaSpacing.space3),
                GlassButton(
                  key: const Key('checkout_back_btn'),
                  text: 'Back to Plans',
                  variant: GlassButtonVariant.secondary,
                  fullWidth: true,
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
        },
      ],
    );
  }
}
