import React, { Suspense, lazy } from 'react';
import { BrowserRouter, Routes, Route, Navigate, useParams } from 'react-router-dom';
import { AuthProvider } from './context/AuthProvider';
import { AppShell } from './components/AppShell';
import { LandingPage, AuthAndOnboardingPage } from './pages/LandingAndAuth';
import { PermissionDeniedState } from './components/glass/PermissionDeniedState';
import { RequireSuperadmin } from './superadmin/components/RequireSuperadmin';

// GAP-045: route-level code splitting. Landing/auth stay eager for instant
// first paint; portal routes and heavy math/CBT viewers load on demand.
const StudentDashboard = lazy(() =>
  import('./pages/student/StudentDashboard').then((m) => ({ default: m.StudentDashboard }))
);
const StudentMentor = lazy(() =>
  import('./pages/student/StudentMentor').then((m) => ({ default: m.StudentMentor }))
);
const StudentPyqAndNcert = lazy(() =>
  import('./pages/student/StudentPyqAndNcert').then((m) => ({ default: m.StudentPyqAndNcert }))
);
const StudentTestsAndCbt = lazy(() =>
  import('./pages/student/StudentTestsAndCbt').then((m) => ({ default: m.StudentTestsAndCbt }))
);
const StudentRevisionAndTools = lazy(() =>
  import('./pages/student/StudentRevisionAndTools').then((m) => ({ default: m.StudentRevisionAndTools }))
);
const AiProcessingStatusPage = lazy(() =>
  import('./pages/student/AiProcessingStatusPage').then((m) => ({ default: m.AiProcessingStatusPage }))
);
const ChildResultsPage = lazy(() =>
  import('./pages/student/ChildResultsPage').then((m) => ({ default: m.ChildResultsPage }))
);
const ChildSchedulePage = lazy(() =>
  import('./pages/student/ChildSchedulePage').then((m) => ({ default: m.ChildSchedulePage }))
);
const ParentResultsViewerPage = lazy(() =>
  import('./pages/parent/ParentResultsViewerPage').then((m) => ({ default: m.ParentResultsViewerPage }))
);
const ScheduleGeneratePage = lazy(() =>
  import('./pages/parent/ScheduleGeneratePage').then((m) => ({ default: m.ScheduleGeneratePage }))
);
const ParentScheduleViewerPage = lazy(() =>
  import('./pages/parent/ParentScheduleViewerPage').then((m) => ({ default: m.ParentScheduleViewerPage }))
);
const ScheduleHistoryPage = lazy(() =>
  import('./pages/parent/ScheduleHistoryPage').then((m) => ({ default: m.ScheduleHistoryPage }))
);
const DayDetailPage = lazy(() =>
  import('./pages/schedule/DayDetailPage').then((m) => ({ default: m.DayDetailPage }))
);
const ParentPortal = lazy(() =>
  import('./pages/ParentPortal').then((m) => ({ default: m.ParentPortal }))
);
const StudentSubscriptionPage = lazy(() =>
  import('./pages/student/StudentSubscriptionPage').then((m) => ({ default: m.StudentSubscriptionPage }))
);
const SuperAdminSubscriptions = lazy(() =>
  import('./superadmin/pages/SuperAdminSubscriptions').then((m) => ({ default: m.SuperAdminSubscriptions }))
);
const SuperAdminPortal = lazy(() =>
  import('./pages/SuperAdminPortal').then((m) => ({ default: m.SuperAdminPortal }))
);
const DesignSystemPreview = lazy(() =>
  import('./pages/DesignSystemPreview').then((m) => ({ default: m.DesignSystemPreview }))
);
const SuperadminPanel = lazy(() =>
  import('./superadmin/components/SuperadminPanel').then((m) => ({ default: m.SuperadminPanel }))
);
const SuperAdminLogin = lazy(() =>
  import('./superadmin/pages/SuperAdminLogin').then((m) => ({ default: m.SuperAdminLogin }))
);
const SuperAdminDashboard = lazy(() =>
  import('./superadmin/pages/SuperAdminDashboard').then((m) => ({ default: m.SuperAdminDashboard }))
);
const SuperAdminUsers = lazy(() =>
  import('./superadmin/pages/SuperAdminUsers').then((m) => ({ default: m.SuperAdminUsers }))
);
const SuperAdminQuestions = lazy(() =>
  import('./superadmin/pages/SuperAdminQuestions').then((m) => ({ default: m.SuperAdminQuestions }))
);
const SuperAdminContent = lazy(() =>
  import('./superadmin/pages/SuperAdminContent').then((m) => ({ default: m.SuperAdminContent }))
);
const SuperAdminAssessments = lazy(() =>
  import('./superadmin/pages/SuperAdminAssessments').then((m) => ({ default: m.SuperAdminAssessments }))
);
const SuperAdminAiSettings = lazy(() =>
  import('./superadmin/pages/SuperAdminAiSettings').then((m) => ({ default: m.SuperAdminAiSettings }))
);
const TestsMonitoring = lazy(() =>
  import('./superadmin/pages/monitoring/TestsMonitoring').then((m) => ({ default: m.TestsMonitoring }))
);
const SubmissionsMonitoring = lazy(() =>
  import('./superadmin/pages/monitoring/SubmissionsMonitoring').then((m) => ({ default: m.SubmissionsMonitoring }))
);
const AiResultsMonitoring = lazy(() =>
  import('./superadmin/pages/monitoring/AiResultsMonitoring').then((m) => ({ default: m.AiResultsMonitoring }))
);
const SchedulesMonitoring = lazy(() =>
  import('./superadmin/pages/monitoring/SchedulesMonitoring').then((m) => ({ default: m.SchedulesMonitoring }))
);
const SuperAdminDesignCheck = lazy(() =>
  import('./superadmin/pages/SuperAdminDesignCheck').then((m) => ({ default: m.SuperAdminDesignCheck }))
);

const MonitoringFeedDispatch: React.FC = () => {
  const { feed } = useParams<{ feed: string }>();
  switch (feed) {
    case 'tests':
      return <TestsMonitoring />;
    case 'submissions':
      return <SubmissionsMonitoring />;
    case 'analytics':
    case 'ai-results':
      return <AiResultsMonitoring />;
    case 'schedules':
      return <SchedulesMonitoring />;
    default:
      return <Navigate to="/superadmin/monitoring/tests" replace />;
  }
};

const RouteLoader: React.FC = () => (
  <div className="min-h-[50vh] flex items-center justify-center glass-page-bg" role="status" aria-live="polite">
    <div className="h-10 w-10 rounded-full border-4 border-[var(--color-glass-surface-strong)] border-t-[var(--color-primary)] shadow-glow-purple animate-spin" />
    <span className="sr-only">Loading page…</span>
  </div>
);

export const App: React.FC = () => {
  return (
    <AuthProvider>
      <BrowserRouter>
        <Suspense fallback={<RouteLoader />}>
        <Routes>
          {/* Development Design System Route (Disabled in production per Phase 03) */}
          <Route
            path="/design-system"
            element={
              Boolean((import.meta as any).env?.DEV) ? (
                <DesignSystemPreview />
              ) : (
                <PermissionDeniedState
                  title="Development Only"
                  message="The design system catalog is only available in development builds."
                  backLabel="Return to Platform"
                  onBack={() => {
                    window.location.href = '/';
                  }}
                />
              )
            }
          />

          {/* Public Landing & Auth Routes */}
          <Route path="/" element={<LandingPage />} />
          <Route path="/login" element={<AuthAndOnboardingPage initialTab="login" />} />
          <Route path="/register" element={<AuthAndOnboardingPage initialTab="register" />} />
          <Route path="/onboarding" element={<AuthAndOnboardingPage initialTab="onboarding" />} />

          {/* Student Portal Routes */}
          <Route
            path="/student/dashboard"
            element={
              <AppShell>
                <StudentDashboard />
              </AppShell>
            }
          />
          <Route
            path="/student/mentor"
            element={
              <AppShell>
                <StudentMentor />
              </AppShell>
            }
          />
          <Route
            path="/student/pyq"
            element={
              <AppShell>
                <StudentPyqAndNcert />
              </AppShell>
            }
          />
          <Route
            path="/student/tests"
            element={
              <AppShell>
                <StudentTestsAndCbt />
              </AppShell>
            }
          />
          <Route
            path="/student/exam/:testId"
            element={
              <AppShell>
                <StudentTestsAndCbt />
              </AppShell>
            }
          />
          <Route
            path="/student/analytics/processing/:testId"
            element={
              <AppShell>
                <AiProcessingStatusPage />
              </AppShell>
            }
          />
          <Route
            path="/student/results"
            element={
              <AppShell>
                <ChildResultsPage />
              </AppShell>
            }
          />
          <Route
            path="/student/results/:analyticsId"
            element={
              <AppShell>
                <ChildResultsPage />
              </AppShell>
            }
          />
          {/* Phase 11 Student Schedule */}
          <Route
            path="/student/schedule"
            element={
              <AppShell>
                <ChildSchedulePage />
              </AppShell>
            }
          />
          <Route
            path="/student/revision"
            element={
              <AppShell>
                <StudentRevisionAndTools />
              </AppShell>
            }
          />
          <Route
            path="/student/tools"
            element={
              <AppShell>
                <StudentRevisionAndTools />
              </AppShell>
            }
          />
          <Route
            path="/student/subscription"
            element={
              <AppShell>
                <StudentSubscriptionPage />
              </AppShell>
            }
          />

          {/* Parent Portal Routes */}
          <Route
            path="/parent/dashboard"
            element={
              <AppShell>
                <ParentPortal />
              </AppShell>
            }
          />
          <Route
            path="/parent/reports"
            element={
              <AppShell>
                <ParentPortal />
              </AppShell>
            }
          />
          <Route
            path="/parent/assignments"
            element={
              <AppShell>
                <ParentPortal />
              </AppShell>
            }
          />
          <Route
            path="/parent/billing"
            element={
              <AppShell>
                <ParentPortal />
              </AppShell>
            }
          />
          <Route
            path="/parent/diagnostic-tests"
            element={
              <AppShell>
                <ParentPortal />
              </AppShell>
            }
          />
          <Route
            path="/parent/schedule-test"
            element={
              <AppShell>
                <ParentPortal />
              </AppShell>
            }
          />
          <Route
            path="/parent/results"
            element={
              <AppShell>
                <ParentResultsViewerPage />
              </AppShell>
            }
          />
          <Route
            path="/parent/results/:analyticsId"
            element={
              <AppShell>
                <ParentResultsViewerPage />
              </AppShell>
            }
          />

          {/* Phase 11 Parent Schedule Management & Day Viewer */}
          {/* childId is optional: without it the viewer resolves the logged-in
              parent's own child from the session (never a hardcoded child). */}
          <Route
            path="/parent/schedule/:childId?"
            element={
              <AppShell>
                <ParentScheduleViewerPage />
              </AppShell>
            }
          />
          <Route
            path="/parent/schedule/generate/:childId?"
            element={
              <AppShell>
                <ScheduleGeneratePage />
              </AppShell>
            }
          />
          <Route
            path="/parent/schedule/:childId/history"
            element={
              <AppShell>
                <ScheduleHistoryPage />
              </AppShell>
            }
          />
          <Route
            path="/schedule/day/:scheduleId/:dayNumber"
            element={
              <AppShell>
                <DayDetailPage />
              </AppShell>
            }
          />

          {/* SuperAdmin Login & Temporary Design Binding Check */}
          <Route path="/superadmin/login" element={<SuperAdminLogin />} />
          <Route path="/superadmin/design-check" element={<SuperAdminDesignCheck />} />

          {/* SuperAdmin Governance & Monitoring Routes (Guarded by RequireSuperadmin) */}
          <Route
            path="/superadmin"
            element={
              <RequireSuperadmin>
                <SuperadminPanel />
              </RequireSuperadmin>
            }
          >
            <Route index element={<Navigate to="/superadmin/dashboard" replace />} />
            <Route path="dashboard" element={<SuperAdminDashboard />} />
            <Route path="users" element={<SuperAdminUsers />} />
            <Route path="subscriptions" element={<SuperAdminSubscriptions />} />
            <Route path="questions" element={<SuperAdminQuestions />} />
            <Route path="content" element={<SuperAdminContent />} />
            <Route path="assessments" element={<SuperAdminAssessments />} />
            <Route path="monitoring/:feed" element={<MonitoringFeedDispatch />} />
            <Route path="ai-settings" element={<SuperAdminAiSettings />} />
          </Route>

          <Route path="*" element={<Navigate to="/" replace />} />
        </Routes>
        </Suspense>
      </BrowserRouter>
    </AuthProvider>
  );
};

export default App;
