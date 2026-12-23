import 'package:dio/dio.dart';
import '../../../../core/network/api_error.dart';
import '../../../../core/network/api_error_mapper.dart';
import '../../../../core/network/api_result.dart';
import '../../data/datasources/payment_remote_data_source.dart';
import '../../data/dtos/payment_dtos.dart';
import '../../domain/repositories/payment_repository.dart';

class PaymentRepositoryImpl implements PaymentRepository {
  PaymentRepositoryImpl({required PaymentRemoteDataSource remoteDataSource})
      : _remote = remoteDataSource;

  final PaymentRemoteDataSource _remote;

  Future<ApiResult<T>> _guard<T>(Future<T> Function() call) async {
    try {
      return ApiSuccess(await call());
    } on DioException catch (e) {
      return ApiFailure(ApiErrorMapper.fromDioException(e));
    } catch (e) {
      return ApiFailure(ApiError(code: 'INTERNAL_ERROR', message: e.toString()));
    }
  }

  @override
  Future<ApiResult<List<PaymentPlanDto>>> getPlans() =>
      _guard(() => _remote.getPlans());

  @override
  Future<ApiResult<bool>> getCheckoutConfig() =>
      _guard(() => _remote.getCheckoutConfig());

  @override
  Future<ApiResult<PaymentOrderDto>> createOrder({
    required String planId,
    String? parentId,
  }) =>
      _guard(() => _remote.createOrder(planId: planId, parentId: parentId));

  @override
  Future<ApiResult<Map<String, dynamic>>> verifyPayment({
    required String orderId,
    required String paymentId,
    required String signature,
  }) =>
      _guard(() => _remote.verifyPayment(
            orderId: orderId,
            paymentId: paymentId,
            signature: signature,
          ));

  @override
  Future<ApiResult<SubscriptionStatusDto>> getSubscriptionStatus(
          String parentId) =>
      _guard(() => _remote.getSubscriptionStatus(parentId));

  @override
  Future<ApiResult<List<PaymentTransactionDto>>> getTransactions(
          String parentId) =>
      _guard(() => _remote.getTransactions(parentId));

  @override
  Future<ApiResult<SubscriptionStatusDto>> cancelSubscription(
          String parentId) =>
      _guard(() => _remote.cancelSubscription(parentId));
}
