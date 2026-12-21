import React, { useEffect, useState } from 'react';
import { NavLink, Outlet, useNavigate } from 'react-router-dom';
import {
  LayoutDashboard,
  Users,
  BookOpen,
  Layers,
  ClipboardCheck,
  Cpu,
  FileBarChart,
  Inbox,
  Brain,
  CalendarDays,
  Crown,
  LogOut,
  Menu,
  X,
  ShieldCheck,
} from 'lucide-react';
import { useAuth } from '../../context/AuthContext';
import { FEATURE_NAMES } from '../../lib/featureNames';
import { logoutSuperAdmin } from '../api';
import { SuperadminSecurityNotice } from './SuperadminSecurityNotice';

export interface SuperadminNavItem {
  to: string;
  label: string;
  icon: React.ComponentType<{ className?: string }>;
  badge?: string;
}

export interface SuperadminNavGroup {
  id: string;
  title: string;
  items: SuperadminNavItem[];
}

export const SUPERADMIN_NAV_GROUPS: SuperadminNavGroup[] = [
  {
    id: 'overview',
    title: 'Overview',
    items: [
      { to: '/superadmin/dashboard', label: FEATURE_NAMES.adminDashboard, icon: LayoutDashboard },
    ],
  },
  {
    id: 'governance',
    title: 'Governance',
    items: [
      { to: '/superadmin/users', label: FEATURE_NAMES.adminUsers, icon: Users },
      { to: '/superadmin/subscriptions', label: 'Subscriptions & Plans', icon: Crown },
    ],
  },
  {
    id: 'content',
    title: 'Content',
    items: [
      { to: '/superadmin/questions', label: FEATURE_NAMES.adminQuestions, icon: BookOpen },
      { to: '/superadmin/content', label: FEATURE_NAMES.adminContent, icon: Layers },
    ],
  },
  {
    id: 'operations',
    title: 'Operations',
    items: [
      { to: '/superadmin/assessments', label: FEATURE_NAMES.adminAssessments, icon: ClipboardCheck },
      {
        to: '/superadmin/monitoring/tests',
        label: 'Monitoring: Tests',
        icon: FileBarChart,
        badge: 'Live',
      },
      {
        to: '/superadmin/monitoring/submissions',
        label: 'Monitoring: Submissions',
        icon: Inbox,
        badge: 'Live',
      },
      {
        to: '/superadmin/monitoring/analytics',
        label: 'Monitoring: AI Results',
        icon: Brain,
        badge: 'Live',
      },
      {
        to: '/superadmin/monitoring/schedules',
        label: 'Monitoring: Schedules',
        icon: CalendarDays,
        badge: 'Live',
      },
    ],
  },
  {
    id: 'system',
    title: 'System',
    items: [
      { to: '/superadmin/ai-settings', label: FEATURE_NAMES.adminAiSettings, icon: Cpu },
    ],
  },
];

export const SuperadminPanel: React.FC = () => {
  const { user, superadminSession, logout } = useAuth();
  const navigate = useNavigate();
  const [drawerOpen, setDrawerOpen] = useState(false);
  const [loggingOut, setLoggingOut] = useState(false);

  const activeAdmin = user?.role === 'superadmin' ? user : superadminSession;
  const adminEmail = activeAdmin?.email || 'admin@eklavya.ai';
  const envLabel = String((import.meta as any).env?.MODE || 'development').toUpperCase();
  const isProd = envLabel === 'PRODUCTION';

  useEffect(() => {
    const onKeyDown = (e: KeyboardEvent) => {
      if (e.key === 'Escape' && drawerOpen) {
        setDrawerOpen(false);
      }
    };
    window.addEventListener('keydown', onKeyDown);
    return () => window.removeEventListener('keydown', onKeyDown);
  }, [drawerOpen]);

  const handleLogout = async () => {
    setLoggingOut(true);
    try {
      await logoutSuperAdmin();
    } catch {
      // Session still clears locally even if backend token already expired/revoked
    } finally {
      logout('superadmin');
      setLoggingOut(false);
      navigate('/superadmin/login', { replace: true });
    }
  };

  return (
    <div className="min-h-screen glass-page-bg text-[var(--color-text-primary)] flex flex-col">
      {/* Top Bar */}
      <header className="sticky top-0 z-40 h-16 border-b border-[var(--color-glass-border)] bg-white/80 backdrop-blur-xl px-3 sm:px-4 lg:px-6 flex items-center justify-between gap-2 sm:gap-3">
        <div className="flex items-center gap-2 sm:gap-3 min-w-0 flex-1">
          <button
            type="button"
            onClick={() => setDrawerOpen((prev) => !prev)}
            aria-expanded={drawerOpen}
            aria-controls="superadmin-sidebar"
            aria-label={drawerOpen ? 'Close navigation sidebar' : 'Open navigation sidebar'}
            className="lg:hidden shrink-0 min-w-[44px] min-h-[44px] inline-flex items-center justify-center rounded-xl border border-[var(--color-glass-border)] bg-white/70 text-[var(--color-text-primary)] cursor-pointer"
          >
            {drawerOpen ? <X className="w-5 h-5" /> : <Menu className="w-5 h-5" />}
          </button>

          <div className="flex items-center gap-2.5 min-w-0">
            <div className="w-9 h-9 shrink-0 rounded-xl bg-gradient-to-br from-[#8B5CF6] to-[#6D28D9] text-white flex items-center justify-center shadow-glow-purple">
              <ShieldCheck className="w-5 h-5" />
            </div>
            <div className="min-w-0">
              <div className="text-sm font-extrabold tracking-tight text-[var(--color-text-primary)] truncate">
                eKlAVYA Control Plane
              </div>
              <div className="hidden sm:block text-[11px] font-medium text-[var(--color-text-secondary)] truncate">
                SuperAdmin Portal
              </div>
            </div>
          </div>

          <span
            data-testid="env-badge"
            className={`hidden sm:inline-flex shrink-0 px-2.5 py-0.5 rounded-full text-[10px] font-bold uppercase tracking-wider border ${
              isProd
                ? 'bg-rose-500/10 text-rose-700 border-rose-500/30'
                : 'bg-[#8B5CF6]/12 text-[#6D28D9] border-[#8B5CF6]/30'
            }`}
          >
            {envLabel}
          </span>
        </div>

        <div className="flex items-center gap-2 sm:gap-3 shrink-0">
          <span
            data-testid="admin-email"
            className="hidden md:inline-block text-xs font-semibold font-mono text-[var(--color-text-secondary)] px-3 py-1.5 rounded-xl bg-white/70 border border-[var(--color-glass-border)]"
          >
            {adminEmail}
          </span>
          <button
            type="button"
            onClick={handleLogout}
            disabled={loggingOut}
            className="min-h-[44px] shrink-0 whitespace-nowrap inline-flex items-center gap-2 px-3 sm:px-3.5 py-2 rounded-xl text-xs font-bold border border-rose-500/30 bg-rose-500/10 text-rose-700 hover:bg-rose-500/20 transition-all cursor-pointer disabled:opacity-50"
          >
            <LogOut className="w-4 h-4" />
            <span>{loggingOut ? 'Signing out…' : 'Logout'}</span>
          </button>
        </div>
      </header>

      <div className="flex-1 flex max-w-[1600px] w-full mx-auto">
        {/* Mobile Drawer Backdrop */}
        {drawerOpen && (
          <div
            aria-hidden="true"
            onClick={() => setDrawerOpen(false)}
            className="fixed inset-0 top-16 z-20 bg-slate-950/30 backdrop-blur-xs lg:hidden"
          />
        )}

        {/* Sidebar Navigation */}
        <aside
          id="superadmin-sidebar"
          aria-label="SuperAdmin Sidebar Navigation"
          className={`${
            drawerOpen ? 'fixed inset-y-16 left-0 z-30 flex' : 'hidden lg:flex'
          } w-72 shrink-0 flex-col border-r border-[var(--color-glass-border)] bg-white/85 lg:bg-white/70 backdrop-blur-xl p-4 overflow-y-auto lg:sticky lg:top-16 lg:h-[calc(100vh-4rem)]`}
        >
          <nav aria-label="SuperAdmin Navigation" className="space-y-5">
            {SUPERADMIN_NAV_GROUPS.map((group) => (
              <div key={group.id}>
                <div className="px-3 mb-1.5 text-[10px] font-bold uppercase tracking-wider text-[var(--color-text-secondary)]">
                  {group.title}
                </div>
                <div className="space-y-1">
                  {group.items.map((item) => {
                    const Icon = item.icon;
                    return (
                      <NavLink
                        key={item.to}
                        to={item.to}
                        onClick={() => setDrawerOpen(false)}
                        className={({ isActive }) =>
                          `min-h-[44px] flex items-center justify-between gap-2 px-3 py-2 rounded-xl text-xs font-semibold transition-all ${
                            isActive
                              ? 'bg-[#8B5CF6]/15 text-[#5B21B6] border border-[#8B5CF6]/35 shadow-glow-purple font-bold'
                              : 'text-[var(--color-text-secondary)] hover:text-[var(--color-text-primary)] hover:bg-white/60 border border-transparent'
                          }`
                        }
                      >
                        <span className="flex items-center gap-2.5 min-w-0">
                          <Icon className="w-4 h-4 shrink-0" />
                          <span className="truncate">{item.label}</span>
                        </span>
                        {item.badge && (
                          <span className="px-1.5 py-0.5 rounded text-[9px] font-bold uppercase tracking-wider bg-emerald-500/15 text-emerald-700 border border-emerald-500/30">
                            {item.badge}
                          </span>
                        )}
                      </NavLink>
                    );
                  })}
                </div>
              </div>
            ))}
          </nav>
        </aside>

        {/* Main Workspace */}
        <main className="flex-1 min-w-0 p-4 lg:p-6 space-y-6">
          <SuperadminSecurityNotice />
          <Outlet />
        </main>
      </div>
    </div>
  );
};

export default SuperadminPanel;
