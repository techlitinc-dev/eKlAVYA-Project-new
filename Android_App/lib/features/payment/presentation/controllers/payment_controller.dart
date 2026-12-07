import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/legacy.dart';
import '../../../../core/network/api_result.dart';
import '../../../../core/session/session_manager.dart';
import '../../data/datasources/razorpay_gateway.dart';
import '../../data/dtos/payment_dtos.dart';
import '../../domain/repositories/payment_repository.dart';

@immutable
class PaymentState {
  const PaymentState({
    this.isLoadingPlans = true,
    this.plans = const [],
    this.plansError,
    this.checkoutPlanId,
    this.checkoutMessage,
    this.isPremiumUnlocked = false,
  });

  final bool isLoadingPlans;
  final List<PaymentPlanDto> plans;
  final String? plansError;
  final String? checkoutPlanId;
  final String? checkoutMessage;
  final bool isPremiumUnlocked;

  PaymentState copyWith({
    bool? isLoadingPlans,
    List<PaymentPlanDto>? plans,
    String? Function()? plansError,
    String? Function()? checkoutPlanId,
    String? Function()? checkoutMessage,
    bool? isPremiumUnlocked,
  }) {
    return PaymentState(
      isLoadingPlans: isLoadingPlans ?? this.isLoadingPlans,
      plans: plans ?? this.plans,
      plansError: plansError != null ? plansError() : this.plansError,
      checkoutPlanId:
          checkoutPlanId != null ? checkoutPlanId() : this.checkoutPlanId,
      checkoutMessage:
          checkoutMessage != null ? checkoutMessage() : this.checkoutMessage,
      isPremiumUnlocked: isPremiumUnlocked ?? this.isPremiumUnlocked,
    );
  }
}

/// Controller for the Phase 17 subscription page (FR-J10-3/4).
class PaymentController extends StateNotifier<PaymentState> {
  PaymentController({
    required PaymentRepository repository,
    required RazorpayGateway razorpay,
    required SessionManager sessionManager,
  })  : _repository = repository,
        _razorpay = razorpay,
        _sessionManager = sessionManager,
        super(const PaymentState()) {
    loadPlans();
  }

  final PaymentRepository _repository;
  final RazorpayGateway _razorpay;
  final SessionManager _sessionManager;

  Future<void> loadPlans() async {
    state = state.copyWith(isLoadingPlans: true, plansError: () => null);
    final result = await _repository.getPlans();
    switch (result) {
      case ApiSuccess(:final data):
        state = state.copyWith(
          isLoadingPlans: false,
          plans: data,
          plansError: () => null,
        );
      case ApiFailure(:final error):
        state = state.copyWith(
          isLoadingPlans: false,
          plansError: () => error.message,
        );
    }
  }

  /// Full checkout pipeline (FR-J10-4): create order → Razorpay checkout →
  /// verify signature → premium unlocked. Local demo checkouts cannot
  /// complete; the failure is surfaced honestly.
  Future<void> upgrade(PaymentPlanDto plan) async {
    if (plan.pricePaise == 0) {
      state = state.copyWith(
          checkoutMessage: () => 'The Free plan is already active.');
      return;
    }
    state = state.copyWith(
      checkoutPlanId: () => plan.planId,
      checkoutMessage: () => null,
      isPremiumUnlocked: false,
    );

    final parentId = _sessionManager.currentSession?.actorId;
    final orderResult = await _repository.createOrder(
      planId: plan.planId,
      parentId: parentId,
    );
    switch (orderResult) {
      case ApiFailure(:final error):
        state = state.copyWith(
          checkoutPlanId: () => null,
          checkoutMessage: () => 'Could not create order: ${error.message}',
        );
        return;
      case ApiSuccess(:final data):
        final outcome = await _razorpay.checkout(
          orderId: data.orderId,
          amountPaise: data.amount,
          currency: data.currency,
          name: 'eKlAVYA Mentor AI',
          description: plan.name,
        );
        switch (outcome) {
          case RazorpaySuccess(
              paymentId: final paymentId,
              orderId: final orderId,
              signature: final signature,
            ):
            final verify = await _repository.verifyPayment(
              orderId: orderId,
              paymentId: paymentId,
              signature: signature,
            );
            switch (verify) {
              case ApiSuccess():
                state = state.copyWith(
                  checkoutPlanId: () => null,
                  isPremiumUnlocked: true,
                  checkoutMessage: () =>
                      'Premium unlocked! Enjoy unlimited Hermes turns and weekly reports.',
                );
              case ApiFailure(:final error):
                state = state.copyWith(
                  checkoutPlanId: () => null,
                  checkoutMessage: () =>
                      'Payment received but verification failed: ${error.message}',
                );
            }
          case RazorpayFailure(message: final message):
            state = state.copyWith(
              checkoutPlanId: () => null,
              checkoutMessage: () =>
                  'Checkout failed: $message. In local demo mode the Razorpay checkout cannot complete — the demo account already carries Premium.',
            );
          case RazorpayCancelled():
            state = state.copyWith(
              checkoutPlanId: () => null,
              checkoutMessage: () => 'Checkout cancelled.',
            );
        }
    }
  }

  void clearCheckoutMessage() =>
      state = state.copyWith(checkoutMessage: () => null);
}
