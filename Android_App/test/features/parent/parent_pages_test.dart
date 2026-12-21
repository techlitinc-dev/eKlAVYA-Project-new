import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:eklavya_app/core/network/api_result.dart';
import 'package:eklavya_app/core/session/secure_session_storage.dart';
import 'package:eklavya_app/core/session/session.dart';
import 'package:eklavya_app/core/session/session_manager.dart';
import 'package:eklavya_app/core/session/session_providers.dart';
import 'package:eklavya_app/core/session/session_scope.dart';
import 'package:eklavya_app/features/auth/data/dto/auth_dtos.dart';
import 'package:eklavya_app/features/auth/domain/repositories/session_repository.dart';
import 'package:eklavya_app/features/auth/presentation/providers/auth_providers.dart';
import 'package:eklavya_app/features/parent/data/dto/onboarding_dtos.dart';
import 'package:eklavya_app/features/parent/data/dto/parent_dtos.dart';
import 'package:eklavya_app/features/parent/domain/repositories/onboarding_repository.dart';
import 'package:eklavya_app/features/parent/domain/repositories/parent_repository.dart';
import 'package:eklavya_app/features/parent/presentation/pages/goals_page.dart';
import 'package:eklavya_app/features/parent/presentation/pages/parent_forgot_password_page.dart';
import 'package:eklavya_app/features/parent/presentation/pages/parent_login_page.dart';
import 'package:eklavya_app/features/parent/presentation/pages/parent_register_page.dart';
import 'package:eklavya_app/features/parent/presentation/pages/parent_results_page.dart';
import 'package:eklavya_app/features/parent/presentation/pages/parent_settings_page.dart';
import 'package:eklavya_app/features/parent/presentation/pages/verify_email_page.dart';
import 'package:eklavya_app/features/parent/presentation/pages/verify_phone_page.dart';
import 'package:eklavya_app/features/parent/presentation/pages/weekly_report_page.dart';
import 'package:eklavya_app/features/parent/presentation/pages/welcome_page.dart';
import 'package:eklavya_app/features/parent/presentation/providers/parent_providers.dart';
import '../../helpers/fake_secure_storage.dart';

class MockParentRepository implements ParentRepository {
  List<Goal> mockGoals = [];
  WeeklyReport? mockReport;
  NotificationSettings? mockSettings;
  List<Map<String, dynamic>> mockAnalytics = [];
  ChildDashboard? mockDashboard;

  @override
  Future<ApiResult<AuthResponse>> registerSimple(SimpleRegisterRequest request) async {
    return const ApiSuccess(AuthResponse(
      parentId: 'parent_123',
      email: 'priya@example.com',
      message: 'Registration successful',
    ));
  }

  @override
  Future<ApiResult<AuthResponse>> registerWithEmail(EmailRegisterRequest request) async =>
      throw UnimplementedError();
  @override
  Future<ApiResult<AuthResponse>> registerWithPhone(PhoneRegisterRequest request) async =>
      throw UnimplementedError();
  @override
  Future<ApiResult<AuthResponse>> registerWithGoogle(GoogleRegisterRequest request) async =>
      throw UnimplementedError();

  @override
  Future<ApiResult<EmailVerificationSendResponse>> sendEmailCode(String email) async =>
      const ApiSuccess(EmailVerificationSendResponse(message: 'Code sent', code: '123456'));

  @override
  Future<ApiResult<VerificationResponse>> confirmEmailCode(String email, String code) async =>
      const ApiSuccess(VerificationResponse(verified: true));

  @override
  Future<ApiResult<PhoneOtpSendResponse>> sendPhoneOtp(String phone) async =>
      const ApiSuccess(PhoneOtpSendResponse(message: 'OTP sent', otp: '654321'));

  @override
  Future<ApiResult<VerificationResponse>> confirmPhoneOtp(String phone, String otp) async =>
      const ApiSuccess(VerificationResponse(verified: true));

  @override
  Future<ApiResult<ChildDashboard>> getDashboard(String childId) async {
    if (mockDashboard != null) return ApiSuccess(mockDashboard!);
    return ApiSuccess(ChildDashboard(
      childId: childId,
      childName: 'Aarav Sharma',
      overallProgress: 68.5,
      currentStreak: 5,
      hoursStudiedToday: 3.5,
      hoursStudiedWeek: 21.0,
      scheduleStatus: 'ahead',
      daysUntilExam: 45,
    ));
  }

  @override
  Future<ApiResult<WeeklyReport>> getWeeklyReport(String childId, {String? weekStart}) async {
    if (mockReport != null) return ApiSuccess(mockReport!);
    return ApiSuccess(WeeklyReport(
      childId: childId,
      weekStart: '2026-10-26',
      weekEnd: '2026-11-01',
      totalHoursStudied: 28.5,
      previousWeekHours: 25.0,
      topicsCompleted: 12,
      testsTaken: 3,
      averageTestScore: 76.5,
      attendanceRate: 85.7,
      achievements: ['7-day streak'],
      areasOfConcern: ['Low study attendance'],
    ));
  }

  @override
  Future<ApiResult<List<Goal>>> getGoals(String childId) async => ApiSuccess(mockGoals);

  @override
  Future<ApiResult<Goal>> createGoal(String childId, GoalRequest request) async {
    final g = Goal(
      goalId: 'goal_new_1',
      childId: childId,
      goalType: request.goalType,
      targetValue: request.targetValue,
      currentValue: 0.0,
      deadline: request.deadline,
    );
    mockGoals.add(g);
    return ApiSuccess(g);
  }

  @override
  Future<ApiResult<Goal>> updateGoal(
    String childId,
    String goalId,
    GoalUpdateRequest request,
  ) async {
    final g = Goal(
      goalId: goalId,
      childId: childId,
      goalType: 'target_score',
      targetValue: request.targetValue ?? 85.0,
      status: request.status ?? 'completed',
    );
    return ApiSuccess(g);
  }

  @override
  Future<ApiResult<NotificationSettings>> getNotificationSettings(String parentId) async {
    return ApiSuccess(mockSettings ?? NotificationSettings(parentId: parentId));
  }

  @override
  Future<ApiResult<NotificationSettings>> updateNotificationSettings(
    NotificationSettings settings,
  ) async {
    mockSettings = settings;
    return ApiSuccess(settings);
  }

  @override
  Future<ApiResult<List<Map<String, dynamic>>>> getStudentAnalytics(String studentId) async {
    return ApiSuccess(mockAnalytics);
  }

  @override
  Future<ApiResult<List<Map<String, dynamic>>>> getChildren(String parentId) async =>
      const ApiSuccess([
        {
          'child_id': 'child_123',
          'name': 'Aarav Sharma',
          'grade': 12,
          'target_exam': 'JEE',
          'username': 'aarav_jee2026',
        }
      ]);

  @override
  Future<ApiResult<Map<String, dynamic>>> createStudentAccount(
      String parentId, Map<String, dynamic> data) async =>
      const ApiSuccess({'child_id': 'child_new', 'name': 'New Student'});

  @override
  Future<ApiResult<Map<String, dynamic>>> requestStudentLinkOtp(
      String parentId, String studentEmail) async =>
      const ApiSuccess({'message': 'OTP sent'});

  @override
  Future<ApiResult<Map<String, dynamic>>> verifyStudentLinkOtp(
      String parentId, String studentEmail, String otp) async =>
      const ApiSuccess({'child_id': 'child_linked', 'message': 'Linked successfully'});

  @override
  Future<ApiResult<Map<String, dynamic>>> unlinkChild(
      String parentId, String childId) async =>
      const ApiSuccess({'message': 'Unlinked successfully'});
}

class MockOnboardingRepository implements OnboardingRepository {
  @override
  Future<ApiResult<ChildProfileResponse>> getChild(String parentId) async {
    return const ApiSuccess(ChildProfileResponse(
      childId: 'child_123',
      name: 'Aarav Sharma',
    ));
  }

  @override
  Future<ApiResult<OnboardingStatusResponse>> getStatus(String parentId) async {
    return const ApiSuccess(OnboardingStatusResponse(
      preferencesCompleted: true,
      childProfileCompleted: true,
      examSelected: true,
      onboardingComplete: true,
    ));
  }
}

class MockSessionRepository implements SessionRepository {
  @override
  Future<ApiResult<Session>> loginWithEmail(String email, String password) async {
    return ApiSuccess(Session(
      token: 'jwt_parent_123',
      refreshToken: 'rf_parent_123',
      actorId: 'parent_123',
      displayName: 'Priya Sharma',
      isStudent: false,
      obtainedAtEpochMs: DateTime.now().millisecondsSinceEpoch,
      expiresInSeconds: 3600,
    ));
  }

  @override
  Future<ApiResult<dynamic>> restoreProfile(Role role) async {
    return const ApiSuccess(ParentProfileResponse(
      parentId: 'parent_123',
      name: 'Priya Sharma',
      email: 'priya@example.com',
      phone: '+919876543210',
    ));
  }

  @override
  Future<ApiResult<LogoutResponse>> logout(Role role) async =>
      const ApiSuccess(LogoutResponse(message: 'Logged out successfully'));

  @override
  Future<void> clearLocalSession(Role role) async {}

  @override
  Future<ApiResult<Session>> loginChild(String username, String password, {String? name}) =>
      throw UnimplementedError();
  @override
  Future<ApiResult<Session>> loginWithGoogle(String idToken) => throw UnimplementedError();
  @override
  Future<ApiResult<Session>> loginWithPhone(String phone, String otp) =>
      throw UnimplementedError();
  @override
  Future<ApiResult<TokenResponse>> refresh(Role role) => throw UnimplementedError();
}

void main() {
  late MockParentRepository mockParentRepo;
  late MockOnboardingRepository mockOnboardingRepo;
  late MockSessionRepository mockSessionRepo;
  late SessionManager sessionManager;
  late FakeSecureStorage fakeStorage;

  setUp(() async {
    mockParentRepo = MockParentRepository();
    mockOnboardingRepo = MockOnboardingRepository();
    mockSessionRepo = MockSessionRepository();
    fakeStorage = FakeSecureStorage();
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final sessionStorage = SecureSessionStorage(
      secureStorage: fakeStorage,
      preferences: prefs,
    );
    sessionManager = SessionManagerImpl(sessionStorage);

    // Seed active parent session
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

  Widget createTestWidget(Widget child) {
    return ProviderScope(
      overrides: [
        parentRepositoryProvider.overrideWithValue(mockParentRepo),
        onboardingRepositoryProvider.overrideWithValue(mockOnboardingRepo),
        sessionRepositoryProvider.overrideWithValue(mockSessionRepo),
        sessionManagerProvider.overrideWithValue(sessionManager),
      ],
      child: MaterialApp(
        home: child,
      ),
    );
  }

  group('WelcomePage Tests', () {
    testWidgets('renders branding and primary role selection buttons', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1080, 1920));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(createTestWidget(const WelcomePage()));

      expect(find.text('eKlAVYA'), findsOneWidget);
      expect(find.text('AI Mentor for JEE & NEET Preparation'), findsOneWidget);
      expect(find.text("I'm a Parent (Sign up)"), findsOneWidget);
      expect(find.text('Parent Log In'), findsOneWidget);
      expect(find.text('Child / Student Sign-in'), findsOneWidget);
    });
  });

  group('ParentRegisterPage Tests', () {
    testWidgets('renders all registration form fields and submit button', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1080, 1920));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(createTestWidget(const ParentRegisterPage()));

      expect(find.text('Parent Registration'), findsOneWidget);
      expect(find.text('Full Name'), findsOneWidget);
      expect(find.text('Email Address'), findsOneWidget);
      expect(find.text('Mobile Number (+91)'), findsOneWidget);
      expect(find.text('Password'), findsOneWidget);
      expect(find.text('Confirm Password'), findsOneWidget);
      expect(find.text('Create Account'), findsOneWidget);
    });
  });

  group('ParentLoginPage Tests', () {
    testWidgets('renders login form and forgot password link', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1080, 1920));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(createTestWidget(const ParentLoginPage()));

      expect(find.text('Parent Login'), findsOneWidget);
      expect(find.text('Welcome Back'), findsOneWidget);
      expect(find.text('Email Address'), findsOneWidget);
      expect(find.text('Password'), findsOneWidget);
      expect(find.text('Forgot password?'), findsOneWidget);
      expect(find.text('Log In'), findsOneWidget);
    });
  });

  group('ParentForgotPasswordPage Tests', () {
    testWidgets('renders 2-step reset request form cleanly with 0 requests on mount', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1080, 1920));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(createTestWidget(const ParentForgotPasswordPage()));

      expect(find.text('Reset Password'), findsOneWidget);
      expect(find.text('Forgot Your Password?'), findsOneWidget);
      expect(find.text('Email Address'), findsOneWidget);
      expect(find.text('Send Reset Code'), findsOneWidget);
      expect(find.text('Back to Login'), findsOneWidget);
    });
  });

  group('VerifyEmailPage & VerifyPhonePage Tests', () {
    testWidgets('VerifyEmailPage renders target email and 6-char input', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1080, 1920));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(createTestWidget(const VerifyEmailPage(email: 'parent@example.com')));
      await tester.pump();

      expect(find.text('Verify Email'), findsNWidgets(2));
      expect(find.text('Check Your Email'), findsOneWidget);
      expect(find.text('6-Character Code'), findsOneWidget);
      expect(find.text('Skip for now and log in'), findsOneWidget);
    });

    testWidgets('VerifyPhonePage renders target phone and 6-digit OTP input', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1080, 1920));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(createTestWidget(const VerifyPhonePage(phone: '+919876543210')));
      await tester.pump();

      expect(find.text('Verify Phone'), findsOneWidget);
      expect(find.text('Enter 6-Digit OTP'), findsOneWidget);
      expect(find.text('6-Digit OTP'), findsOneWidget);
      expect(find.text('Confirm OTP'), findsOneWidget);
      expect(find.text('Skip for now and log in'), findsOneWidget);
    });
  });

  group('GoalsPage Tests', () {
    testWidgets('renders empty state when no goals set', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1080, 1920));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      mockParentRepo.mockGoals = [];

      await tester.pumpWidget(createTestWidget(const GoalsPage(childId: 'child_123')));
      await tester.pumpAndSettle();

      expect(find.text('Goals & Targets'), findsOneWidget);
      expect(find.text('No goals set yet'), findsOneWidget);
      expect(find.text('New Goal'), findsOneWidget);
    });

    testWidgets('renders populated goals with progress and status', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1080, 1920));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      mockParentRepo.mockGoals = [
        const Goal(
          goalId: 'goal_1',
          childId: 'child_123',
          goalType: 'target_score',
          targetValue: 85.0,
          currentValue: 72.0,
          status: 'active',
          deadline: '2026-11-30',
        ),
      ];

      await tester.pumpWidget(createTestWidget(const GoalsPage(childId: 'child_123')));
      // Controlled frame pumping: GoalsPage renders GlassProgress with a repeating sheen animation.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));

      expect(find.text('Target Score'), findsOneWidget);
      expect(find.text('Active'), findsOneWidget);
      expect(find.text('72.0 / 85.0 %'), findsOneWidget);
      expect(find.text('Due: 2026-11-30'), findsOneWidget);
    });
  });

  group('WeeklyReportPage Tests', () {
    testWidgets('renders weekly report metrics and concerns', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1080, 1920));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(createTestWidget(const WeeklyReportPage(childId: 'child_123')));
      await tester.pumpAndSettle();

      expect(find.text('Weekly Progress Report'), findsOneWidget);
      expect(find.text('Total Hours'), findsOneWidget);
      expect(find.text('28.5 hrs'), findsOneWidget);
      expect(find.text('Topics Done'), findsOneWidget);
      expect(find.text('12'), findsOneWidget);
      expect(find.text('7-day streak'), findsOneWidget);
      expect(find.text('Low study attendance'), findsOneWidget);
    });
  });

  group('ParentResultsPage Tests', () {
    testWidgets('renders empty state when no diagnostic results available', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1080, 1920));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      mockParentRepo.mockAnalytics = [];

      await tester.pumpWidget(createTestWidget(const ParentResultsPage(childId: 'child_123')));
      await tester.pumpAndSettle();

      expect(find.text('Test & Diagnostic Results'), findsOneWidget);
      expect(find.text('No diagnostic test results yet'), findsOneWidget);
    });

    testWidgets('renders diagnostic test cards when analytics available', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1080, 1920));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      mockParentRepo.mockAnalytics = [
        {
          'title': 'JEE Full Diagnostic Mock #1',
          'subject': 'Physics & Chemistry',
          'score': '82%',
          'created_at': '2026-11-01',
        }
      ];

      await tester.pumpWidget(createTestWidget(const ParentResultsPage(childId: 'child_123')));
      await tester.pumpAndSettle();

      expect(find.text('JEE Full Diagnostic Mock #1'), findsOneWidget);
      expect(find.text('Subject: Physics & Chemistry'), findsOneWidget);
      expect(find.text('Score: 82%'), findsOneWidget);
    });
  });

  group('ParentSettingsPage Tests', () {
    testWidgets('renders profile, notification toggles, and logout action', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1080, 1920));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(createTestWidget(const ParentSettingsPage()));
      await tester.pumpAndSettle();

      expect(find.text('Parent Settings'), findsOneWidget);
      expect(find.text('Notification Preferences'), findsOneWidget);
      expect(find.text('Missed Study Days Alert'), findsOneWidget);
      expect(find.text('Daily Summary'), findsOneWidget);
      expect(find.text('Test Completion'), findsOneWidget);
      expect(find.text('Schedule Milestones'), findsOneWidget);
      expect(find.text('Email Notifications'), findsOneWidget);
      expect(find.text('Push Notifications'), findsOneWidget);
      expect(find.text('Weekly Progress Report'), findsOneWidget);
      expect(find.text('Switch to Child Mode'), findsOneWidget);
      expect(find.text('Sign Out'), findsOneWidget);
    });
  });
}
