import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eklavya_app/core/network/api_error.dart';
import 'package:eklavya_app/core/network/api_result.dart';
import 'package:eklavya_app/features/payment/data/datasources/razorpay_gateway.dart';
import 'package:eklavya_app/features/payment/data/dtos/payment_dtos.dart';
import 'package:eklavya_app/features/payment/domain/repositories/payment_repository.dart';
import 'package:eklavya_app/features/payment/presentation/controllers/payment_controller.dart';
import 'package:eklavya_app/features/payment/presentation/pages/subscription_page.dart';
import 'package:eklavya_app/features/payment/presentation/providers/payment_providers.dart';
import 'package:eklavya_app/core/session/secure_session_storage.dart';
import 'package:eklavya_app/core/session/session.dart';
import 'package:eklavya_app/core/session/session_manager.dart';
import 'package:eklavya_app/core/session/session_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../helpers/fake_secure_storage.dart';

class MockPaymentRepository implements PaymentRepository {
  List<PaymentPlanDto> mockPlans = const [
    PaymentPlanDto(
      planId: 'free',
      name: 'Free Plan',
      pricePaise: 0,
      durationDays: 365,
      features: ['1 diagnostic test', 'Hermes mentor: 5 turns/day'],
      currency: 'INR',
      isActive: true,
    ),
    PaymentPlanDto(
      planId: 'premium_monthly',
      name: 'Premium Monthly',
      pricePaise: 99900,
      durationDays: 30,
      features: ['Unlimited Hermes turns', 'Weekly reports'],
      currency: 'INR',
      isActive: true,
      description: 'For consistent prep',
    ),
    PaymentPlanDto(
      planId: 'premium_yearly',
      name: 'Premium Yearly',
      pricePaise: 799900,
      durationDays: 365,
      features: ['Everything in Monthly', 'Score prediction'],
      currency: 'INR',
      isActive: true,
    ),
  ];

  String? lastPlanId;
  String? lastVerifyOrderId;
  bool failVerify = false;

  @override
  Future<ApiResult<List<PaymentPlanDto>>> getPlans() async =>
      ApiSuccess(mockPlans);

  @override
  Future<ApiResult<PaymentOrderDto>> createOrder({
    required String planId,
    String? parentId,
  }) async {
    lastPlanId = planId;
    return ApiSuccess(PaymentOrderDto(
      orderId: 'order_demo_1',
      amount: planId == 'premium_yearly' ? 799900 : 99900,
      currency: 'INR',
      receipt: 'rcpt_1',
      status: 'created',
    ));
  }

  @override
  Future<ApiResult<Map<String, dynamic>>> verifyPayment({
    required String orderId,
    required String paymentId,
    required String signature,
  }) async {
    lastVerifyOrderId = orderId;
    if (failVerify) {
      return const ApiFailure(
          ApiError(code: 'VALIDATION_ERROR', message: 'bad signature'));
    }
    return const ApiSuccess({'status': 'active', 'plan_id': 'premium_monthly'});
  }
}

class FakeRazorpayGateway implements RazorpayGateway {
  RazorpayOutcome outcome = const RazorpaySuccess(
    paymentId: 'pay_1',
    orderId: 'order_demo_1',
    signature: 'sig_1',
  );
  String? lastOrderId;

  @override
  Future<RazorpayOutcome> checkout({
    required String orderId,
    required int amountPaise,
    required String currency,
    required String name,
    required String description,
    String? keyId,
  }) async {
    lastOrderId = orderId;
    return outcome;
  }
}

void main() {
  late MockPaymentRepository repo;
  late FakeRazorpayGateway gateway;
  late SessionManager sessionManager;

  setUp(() async {
    repo = MockPaymentRepository();
    gateway = FakeRazorpayGateway();
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    sessionManager = SessionManagerImpl(
      SecureSessionStorage(
          secureStorage: FakeSecureStorage(), preferences: prefs),
    );
    await sessionManager.saveParentSession(const Session(
      token: 'jwt_parent',
      refreshToken: 'rf_parent',
      actorId: 'parent_123',
      displayName: 'Rajesh',
      isStudent: false,
      obtainedAtEpochMs: 1,
      expiresInSeconds: 3600,
    ));
  });

  PaymentController buildController() => PaymentController(
        repository: repo,
        razorpay: gateway,
        sessionManager: sessionManager,
      );

  group('PaymentController', () {
    test('loads plans on start', () async {
      final controller = buildController();
      for (var i = 0; i < 50 && controller.state.plans.isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      expect(controller.state.plans, hasLength(3));
      expect(controller.state.plans[1].priceInr, 999);
    });

    test('free plan does not open checkout', () async {
      final controller = buildController();
      for (var i = 0; i < 50 && controller.state.plans.isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      await controller.upgrade(controller.state.plans.first);
      expect(gateway.lastOrderId, isNull);
      expect(controller.state.checkoutMessage, contains('already active'));
    });

    test('successful checkout verifies and unlocks premium', () async {
      final controller = buildController();
      for (var i = 0; i < 50 && controller.state.plans.isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      await controller.upgrade(controller.state.plans[1]);
      expect(repo.lastPlanId, 'premium_monthly');
      expect(gateway.lastOrderId, 'order_demo_1');
      expect(repo.lastVerifyOrderId, 'order_demo_1');
      expect(controller.state.isPremiumUnlocked, isTrue);
      expect(controller.state.checkoutMessage, contains('Premium unlocked'));
    });

    test('failed checkout surfaces an honest demo-mode message', () async {
      gateway.outcome = const RazorpayFailure('payment unavailable');
      final controller = buildController();
      for (var i = 0; i < 50 && controller.state.plans.isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      await controller.upgrade(controller.state.plans[1]);
      expect(controller.state.isPremiumUnlocked, isFalse);
      expect(controller.state.checkoutMessage, contains('demo'));
    });

    test('verify failure is surfaced', () async {
      repo.failVerify = true;
      final controller = buildController();
      for (var i = 0; i < 50 && controller.state.plans.isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      await controller.upgrade(controller.state.plans[1]);
      expect(controller.state.isPremiumUnlocked, isFalse);
      expect(controller.state.checkoutMessage, contains('verification failed'));
    });
  });

  group('SubscriptionPage', () {
    Widget buildPage() => ProviderScope(
          overrides: [
            paymentRepositoryProvider.overrideWithValue(repo),
            razorpayGatewayProvider.overrideWithValue(gateway),
            sessionManagerProvider.overrideWithValue(sessionManager),
          ],
          child: const MaterialApp(home: SubscriptionPage()),
        );

    testWidgets('renders all three plans with prices and features',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(1080, 2400));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(buildPage());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('Free Plan'), findsOneWidget);
      expect(find.text('Premium Monthly'), findsOneWidget);
      expect(find.text('Premium Yearly'), findsOneWidget);
      expect(find.text('₹999'), findsOneWidget);
      expect(find.text('₹7999'), findsOneWidget);
      expect(find.text('BEST VALUE'), findsOneWidget);
      expect(find.text('Unlimited Hermes turns'), findsOneWidget);
      expect(find.text('Upgrade via Razorpay'), findsNWidgets(2));
    });

    testWidgets('upgrade flow shows the unlocked confirmation', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1080, 2400));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(buildPage());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      await tester.tap(find.text('Upgrade via Razorpay').first);
      await tester.pumpAndSettle();

      expect(find.textContaining('Premium unlocked'), findsOneWidget);
    });
  });
}
