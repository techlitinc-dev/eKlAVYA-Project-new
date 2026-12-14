import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/design_system/design_system_catalog_page.dart';
import '../core/session/session_providers.dart';
import '../features/analytics/presentation/pages/ai_processing_status_page.dart';
import '../features/analytics/presentation/pages/child_results_page.dart';
import '../features/auth/presentation/pages/child_login_page.dart';
import '../features/child/presentation/pages/child_dashboard_page.dart';
import '../features/child/presentation/pages/child_profile_create_page.dart';
import '../features/child/presentation/pages/child_profile_view_page.dart';
import '../features/child/presentation/pages/child_submission_status_page.dart';
import '../features/child/presentation/pages/child_test_instructions_page.dart';
import '../features/child/presentation/pages/child_shell_page.dart';
import '../features/child/presentation/pages/child_test_runner_page.dart';
import '../features/child/presentation/pages/child_tests_hub_page.dart';
import '../features/custom_test/presentation/pages/ctg_step1_page.dart';
import '../features/custom_test/presentation/pages/ctg_step2_page.dart';
import '../features/custom_test/presentation/pages/custom_test_report_card_page.dart';
import '../features/custom_test/presentation/pages/custom_test_runner_page.dart';
import '../features/custom_test/presentation/pages/homework_join_page.dart';
import '../features/ai_hub/presentation/pages/ai_hub_page.dart';
import '../features/mentor/presentation/pages/hermes_mentor_page.dart';
import '../features/revision/presentation/pages/notebook_questions_page.dart';
import '../features/revision/presentation/pages/revision_hub_page.dart';
import '../features/tools/presentation/pages/exam_tools_page.dart';
import '../features/onboarding/presentation/pages/onboarding_exam_select_page.dart';
import '../features/onboarding/presentation/pages/onboarding_preferences_page.dart';
import '../features/parent/data/dto/exam_dtos.dart';
import '../features/pyq/presentation/pages/pyq_bank_page.dart';
import '../features/parent/presentation/pages/classroom_analytics_page.dart';
import '../features/parent/presentation/pages/goals_page.dart';
import '../features/parent/presentation/pages/homework_builder_page.dart';
import '../features/parent/presentation/pages/parent_dashboard_page.dart';
import '../features/parent/presentation/pages/parent_forgot_password_page.dart';
import '../features/parent/presentation/pages/parent_login_page.dart';
import '../features/parent/presentation/pages/parent_register_page.dart';
import '../features/parent/presentation/pages/parent_results_page.dart';
import '../features/parent/presentation/pages/parent_settings_page.dart';
import '../features/parent/presentation/pages/schedule_success_page.dart';
import '../features/parent/presentation/pages/schedule_test_page.dart';
import '../features/parent/presentation/pages/scheduled_tests_tracker_page.dart';
import '../features/parent/presentation/pages/verify_email_page.dart';
import '../features/parent/presentation/pages/verify_phone_page.dart';
import '../features/parent/presentation/pages/weekly_report_page.dart';
import '../features/parent/presentation/pages/welcome_page.dart';
import '../features/payment/presentation/pages/subscription_page.dart';
import '../features/schedule/data/dto/schedule_dtos.dart';
import '../features/schedule/presentation/pages/child_schedule_page.dart';
import '../features/schedule/presentation/pages/day_detail_page.dart';
import '../features/schedule/presentation/pages/parent_schedule_viewer_page.dart';
import '../features/schedule/presentation/pages/schedule_generate_page.dart';
import '../features/schedule/presentation/pages/schedule_history_page.dart';
import 'routes.dart';

/// Placeholder stub page for scaffold routes displaying only the route name.
/// No domain data, hardcoded profiles, or fake lists are rendered.
class PlaceholderPage extends StatelessWidget {
  const PlaceholderPage({
    super.key,
    required this.routeName,
    this.parameters,
  });

  final String routeName;
  final Map<String, String>? parameters;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(routeName),
      ),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              'Route: $routeName',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            if (parameters != null && parameters!.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                'Parameters: $parameters',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Pure child-route guard decision (Phase 18 / task.md 18.5).
///
/// - Unauthenticated access to any `/child/*` route → child login.
/// - Authenticated child visiting the login page → child dashboard.
/// Returns null when no redirect applies.
String? resolveChildRedirect({
  required String location,
  required bool childAuthenticated,
}) {
  final isChildLogin = location == AppRoutes.childLogin;
  final isChildRoute = location.startsWith('/child/');
  if (!childAuthenticated && isChildRoute) return AppRoutes.childLogin;
  if (childAuthenticated && isChildLogin) return AppRoutes.childDashboard;
  return null;
}

/// Provider for the root GoRouter.
final appRouterProvider = Provider<GoRouter>((ref) {
  final sessionManager = ref.watch(sessionManagerProvider);

  return GoRouter(
    initialLocation: AppRoutes.parentWelcome,
    redirect: (context, state) {
      final session = sessionManager.currentSession;
      final isAuthenticated = session != null && !session.isExpired();
      // GAP-033: role-aware sessions. A parent route requires a PARENT
      // session (a child session must not enter /parent/*); a child route
      // requires a STUDENT session (existing resolveChildRedirect below).
      final isParentSession = isAuthenticated && !session.isStudent;
      final loc = state.matchedLocation;

      final isAuthRoute = loc == AppRoutes.parentWelcome ||
          loc == AppRoutes.parentLogin ||
          loc == AppRoutes.parentRegister ||
          loc == AppRoutes.parentVerifyEmail ||
          loc == AppRoutes.parentVerifyPhone ||
          loc == AppRoutes.parentForgotPassword;

      final isParentProtectedRoute = loc.startsWith('/parent/') && !isAuthRoute;

      // If authenticated parent attempts to visit welcome or login, route to dashboard
      if (isParentSession && (loc == AppRoutes.parentWelcome || loc == AppRoutes.parentLogin)) {
        return AppRoutes.parentDashboard;
      }

      // If an unauthenticated (or wrong-role) user attempts to visit a
      // protected parent route, route to the parent login.
      if (!isParentSession && isParentProtectedRoute) {
        return AppRoutes.parentLogin;
      }

      // GAP-033: shared schedule day routes are viewable by either role but
      // require SOME authenticated session — never render anonymously.
      final isSharedScheduleRoute = loc.startsWith('/schedule/');
      if (!isAuthenticated && isSharedScheduleRoute) {
        return AppRoutes.parentLogin;
      }

      // Phase 18 child guards (role-isolated: only a valid STUDENT session
      // counts, so an active parent session cannot enter /child/*).
      final childRedirect = resolveChildRedirect(
        location: loc,
        childAuthenticated: session != null &&
            session.isStudent &&
            !session.isExpired(),
      );
      if (childRedirect != null) return childRedirect;

      return null;
    },
    routes: [
      // Welcome / Hero
      GoRoute(
        name: AppRoutes.nameParentWelcome,
        path: AppRoutes.parentWelcome,
        builder: (context, state) => const WelcomePage(),
      ),

      // Parent Auth & Registration
      GoRoute(
        name: AppRoutes.nameParentRegister,
        path: AppRoutes.parentRegister,
        builder: (context, state) => const ParentRegisterPage(),
      ),
      GoRoute(
        name: AppRoutes.nameParentVerifyEmail,
        path: AppRoutes.parentVerifyEmail,
        builder: (context, state) {
          final email = state.uri.queryParameters['email'] ?? '';
          return VerifyEmailPage(email: email);
        },
      ),
      GoRoute(
        name: AppRoutes.nameParentVerifyPhone,
        path: AppRoutes.parentVerifyPhone,
        builder: (context, state) {
          final phone = state.uri.queryParameters['phone'] ?? '';
          return VerifyPhonePage(phone: phone);
        },
      ),
      GoRoute(
        name: AppRoutes.nameParentLogin,
        path: AppRoutes.parentLogin,
        builder: (context, state) => const ParentLoginPage(),
      ),
      GoRoute(
        name: AppRoutes.nameParentForgotPassword,
        path: AppRoutes.parentForgotPassword,
        builder: (context, state) => const ParentForgotPasswordPage(),
      ),

      // Child Login (Phase 07)
      GoRoute(
        name: AppRoutes.nameChildLogin,
        path: AppRoutes.childLogin,
        builder: (context, state) => const ChildLoginPage(),
      ),

      // Parent Dashboard & Features
      GoRoute(
        name: AppRoutes.nameParentDashboard,
        path: AppRoutes.parentDashboard,
        builder: (context, state) => const ParentDashboardPage(),
      ),
      GoRoute(
        name: AppRoutes.nameParentReports,
        path: AppRoutes.parentReports,
        builder: (context, state) {
          final childId = state.uri.queryParameters['child_id'] ?? '';
          return WeeklyReportPage(childId: childId);
        },
      ),
      GoRoute(
        name: AppRoutes.nameParentGoals,
        path: AppRoutes.parentGoals,
        builder: (context, state) {
          final childId = state.uri.queryParameters['child_id'] ?? '';
          return GoalsPage(childId: childId);
        },
      ),
      GoRoute(
        name: AppRoutes.nameParentSettings,
        path: AppRoutes.parentSettings,
        builder: (context, state) => const ParentSettingsPage(),
      ),
      GoRoute(
        name: AppRoutes.nameParentResults,
        path: AppRoutes.parentResults,
        builder: (context, state) {
          final childId = state.uri.queryParameters['child_id'] ?? '';
          final analyticsId = state.uri.queryParameters['analyticsId'];
          return ParentResultsPage(
            childId: childId,
            analyticsId: analyticsId,
          );
        },
      ),
      GoRoute(
        name: AppRoutes.nameParentResultsDetail,
        path: AppRoutes.parentResultsDetail,
        builder: (context, state) {
          final analyticsId = state.pathParameters['analyticsId'] ?? '';
          return ParentResultsPage(
            childId: '',
            analyticsId: analyticsId,
          );
        },
      ),

      // Auth aliases for Phase 02 compatibility
      GoRoute(
        path: AppRoutes.loginParent,
        builder: (context, state) => const ParentLoginPage(),
      ),
      GoRoute(
        path: AppRoutes.registerParent,
        builder: (context, state) => const ParentRegisterPage(),
      ),

      // Child profile management routes (Phase 06)
      GoRoute(
        name: AppRoutes.nameChildProfileCreate,
        path: AppRoutes.parentChildProfileCreate,
        builder: (context, state) => const ChildProfileCreatePage(),
      ),
      GoRoute(
        name: AppRoutes.nameChildProfileView,
        path: AppRoutes.parentChildProfile,
        builder: (context, state) => const ChildProfileViewPage(),
      ),

      // Parent Onboarding Wizard (Phase 09)
      GoRoute(
        name: AppRoutes.nameOnboardingPreferences,
        path: AppRoutes.onboardingPreferences,
        builder: (context, state) => const OnboardingPreferencesPage(),
      ),
      GoRoute(
        name: AppRoutes.nameOnboardingExamSelect,
        path: AppRoutes.onboardingExamSelect,
        builder: (context, state) {
          final childId = state.uri.queryParameters['child_id'] ?? '';
          return OnboardingExamSelectPage(childId: childId);
        },
      ),

      // Parent Monitoring & Subscription (Phase 17)
      GoRoute(
        name: AppRoutes.nameParentSubscription,
        path: AppRoutes.parentSubscription,
        builder: (context, state) => const SubscriptionPage(),
      ),
      GoRoute(
        name: AppRoutes.nameParentHomeworkBuilder,
        path: AppRoutes.parentHomeworkBuilder,
        builder: (context, state) => const HomeworkBuilderPage(),
      ),
      GoRoute(
        name: AppRoutes.nameParentClassroomAnalytics,
        path: AppRoutes.parentClassroomAnalytics,
        builder: (context, state) => ClassroomAnalyticsPage(
          initialCode: state.uri.queryParameters['code'],
        ),
      ),
      // Test Scheduling & Tracker routes (Phase 08)
      GoRoute(
        name: AppRoutes.nameParentScheduleTest,
        path: AppRoutes.parentScheduleTest,
        builder: (context, state) {
          final childId = state.uri.queryParameters['child_id'];
          return ScheduleTestPage(childId: childId);
        },
      ),
      GoRoute(
        name: AppRoutes.nameParentScheduleSuccess,
        path: AppRoutes.parentScheduleSuccess,
        builder: (context, state) {
          final response = state.extra as ExamSelectionResponse?;
          if (response == null) {
            return const ScheduleTestPage();
          }
          return ScheduleSuccessPage(response: response);
        },
      ),
      GoRoute(
        name: AppRoutes.nameParentScheduledTracker,
        path: AppRoutes.parentScheduledTracker,
        builder: (context, state) {
          final childId = state.uri.queryParameters['child_id'];
          return ScheduledTestsTrackerPage(childId: childId);
        },
      ),

      // Student Shell (Phase 18): persistent 5-tab bottom navigation.
      // Fullscreen exam runners stay outside to preserve exam focus.
      ShellRoute(
        builder: (context, state, child) => ChildShellPage(child: child),
        routes: [
        // Child routes (Phase 07)
        GoRoute(
          name: AppRoutes.nameChildDashboard,
          path: AppRoutes.childDashboard,
          builder: (context, state) => const ChildDashboardPage(),
        ),
        GoRoute(
          name: AppRoutes.nameChildTestInstructions,
          path: AppRoutes.childTestInstructions,
          builder: (context, state) {
            final testId = state.pathParameters['testId'] ?? '';
            final examType = state.uri.queryParameters['exam_type'];
            final examDate = state.uri.queryParameters['exam_date'];
            return ChildTestInstructionsPage(
              testId: testId,
              examType: examType,
              examDate: examDate,
            );
          },
        ),
        GoRoute(
          name: AppRoutes.nameChildSubmissionStatus,
          path: AppRoutes.childSubmissionStatus,
          builder: (context, state) {
            final testId = state.pathParameters['testId'] ?? '';
            return ChildSubmissionStatusPage(testId: testId);
          },
        ),
        GoRoute(
          path: AppRoutes.childTestList,
          builder: (context, state) => const ChildTestsHubPage(),
        ),
        GoRoute(
          path: AppRoutes.childTestTaking,
          builder: (context, state) {
            final testId = state.pathParameters['testId'] ?? '';
            final examType = state.uri.queryParameters['exam_type'];
            final examDate = state.uri.queryParameters['exam_date'];
            return ChildTestInstructionsPage(
              testId: testId,
              examType: examType,
              examDate: examDate,
            );
          },
        ),
        GoRoute(
          name: AppRoutes.nameChildAiProcessing,
          path: AppRoutes.childAiProcessing,
          builder: (context, state) {
            final testId = state.pathParameters['testId'] ?? '';
            return AiProcessingStatusPage(testId: testId);
          },
        ),
        GoRoute(
          path: AppRoutes.childResultsList,
          builder: (context, state) {
            final analyticsId = state.uri.queryParameters['analyticsId'];
            return ChildResultsPage(analyticsId: analyticsId);
          },
        ),
        GoRoute(
          name: AppRoutes.nameChildResults,
          path: AppRoutes.childResults,
          builder: (context, state) {
            final testId = state.pathParameters['testId'] ?? '';
            return ChildSubmissionStatusPage(testId: testId);
          },
        ),
        GoRoute(
          name: AppRoutes.nameChildResultsDetail,
          path: AppRoutes.childResultsDetail,
          builder: (context, state) {
            final analyticsId = state.pathParameters['analyticsId'] ?? '';
            return ChildResultsPage(analyticsId: analyticsId);
          },
        ),
        GoRoute(
          name: AppRoutes.nameChildSchedule,
          path: AppRoutes.childSchedule,
          builder: (context, state) {
            final scheduleId = state.uri.queryParameters['scheduleId'];
            return ChildSchedulePage(scheduleId: scheduleId);
          },
        ),

        // Hermes Mentor (Phase 11)
        GoRoute(
          name: AppRoutes.nameChildMentor,
          path: AppRoutes.childMentor,
          builder: (context, state) => const HermesMentorPage(),
        ),

        // Chapter-wise PYQ Bank (Phase 12)
        GoRoute(
          name: AppRoutes.nameChildPyq,
          path: AppRoutes.childPyq,
          builder: (context, state) => const PyqBankPage(),
        ),

        // Custom Test Generator & NTA CBT (Phase 13)
        GoRoute(
          name: AppRoutes.nameChildCtgStep1,
          path: AppRoutes.childCtgStep1,
          builder: (context, state) => const CtgStep1Page(),
        ),
        GoRoute(
          name: AppRoutes.nameChildCtgStep2,
          path: AppRoutes.childCtgStep2,
          builder: (context, state) => const CtgStep2Page(),
        ),
        GoRoute(
          name: AppRoutes.nameChildCustomReport,
          path: AppRoutes.childCustomReport,
          builder: (context, state) => CustomTestReportCardPage(
            testId: state.uri.queryParameters['testId'] ?? '',
          ),
        ),
        GoRoute(
          name: AppRoutes.nameChildHomeworkJoin,
          path: AppRoutes.childHomeworkJoin,
          builder: (context, state) => const HomeworkJoinPage(),
        ),

        // AI Hub: Snap & Solve + SSE Doubt Solver (Phase 14)
        GoRoute(
          name: AppRoutes.nameChildAiHub,
          path: AppRoutes.childAiHub,
          builder: (context, state) => const AiHubPage(),
        ),

        // Revision Hub: Flashcards, Notebooks, Error Notebook (Phase 15)
        GoRoute(
          name: AppRoutes.nameChildRevision,
          path: AppRoutes.childRevision,
          builder: (context, state) => const RevisionHubPage(),
        ),
        GoRoute(
          name: AppRoutes.nameChildRevisionNotebook,
          path: AppRoutes.childRevisionNotebook,
          builder: (context, state) => NotebookQuestionsPage(
            notebookId: state.uri.queryParameters['notebookId'] ?? '',
            title: state.uri.queryParameters['title'] ?? '',
          ),
        ),

        // Exam Utilities: OMR Grader, Rank Predictor, Cutoffs (Phase 16)
        GoRoute(
          name: AppRoutes.nameChildTools,
          path: AppRoutes.childTools,
          builder: (context, state) => const ExamToolsPage(),
        ),
        ],
      ),

      // Fullscreen exam runners (outside the shell)
      GoRoute(
        name: AppRoutes.nameChildTestRunner,
        path: AppRoutes.childTestRunner,
        builder: (context, state) {
          final testId = state.pathParameters['testId'] ?? '';
          return ChildTestRunnerPage(testId: testId);
        },
      ),
      GoRoute(
        name: AppRoutes.nameChildCustomRunner,
        path: AppRoutes.childCustomRunner,
        builder: (context, state) => CustomTestRunnerPage(
          testId: state.uri.queryParameters['testId'],
        ),
      ),
      GoRoute(
        name: AppRoutes.nameScheduleGenerate,
        path: AppRoutes.scheduleGenerate,
        builder: (context, state) {
          final childId = state.pathParameters['childId'] ?? '';
          final analyticsId = state.uri.queryParameters['analyticsId'];
          return ScheduleGeneratePage(
            childId: childId,
            initialAnalyticsId: analyticsId,
          );
        },
      ),
      GoRoute(
        name: AppRoutes.nameParentSchedule,
        path: AppRoutes.parentSchedule,
        builder: (context, state) {
          final childId = state.pathParameters['childId'] ?? '';
          return ParentScheduleViewerPage(childId: childId);
        },
      ),
      GoRoute(
        name: AppRoutes.nameDayDetail,
        path: AppRoutes.dayDetail,
        builder: (context, state) {
          final scheduleId = state.pathParameters['scheduleId'] ?? '';
          final dayNumber = int.tryParse(state.pathParameters['dayNumber'] ?? '') ?? 1;
          final extra = state.extra as Map<String, dynamic>?;
          // GAP-033: navigation normally passes the full objects. When extra
          // is absent (deep link / refresh) the page fetches the schedule by
          // ID — empty fabricated objects are never shown.
          return DayDetailPage(
            scheduleId: scheduleId,
            dayNumber: dayNumber,
            day: extra?['day'] as ScheduleDay?,
            schedule: extra?['schedule'] as Schedule?,
            isParent: extra?['isParent'] as bool? ?? false,
          );
        },
      ),
      GoRoute(
        name: AppRoutes.nameScheduleHistory,
        path: AppRoutes.scheduleHistory,
        builder: (context, state) {
          final childId = state.pathParameters['childId'] ?? '';
          return ScheduleHistoryPage(childId: childId);
        },
      ),

      // Debug-only design system catalog route
      if (kDebugMode)
        GoRoute(
          path: AppRoutes.designSystem,
          builder: (context, state) => const DesignSystemCatalogPage(),
        ),
    ],
  );
});
