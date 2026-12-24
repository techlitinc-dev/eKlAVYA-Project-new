import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/design_system/components/app_shell.dart';
import '../core/design_system/components/glass_card.dart';
import '../core/design_system/design_system_catalog_page.dart';
import '../core/design_system/tokens/colors.dart';
import '../core/design_system/tokens/spacing.dart';
import '../core/design_system/tokens/typography.dart';
import '../core/session/session.dart';
import '../core/session/session_events.dart';
import '../core/session/session_manager.dart';
import '../core/session/session_providers.dart';
import '../core/session/session_scope.dart';
import '../features/analytics/presentation/pages/ai_processing_status_page.dart';
import '../features/analytics/presentation/pages/child_results_page.dart';
import '../features/auth/presentation/pages/child_login_page.dart';
import '../features/child/presentation/pages/child_create_page.dart';
import '../features/child/presentation/pages/child_profile_create_page.dart';
import '../features/dashboard/presentation/pages/child_dashboard_page.dart'
    as dashboard_feature;
import '../features/child/presentation/pages/child_profile_page.dart';
import '../features/child/presentation/pages/child_profile_view_page.dart';
import '../features/child/presentation/pages/children_list_page.dart';
import '../features/child/presentation/pages/link_child_page.dart';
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

/// Pure child-route guard decision preserved for Phase 18 unit tests.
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

bool _isSafeDeepLinkForRole(String rawTarget, Role role) {
  final parsed = Uri.tryParse(rawTarget);
  if (parsed == null || parsed.hasScheme || parsed.host.isNotEmpty) {
    return false;
  }
  final path = parsed.path;
  if (!path.startsWith('/')) {
    return false;
  }
  final requiredRole = AppRoutes.routeRoleForPath(path);
  return switch (role) {
    Role.parent =>
      requiredRole == RouteRole.parent ||
          requiredRole == RouteRole.anyAuthenticated,
    Role.child =>
      requiredRole == RouteRole.student ||
          requiredRole == RouteRole.anyAuthenticated,
  };
}

/// Resolves whether `/schedule/day/*` renders in read-only parent viewer mode
/// (`true`) or child completion mode (`false`) (`GAP-033`).
bool resolveDayDetailIsParent({
  bool? explicitIsParent,
  required Session? session,
  required Role? activeRole,
}) {
  if (explicitIsParent != null) return explicitIsParent;
  return activeRole == Role.parent && session != null && !session.isStudent;
}

/// Pure, matrix-testable strict role-guard decision (Task 3.4 / GAP-033).
///
/// Enforces:
/// - Parent routes require `activeRole == Role.parent` AND a valid non-expired
///   parent session (`!session.isStudent`).
/// - Student routes require `activeRole == Role.child` AND a valid non-expired
///   student session (`session.isStudent`).
/// - Cross-role navigation is strictly blocked and redirected to the target
///   role's login screen with a notice query parameter.
/// - Unauthenticated protected navigation preserves `from` for post-login return.
/// - Public login/welcome routes redirect already-authenticated users to their
///   role dashboard (or validated `from` deep link).
String? resolveAppRedirect({
  required Uri uri,
  required Session? session,
  required Role? activeRole,
  Role? lastExpiredRole,
  int? nowEpochMs,
}) {
  final path = uri.path.isEmpty ? '/' : uri.path;
  final targetLocation = uri.toString();

  final hasValidParent = session != null &&
      activeRole == Role.parent &&
      !session.isStudent &&
      !session.isExpired(nowEpochMs);
  final hasValidStudent = session != null &&
      activeRole == Role.child &&
      session.isStudent &&
      !session.isExpired(nowEpochMs);
  final hasAnyValidSession = hasValidParent || hasValidStudent;

  final requiredRole = AppRoutes.routeRoleForPath(path);

  switch (requiredRole) {
    case RouteRole.parent:
      if (hasValidParent) return null;
      if (hasValidStudent) {
        return Uri(
          path: AppRoutes.parentLogin,
          queryParameters: const {'notice': 'parent_role_required'},
        ).toString();
      }
      return Uri(
        path: AppRoutes.parentLogin,
        queryParameters: {'from': targetLocation},
      ).toString();

    case RouteRole.student:
      if (hasValidStudent) return null;
      if (hasValidParent) {
        return Uri(
          path: AppRoutes.childLogin,
          queryParameters: const {'notice': 'student_role_required'},
        ).toString();
      }
      return Uri(
        path: AppRoutes.childLogin,
        queryParameters: {'from': targetLocation},
      ).toString();

    case RouteRole.anyAuthenticated:
      if (hasAnyValidSession) return null;
      final loginPath = lastExpiredRole == Role.child
          ? AppRoutes.childLogin
          : AppRoutes.parentLogin;
      return Uri(
        path: loginPath,
        queryParameters: {'from': targetLocation},
      ).toString();

    case RouteRole.public:
      if (path == AppRoutes.parentWelcome || path == '/') {
        if (hasValidParent) return AppRoutes.parentDashboard;
        if (hasValidStudent) return AppRoutes.childDashboard;
        return null;
      }
      if (path == AppRoutes.parentLogin || path == AppRoutes.loginParent) {
        if (hasValidParent) {
          final from = uri.queryParameters['from'];
          if (from != null && _isSafeDeepLinkForRole(from, Role.parent)) {
            return from;
          }
          return AppRoutes.parentDashboard;
        }
        return null;
      }
      if (path == AppRoutes.childLogin) {
        if (hasValidStudent) {
          final from = uri.queryParameters['from'];
          if (from != null && _isSafeDeepLinkForRole(from, Role.child)) {
            return from;
          }
          return AppRoutes.childDashboard;
        }
        return null;
      }
      return null;
  }
}

/// Bridges [SessionManager.activeSession] and [SessionEventBus] into GoRouter's
/// `refreshListenable` so login, logout, role switch, and token expiration
/// immediately re-evaluate route guards.
class _RouterSessionRefreshNotifier extends ChangeNotifier {
  _RouterSessionRefreshNotifier(SessionManager sessionManager) {
    _sessionSub = sessionManager.activeSession.listen((session) {
      if (session != null) {
        lastExpiredRole = null;
      }
      notifyListeners();
    });
    _eventSub = SessionEventBus.events.listen((event) {
      if (event is SessionExpired ||
          event is LoggedOut ||
          event is SessionStorageError) {
        lastExpiredRole = event.role;
        notifyListeners();
      }
    });
  }

  Role? lastExpiredRole;
  late final StreamSubscription<Session?> _sessionSub;
  late final StreamSubscription<SessionEvent> _eventSub;

  @override
  void dispose() {
    _sessionSub.cancel();
    _eventSub.cancel();
    super.dispose();
  }
}

/// Pure tab-resolution helper mapping a parent location to [EklavyaAppShell] tab index.
int resolveParentTabIndex(String location) {
  if (location == AppRoutes.parentDashboard) return 0;
  if (location == AppRoutes.parentReports ||
      location.startsWith(AppRoutes.parentResults) ||
      location == AppRoutes.parentClassroomAnalytics) {
    return 1;
  }
  if (location == AppRoutes.parentScheduledTracker ||
      location == AppRoutes.parentScheduleTest ||
      location == AppRoutes.parentScheduleSuccess ||
      location.startsWith('/parent/schedule/')) {
    return 2;
  }
  return 3;
}

/// Parent portal shell built with Phase 02 [EklavyaAppShell].
class ParentShellPage extends StatelessWidget {
  const ParentShellPage({super.key, required this.child});

  final Widget child;

  static const List<({String path, String label, IconData icon})>
      _moreDestinations = [
    (path: AppRoutes.parentGoals, label: 'Learning Goals', icon: Icons.flag_rounded),
    (
      path: AppRoutes.parentAssignments,
      label: 'Assignments',
      icon: Icons.assignment_rounded,
    ),
    (
      path: AppRoutes.parentBilling,
      label: 'Billing & Plan',
      icon: Icons.workspace_premium_rounded,
    ),
    (
      path: AppRoutes.parentChildren,
      label: 'Child Profiles',
      icon: Icons.family_restroom_rounded,
    ),
    (path: AppRoutes.parentSettings, label: 'Settings', icon: Icons.settings_rounded),
  ];

  @override
  Widget build(BuildContext context) {
    final location = GoRouterState.of(context).uri.path;
    final currentIndex = resolveParentTabIndex(location);

    return EklavyaAppShell(
      role: EklavyaShellRole.parent,
      currentIndex: currentIndex,
      onSelectTab: (index) {
        switch (index) {
          case 0:
            context.go(AppRoutes.parentDashboard);
          case 1:
            context.go(AppRoutes.parentReports);
          case 2:
            context.go(AppRoutes.parentScheduledTracker);
          default:
            _showMoreSheet(context);
        }
      },
      child: child,
    );
  }

  void _showMoreSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => GlassCard(
        margin: const EdgeInsets.all(EklavyaSpacing.space3),
        padding: const EdgeInsets.all(EklavyaSpacing.space4),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Parent Menu',
                style: EklavyaTypography.h2.copyWith(
                  color: EklavyaColors.textPrimary,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: EklavyaSpacing.space2),
              for (final dest in _moreDestinations)
                ListTile(
                  leading: Icon(dest.icon, color: EklavyaColors.primaryStrong),
                  title: Text(dest.label),
                  onTap: () {
                    Navigator.of(ctx).pop();
                    context.go(dest.path);
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Provider for the root GoRouter.
final appRouterProvider = Provider<GoRouter>((ref) {
  final sessionManager = ref.watch(sessionManagerProvider);
  // Keep stream subscription active so UI/router share session updates reactively.
  ref.watch(sessionChangesProvider);
  final refreshNotifier = _RouterSessionRefreshNotifier(sessionManager);
  ref.onDispose(refreshNotifier.dispose);

  return GoRouter(
    initialLocation: AppRoutes.parentWelcome,
    refreshListenable: refreshNotifier,
    redirect: (context, state) {
      return resolveAppRedirect(
        uri: state.uri,
        session: sessionManager.currentSession,
        activeRole: sessionManager.currentScope,
        lastExpiredRole: refreshNotifier.lastExpiredRole,
      );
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
          final phone = state.uri.queryParameters['phone'] ?? '';
          return VerifyEmailPage(email: email, phone: phone);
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

      // Auth aliases for Phase 02 compatibility
      GoRoute(
        path: AppRoutes.loginParent,
        builder: (context, state) => const ParentLoginPage(),
      ),
      GoRoute(
        path: AppRoutes.registerParent,
        builder: (context, state) => const ParentRegisterPage(),
      ),

      // Child Login (Phase 07)
      GoRoute(
        name: AppRoutes.nameChildLogin,
        path: AppRoutes.childLogin,
        builder: (context, state) => const ChildLoginPage(),
      ),
      GoRoute(
        path: AppRoutes.childForgotPassword,
        builder: (context, state) =>
            const ParentForgotPasswordPage(isStudent: true),
      ),

      // Parent Onboarding Wizard (outside bottom-nav shell)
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

      // Parent Shell (Phase 02 EklavyaAppShell): persistent 4-tab bottom navigation
      ShellRoute(
        builder: (context, state, child) => ParentShellPage(child: child),
        routes: [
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
          GoRoute(
            name: AppRoutes.nameChildProfileCreate,
            path: AppRoutes.parentChildProfileCreate,
            builder: (context, state) => const ChildProfileCreatePage(),
          ),
          GoRoute(
            name: AppRoutes.nameParentChildrenCreate,
            path: AppRoutes.parentChildrenCreate,
            builder: (context, state) => const ChildCreatePage(),
          ),
          GoRoute(
            name: AppRoutes.nameParentChildrenLink,
            path: AppRoutes.parentChildrenLink,
            builder: (context, state) => const LinkChildPage(),
          ),
          GoRoute(
            name: AppRoutes.nameChildProfileView,
            path: AppRoutes.parentChildProfile,
            builder: (context, state) => const ChildProfileViewPage(),
          ),
          GoRoute(
            name: AppRoutes.nameParentChildren,
            path: AppRoutes.parentChildren,
            builder: (context, state) => const ChildrenListPage(),
          ),
          GoRoute(
            name: AppRoutes.nameParentChildDetail,
            path: AppRoutes.parentChildDetail,
            builder: (context, state) => ChildProfilePage(
              childId: state.pathParameters['childId'] ?? '',
            ),
          ),
          GoRoute(
            name: AppRoutes.nameParentSubscription,
            path: AppRoutes.parentSubscription,
            builder: (context, state) => const SubscriptionPage(),
          ),
          GoRoute(
            name: AppRoutes.nameParentBilling,
            path: AppRoutes.parentBilling,
            builder: (context, state) => const SubscriptionPage(),
          ),
          GoRoute(
            name: AppRoutes.nameParentHomeworkBuilder,
            path: AppRoutes.parentHomeworkBuilder,
            builder: (context, state) => const HomeworkBuilderPage(),
          ),
          GoRoute(
            name: AppRoutes.nameParentAssignments,
            path: AppRoutes.parentAssignments,
            builder: (context, state) => const HomeworkBuilderPage(),
          ),
          GoRoute(
            name: AppRoutes.nameParentClassroomAnalytics,
            path: AppRoutes.parentClassroomAnalytics,
            builder: (context, state) => ClassroomAnalyticsPage(
              initialCode: state.uri.queryParameters['code'],
            ),
          ),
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
            name: AppRoutes.nameScheduleHistory,
            path: AppRoutes.scheduleHistory,
            builder: (context, state) {
              final childId = state.pathParameters['childId'] ?? '';
              return ScheduleHistoryPage(childId: childId);
            },
          ),
        ],
      ),

      // Student Shell (Phase 18): persistent 5-tab bottom navigation.
      // Fullscreen exam runners stay outside to preserve exam focus.
      ShellRoute(
        builder: (context, state, child) => ChildShellPage(child: child),
        routes: [
          GoRoute(
            name: AppRoutes.nameChildDashboard,
            path: AppRoutes.childDashboard,
            builder: (context, state) =>
                const dashboard_feature.ChildDashboardPage(),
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
          GoRoute(
            name: AppRoutes.nameChildMentor,
            path: AppRoutes.childMentor,
            builder: (context, state) => const HermesMentorPage(),
          ),
          GoRoute(
            name: AppRoutes.nameChildPyq,
            path: AppRoutes.childPyq,
            builder: (context, state) => const PyqBankPage(),
          ),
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
          GoRoute(
            name: AppRoutes.nameChildAiHub,
            path: AppRoutes.childAiHub,
            builder: (context, state) => const AiHubPage(),
          ),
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
          GoRoute(
            name: AppRoutes.nameChildTools,
            path: AppRoutes.childTools,
            builder: (context, state) => const ExamToolsPage(),
          ),
          GoRoute(
            name: AppRoutes.nameChildSettings,
            path: AppRoutes.childSettings,
            builder: (context, state) =>
                const ParentSettingsPage(role: Role.child),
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
        path: AppRoutes.childCustomRunnerWithId,
        builder: (context, state) => CustomTestRunnerPage(
          testId: state.pathParameters['testId'],
        ),
      ),

      // Shared schedule day detail (GAP-033: authenticated either role)
      GoRoute(
        name: AppRoutes.nameDayDetail,
        path: AppRoutes.dayDetail,
        builder: (context, state) {
          final scheduleId = state.pathParameters['scheduleId'] ?? '';
          final dayNumber =
              int.tryParse(state.pathParameters['dayNumber'] ?? '') ?? 1;
          final extra = state.extra as Map<String, dynamic>?;
          return DayDetailPage(
            scheduleId: scheduleId,
            dayNumber: dayNumber,
            day: extra?['day'] as ScheduleDay?,
            schedule: extra?['schedule'] as Schedule?,
            isParent: resolveDayDetailIsParent(
              explicitIsParent: extra?['isParent'] as bool?,
              session: sessionManager.currentSession,
              activeRole: sessionManager.currentScope,
            ),
          );
        },
      ),
      GoRoute(
        path: AppRoutes.dayDetailShort,
        builder: (context, state) {
          final dayNumber =
              int.tryParse(state.pathParameters['dayNumber'] ?? '') ?? 1;
          final scheduleId = state.uri.queryParameters['scheduleId'] ?? '';
          final extra = state.extra as Map<String, dynamic>?;
          return DayDetailPage(
            scheduleId: scheduleId,
            dayNumber: dayNumber,
            day: extra?['day'] as ScheduleDay?,
            schedule: extra?['schedule'] as Schedule?,
            isParent: resolveDayDetailIsParent(
              explicitIsParent: extra?['isParent'] as bool?,
              session: sessionManager.currentSession,
              activeRole: sessionManager.currentScope,
            ),
          );
        },
      ),

      // Debug-only design system catalog routes
      if (kDebugMode) ...[
        GoRoute(
          path: AppRoutes.devDesignSystem,
          builder: (context, state) => const DesignSystemCatalogPage(),
        ),
        GoRoute(
          path: AppRoutes.designSystem,
          builder: (context, state) => const DesignSystemCatalogPage(),
        ),
      ],
    ],
  );
});
