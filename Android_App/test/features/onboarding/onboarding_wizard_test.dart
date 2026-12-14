import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:eklavya_app/core/session/secure_session_storage.dart';
import 'package:eklavya_app/core/session/session.dart';
import 'package:eklavya_app/core/session/session_manager.dart';
import 'package:eklavya_app/core/session/session_providers.dart';
import 'package:eklavya_app/features/onboarding/presentation/controllers/onboarding_controller.dart';
import 'package:eklavya_app/features/onboarding/presentation/pages/onboarding_exam_select_page.dart';
import 'package:eklavya_app/features/onboarding/presentation/pages/onboarding_preferences_page.dart';
import 'package:eklavya_app/features/onboarding/presentation/providers/onboarding_providers.dart';
import 'package:eklavya_app/features/parent/presentation/providers/exam_providers.dart';
import '../../helpers/fake_secure_storage.dart';
import 'onboarding_mocks.dart';

void main() {
  late MockOnboardingWizardRepository mockWizardRepo;
  late MockExamRepository mockExamRepo;
  late SessionManager sessionManager;
  late FakeSecureStorage fakeStorage;

  setUp(() async {
    mockWizardRepo = MockOnboardingWizardRepository();
    mockExamRepo = MockExamRepository();
    fakeStorage = FakeSecureStorage();
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    sessionManager = SessionManagerImpl(
      SecureSessionStorage(secureStorage: fakeStorage, preferences: prefs),
    );
    await sessionManager.saveParentSession(Session(
      token: 'jwt_parent_123',
      refreshToken: 'rf_parent_123',
      actorId: 'parent_123',
      displayName: 'Priya Sharma',
      isStudent: false,
      obtainedAtEpochMs: DateTime.now().millisecondsSinceEpoch,
      expiresInSeconds: 3600,
    ));
  });

  OnboardingController buildController() => OnboardingController(
        wizardRepository: mockWizardRepo,
        examRepository: mockExamRepo,
        sessionManager: sessionManager,
      );

  Widget createTestWidget(Widget child) {
    return ProviderScope(
      overrides: [
        onboardingWizardRepositoryProvider.overrideWithValue(mockWizardRepo),
        examRepositoryProvider.overrideWithValue(mockExamRepo),
        sessionManagerProvider.overrideWithValue(sessionManager),
      ],
      child: MaterialApp(home: child),
    );
  }

  group('distributeWeights', () {
    test('PCM exams use 35/30/35', () {
      final w = distributeWeights(const ['Physics', 'Chemistry', 'Mathematics']);
      expect(w, {'Physics': 35, 'Chemistry': 30, 'Mathematics': 35});
      expect(w.values.fold<int>(0, (a, b) => a + b), 100);
    });

    test('Biology-heavy exams use 25/25/50', () {
      final w = distributeWeights(const ['Physics', 'Chemistry', 'Biology']);
      expect(w, {'Physics': 25, 'Chemistry': 25, 'Biology': 50});
    });

    test('unknown subject lists still sum to 100 in 5% steps', () {
      final w = distributeWeights(const ['Botany', 'Zoology']);
      expect(w.values.fold<int>(0, (a, b) => a + b), 100);
      expect(w.values.every((v) => v % 5 == 0), isTrue);
    });
  });

  group('OnboardingController', () {
    test('initializes parentId from the active session', () {
      final controller = buildController();
      expect(controller.state.parentId, 'parent_123');
      expect(controller.state.step, OnboardingStep.preferences);
    });

    test('submitPreferences advances to childProfile on success', () async {
      final controller = buildController();
      controller.onLanguageChanged('hi');
      final ok = await controller.submitPreferences();
      expect(ok, isTrue);
      expect(controller.state.step, OnboardingStep.childProfile);
      expect(mockWizardRepo.savedLanguages, ['hi']);
    });

    test('submitPreferences surfaces backend errors', () async {
      mockWizardRepo.failPreferences = true;
      final controller = buildController();
      final ok = await controller.submitPreferences();
      expect(ok, isFalse);
      expect(controller.state.stepError, isNotNull);
      expect(controller.state.step, OnboardingStep.preferences);
    });

    test('submitExamSelection rejects weights that do not total 100', () async {
      final controller = buildController();
      await controller.loadAvailableExams();
      controller
        ..onChildCreated('child_123')
        ..onExamSelected('JEE_MAIN')
        ..onExamDateChanged('2027-01-24')
        ..onWeightChanged('Physics', 70);
      final ok = await controller.submitExamSelection();
      expect(ok, isFalse);
      expect(controller.state.stepError, contains('100'));
      expect(controller.state.stepError, contains('135'));
    });

    test('submitExamSelection seeds topics and completes the wizard', () async {
      final controller = buildController();
      await controller.loadAvailableExams();
      controller.onChildCreated('child_123');
      controller.onExamSelected('JEE_MAIN');
      final ok = await controller.submitExamSelection();
      expect(ok, isTrue);
      expect(controller.state.wizardComplete, isTrue);
      expect(controller.state.seedResult?.microTopicsCount, 126);
      expect(mockExamRepo.selectedExamType, 'JEE_MAIN');
      expect(mockExamRepo.selectedChildId, 'child_123');
    });
  });

  group('OnboardingPreferencesPage', () {
    testWidgets('renders language chips, toggles and continue button', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1080, 1920));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(createTestWidget(const OnboardingPreferencesPage()));

      expect(find.text('Language & Notifications'), findsOneWidget);
      expect(find.text('English'), findsOneWidget);
      expect(find.text('हिंदी (Hindi)'), findsOneWidget);
      expect(find.text('मराठी (Marathi)'), findsOneWidget);
      expect(find.text('Email notifications'), findsOneWidget);
      expect(find.text('Push notifications'), findsOneWidget);
      expect(find.text('Continue — Create Child Profile'), findsOneWidget);
    });
  });

  group('OnboardingExamSelectPage', () {
    testWidgets('renders exam chips and weight sliders after loading', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1080, 1920));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(createTestWidget(const OnboardingExamSelectPage(childId: 'child_123')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Target Exam & Subject Weightages'), findsOneWidget);
      expect(find.text('JEE Main'), findsOneWidget);
      expect(find.text('NEET-UG'), findsOneWidget);
      expect(find.text('Physics'), findsWidgets);
    });
  });
}
