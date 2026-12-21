import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import '../../../../core/network/dio_provider.dart';
import '../../../../core/session/session_providers.dart';
import '../../data/datasources/payment_remote_data_source.dart';
import '../../data/datasources/razorpay_gateway.dart';
import '../../data/dtos/payment_dtos.dart';
import '../../data/repositories/payment_repository_impl.dart';
import '../../domain/repositories/payment_repository.dart';
import '../controllers/payment_controller.dart';

/// Provider for [RazorpayGateway].
final razorpayGatewayProvider = Provider<RazorpayGateway>((ref) {
  return RazorpayGatewayImpl();
});

/// Provider for [PaymentRemoteDataSource].
final paymentRemoteDataSourceProvider = Provider<PaymentRemoteDataSource>((ref) {
  final dio = ref.watch(dioProvider);
  return PaymentRemoteDataSourceImpl(dio: dio);
});

/// Provider for [PaymentRepository].
final paymentRepositoryProvider = Provider<PaymentRepository>((ref) {
  final remote = ref.watch(paymentRemoteDataSourceProvider);
  return PaymentRepositoryImpl(remoteDataSource: remote);
});

/// Provider for the Phase 13 payment controller.
final paymentControllerProvider =
    StateNotifierProvider.autoDispose<PaymentController, PaymentState>((ref) {
  final repository = ref.watch(paymentRepositoryProvider);
  final razorpay = ref.watch(razorpayGatewayProvider);
  final sessionManager = ref.watch(sessionManagerProvider);
  return PaymentController(
    repository: repository,
    razorpay: razorpay,
    sessionManager: sessionManager,
  );
});

/// Authoritative server-driven subscription status provider (`GAP-040`).
final subscriptionProvider = Provider.autoDispose<SubscriptionStatusDto?>((ref) {
  return ref.watch(paymentControllerProvider).subscriptionStatus;
});

/// Convenience entitlement flag derived from [subscriptionProvider].
final isPremiumProvider = Provider.autoDispose<bool>((ref) {
  return ref.watch(subscriptionProvider)?.isPremium ?? false;
});
