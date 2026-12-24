/// Access-control role metadata for router paths (Phase 03 Task 3.4).
enum RouteRole {
  /// Accessible without an authenticated session.
  public,

  /// Strictly requires an active, non-expired parent session.
  parent,

  /// Strictly requires an active, non-expired student/child session.
  student,

  /// Requires an active, non-expired session of either role (e.g. shared schedule day view).
  anyAuthenticated,
}

/// Route constant definitions matching Phase 02, Phase 03, & Phase 05 navigation contracts.
abstract final class AppRoutes {
  // Logical route names
  static const String nameParentWelcome = 'parent_welcome';
  static const String nameParentRegister = 'parent_register';
  static const String nameParentVerifyEmail = 'parent_verify_email';
  static const String nameParentVerifyPhone = 'parent_verify_phone';
  static const String nameParentLogin = 'parent_login';
  static const String nameParentForgotPassword = 'parent_forgot_password';
  static const String nameParentDashboard = 'parent_dashboard';
  static const String nameParentReports = 'parent_reports';
  static const String nameParentGoals = 'parent_goals';
  static const String nameParentSettings = 'parent_settings';
  static const String nameParentResults = 'parent_results';
  static const String nameParentAssignments = 'parent_assignments';
  static const String nameParentBilling = 'parent_billing';
  static const String nameChildLogin = 'child_login';
  static const String nameChildDashboard = 'child_dashboard';
  static const String nameChildTestInstructions = 'child_test_instructions';
  static const String nameChildTestRunner = 'child_test_runner';
  static const String nameChildSubmissionStatus = 'child_submission_status';
  static const String nameChildResults = 'child_results';
  static const String nameChildSchedule = 'child_schedule';
  static const String nameChildMentor = 'child_mentor';
  static const String nameChildPyq = 'child_pyq';
  static const String nameChildCtgStep1 = 'child_ctg_step1';
  static const String nameChildCtgStep2 = 'child_ctg_step2';
  static const String nameChildCustomRunner = 'child_custom_runner';
  static const String nameChildCustomReport = 'child_custom_report';
  static const String nameChildHomeworkJoin = 'child_homework_join';
  static const String nameChildAiHub = 'child_ai_hub';
  static const String nameChildRevision = 'child_revision';
  static const String nameChildRevisionNotebook = 'child_revision_notebook';
  static const String nameChildTools = 'child_tools';
  static const String nameChildSettings = 'child_settings';
  static const String nameChildProfileCreate = 'child_profile_create';
  static const String nameChildProfileView = 'child_profile_view';
  static const String nameChildProfileEdit = 'child_profile_edit';
  static const String nameParentScheduleTest = 'parent_schedule_test';
  static const String nameParentScheduleSuccess = 'parent_schedule_success';
  static const String nameParentScheduledTracker = 'parent_scheduled_tracker';
  static const String nameParentResultsDetail = 'parent_results_detail';
  static const String nameChildAiProcessing = 'child_ai_processing';
  static const String nameChildResultsDetail = 'child_results_detail';
  static const String nameScheduleGenerate = 'schedule_generate';
  static const String nameParentSchedule = 'parent_schedule';
  static const String nameParentSubscription = 'parent_subscription';
  static const String nameParentHomeworkBuilder = 'parent_homework_builder';
  static const String nameParentClassroomAnalytics = 'parent_classroom_analytics';
  static const String nameDayDetail = 'day_detail';
  static const String nameScheduleHistory = 'schedule_history';
  static const String nameOnboardingPreferences = 'onboarding_preferences';
  static const String nameOnboardingExamSelect = 'onboarding_exam_select';
  static const String nameParentChildren = 'parent_children';
  static const String nameParentChildrenCreate = 'parent_children_create';
  static const String nameParentChildrenLink = 'parent_children_link';
  static const String nameParentChildDetail = 'parent_child_detail';

  // Path constants — Public & Auth
  static const String parentWelcome = '/welcome';
  static const String parentRegister = '/parent/register';
  static const String parentVerifyEmail = '/parent/verify-email';
  static const String parentVerifyPhone = '/parent/verify-phone';
  static const String parentLogin = '/parent/login';
  static const String parentForgotPassword = '/parent/forgot-password';
  static const String loginParent = '/auth/login-parent';
  static const String registerParent = '/auth/register-parent';
  static const String loginChild = '/auth/login-child';
  static const String childLogin = '/auth/login-child';
  static const String childForgotPassword = '/auth/child-forgot-password';

  // Path constants — Parent Portal
  static const String parentDashboard = '/parent/dashboard';
  static const String parentReports = '/parent/reports';
  static const String parentGoals = '/parent/goals';
  static const String parentSettings = '/parent/settings';
  static const String parentResults = '/parent/results';
  static const String parentResultsDetail = '/parent/results/detail/:analyticsId';
  static const String parentScheduleTest = '/parent/schedule-test';
  static const String parentScheduleSuccess = '/parent/schedule-success';
  static const String parentScheduledTracker = '/parent/scheduled-tracker';
  static const String parentAssignments = '/parent/assignments';
  static const String parentBilling = '/parent/billing';
  static const String parentSubscription = '/parent/subscription';
  static const String parentHomeworkBuilder = '/parent/homework-builder';
  static const String parentClassroomAnalytics = '/parent/classroom-analytics';
  static const String parentChildProfile = '/parent/child-profile';
  static const String parentChildProfileCreate = '/parent/child-profile/create';
  static const String parentChildProfileEdit = '/parent/child-profile/edit';
  static const String parentChildren = '/parent/children';
  static const String parentChildrenCreate = '/parent/children/create';
  static const String parentChildrenEdit = '/parent/children/edit';
  static const String parentChildrenLink = '/parent/children/link';
  static const String parentChildDetail = '/parent/children/:childId';
  static const String onboardingPreferences = '/parent/onboarding/preferences';
  static const String onboardingExamSelect = '/parent/onboarding/exam-select';
  static const String scheduleGenerate = '/parent/schedule/generate/:childId';
  static const String parentSchedule = '/parent/schedule/:childId';
  static const String scheduleHistory = '/parent/schedule/history/:childId';

  /// Step 2 → 3 wizard link: child profile creation re-enters the wizard at
  /// exam selection after a successful creation.
  static const String parentChildProfileCreateWithNext =
      '$parentChildProfileCreate?next=onboarding_exam';

  // Path constants — Student / Child Portal
  static const String childDashboard = '/child/dashboard';
  static const String childTestList = '/child/tests';
  static const String childTestTaking = '/child/tests/:testId';
  static const String childTestInstructions = '/child/tests/:testId/instructions';
  static const String childTestRunner = '/child/tests/:testId/runner';
  static const String childSubmissionStatus = '/child/tests/:testId/submission';
  static const String childAiProcessing = '/child/analytics/processing/:testId';
  static const String childResults = '/child/results/:testId';
  static const String childResultsList = '/child/results';
  static const String childResultsDetail = '/child/results/detail/:analyticsId';
  static const String childSchedule = '/child/schedule';
  static const String childMentor = '/child/mentor';
  static const String childPyq = '/child/pyq';
  static const String childCtgStep1 = '/child/tests/custom/step1';
  static const String childCtgStep2 = '/child/tests/custom/step2';
  static const String childCustomRunner = '/child/tests/custom/runner';
  static const String childCustomRunnerWithId = '/child/tests/custom/:testId/runner';
  static const String childCustomReport = '/child/tests/custom/report';
  static const String childHomeworkJoin = '/child/homework/join';
  static const String childAiHub = '/child/ai-hub';
  static const String childRevision = '/child/revision';
  static const String childRevisionNotebook = '/child/revision/notebook';
  static const String childTools = '/child/tools';
  static const String childSettings = '/child/settings';

  // GAP-033: the schedule id is part of the day deep link so the page can
  // reload real data when navigation `extra` is absent (refresh / cold open).
  static const String dayDetail = '/schedule/day/:scheduleId/:dayNumber';
  static const String dayDetailShort = '/schedule/day/:dayNumber';

  /// Public path set that does not require an authenticated session.
  static const Set<String> publicPaths = <String>{
    '/',
    parentWelcome,
    parentLogin,
    parentRegister,
    parentForgotPassword,
    parentVerifyEmail,
    parentVerifyPhone,
    loginParent,
    registerParent,
    childLogin,
    childForgotPassword,
    devDesignSystem,
    designSystem,
  };

  /// Returns the required [RouteRole] for a normalized URI [path].
  static RouteRole routeRoleForPath(String path) {
    final normalized = path.isEmpty ? '/' : path;
    if (publicPaths.contains(normalized)) {
      return RouteRole.public;
    }
    if (normalized == '/parent' || normalized.startsWith('/parent/')) {
      return RouteRole.parent;
    }
    if (normalized == '/child' || normalized.startsWith('/child/')) {
      return RouteRole.student;
    }
    if (normalized == '/schedule' || normalized.startsWith('/schedule/')) {
      return RouteRole.anyAuthenticated;
    }
    return RouteRole.public;
  }

  /// Helper to construct parameterised test AI processing path.
  static String childAiStatusPath(String testId) => '/child/analytics/processing/$testId';

  /// Helper to construct parameterised child results detail path.
  static String childResultsDetailPath(String analyticsId) => '/child/results/detail/$analyticsId';

  /// Helper to construct parameterised parent results detail path.
  static String parentResultsDetailPath(String analyticsId) => '/parent/results/detail/$analyticsId';

  /// Helper to construct parameterised test instructions path.
  static String childTestInstructionsPath(String testId) => '/child/tests/$testId/instructions';

  /// Helper to construct parameterised test runner path.
  static String childTestRunnerPath(String testId) => '/child/tests/$testId/runner';

  /// Helper to construct parameterised custom test runner path with testId.
  static String childCustomRunnerPath(String testId) => '/child/tests/custom/$testId/runner';

  /// Helper to construct parameterised test submission status path.
  static String childSubmissionStatusPath(String testId) => '/child/tests/$testId/submission';

  /// Helper to construct parameterised test taking path.
  static String childTestTakingPath(String testId) => '/child/tests/$testId';

  /// Helper to construct parameterised test results path.
  static String childResultsPath(String testId) => '/child/results/$testId';

  /// Helper to construct parent results path with analyticsId query parameter.
  static String parentResultsPath([String? analyticsId]) =>
      analyticsId != null ? '$parentResults?analyticsId=$analyticsId' : parentResults;

  /// Helper to construct parent results path with child_id query parameter.
  static String parentResultsChildPath(String childId) => '$parentResults?child_id=$childId';

  /// Helper to construct parent reports path with child_id query parameter.
  static String parentReportsPath(String childId) => '$parentReports?child_id=$childId';

  /// Helper to construct parent schedule test path with optional child_id query parameter.
  static String parentScheduleTestPath([String? childId]) =>
      childId != null ? '$parentScheduleTest?child_id=$childId' : parentScheduleTest;

  /// Helper to construct parent scheduled tracker path with optional child_id query parameter.
  static String parentScheduledTrackerPath([String? childId]) =>
      childId != null ? '$parentScheduledTracker?child_id=$childId' : parentScheduledTracker;

  /// Helper to construct parent goals path with child_id query parameter.
  static String parentGoalsPath(String childId) => '$parentGoals?child_id=$childId';

  /// Helper to construct child schedule path with optional query parameter.
  static String childSchedulePath([String? scheduleId]) =>
      scheduleId != null ? '$childSchedule?scheduleId=$scheduleId' : childSchedule;

  /// Helper to construct schedule generation path for a child.
  static String scheduleGeneratePath(String childId) => '/parent/schedule/generate/$childId';

  /// Helper to construct parent schedule viewer path for a child.
  static String parentSchedulePath(String childId) => '/parent/schedule/$childId';

  /// Helper to construct schedule day detail path (GAP-033: includes the
  /// schedule id so deep links reload from the backend).
  static String dayDetailPath(String scheduleId, int dayNumber) =>
      '/schedule/day/$scheduleId/$dayNumber';

  /// Helper to construct parent child detail path.
  static String parentChildDetailPath(String childId) =>
      '/parent/children/${Uri.encodeComponent(childId)}';

  /// Helper to construct schedule history path for a child.
  static String scheduleHistoryPath(String childId) => '/parent/schedule/history/$childId';

  /// Development-only design system catalog routes (only available in debug mode).
  static const String designSystem = '/design-system';
  static const String devDesignSystem = '/dev/design-system';
}
