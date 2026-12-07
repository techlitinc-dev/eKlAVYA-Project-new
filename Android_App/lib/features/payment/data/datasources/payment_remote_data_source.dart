import 'package:dio/dio.dart';
import '../dtos/payment_dtos.dart';

/// Remote data source for the Phase 17 payment endpoints (FR-J10-3/4).
abstract interface class PaymentRemoteDataSource {
  /// GET `/api/payment/plans` — raw list.
  Future<List<PaymentPlanDto>> getPlans();

  /// POST `/api/payment/create-order` `{parent_id?, plan_id}`.
  Future<PaymentOrderDto> createOrder({
    required String planId,
    String? parentId,
  });

  /// POST `/api/payment/verify` `{order_id, payment_id, signature}`.
  Future<Map<String, dynamic>> verifyPayment({
    required String orderId,
    required String paymentId,
    required String signature,
  });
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
  Future<PaymentOrderDto> createOrder({
    required String planId,
    String? parentId,
  }) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/api/payment/create-order',
      data: {
        'plan_id': planId,
        if (parentId != null) 'parent_id': parentId,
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
    final response = await _dio.post<Map<String, dynamic>>(
      '/api/payment/verify',
      data: {
        'order_id': orderId,
        'payment_id': paymentId,
        'signature': signature,
      },
    );
    return response.data ?? const {};
  }
}
