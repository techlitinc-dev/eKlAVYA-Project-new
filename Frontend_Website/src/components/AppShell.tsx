import React, { useEffect, useState } from 'react';
import { Link, useLocation, useNavigate } from 'react-router-dom';
import {
  LayoutDashboard,
  Bot,
  BookOpen,
  ClipboardCheck,
  Cpu,
  Wrench,
  Users,
  FileBarChart,
  CreditCard,
  ShieldCheck,
  Database,
  Layers,
  GraduationCap,
  Settings,
  LogOut,
  Flame,
  ChevronRight,
  Menu,
  X,
  Inbox,
  Brain,
  CalendarDays,
  Award,
  Crown,
} from 'lucide-react';
import { useAuth, UserRole, UserSession } from '../context/AuthContext';
import { apiFetch } from '../lib/api';
import { FEATURE_NAMES } from '../lib/featureNames';
import { LogoutButton } from './LogoutButton';
import { FloatingOrbs } from './FloatingOrbs';
import { Navigate } from 'react-router-dom';

// The seeded demo accounts — used only for the explicit demo experience.
const DEMO_IDS = ['child_demo_aarav', 'parent_demo_eklavya', 'superadmin_root'];
const isDemoSession = (s: UserSession | null | undefined): boolean =>
  !!s && DEMO_IDS.includes((s.child_id || s.student_id || s.parent_id || s.admin_id || '') as string);

export const AppShell: React.FC<{ children: React.ReactNode }> = ({ children }) => {
  const {
    user,
    loading,
    selectedExam,
    setSelectedExam,
    switchDemoRole,
    switchActiveRole,
    parentSession,
    childSession,
    superadminSession,
    logout,
  } = useAuth();
  const location = useLocation();
  const navigate = useNavigate();
  const [switching, setSwitching] = useState(false);
  const [mobileOpen, setMobileOpen] = useState(false);
  const [demoEnabled, setDemoEnabled] = useState(false);

  useEffect(() => {
    let cancelled = false;
    apiFetch('/api/superadmin/public-stats')
      .then((res) => {
        if (!cancelled) setDemoEnabled(Boolean(res?.demo_enabled));
      })
      .catch(() => {});
    return () => {
      cancelled = true;
    };
  }, []);

  const activeRole: UserRole = location.pathname.startsWith('/superadmin')
    ? 'superadmin'
    : location.pathname.startsWith('/parent')
    ? 'parent'
    : user?.role || 'student';

  // ── Route guard: every portal path requires a session of that role ──
  // GAP-033: shared schedule routes (/schedule/...) are day viewers usable by
  // a PARENT or a STUDENT session — they previously matched no prefix and
  // rendered for anonymous users.
  const isSharedScheduleRoute = location.pathname.startsWith('/schedule');
  const requiredRole: UserRole | null = isSharedScheduleRoute
    ? null
    : location.pathname.startsWith('/superadmin')
    ? 'superadmin'
    : location.pathname.startsWith('/parent')
    ? 'parent'
    : location.pathname.startsWith('/student')
    ? 'student'
    : null;
  const roleSession = isSharedScheduleRoute
    ? parentSession ?? childSession // either role may view a schedule day
    : requiredRole === 'parent'
    ? parentSession
    : requiredRole === 'student'
    ? childSession
    : requiredRole === 'superadmin'
    ? superadminSession
    : null;
  // A demo session must not satisfy the guard while a REAL account is the
  // active identity (that would silently substitute the demo identity). An
  // explicitly activated demo session (landing demo buttons, role switcher)
  // IS the active identity, so the demo experience keeps working.
  const activeIsRealAccount = !!user && !isDemoSession(user);
  const usableRoleSession =
    roleSession && !(isDemoSession(roleSession) && activeIsRealAccount) ? roleSession : null;

  // Activate the path's role session when it differs from the active one, so
  // the API token always matches the portal being viewed.
  useEffect(() => {
    if (!requiredRole || loading || !usableRoleSession) return;
    if (user?.role !== requiredRole) {
      switchActiveRole(requiredRole);
    }
  }, [requiredRole, usableRoleSession, user?.role, loading]);

  // Real linked children for the Active Session card — the card renders only
  // authenticated-session data, never placeholder identities. Requires an
  // actual PARENT session: student sessions also carry a parent_id (their
  // own parent's), and using it here sent parent requests with a student
  // token (403s).
  const [linkedChildren, setLinkedChildren] = useState<any[]>([]);
  useEffect(() => {
    if (activeRole !== 'parent' || user?.role !== 'parent' || !user?.parent_id || !user?.token) {
      setLinkedChildren([]);
      return;
    }
    let cancelled = false;
    // Attach THIS session's own token explicitly — identity and credential
    // can never diverge, regardless of any shared-token pointer state.
    apiFetch(`/api/parent/children?parent_id=${encodeURIComponent(user.parent_id)}`, {
      headers: { Authorization: `Bearer ${user.token}` },
    })
      .then((res) => {
        if (!cancelled) setLinkedChildren(Array.isArray(res) ? res : []);
      })
      .catch(() => {
        if (!cancelled) setLinkedChildren([]);
      });
    return () => {
      cancelled = true;
    };
  }, [activeRole, user?.parent_id, user?.token]);

  // F104: Escape closes the mobile navigation drawer. All hooks must run
  // unconditionally before the guard/fullscreen early returns below.
  useEffect(() => {
    if (!mobileOpen) return;
    const onKey = (e: KeyboardEvent) => {
      if (e.key === 'Escape') setMobileOpen(false);
    };
    window.addEventListener('keydown', onKey);
    return () => window.removeEventListener('keydown', onKey);
  }, [mobileOpen]);

  // Unauthenticated / wrong-role direct URL access -> the appropriate login.
  // Shared schedule routes require ANY authenticated parent/student session.
  const guardApplies = requiredRole !== null || isSharedScheduleRoute;
  if (guardApplies && !loading && !usableRoleSession) {
    return <Navigate to={requiredRole === 'superadmin' ? '/superadmin/login' : '/login'} replace />;
  }

  // Do not mount portal children until AuthProvider finishes switching to the
  // route's requiredRole; otherwise child effects can fire with the previous
  // role's active token (producing spurious 403s on /api/hermes/today, etc.).
  if (requiredRole && !loading && usableRoleSession && user?.role !== requiredRole) {
    return (
      <div className="min-h-screen flex items-center justify-center glass-page-bg" role="status" aria-live="polite">
        <div className="h-10 w-10 rounded-full border-4 border-[var(--color-glass-surface-strong)] border-t-[var(--color-primary)] shadow-glow-purple animate-spin" />
        <span className="sr-only">Switching portal session…</span>
      </div>
    );
  }

  // Fullscreen CBT Exam route hides the shell navigation for distraction-free mode
  if (location.pathname.startsWith('/student/exam/')) {
    return <div className="min-h-screen glass-page-bg text-slate-100">{children}</div>;
  }

  const handleRoleSwitch = async (role: UserRole) => {
    setSwitching(true);
    const activeIsRealAccount = !!user && !isDemoSession(user);
    try {
      // Prefer the user's REAL session for that role. A demo session must not
      // count as "the user's" session while a real account is signed in —
      // activating it shows another student's dashboard (the demo child).
      const existing =
        role === 'parent' ? parentSession : role === 'student' ? childSession : superadminSession;
      const usable = existing && !(activeIsRealAccount && isDemoSession(existing));
      if (usable) {
        switchActiveRole(role);
        if (role === 'student') navigate('/student/dashboard');
        else if (role === 'parent') navigate('/parent/dashboard');
        else navigate('/superadmin/dashboard');
      } else if (role === 'superadmin') {
        // SuperAdmin demo sessions are strictly prohibited by the backend —
        // always route directly to explicit SuperAdmin authentication.
        navigate('/superadmin/login');
      } else if (activeIsRealAccount || !demoEnabled) {
        // Real accounts (or environments with DEMO_SEEDING=false) route
        // directly to role login rather than triggering a 403 on /demo-session.
        navigate(`/login?role=${role}`);
      } else {
        // Demo context with DEMO_SEEDING=true — preserve 1-click demo switch.
        const demoSession = await switchDemoRole(role).catch((err) => {
          console.warn(err);
          return null;
        });
        if (demoSession) {
          if (role === 'student') navigate('/student/dashboard');
          else navigate('/parent/dashboard');
        } else {
          navigate(`/login?role=${role}`);
        }
      }
    } catch {
      // Session switch failed — never land on a protected dashboard without
      // a valid session for it; send the user to that portal's login.
      navigate(role === 'superadmin' ? '/superadmin/login' : '/login');
    } finally {
      setSwitching(false);
    }
  };

  const studentNav = [
    { to: '/student/dashboard', label: 'Home Hub', icon: LayoutDashboard, badge: 'Live' },
    { to: '/student/subscription', label: 'Subscription & Plans', icon: Crown, badge: 'Plans' },
    { to: '/student/results', label: FEATURE_NAMES.studentTestResults, icon: Award, badge: 'AI' },
    { to: '/student/schedule', label: 'Personalized Study Schedule', icon: CalendarDays, badge: 'AI' },
    { to: '/student/mentor', label: 'Hermes AI Mentor', icon: Bot, badge: 'Socratic' },
    { to: '/student/pyq', label: 'PYQ & NCERT Bank', icon: BookOpen, badge: '20+ Yrs' },
    { to: '/student/tests', label: 'CBT Tests & Homework', icon: ClipboardCheck },
    { to: '/student/revision', label: 'Flashcards & Notebooks', icon: Cpu },
    { to: '/student/tools', label: 'Rank & Cutoffs', icon: Wrench },
  ];

  const parentChildId = user?.child_id || user?.studentId;

  const parentNav = [
    { to: '/parent/dashboard', label: FEATURE_NAMES.parentOverview, icon: LayoutDashboard, badge: '7-Day' },
    { to: '/parent/results', label: FEATURE_NAMES.parentChildResults, icon: Award, badge: 'AI' },
    { to: parentChildId ? `/parent/schedule/${parentChildId}` : '/parent/schedule', label: 'Study Schedule', icon: CalendarDays, badge: 'AI' },
    { to: '/parent/reports', label: FEATURE_NAMES.parentWeeklyReports, icon: FileBarChart },
    { to: '/parent/assignments', label: FEATURE_NAMES.parentHomework, icon: ClipboardCheck },
    { to: '/parent/billing', label: 'Subscription & Plans', icon: Crown, badge: 'Plans' },
  ];

  const superAdminNav = [
    { to: '/superadmin/dashboard', label: FEATURE_NAMES.adminDashboard, icon: ShieldCheck, badge: 'Root' },
    { to: '/superadmin/users', label: FEATURE_NAMES.adminUsers, icon: Users },
    { to: '/superadmin/subscriptions', label: 'Subscriptions & Plans', icon: Crown, badge: 'Billing' },
    { to: '/superadmin/questions', label: FEATURE_NAMES.adminQuestions, icon: Database },
    { to: '/superadmin/content', label: FEATURE_NAMES.adminContent, icon: Layers },
    { to: '/superadmin/assessments', label: FEATURE_NAMES.adminAssessments, icon: ClipboardCheck },
    { to: '/superadmin/ai-settings', label: FEATURE_NAMES.adminAiSettings, icon: Settings },
    { to: '/superadmin/monitoring/tests', label: FEATURE_NAMES.adminTestsMonitoring, icon: FileBarChart, badge: 'Live' },
    { to: '/superadmin/monitoring/submissions', label: FEATURE_NAMES.adminSubmissionsMonitoring, icon: Inbox, badge: 'Live' },
    { to: '/superadmin/monitoring/ai-results', label: FEATURE_NAMES.adminAiResultsMonitoring, icon: Brain, badge: 'Live' },
    { to: '/superadmin/monitoring/schedules', label: FEATURE_NAMES.adminSchedulesMonitoring, icon: CalendarDays, badge: 'Live' },
  ];

  const navItems =
    activeRole === 'superadmin'
      ? superAdminNav
      : activeRole === 'parent'
      ? parentNav
      : studentNav;

  return (
    <div className="relative min-h-screen glass-page-bg text-slate-100 flex flex-col">
      <FloatingOrbs />
      {/* Top Global Command Bar */}
      <header className="sticky top-0 z-40 h-16 border-b border-[var(--color-glass-border)] bg-white/75 backdrop-blur-xl px-4 lg:px-6 flex items-center justify-between gap-3">
        <div className="flex items-center gap-3">
          <button
            onClick={() => setMobileOpen(!mobileOpen)}
            aria-expanded={mobileOpen}
            aria-controls="app-shell-sidebar"
            aria-label={mobileOpen ? 'Close navigation menu' : 'Open navigation menu'}
            className="lg:hidden p-2 min-w-[44px] min-h-[44px] flex items-center justify-center rounded-lg bg-slate-900 border border-slate-800 text-slate-300"
          >
            {mobileOpen ? <X className="w-5 h-5" /> : <Menu className="w-5 h-5" />}
          </button>
          <Link to="/" className="flex items-center gap-2.5 group">
            <div className="w-9 h-9 rounded-xl bg-gradient-to-br from-sky-400 via-[var(--color-primary)] to-[var(--color-primary-strong)] flex items-center justify-center shadow-glow-purple border border-white/60">
              <GraduationCap className="w-5 h-5 text-white stroke-[2.5]" />
            </div>
            <div>
              <div className="flex items-center gap-2">
                <span className="font-extrabold tracking-tight text-lg text-white">
                  eKlAVYA
                </span>
                <span className="text-[10px] font-bold uppercase tracking-wider px-2 py-0.5 rounded-full bg-[var(--color-glass-surface-strong)] text-[var(--color-primary-strong)] border border-[var(--color-glass-border)]">
                  Mentor AI
                </span>
              </div>
              <p className="text-[11px] text-slate-400 hidden sm:block">
                JEE Main • JEE Advanced • NEET-UG Cognitive Platform
              </p>
            </div>
          </Link>
        </div>

        {/* Center Exam Selector (for Student mode) */}
        {activeRole === 'student' && (
          <div className="hidden md:flex items-center bg-slate-900/90 border border-slate-800 rounded-xl p-1 gap-1">
            {[
              { id: 'jee_main', label: 'JEE Main 2026', accent: 'bg-sky-500 text-slate-950' },
              { id: 'jee_advanced', label: 'JEE Advanced', accent: 'bg-indigo-500 text-white' },
              { id: 'neet', label: 'NEET-UG (Medical)', accent: 'bg-emerald-500 text-slate-950' },
              { id: 'mht_cet', label: 'MHT-CET', accent: 'bg-purple-500 text-white' },
            ].map((ex) => (
              <button
                key={ex.id}
                onClick={() => setSelectedExam(ex.id as any)}
                className={`px-3 py-1.5 rounded-lg text-xs font-semibold transition-all ${
                  selectedExam === ex.id
                    ? `${ex.accent} shadow-sm`
                    : 'text-slate-400 hover:text-slate-200'
                }`}
              >
                {ex.label}
              </button>
            ))}
          </div>
        )}

        {/* Right: 1-Click Live Portal Switcher & User Profile */}
        <div className="flex items-center gap-2 sm:gap-3">
          <div className="hidden sm:flex items-center bg-slate-900 border border-slate-800 rounded-xl p-1">
            <span className="text-[11px] text-slate-400 px-2 hidden xl:inline">Portal:</span>
            {(
              [
                { role: 'student', label: 'Student', color: 'bg-sky-500 text-slate-950' },
                { role: 'parent', label: 'Parent', color: 'bg-emerald-500 text-slate-950' },
                { role: 'superadmin', label: 'SuperAdmin', color: 'bg-amber-500 text-slate-950' },
              ] as const
            ).map((item) => (
              <button
                key={item.role}
                disabled={switching}
                onClick={() => handleRoleSwitch(item.role)}
                className={`px-2.5 py-1 rounded-lg text-xs font-bold transition-all ${
                  activeRole === item.role
                    ? item.color
                    : 'text-slate-400 hover:text-white'
                }`}
              >
                {item.label}
              </button>
            ))}
          </div>

          {(activeRole === 'student' || activeRole === 'parent') && (
            <Link
              to={activeRole === 'student' ? '/student/subscription' : '/parent/billing'}
              className="flex items-center gap-1.5 px-2.5 sm:px-3 py-1.5 rounded-xl bg-[var(--color-glass-surface-strong)] hover:bg-[var(--color-primary)]/15 border border-[var(--color-glass-border)] hover:border-[var(--color-primary)] text-[var(--color-primary-strong)] text-xs font-bold transition-all"
              title="Subscription & Plans"
            >
              <Crown className="w-3.5 h-3.5" />
              <span className="hidden sm:inline">Plans</span>
            </Link>
          )}

          <Link
            to="/login"
            className="hidden sm:flex items-center gap-2 px-3 py-1.5 rounded-xl bg-slate-900 hover:bg-slate-800 border border-slate-800 text-xs font-medium text-slate-300"
            title="Switch Account / Onboarding Wizard"
          >
            <span className="w-2 h-2 rounded-full bg-emerald-400 animate-pulse" />
            <span className="truncate max-w-[120px]">{user?.name || 'Sign in'}</span>
          </Link>
        </div>
      </header>

      {/* Main Workspace with Left Sidebar */}
      <div className="flex-1 flex">
        {mobileOpen && (
          <button
            type="button"
            aria-label="Close navigation menu"
            onClick={() => setMobileOpen(false)}
            className="fixed inset-0 z-40 bg-[var(--color-scrim)] backdrop-blur-sm lg:hidden"
          />
        )}
        {/* Sidebar */}
        <aside
          id="app-shell-sidebar"
          aria-label="Portal navigation"
          className={`${
            mobileOpen ? 'fixed inset-y-0 left-0 z-50 w-72 max-w-[85vw] bg-[var(--color-glass-fallback-solid)] pt-16' : 'hidden'
          } lg:flex lg:sticky lg:top-16 lg:z-10 lg:h-[calc(100vh-4rem)] lg:w-64 lg:flex-col overflow-y-auto border-r border-[var(--color-glass-border)] lg:bg-white/60 lg:backdrop-blur-xl p-4 justify-between shrink-0`}
        >
          <div className="space-y-6">
            <div className="sm:hidden px-1 space-y-1.5">
              <span className="text-[10px] font-bold uppercase tracking-wider text-slate-400">Switch Portal</span>
              <div className="flex items-center bg-slate-900 border border-slate-800 rounded-xl p-1">
                {(
                  [
                    { role: 'student', label: 'Student', color: 'bg-sky-500 text-slate-950' },
                    { role: 'parent', label: 'Parent', color: 'bg-emerald-500 text-slate-950' },
                    { role: 'superadmin', label: 'SuperAdmin', color: 'bg-amber-500 text-slate-950' },
                  ] as const
                ).map((item) => (
                  <button
                    key={item.role}
                    disabled={switching}
                    onClick={() => handleRoleSwitch(item.role)}
                    className={`flex-1 px-2 py-1.5 rounded-lg text-xs font-bold transition-all ${
                      activeRole === item.role
                        ? item.color
                        : 'text-slate-400 hover:text-white'
                    }`}
                  >
                    {item.label}
                  </button>
                ))}
              </div>
            </div>
            <div className="px-3 py-2.5 rounded-xl glass-panel border-[var(--color-glass-border)]">
              <div className="flex items-center justify-between text-xs text-slate-400 mb-1">
                <span className="uppercase tracking-wider font-bold text-[10px]">
                  Active Session
                </span>
                <span className="px-1.5 py-0.5 rounded bg-emerald-500/15 text-emerald-400 font-semibold text-[10px]">
                  {activeRole.toUpperCase()}
                </span>
              </div>
              <div className="font-bold text-sm text-white truncate">
                {activeRole === 'superadmin'
                  ? user?.name || 'SuperAdmin'
                  : user?.name || 'Loading…'}
              </div>
              <div className="text-xs text-slate-400 truncate mt-0.5">
                {activeRole === 'superadmin'
                  ? user?.email || 'Root Access'
                  : activeRole === 'parent'
                  ? linkedChildren.length > 0
                    ? `Child: ${linkedChildren[0].name}${
                        linkedChildren[0].grade ? ` (Class ${linkedChildren[0].grade})` : ''
                      }${linkedChildren.length > 1 ? ` +${linkedChildren.length - 1} more` : ''}`
                    : user?.child_id || user?.studentId
                    ? 'Loading child…'
                    : 'No child linked'
                  : `Target: ${selectedExam.replace('_', ' ').toUpperCase()}`}
              </div>
            </div>

            <nav className="space-y-1">
              {navItems.map((item) => {
                const Icon = item.icon;
                const isActive =
                  location.pathname === item.to ||
                  (item.to !== '/' && location.pathname.startsWith(item.to));
                return (
                  <Link
                    key={item.label}
                    to={item.to}
                    onClick={() => setMobileOpen(false)}
                    className={`flex items-center justify-between px-3 py-2.5 rounded-xl text-sm font-medium transition-all ${
                      isActive
                        ? 'bg-[var(--color-primary)]/12 text-[var(--color-primary-strong)] border border-[var(--color-primary)]/35 shadow-glow-purple'
                        : 'text-slate-400 hover:text-slate-100 hover:bg-[var(--color-pressed-overlay)] border border-transparent'
                    }`}
                  >
                    <div className="flex items-center gap-3">
                      <Icon className={`w-4 h-4 ${isActive ? 'text-[var(--color-primary-strong)]' : 'text-slate-400'}`} />
                      <span>{item.label}</span>
                    </div>
                    {item.badge ? (
                      <span
                        className={`text-[10px] font-bold px-2 py-0.5 rounded-full ${
                          item.badge === 'Blocked'
                            ? 'bg-amber-500/20 text-amber-300 border border-amber-500/40'
                            : 'bg-white/80 text-slate-200 border border-[var(--color-glass-border)]'
                        }`}
                      >
                        {item.badge}
                      </span>
                    ) : (
                      isActive && <ChevronRight className="w-4 h-4 text-[var(--color-primary-strong)]" />
                    )}
                  </Link>
                );
              })}
            </nav>
          </div>

          <div className="pt-4 border-t border-[var(--color-glass-border)]">
            <div className="flex gap-2">
              <Link
                to="/onboarding"
                onClick={() => setMobileOpen(false)}
                className="flex-1 text-center py-2 px-3 rounded-xl bg-slate-900 hover:bg-slate-800 border border-slate-800 text-xs font-semibold text-slate-300"
              >
                Onboarding
              </Link>
              <LogoutButton role={activeRole} className="flex-1 flex items-center justify-center gap-2 py-2 px-3 rounded-xl bg-slate-900 hover:bg-rose-500/20 border border-slate-800 hover:border-rose-500/30 text-xs font-semibold text-slate-300 hover:text-rose-400 transition-colors cursor-pointer" />
            </div>
          </div>
        </aside>

        {/* Viewport Content */}
        <main className="relative z-10 flex-1 min-w-0 p-4 sm:p-6 lg:p-8 overflow-y-auto">
          <div key={location.pathname} className="animate-page-enter">{children}</div>
        </main>
      </div>
    </div>
  );
};

export default AppShell;
