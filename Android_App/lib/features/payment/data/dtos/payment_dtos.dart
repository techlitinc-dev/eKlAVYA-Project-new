/// DTOs for the Phase 17 payment feature (FR-J10-3/4).
///
/// Contracts verified live in Phase 06:
/// - `GET /api/payment/plans`         → raw list of [PaymentPlanDto]
/// - `POST /api/payment/create-order` → [PaymentOrderDto]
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
  });

  final String orderId;
  final int amount;
  final String currency;
  final String receipt;
  final String status;

  factory PaymentOrderDto.fromJson(Map<String, dynamic> json) =>
      PaymentOrderDto(
        orderId: json['order_id']?.toString() ?? '',
        amount: _toInt(json['amount']),
        currency: json['currency']?.toString() ?? 'INR',
        receipt: json['receipt']?.toString() ?? '',
        status: json['status']?.toString() ?? '',
      );
}
