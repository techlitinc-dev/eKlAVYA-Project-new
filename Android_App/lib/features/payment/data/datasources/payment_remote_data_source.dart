import 'package:dio/dio.dart';
import '../dtos/payment_dtos.dart';

/// Remote data source for the Phase 13 payment & subscription endpoints.
abstract interface class PaymentRemoteDataSource {
  /// GET `/api/payment/plans`
  Future<List<PaymentPlanDto>> getPlans();

  /// GET `/api/payment/checkout-config`
  Future<bool> getCheckoutConfig();

  /// POST `/api/payment/create-order` `{parent_id?, plan_id}`
  Future<PaymentOrderDto> createOrder({
    required String planId,
    String? parentId,
  });

  /// POST `/api/payment/verify` `{order_id, payment_id, signature}`
  Future<Map<String, dynamic>> verifyPayment({
    required String orderId,
    required String paymentId,
    required String signature,
  });

  /// GET `/api/payment/subscription/{parent_id}`
  Future<SubscriptionStatusDto> getSubscriptionStatus(String parentId);

  /// GET `/api/payment/transactions/{parent_id}`
  Future<List<PaymentTransactionDto>> getTransactions(String parentId);

  /// POST `/api/payment/cancel/{parent_id}`
  Future<SubscriptionStatusDto> cancelSubscription(String parentId);
}

class PaymentRemoteDataSourceImpl implements PaymentRemoteDataSource {
  PaymentRemoteDataSourceImpl({required Dio dio}) : _dio = dio;

  final Dio _dio;

  @override
  Future<List<PaymentPlanDto>> getPlans() async {
    final response = await _dio.get<dynamic>('/api/payment/plans');
    final data = response.data;
    final raw = data is List ? data : (data is Map ? data['plans'] : null);
    if (raw is List) {
      return raw
          .whereType<Map<String, dynamic>>()
          .map(PaymentPlanDto.fromJson)
          .toList();
    }
    return const [];
  }

  @override
  Future<bool> getCheckoutConfig() async {
    final response =
        await _dio.get<Map<String, dynamic>>('/api/payment/checkout-config');
    return (response.data?['checkout_enabled'] as bool?) ?? true;
  }

  @override
  Future<PaymentOrderDto> createOrder({
    required String planId,
    String? parentId,
  }) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/api/payment/create-order',
      data: {
        'plan_id': planId,
        'parent_id': ?parentId,
      },
    );
    return PaymentOrderDto.fromJson(response.data ?? const {});
  }

  @override
  Future<Map<String, dynamic>> verifyPayment({
    required String orderId,
    required String paymentId,
    required String signature,
  }) async {
    final req = VerifyRequestDto(
      orderId: orderId,
      paymentId: paymentId,
      signature: signature,
    );
    final response = await _dio.post<Map<String, dynamic>>(
      '/api/payment/verify',
      data: req.toJson(),
    );
    return response.data ?? const {};
  }

  @override
  Future<SubscriptionStatusDto> getSubscriptionStatus(String parentId) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/api/payment/subscription/${Uri.encodeComponent(parentId)}',
    );
    return SubscriptionStatusDto.fromJson(response.data ?? const {});
  }

  @override
  Future<List<PaymentTransactionDto>> getTransactions(String parentId) async {
    final response = await _dio.get<dynamic>(
      '/api/payment/transactions/${Uri.encodeComponent(parentId)}',
    );
    final data = response.data;
    final raw = data is List
        ? data
        : (data is Map ? (data['transactions'] ?? data['items']) : null);
    if (raw is List) {
      return raw
          .whereType<Map<String, dynamic>>()
          .map(PaymentTransactionDto.fromJson)
          .toList();
    }
    return const [];
  }

  @override
  Future<SubscriptionStatusDto> cancelSubscription(String parentId) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/api/payment/cancel/${Uri.encodeComponent(parentId)}',
    );
    return SubscriptionStatusDto.fromJson(response.data ?? const {});
  }
}
