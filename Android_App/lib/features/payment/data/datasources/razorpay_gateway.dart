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
  const RazorpayFailure(this.message);

  final String message;
}

class RazorpayCancelled extends RazorpayOutcome {
  const RazorpayCancelled();
}

/// Thin wrapper over `razorpay_flutter` so the controller and tests do not
/// depend on the plugin's event channels directly.
abstract interface class RazorpayGateway {
  /// Opens the checkout for [orderId]; completes with the outcome.
  Future<RazorpayOutcome> checkout({
    required String orderId,
    required int amountPaise,
    required String currency,
    required String name,
    required String description,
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
  }) async {
    final completer = _OutcomeCompleter();
    void onSuccess(PaymentSuccessResponse r) => completer.complete(
          RazorpaySuccess(
            paymentId: r.paymentId ?? '',
            orderId: r.orderId ?? orderId,
            signature: r.signature ?? '',
          ),
        );
    void onFailure(PaymentFailureResponse r) =>
        completer.complete(RazorpayFailure(r.message ?? 'Payment failed'));
    _razorpay.on(Razorpay.EVENT_PAYMENT_SUCCESS, onSuccess);
    _razorpay.on(Razorpay.EVENT_PAYMENT_ERROR, onFailure);

    try {
      _razorpay.open({
        'key': const String.fromEnvironment('RAZORPAY_KEY_ID',
            defaultValue: 'rzp_test_demo'),
        'order_id': orderId,
        'amount': amountPaise,
        'currency': currency,
        'name': name,
        'description': description,
        'prefill': const {'contact': '', 'email': ''},
      });
    } catch (e) {
      completer.complete(RazorpayFailure(e.toString()));
    }

    final outcome = await completer.future;
    _razorpay.clear();
    return outcome;
  }
}

class _OutcomeCompleter {
  final _completer = Completer<RazorpayOutcome>();

  Future<RazorpayOutcome> get future => _completer.future;

  void complete(RazorpayOutcome outcome) {
    if (!_completer.isCompleted) _completer.complete(outcome);
  }
}
