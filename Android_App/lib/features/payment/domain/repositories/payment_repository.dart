import '../../../../core/network/api_result.dart';
import '../../data/dtos/payment_dtos.dart';

/// Domain repository contract for payments & subscriptions (`Task 13.2`).
abstract interface class PaymentRepository {
  Future<ApiResult<List<PaymentPlanDto>>> getPlans();
  Future<ApiResult<bool>> getCheckoutConfig();
  Future<ApiResult<PaymentOrderDto>> createOrder({
    required String planId,
    String? parentId,
  });
  Future<ApiResult<Map<String, dynamic>>> verifyPayment({
    required String orderId,
    required String paymentId,
    required String signature,
  });
  Future<ApiResult<SubscriptionStatusDto>> getSubscriptionStatus(String parentId);
  Future<ApiResult<List<PaymentTransactionDto>>> getTransactions(String parentId);
  Future<ApiResult<SubscriptionStatusDto>> cancelSubscription(String parentId);
}
