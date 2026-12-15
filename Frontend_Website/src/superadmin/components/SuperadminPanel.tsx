import React from 'react';
import { NavLink, Outlet, useLocation } from 'react-router-dom';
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
} from 'lucide-react';
import { FEATURE_NAMES } from '../../lib/featureNames';
import { SuperadminSecurityNotice } from './SuperadminSecurityNotice';

interface NavItem {
  to: string;
  label: string;
  icon: React.ComponentType<{ className?: string }>;
}

const GOVERNANCE_NAV_ITEMS: NavItem[] = [
  { to: '/superadmin/dashboard', label: FEATURE_NAMES.adminDashboard, icon: LayoutDashboard },
  { to: '/superadmin/users', label: FEATURE_NAMES.adminUsers, icon: Users },
  { to: '/superadmin/subscriptions', label: 'Subscriptions & Plans', icon: Crown },
  { to: '/superadmin/questions', label: FEATURE_NAMES.adminQuestions, icon: BookOpen },
  { to: '/superadmin/content', label: FEATURE_NAMES.adminContent, icon: Layers },
  { to: '/superadmin/assessments', label: FEATURE_NAMES.adminAssessments, icon: ClipboardCheck },
  { to: '/superadmin/ai-settings', label: FEATURE_NAMES.adminAiSettings, icon: Cpu },
];

const MONITORING_NAV_ITEMS: NavItem[] = [
  { to: '/superadmin/monitoring/tests', label: FEATURE_NAMES.adminTestsMonitoring, icon: FileBarChart },
  { to: '/superadmin/monitoring/submissions', label: FEATURE_NAMES.adminSubmissionsMonitoring, icon: Inbox },
  { to: '/superadmin/monitoring/ai-results', label: FEATURE_NAMES.adminAiResultsMonitoring, icon: Brain },
  { to: '/superadmin/monitoring/schedules', label: FEATURE_NAMES.adminSchedulesMonitoring, icon: CalendarDays },
];

export const SuperadminPanel: React.FC = () => {
  const location = useLocation();

  return (
    <div className="max-w-7xl mx-auto space-y-6 pb-12">
      {/* 1. Mandatory Non-Dismissible Security Warning Banner */}
      <SuperadminSecurityNotice />

      {/* 2. SuperAdmin Section Navigation Bar */}
      <div className="p-3 rounded-2xl glass-panel space-y-3">
        {/* Core Governance Tabs */}
        <div>
          <div className="text-[10px] font-bold uppercase tracking-wider text-slate-500 px-3 mb-1.5">
            Core Governance
          </div>
          <nav
            aria-label="Core Governance Navigation"
            className="flex flex-wrap items-center gap-1.5"
          >
            {GOVERNANCE_NAV_ITEMS.map((item) => {
              const Icon = item.icon;
              return (
                <NavLink
                  key={item.to}
                  to={item.to}
                  className={({ isActive }) =>
                    `inline-flex items-center gap-2 px-3.5 py-2 rounded-xl text-xs font-bold transition-all ${
                      isActive
                        ? 'bg-[var(--color-primary)]/12 text-[var(--color-primary-strong)] border border-[var(--color-primary)]/35 shadow-glow-purple'
                        : 'text-slate-400 hover:text-slate-200 hover:bg-[var(--color-pressed-overlay)] border border-transparent'
                    }`
                  }
                >
                  <Icon className="w-4 h-4 shrink-0" />
                  <span>{item.label}</span>
                </NavLink>
              );
            })}
          </nav>
        </div>

        {/* Workflow Monitoring Tabs (GAP-025: connected to live endpoints) */}
        <div className="pt-2 border-t border-[var(--color-glass-border)]">
          <div className="flex items-center justify-between px-3 mb-1.5">
            <span className="text-[10px] font-bold uppercase tracking-wider text-emerald-400">
              Workflow Monitoring (Live)
            </span>
          </div>
          <nav
            aria-label="Workflow Monitoring Navigation"
            className="flex flex-wrap items-center gap-1.5"
          >
            {MONITORING_NAV_ITEMS.map((item) => {
              const Icon = item.icon;
              return (
                <NavLink
                  key={item.to}
                  to={item.to}
                  className={({ isActive }) =>
                    `inline-flex items-center gap-2 px-3 py-1.5 rounded-xl text-xs font-semibold transition-all ${
                      isActive
                        ? 'bg-emerald-500/20 text-emerald-200 border border-emerald-500/40 shadow-sm'
                        : 'text-slate-400 hover:text-slate-200 hover:bg-slate-800/60 border border-transparent'
                    }`
                  }
                >
                  <Icon className="w-3.5 h-3.5 shrink-0" />
                  <span>{item.label}</span>
                  <span className="px-1.5 py-0.2 rounded text-[9px] font-bold uppercase tracking-wider bg-emerald-500/15 text-emerald-300 border border-emerald-500/30">
                    Live
                  </span>
                </NavLink>
              );
            })}
          </nav>
        </div>
      </div>

      {/* 3. Section Content */}
      <main className="w-full">
        <Outlet />
      </main>
    </div>
  );
};

export default SuperadminPanel;
