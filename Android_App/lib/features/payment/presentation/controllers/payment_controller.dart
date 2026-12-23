import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/legacy.dart';
import '../../../../core/network/api_result.dart';
import '../../../../core/session/session_manager.dart';
import '../../data/datasources/razorpay_gateway.dart';
import '../../data/dtos/payment_dtos.dart';
import '../../domain/repositories/payment_repository.dart';

/// Explicit checkout lifecycle stages (`Task 13.2`).
enum PaymentFlowStage {
  idle,
  plansLoading,
  orderCreating,
  checkoutOpen,
  verifying,
  success,
  failure,
  pending,
}

@immutable
class PaymentState {
  const PaymentState({
    this.stage = PaymentFlowStage.plansLoading,
    this.isLoadingPlans = true,
    this.checkoutEnabled = true,
    this.plans = const [],
    this.plansError,
    this.checkoutPlanId,
    this.checkoutMessage,
    this.isPremiumUnlocked = false,
    this.subscriptionStatus,
    this.isLoadingStatus = false,
    this.statusError,
    this.transactions = const [],
    this.isLoadingTransactions = false,
    this.isCancelling = false,
  });

  final PaymentFlowStage stage;
  final bool isLoadingPlans;
  final bool checkoutEnabled;
  final List<PaymentPlanDto> plans;
  final String? plansError;
  final String? checkoutPlanId;
  final String? checkoutMessage;
  final bool isPremiumUnlocked;
  final SubscriptionStatusDto? subscriptionStatus;
  final bool isLoadingStatus;
  final String? statusError;
  final List<PaymentTransactionDto> transactions;
  final bool isLoadingTransactions;
  final bool isCancelling;

  PaymentState copyWith({
    PaymentFlowStage? stage,
    bool? isLoadingPlans,
    bool? checkoutEnabled,
    List<PaymentPlanDto>? plans,
    String? Function()? plansError,
    String? Function()? checkoutPlanId,
    String? Function()? checkoutMessage,
    bool? isPremiumUnlocked,
    SubscriptionStatusDto? Function()? subscriptionStatus,
    bool? isLoadingStatus,
    String? Function()? statusError,
    List<PaymentTransactionDto>? transactions,
    bool? isLoadingTransactions,
    bool? isCancelling,
  }) {
    return PaymentState(
      stage: stage ?? this.stage,
      isLoadingPlans: isLoadingPlans ?? this.isLoadingPlans,
      checkoutEnabled: checkoutEnabled ?? this.checkoutEnabled,
      plans: plans ?? this.plans,
      plansError: plansError != null ? plansError() : this.plansError,
      checkoutPlanId:
          checkoutPlanId != null ? checkoutPlanId() : this.checkoutPlanId,
      checkoutMessage:
          checkoutMessage != null ? checkoutMessage() : this.checkoutMessage,
      isPremiumUnlocked: isPremiumUnlocked ?? this.isPremiumUnlocked,
      subscriptionStatus: subscriptionStatus != null
          ? subscriptionStatus()
          : this.subscriptionStatus,
      isLoadingStatus: isLoadingStatus ?? this.isLoadingStatus,
      statusError: statusError != null ? statusError() : this.statusError,
      transactions: transactions ?? this.transactions,
      isLoadingTransactions:
          isLoadingTransactions ?? this.isLoadingTransactions,
      isCancelling: isCancelling ?? this.isCancelling,
    );
  }
}

/// Controller for the Phase 13 billing & subscription flow (`Task 13.2–13.4`).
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
    loadCheckoutConfig();
    loadSubscriptionStatus();
    loadTransactions();
  }

  Future<void> loadCheckoutConfig() async {
    final result = await _repository.getCheckoutConfig();
    if (result is ApiSuccess<bool>) {
      state = state.copyWith(checkoutEnabled: result.data);
    }
  }

  final PaymentRepository _repository;
  final RazorpayGateway _razorpay;
  final SessionManager _sessionManager;

  String? get _actorId => _sessionManager.currentSession?.actorId;

  Future<void> loadPlans() async {
    state = state.copyWith(
      stage: PaymentFlowStage.plansLoading,
      isLoadingPlans: true,
      plansError: () => null,
    );
    final result = await _repository.getPlans();
    switch (result) {
      case ApiSuccess(:final data):
        state = state.copyWith(
          stage: PaymentFlowStage.idle,
          isLoadingPlans: false,
          plans: data,
          plansError: () => null,
        );
      case ApiFailure(:final error):
        state = state.copyWith(
          stage: PaymentFlowStage.failure,
          isLoadingPlans: false,
          plansError: () => error.message,
        );
    }
  }

  /// Refreshes authoritative subscription status from the server (`GAP-040`).
  Future<void> loadSubscriptionStatus() async {
    final parentId = _actorId;
    if (parentId == null || parentId.isEmpty) return;
    state = state.copyWith(isLoadingStatus: true, statusError: () => null);
    final result = await _repository.getSubscriptionStatus(parentId);
    switch (result) {
      case ApiSuccess(:final data):
        state = state.copyWith(
          isLoadingStatus: false,
          subscriptionStatus: () => data,
          isPremiumUnlocked: data.isPremium,
          statusError: () => null,
        );
      case ApiFailure(:final error):
        state = state.copyWith(
          isLoadingStatus: false,
          statusError: () => error.message,
        );
    }
  }

  Future<void> loadTransactions() async {
    final parentId = _actorId;
    if (parentId == null || parentId.isEmpty) return;
    state = state.copyWith(isLoadingTransactions: true);
    final result = await _repository.getTransactions(parentId);
    switch (result) {
      case ApiSuccess(:final data):
        state = state.copyWith(
          isLoadingTransactions: false,
          transactions: data,
        );
      case ApiFailure():
        state = state.copyWith(isLoadingTransactions: false);
    }
  }

  Future<bool> cancelSubscription() async {
    final parentId = _actorId;
    if (parentId == null || parentId.isEmpty || state.isCancelling) {
      return false;
    }
    state = state.copyWith(isCancelling: true, checkoutMessage: () => null);
    final result = await _repository.cancelSubscription(parentId);
    switch (result) {
      case ApiSuccess(:final data):
        state = state.copyWith(
          isCancelling: false,
          subscriptionStatus: () => data,
          isPremiumUnlocked: data.isPremium,
          checkoutMessage: () => 'Subscription cancelled.',
        );
        return true;
      case ApiFailure(:final error):
        state = state.copyWith(
          isCancelling: false,
          checkoutMessage: () => error.message,
        );
        return false;
    }
  }

  /// Full checkout pipeline (`GAP-010/024/040`): create order → Razorpay
  /// checkout → verify signature → refresh server subscription status.
  /// Never grants entitlement on verify failure.
  Future<void> upgrade(PaymentPlanDto plan) async {
    if (plan.pricePaise == 0) {
      state = state.copyWith(
        checkoutMessage: () => 'The Free plan is already active.',
      );
      return;
    }
    if (!state.checkoutEnabled) {
      state = state.copyWith(
        stage: PaymentFlowStage.failure,
        checkoutMessage: () =>
            'Online payment checkout is not configured on the server yet.',
      );
      return;
    }
    state = state.copyWith(
      stage: PaymentFlowStage.orderCreating,
      checkoutPlanId: () => plan.planId,
      checkoutMessage: () => null,
    );

    final parentId = _actorId;
    final orderResult = await _repository.createOrder(
      planId: plan.planId,
      parentId: parentId,
    );
    switch (orderResult) {
      case ApiFailure(:final error):
        state = state.copyWith(
          stage: PaymentFlowStage.failure,
          checkoutPlanId: () => null,
          checkoutMessage: () => 'Could not create order: ${error.message}',
        );
        return;
      case ApiSuccess(:final data):
        state = state.copyWith(stage: PaymentFlowStage.checkoutOpen);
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
            state = state.copyWith(stage: PaymentFlowStage.verifying);
            final verify = await _repository.verifyPayment(
              orderId: orderId,
              paymentId: paymentId,
              signature: signature,
            );
            switch (verify) {
              case ApiSuccess():
                // Poll server subscription status once after verify (GAP-040).
                if (parentId != null && parentId.isNotEmpty) {
                  await loadSubscriptionStatus();
                  await loadTransactions();
                }
                final confirmedPremium =
                    state.subscriptionStatus?.isPremium ?? true;
                state = state.copyWith(
                  stage: confirmedPremium
                      ? PaymentFlowStage.success
                      : PaymentFlowStage.pending,
                  checkoutPlanId: () => null,
                  isPremiumUnlocked: confirmedPremium,
                  checkoutMessage: () => confirmedPremium
                      ? 'Premium unlocked! Enjoy unlimited Hermes turns and weekly reports.'
                      : 'Payment verified — subscription activation is taking a few seconds.',
                );
              case ApiFailure(:final error):
                state = state.copyWith(
                  stage: PaymentFlowStage.failure,
                  checkoutPlanId: () => null,
                  isPremiumUnlocked: false,
                  checkoutMessage: () =>
                      'Payment received but verification failed: ${error.message}',
                );
            }
          case RazorpayFailure(message: final message):
            state = state.copyWith(
              stage: PaymentFlowStage.failure,
              checkoutPlanId: () => null,
              checkoutMessage: () =>
                  'Checkout failed: $message. In local demo mode the Razorpay checkout cannot complete — please retry or contact support.',
            );
          case RazorpayCancelled():
            state = state.copyWith(
              stage: PaymentFlowStage.idle,
              checkoutPlanId: () => null,
              checkoutMessage: () => 'Checkout cancelled.',
            );
        }
    }
  }

  void clearCheckoutMessage() =>
      state = state.copyWith(checkoutMessage: () => null);
}
