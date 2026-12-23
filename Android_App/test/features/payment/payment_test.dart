import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eklavya_app/core/network/api_error.dart';
import 'package:eklavya_app/core/network/api_result.dart';
import 'package:eklavya_app/features/payment/data/datasources/razorpay_gateway.dart';
import 'package:eklavya_app/features/payment/data/dtos/payment_dtos.dart';
import 'package:eklavya_app/features/payment/domain/repositories/payment_repository.dart';
import 'package:eklavya_app/features/payment/presentation/controllers/payment_controller.dart';
import 'package:eklavya_app/features/payment/presentation/pages/parent_billing_page.dart';
import 'package:eklavya_app/features/payment/presentation/pages/subscription_page.dart';
import 'package:eklavya_app/features/payment/presentation/providers/payment_providers.dart';
import 'package:eklavya_app/features/payment/presentation/widgets/razorpay_checkout_sheet.dart';
import 'package:eklavya_app/features/payment/presentation/widgets/student_upgrade_sheet.dart';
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
  bool mockCheckoutEnabled = true;

  @override
  Future<ApiResult<List<PaymentPlanDto>>> getPlans() async =>
      ApiSuccess(mockPlans);

  @override
  Future<ApiResult<bool>> getCheckoutConfig() async =>
      ApiSuccess(mockCheckoutEnabled);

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
    mockSubscription = const SubscriptionStatusDto(
      plan: 'premium_monthly',
      status: 'active',
      renewsAt: '2027-01-21',
      premiumFeatures: ['unlimited_hermes', 'rank_predictor'],
    );
    return const ApiSuccess({'status': 'active', 'plan_id': 'premium_monthly'});
  }

  SubscriptionStatusDto mockSubscription = const SubscriptionStatusDto(
    plan: 'free',
    status: 'active',
    premiumFeatures: ['5_hermes_turns'],
  );

  List<PaymentTransactionDto> mockTransactions = const [
    PaymentTransactionDto(
      transactionId: 'txn_101',
      orderId: 'order_prev_1',
      paymentId: 'pay_prev_1',
      amountPaise: 99900,
      currency: 'INR',
      status: 'completed',
      planId: 'premium_monthly',
      createdAt: '2026-11-21',
    ),
  ];

  bool cancelCalled = false;

  @override
  Future<ApiResult<SubscriptionStatusDto>> getSubscriptionStatus(
          String parentId) async =>
      ApiSuccess(mockSubscription);

  @override
  Future<ApiResult<List<PaymentTransactionDto>>> getTransactions(
          String parentId) async =>
      ApiSuccess(mockTransactions);

  @override
  Future<ApiResult<SubscriptionStatusDto>> cancelSubscription(
      String parentId) async {
    cancelCalled = true;
    mockSubscription = const SubscriptionStatusDto(
      plan: 'free',
      status: 'cancelled',
      cancelAtPeriodEnd: true,
    );
    return ApiSuccess(mockSubscription);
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
    String? prefillEmail,
    String? prefillContact,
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

  group('Task 13.2 PaymentController status, verify & cancel', () {
    test('cancelSubscription updates server status and revokes premium',
        () async {
      final controller = buildController();
      for (var i = 0; i < 50 && controller.state.plans.isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }

      // Upgrade to premium -> verify refreshes subscriptionStatus from server
      await controller.upgrade(repo.mockPlans[1]);
      expect(controller.state.stage, PaymentFlowStage.success);
      expect(controller.state.isPremiumUnlocked, isTrue);
      expect(controller.state.subscriptionStatus?.plan, 'premium_monthly');

      // Cancel -> updates server status and revokes premium
      final cancelled = await controller.cancelSubscription();
      expect(cancelled, isTrue);
      expect(repo.cancelCalled, isTrue);
      expect(controller.state.subscriptionStatus?.status, 'cancelled');
      expect(controller.state.isPremiumUnlocked, isFalse);
    });

    test('verify failure keeps stage=failure and grants no entitlement',
        () async {
      repo.failVerify = true;
      final controller = buildController();
      for (var i = 0; i < 50 && controller.state.plans.isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }

      await controller.upgrade(repo.mockPlans[1]);
      expect(controller.state.stage, PaymentFlowStage.failure);
      expect(controller.state.isPremiumUnlocked, isFalse);
      expect(controller.state.subscriptionStatus?.isPremium, isFalse);
    });
  });

  group('Task 13.3 ParentBillingPage current plan, history & cancel confirm',
      () {
    testWidgets(
        'renders current plan card, transaction history, and cancel confirm dialog',
        (tester) async {
      repo.mockSubscription = const SubscriptionStatusDto(
        plan: 'premium_monthly',
        status: 'active',
        renewsAt: '2027-01-21',
        premiumFeatures: ['unlimited_hermes'],
      );
      await tester.binding.setSurfaceSize(const Size(1080, 2400));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            paymentRepositoryProvider.overrideWithValue(repo),
            razorpayGatewayProvider.overrideWithValue(gateway),
            sessionManagerProvider.overrideWithValue(sessionManager),
          ],
          child: const MaterialApp(home: ParentBillingPage()),
        ),
      );
      await tester.pumpAndSettle();

      // Current plan card & transaction history
      expect(find.byKey(const Key('billing_current_plan_card')), findsOneWidget);
      expect(find.text('Renews on: 2027-01-21'), findsOneWidget);
      expect(find.byKey(const Key('billing_tx_txn_101')), findsOneWidget);

      // Cancel subscription -> confirm dialog -> calls API & refreshes status
      await tester.tap(find.byKey(const Key('billing_cancel_btn')));
      await tester.pumpAndSettle();

      expect(find.text('Cancel Subscription?'), findsOneWidget);
      await tester.tap(find.text('Cancel Subscription'));
      await tester.pumpAndSettle();

      expect(repo.cancelCalled, isTrue);
      expect(find.text('CANCELLED'), findsOneWidget);
    });
  });

  group('Task 13.4 RazorpayCheckoutSheet', () {
    testWidgets('success -> verify -> refresh shows verified card',
        (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            paymentRepositoryProvider.overrideWithValue(repo),
            razorpayGatewayProvider.overrideWithValue(gateway),
            sessionManagerProvider.overrideWithValue(sessionManager),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: RazorpayCheckoutSheet(plan: repo.mockPlans[1]),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('checkout_success_card')), findsOneWidget);
      expect(find.text('PAYMENT VERIFIED'), findsOneWidget);
      expect(repo.lastVerifyOrderId, 'order_demo_1');
    });

    testWidgets('provider failure shows failure card with retry and no entitlement',
        (tester) async {
      gateway.outcome = const RazorpayFailure('Bank declined', code: 2);
      final container = ProviderContainer(
        overrides: [
          paymentRepositoryProvider.overrideWithValue(repo),
          razorpayGatewayProvider.overrideWithValue(gateway),
          sessionManagerProvider.overrideWithValue(sessionManager),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: Scaffold(
              body: RazorpayCheckoutSheet(plan: repo.mockPlans[1]),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('checkout_failure_card')), findsOneWidget);
      expect(find.textContaining('support@eklavya.ai'), findsOneWidget);
      expect(find.byKey(const Key('checkout_retry_btn')), findsOneWidget);
      expect(container.read(paymentControllerProvider).isPremiumUnlocked, isFalse);
    });

    testWidgets('external-wallet / dismiss shows cancelled card without state corruption',
        (tester) async {
      gateway.outcome = const RazorpayCancelled();
      final container = ProviderContainer(
        overrides: [
          paymentRepositoryProvider.overrideWithValue(repo),
          razorpayGatewayProvider.overrideWithValue(gateway),
          sessionManagerProvider.overrideWithValue(sessionManager),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: Scaffold(
              body: RazorpayCheckoutSheet(plan: repo.mockPlans[1]),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('checkout_cancelled_card')), findsOneWidget);
      expect(find.byKey(const Key('checkout_back_btn')), findsOneWidget);
      expect(container.read(paymentControllerProvider).isPremiumUnlocked, isFalse);
    });
  });

  group('Task 13.5 StudentUpgradeSheet (no student payment UI)', () {
    testWidgets(
        'renders usage meter, parent deep-link text, and no Razorpay payment CTA',
        (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: StudentUpgradeSheet(
              featureName: 'Hermes Mentor Turns',
              usedCount: 5,
              limitCount: 5,
              resetLabel: 'resets daily',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('student_usage_meter_card')), findsOneWidget);
      expect(find.byKey(const Key('student_usage_progress')), findsOneWidget);
      expect(find.text('LIMIT REACHED'), findsOneWidget);
      expect(find.textContaining('5 / 5 used'), findsOneWidget);
      expect(find.textContaining('/parent/billing'), findsOneWidget);
      expect(find.byKey(const Key('student_copy_parent_btn')), findsOneWidget);

      // No direct payment UI in student role
      expect(find.textContaining('Upgrade via Razorpay'), findsNothing);
      expect(find.textContaining('₹'), findsNothing);
    });
  });

  group('Phase 3 checkout-config preflight', () {
    testWidgets('shows disabled notice when checkout_enabled is false',
        (tester) async {
      final repo = MockPaymentRepository()..mockCheckoutEnabled = false;
      final rzp = FakeRazorpayGateway();
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final storage = SecureSessionStorage(
        secureStorage: FakeSecureStorage(),
        preferences: prefs,
      );
      final sm = SessionManagerImpl(storage);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            paymentRepositoryProvider.overrideWithValue(repo),
            razorpayGatewayProvider.overrideWithValue(rzp),
            sessionManagerProvider.overrideWithValue(sm),
          ],
          child: const MaterialApp(home: SubscriptionPage()),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('payment_checkout_disabled_notice')),
        findsOneWidget,
      );
      expect(repo.lastPlanId, isNull);
    });
  });
}
