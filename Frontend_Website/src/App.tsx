import React from 'react';
import { BrowserRouter, Routes, Route, Navigate } from 'react-router-dom';
import { AuthProvider } from './context/AuthProvider';
import { AppShell } from './components/AppShell';
import { LandingPage, AuthAndOnboardingPage } from './pages/LandingAndAuth';
import { StudentDashboard } from './pages/student/StudentDashboard';
import { StudentMentor } from './pages/student/StudentMentor';
import { StudentPyqAndNcert } from './pages/student/StudentPyqAndNcert';
import { StudentTestsAndCbt } from './pages/student/StudentTestsAndCbt';
import { StudentRevisionAndTools } from './pages/student/StudentRevisionAndTools';
import { AiProcessingStatusPage } from './pages/student/AiProcessingStatusPage';
import { ChildResultsPage } from './pages/student/ChildResultsPage';
import { ChildSchedulePage } from './pages/student/ChildSchedulePage';
import { ParentResultsViewerPage } from './pages/parent/ParentResultsViewerPage';
import { ScheduleGeneratePage } from './pages/parent/ScheduleGeneratePage';
import { ParentScheduleViewerPage } from './pages/parent/ParentScheduleViewerPage';
import { ScheduleHistoryPage } from './pages/parent/ScheduleHistoryPage';
import { DayDetailPage } from './pages/schedule/DayDetailPage';
import { ParentPortal } from './pages/ParentPortal';
import { SuperAdminPortal } from './pages/SuperAdminPortal';
import { DesignSystemPreview } from './pages/DesignSystemPreview';
import { PermissionDeniedState } from './components/glass/PermissionDeniedState';

// SuperAdmin Module Components & Pages (Phase 12)
import { SuperadminPanel } from './superadmin/components/SuperadminPanel';
import { RequireSuperadmin } from './superadmin/components/RequireSuperadmin';
import { SuperAdminLogin } from './superadmin/pages/SuperAdminLogin';
import { SuperAdminDashboard } from './superadmin/pages/SuperAdminDashboard';
import { SuperAdminUsers } from './superadmin/pages/SuperAdminUsers';
import { SuperAdminQuestions } from './superadmin/pages/SuperAdminQuestions';
import { SuperAdminContent } from './superadmin/pages/SuperAdminContent';
import { SuperAdminAssessments } from './superadmin/pages/SuperAdminAssessments';
import { SuperAdminAiSettings } from './superadmin/pages/SuperAdminAiSettings';
import { TestsMonitoring } from './superadmin/pages/monitoring/TestsMonitoring';
import { SubmissionsMonitoring } from './superadmin/pages/monitoring/SubmissionsMonitoring';
import { AiResultsMonitoring } from './superadmin/pages/monitoring/AiResultsMonitoring';
import { SchedulesMonitoring } from './superadmin/pages/monitoring/SchedulesMonitoring';

export const App: React.FC = () => {
  return (
    <AuthProvider>
      <BrowserRouter>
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
                  message="The design system catalog is disabled in release configuration per Phase 03 specifications."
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

          {/* SuperAdmin Login */}
          <Route path="/superadmin/login" element={<SuperAdminLogin />} />

          {/* SuperAdmin Governance & Monitoring Routes (Guarded by RequireSuperadmin) */}
          <Route
            path="/superadmin"
            element={
              <RequireSuperadmin>
                <AppShell>
                  <SuperadminPanel />
                </AppShell>
              </RequireSuperadmin>
            }
          >
            <Route index element={<Navigate to="/superadmin/dashboard" replace />} />
            <Route path="dashboard" element={<SuperAdminDashboard />} />
            <Route path="users" element={<SuperAdminUsers />} />
            <Route path="questions" element={<SuperAdminQuestions />} />
            <Route path="content" element={<SuperAdminContent />} />
            <Route path="assessments" element={<SuperAdminAssessments />} />
            <Route path="ai-settings" element={<SuperAdminAiSettings />} />
            <Route path="monitoring/tests" element={<TestsMonitoring />} />
            <Route path="monitoring/submissions" element={<SubmissionsMonitoring />} />
            <Route path="monitoring/ai-results" element={<AiResultsMonitoring />} />
            <Route path="monitoring/schedules" element={<SchedulesMonitoring />} />
          </Route>

          <Route path="*" element={<Navigate to="/" replace />} />
        </Routes>
      </BrowserRouter>
    </AuthProvider>
  );
};

export default App;
