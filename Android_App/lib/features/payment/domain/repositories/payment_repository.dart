import '../../../../core/network/api_result.dart';
import '../../data/dtos/payment_dtos.dart';

/// Domain repository contract for payments (Phase 17).
abstract interface class PaymentRepository {
  Future<ApiResult<List<PaymentPlanDto>>> getPlans();
  Future<ApiResult<PaymentOrderDto>> createOrder({
    required String planId,
    String? parentId,
  });
  Future<ApiResult<Map<String, dynamic>>> verifyPayment({
    required String orderId,
    required String paymentId,
    required String signature,
  });
}
