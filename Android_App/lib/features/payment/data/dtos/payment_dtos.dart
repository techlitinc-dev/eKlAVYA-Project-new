/// DTOs for the Phase 13 payment & subscription feature (`Task 13.2`).
///
/// Contracts verified against `Backend/models/payment_models.py` & `payment_router.py`:
/// - `GET /api/payment/plans`                  → list of [PaymentPlanDto]
/// - `POST /api/payment/create-order`          → [PaymentOrderDto]
/// - `POST /api/payment/verify`                → [VerifyRequestDto]
/// - `GET /api/payment/subscription/{id}`      → [SubscriptionStatusDto]
/// - `GET /api/payment/transactions/{id}`      → list of [PaymentTransactionDto]
library;

int _toInt(dynamic v) {
  if (v is int) return v;
  if (v is num) return v.toInt();
  if (v is String) return int.tryParse(v) ?? 0;
  return 0;
}

/// One subscription plan from GET `/api/payment/plans`.
class PaymentPlanDto {
  const PaymentPlanDto({
    required this.planId,
    required this.name,
    required this.pricePaise,
    required this.durationDays,
    required this.features,
    required this.currency,
    required this.isActive,
    this.description,
    this.discountPercentage = 0,
  });

  final String planId;
  final String name;
  final int pricePaise;
  final int durationDays;
  final List<String> features;
  final String currency;
  final bool isActive;
  final String? description;
  final double discountPercentage;

  int get priceInr => pricePaise ~/ 100;

  factory PaymentPlanDto.fromJson(Map<String, dynamic> json) => PaymentPlanDto(
        planId: json['plan_id']?.toString() ?? '',
        name: json['name']?.toString() ?? '',
        pricePaise: _toInt(json['price']),
        durationDays: _toInt(json['duration_days']),
        features: json['features'] is List
            ? (json['features'] as List).map((e) => e.toString()).toList()
            : const [],
        currency: json['currency']?.toString() ?? 'INR',
        isActive: json['is_active'] != false,
        description: json['description']?.toString(),
        discountPercentage: json['discount_percentage'] is num
            ? (json['discount_percentage'] as num).toDouble()
            : 0,
      );
}

/// Result of POST `/api/payment/create-order`.
class PaymentOrderDto {
  const PaymentOrderDto({
    required this.orderId,
    required this.amount,
    required this.currency,
    required this.receipt,
    required this.status,
    this.providerOrderId,
  });

  final String orderId;
  final int amount;
  final String currency;
  final String receipt;
  final String status;
  final String? providerOrderId;

  int get amountInr => amount ~/ 100;
  String get effectiveProviderOrderId => providerOrderId ?? orderId;

  factory PaymentOrderDto.fromJson(Map<String, dynamic> json) =>
      PaymentOrderDto(
        orderId: json['order_id']?.toString() ?? '',
        amount: _toInt(json['amount']),
        currency: json['currency']?.toString() ?? 'INR',
        receipt: json['receipt']?.toString() ?? '',
        status: json['status']?.toString() ?? '',
        providerOrderId: json['provider_order_id']?.toString(),
      );
}

/// Request body for POST `/api/payment/verify`.
class VerifyRequestDto {
  const VerifyRequestDto({
    required this.orderId,
    required this.paymentId,
    required this.signature,
  });

  final String orderId;
  final String paymentId;
  final String signature;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'order_id': orderId,
        'payment_id': paymentId,
        'signature': signature,
      };
}

/// Server-authoritative subscription status (`GET /api/payment/subscription/{id}`).
class SubscriptionStatusDto {
  const SubscriptionStatusDto({
    required this.plan,
    required this.status,
    this.renewsAt,
    this.premiumFeatures = const <String>[],
    this.cancelAtPeriodEnd = false,
  });

  final String plan;
  final String status;
  final String? renewsAt;
  final List<String> premiumFeatures;
  final bool cancelAtPeriodEnd;

  bool get isActive => status.toLowerCase() == 'active';
  bool get isPremium => isActive && plan.toLowerCase() != 'free';

  factory SubscriptionStatusDto.fromJson(Map<String, dynamic> json) {
    final rawFeatures = json['premium_features'] ?? json['features'];
    return SubscriptionStatusDto(
      plan: json['plan']?.toString() ??
          json['plan_id']?.toString() ??
          'free',
      status: json['status']?.toString() ?? 'active',
      renewsAt: json['renews_at']?.toString() ??
          json['end_date']?.toString() ??
          json['renewsAt']?.toString(),
      premiumFeatures: rawFeatures is List
          ? rawFeatures.map((e) => e.toString()).toList()
          : const <String>[],
      cancelAtPeriodEnd: json['cancel_at_period_end'] == true ||
          json['cancelAtPeriodEnd'] == true,
    );
  }
}

/// One transaction entry from `GET /api/payment/transactions/{parent_id}`.
class PaymentTransactionDto {
  const PaymentTransactionDto({
    required this.transactionId,
    required this.orderId,
    this.paymentId,
    required this.amountPaise,
    required this.currency,
    required this.status,
    required this.planId,
    required this.createdAt,
  });

  final String transactionId;
  final String orderId;
  final String? paymentId;
  final int amountPaise;
  final String currency;
  final String status;
  final String planId;
  final String createdAt;

  int get amountInr => amountPaise ~/ 100;

  factory PaymentTransactionDto.fromJson(Map<String, dynamic> json) =>
      PaymentTransactionDto(
        transactionId: json['transaction_id']?.toString() ??
            json['id']?.toString() ??
            '',
        orderId: json['order_id']?.toString() ?? '',
        paymentId: json['payment_id']?.toString(),
        amountPaise: _toInt(json['amount']),
        currency: json['currency']?.toString() ?? 'INR',
        status: json['status']?.toString() ?? 'pending',
        planId: json['plan_id']?.toString() ?? '',
        createdAt: json['created_at']?.toString() ?? '',
      );
}
