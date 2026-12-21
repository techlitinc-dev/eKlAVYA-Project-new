import 'dart:async';

import 'package:razorpay_flutter/razorpay_flutter.dart';

/// Outcome of a Razorpay checkout attempt.
sealed class RazorpayOutcome {
  const RazorpayOutcome();
}

class RazorpaySuccess extends RazorpayOutcome {
  const RazorpaySuccess({
    required this.paymentId,
    required this.orderId,
    required this.signature,
  });

  final String paymentId;
  final String orderId;
  final String signature;
}

class RazorpayFailure extends RazorpayOutcome {
  const RazorpayFailure(this.message, {this.code});

  final String message;
  final int? code;
}

class RazorpayCancelled extends RazorpayOutcome {
  const RazorpayCancelled();
}

/// Thin wrapper over `razorpay_flutter` so the controller and tests do not
/// depend on the plugin's event channels directly.
abstract interface class RazorpayGateway {
  /// Opens the checkout for [orderId]; completes with the outcome.
  /// [keyId] may carry the order's public key id so client and backend
  /// environments always match (GAP-039).
  Future<RazorpayOutcome> checkout({
    required String orderId,
    required int amountPaise,
    required String currency,
    required String name,
    required String description,
    String? keyId,
    String? prefillEmail,
    String? prefillContact,
  });
}

class RazorpayGatewayImpl implements RazorpayGateway {
  RazorpayGatewayImpl({Razorpay? razorpay})
      : _razorpay = razorpay ?? Razorpay();

  final Razorpay _razorpay;

  @override
  Future<RazorpayOutcome> checkout({
    required String orderId,
    required int amountPaise,
    required String currency,
    required String name,
    required String description,
    String? keyId,
    String? prefillEmail,
    String? prefillContact,
  }) async {
    // GAP-039: never fall back to a demo key. Missing or placeholder keys
    // fail deliberately before opening checkout.
    final effectiveKey = (keyId ?? const String.fromEnvironment('RAZORPAY_KEY_ID')).trim();
    if (effectiveKey.isEmpty || effectiveKey == 'rzp_test_demo') {
      return const RazorpayFailure(
        'Razorpay public key is not configured for this build. Payment was not started.',
      );
    }

    final completer = _OutcomeCompleter();
    Timer? timeoutTimer;
    void onSuccess(PaymentSuccessResponse r) => completer.complete(
          RazorpaySuccess(
            paymentId: r.paymentId ?? '',
            orderId: r.orderId ?? orderId,
            signature: r.signature ?? '',
          ),
        );
    void onFailure(PaymentFailureResponse r) => completer.complete(
          RazorpayFailure(r.message ?? 'Payment failed', code: r.code),
        );
    void onExternalWallet(ExternalWalletResponse r) =>
        completer.complete(const RazorpayCancelled());
    _razorpay.on(Razorpay.EVENT_PAYMENT_SUCCESS, onSuccess);
    _razorpay.on(Razorpay.EVENT_PAYMENT_ERROR, onFailure);
    _razorpay.on(Razorpay.EVENT_EXTERNAL_WALLET, onExternalWallet);

    try {
      _razorpay.open({
        'key': effectiveKey,
        'order_id': orderId,
        'amount': amountPaise,
        'currency': currency,
        'name': name,
        'description': description,
        'prefill': {
          'contact': prefillContact ?? '',
          'email': prefillEmail ?? '',
        },
      });
    } catch (e) {
      completer.complete(RazorpayFailure(e.toString()));
    }

    // GAP-039: a user dismissing the checkout sheet without firing success or
    // error must not hang forever; listener cleanup always runs.
    timeoutTimer = Timer(const Duration(minutes: 5), () {
      completer.complete(
        const RazorpayFailure(
          'Checkout timed out or was closed. Reconcile the order before paying again.',
        ),
      );
    });
    try {
      return await completer.future;
    } finally {
      timeoutTimer.cancel();
      _razorpay.clear();
    }
  }
}

class _OutcomeCompleter {
  final _completer = Completer<RazorpayOutcome>();

  Future<RazorpayOutcome> get future => _completer.future;

  void complete(RazorpayOutcome outcome) {
    if (!_completer.isCompleted) _completer.complete(outcome);
  }
}
