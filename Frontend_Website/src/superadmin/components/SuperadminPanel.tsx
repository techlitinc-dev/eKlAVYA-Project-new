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
} from 'lucide-react';
import { SuperadminSecurityNotice } from './SuperadminSecurityNotice';

interface NavItem {
  to: string;
  label: string;
  icon: React.ComponentType<{ className?: string }>;
  isBlocked?: boolean;
}

const GOVERNANCE_NAV_ITEMS: NavItem[] = [
  { to: '/superadmin/dashboard', label: 'Dashboard', icon: LayoutDashboard },
  { to: '/superadmin/users', label: 'Users & Subscriptions', icon: Users },
  { to: '/superadmin/questions', label: 'PYQ CMS', icon: BookOpen },
  { to: '/superadmin/content', label: 'Content (RFC & Colleges)', icon: Layers },
  { to: '/superadmin/assessments', label: 'Assessments', icon: ClipboardCheck },
  { to: '/superadmin/ai-settings', label: 'AI Settings', icon: Cpu },
];

const MONITORING_NAV_ITEMS: NavItem[] = [
  { to: '/superadmin/monitoring/tests', label: 'Tests', icon: FileBarChart, isBlocked: true },
  { to: '/superadmin/monitoring/submissions', label: 'Submissions', icon: Inbox, isBlocked: true },
  { to: '/superadmin/monitoring/ai-results', label: 'AI Results', icon: Brain, isBlocked: true },
  { to: '/superadmin/monitoring/schedules', label: 'Schedules', icon: CalendarDays, isBlocked: true },
];

export const SuperadminPanel: React.FC = () => {
  const location = useLocation();

  return (
    <div className="max-w-7xl mx-auto space-y-6 pb-12">
      {/* 1. Mandatory Non-Dismissible Security Warning Banner */}
      <SuperadminSecurityNotice />

      {/* 2. SuperAdmin Section Navigation Bar */}
      <div className="p-3 rounded-2xl border border-slate-800 bg-slate-900/70 backdrop-blur-md space-y-3">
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
                        ? 'bg-amber-500/20 text-amber-300 border border-amber-500/40 shadow-sm'
                        : 'text-slate-400 hover:text-slate-200 hover:bg-slate-800/60 border border-transparent'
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

        {/* Workflow Monitoring Tabs (Blocked per Gap #8) */}
        <div className="pt-2 border-t border-slate-800/80">
          <div className="flex items-center justify-between px-3 mb-1.5">
            <span className="text-[10px] font-bold uppercase tracking-wider text-amber-400">
              Workflow Monitoring (Blocked — Gap #8)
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
                        ? 'bg-amber-500/25 text-amber-200 border border-amber-500/50 shadow-sm'
                        : 'text-slate-400 hover:text-slate-200 hover:bg-slate-800/60 border border-transparent'
                    }`
                  }
                >
                  <Icon className="w-3.5 h-3.5 shrink-0" />
                  <span>{item.label}</span>
                  <span className="px-1.5 py-0.2 rounded text-[9px] font-bold uppercase tracking-wider bg-amber-500/20 text-amber-400 border border-amber-500/30">
                    Blocked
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
