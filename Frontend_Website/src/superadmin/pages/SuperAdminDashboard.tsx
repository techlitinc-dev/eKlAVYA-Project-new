import React, { useEffect, useState, useCallback } from 'react';
import {
  Users,
  Award,
  IndianRupee,
  BookOpen,
  Layers,
  Building2,
  ListTree,
  FileBarChart,
  ClipboardList,
  Flame,
  Activity,
  RefreshCw,
  Zap,
} from 'lucide-react';
import { getOverview, toPanelError } from '../api';
import api from '../../lib/api';
import type { OverviewResponse } from '../types';
import { GlassCard } from '../../components/glass/GlassCard';
import { StatusPill } from '../../components/glass/StatusPill';
import { SkeletonLoader } from '../../components/glass/SkeletonLoader';
import { ErrorState } from '../../components/glass/ErrorState';

export const SuperAdminDashboard: React.FC = () => {
  const [data, setData] = useState<OverviewResponse | null>(null);
  const [seedingDemo, setSeedingDemo] = useState(false);
  const [seedMessage, setSeedMessage] = useState<string | null>(null);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);

  const fetchOverview = useCallback(async () => {
    setLoading(true);
    setError(null);
    try {
      const res = await getOverview();
      setData(res);
    } catch (err: unknown) {
      const panelErr = toPanelError(err);
      setError(panelErr.detail || panelErr.message);
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => {
    fetchOverview();
  }, [fetchOverview]);

  if (loading) {
    return (
      <div className="space-y-6">
        <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 gap-4">
          {Array.from({ length: 4 }).map((_, i) => (
            <SkeletonLoader key={i} height={110} className="w-full rounded-2xl" />
          ))}
        </div>
        <div className="grid grid-cols-2 sm:grid-cols-3 lg:grid-cols-4 gap-4">
          {Array.from({ length: 8 }).map((_, i) => (
            <SkeletonLoader key={i} height={90} className="w-full rounded-2xl" />
          ))}
        </div>
        <SkeletonLoader height={240} className="w-full rounded-2xl" />
      </div>
    );
  }

  if (error || !data) {
    return (
      <ErrorState
        title="Failed to Load Overview"
        message={error || 'An unexpected error occurred while fetching system overview data.'}
        onRetry={fetchOverview}
        retryLabel="Retry Overview Request"
      />
    );
  }

  const { kpis, distributions, active_concept_walls, system_health, recent_audit_logs } = data;

  // Max counts for distribution bar calculations
  const maxSubjectCount = Math.max(
    ...Object.values(distributions?.pyq_by_subject || {}),
    1
  );
  const maxExamCount = Math.max(
    ...Object.values(distributions?.pyq_by_exam || {}),
    1
  );

  return (
    <div className="space-y-8">
      {/* Top action row */}
      <div className="flex items-center justify-between">
        <div>
          <h2 className="text-xl font-extrabold text-white">System Governance Overview</h2>
          <p className="text-xs text-slate-400 mt-0.5">
            Real-time platform metrics, telemetry health, and audit trail
          </p>
        </div>
        <div className="flex items-center gap-2">
          <button
            type="button"
            onClick={async () => {
              setSeedingDemo(true);
              setSeedMessage(null);
              try {
                // Re-runs the demo seeding pipeline (parent + student + premium
                // subscription + micro-topics) and refreshes telemetry.
                const seedRes = await api.post('/api/superadmin/demo-session', { role: 'student' });
                await fetchOverview();
                const sid = seedRes.data?.active_session?.student_id || seedRes.data?.active_session?.child_id || 'active';
                setSeedMessage(`Demo session established (student: ${sid}). Live counts refreshed below.`);
              } catch (err: unknown) {
                setSeedMessage(`Seed trigger failed: ${toPanelError(err).message}`);
              } finally {
                setSeedingDemo(false);
                setTimeout(() => setSeedMessage(null), 6000);
              }
            }}
            disabled={seedingDemo}
            className="inline-flex items-center gap-2 px-3 py-1.5 rounded-xl border border-amber-500/40 bg-amber-500/10 hover:bg-amber-500/20 text-amber-300 text-xs font-semibold transition-colors cursor-pointer disabled:opacity-50"
          >
            <Zap className={`w-3.5 h-3.5 ${seedingDemo ? 'animate-pulse' : ''}`} />
            <span>{seedingDemo ? 'Seeding…' : '1-Click Demo Seed'}</span>
          </button>
          <button
            type="button"
            onClick={fetchOverview}
            className="inline-flex items-center gap-2 px-3 py-1.5 rounded-xl border border-slate-700 bg-slate-900/60 hover:bg-slate-800 text-slate-300 text-xs font-semibold transition-colors cursor-pointer"
          >
            <RefreshCw className="w-3.5 h-3.5" />
            <span>Refresh</span>
          </button>
        </div>
      </div>

      {seedMessage && (
        <div className="p-3 rounded-xl bg-amber-500/10 border border-amber-500/30 text-amber-200 text-xs">
          {seedMessage}
        </div>
      )}

      {/* 1. Headline KPIs (4 cards) */}
      <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 gap-4">
        <GlassCard className="p-5 border-slate-800 bg-slate-900/60 flex items-center justify-between">
          <div>
            <p className="text-xs font-semibold uppercase tracking-wider text-slate-400">Total Accounts</p>
            <p className="text-2xl font-black text-white mt-1">
              {(kpis.total_parents ?? 0) + (kpis.total_students ?? 0)}
            </p>
            <p className="text-[11px] text-slate-500 mt-0.5">
              {kpis.total_parents ?? 0} parents • {kpis.total_students ?? 0} students
            </p>
          </div>
          <div className="p-3 rounded-2xl bg-sky-500/10 border border-sky-500/30 text-sky-400">
            <Users className="w-6 h-6" />
          </div>
        </GlassCard>

        <GlassCard className="p-5 border-slate-800 bg-slate-900/60 flex items-center justify-between">
          <div>
            <p className="text-xs font-semibold uppercase tracking-wider text-slate-400">Active Premium</p>
            <p className="text-2xl font-black text-emerald-400 mt-1">
              {kpis.active_premium_subscriptions ?? 0}
            </p>
            <p className="text-[11px] text-emerald-500/80 mt-0.5">Paid subscriptions</p>
          </div>
          <div className="p-3 rounded-2xl bg-emerald-500/10 border border-emerald-500/30 text-emerald-400">
            <Award className="w-6 h-6" />
          </div>
        </GlassCard>

        <GlassCard className="p-5 border-slate-800 bg-slate-900/60 flex items-center justify-between">
          <div>
            <p className="text-xs font-semibold uppercase tracking-wider text-slate-400">Total Revenue</p>
            <p className="text-2xl font-black text-amber-300 mt-1">
              ₹{(kpis.total_revenue_inr ?? 0).toLocaleString('en-IN')}
            </p>
            <p className="text-[11px] text-amber-400/80 mt-0.5">Calculated in INR</p>
          </div>
          <div className="p-3 rounded-2xl bg-amber-500/10 border border-amber-500/30 text-amber-400">
            <IndianRupee className="w-6 h-6" />
          </div>
        </GlassCard>

        <GlassCard className="p-5 border-slate-800 bg-slate-900/60 flex items-center justify-between">
          <div>
            <p className="text-xs font-semibold uppercase tracking-wider text-slate-400">Content Pool</p>
            <p className="text-2xl font-black text-violet-300 mt-1">
              {(kpis.total_pyq_questions ?? 0) + (kpis.total_flashcards ?? 0)}
            </p>
            <p className="text-[11px] text-violet-400/80 mt-0.5">
              {kpis.total_pyq_questions ?? 0} PYQs • {kpis.total_flashcards ?? 0} Cards
            </p>
          </div>
          <div className="p-3 rounded-2xl bg-violet-500/10 border border-violet-500/30 text-violet-400">
            <BookOpen className="w-6 h-6" />
          </div>
        </GlassCard>
      </div>

      {/* 2. Secondary KPIs Grid (8 cards) */}
      <div>
        <h3 className="text-xs font-semibold uppercase tracking-wider text-slate-400 mb-3">
          Secondary Domain Telemetry
        </h3>
        <div className="grid grid-cols-2 sm:grid-cols-4 gap-3">
          <GlassCard className="p-3.5 border-slate-800/80 bg-slate-900/40">
            <div className="flex items-center gap-2 text-slate-400 mb-1">
              <Layers className="w-3.5 h-3.5 text-sky-400" />
              <span className="text-[11px] uppercase tracking-wide">NCERT Modules</span>
            </div>
            <p className="text-lg font-bold text-white">{kpis.total_ncert_modules ?? 0}</p>
          </GlassCard>

          <GlassCard className="p-3.5 border-slate-800/80 bg-slate-900/40">
            <div className="flex items-center gap-2 text-slate-400 mb-1">
              <Building2 className="w-3.5 h-3.5 text-emerald-400" />
              <span className="text-[11px] uppercase tracking-wide">Colleges Tracked</span>
            </div>
            <p className="text-lg font-bold text-white">{kpis.total_colleges_tracked ?? 0}</p>
          </GlassCard>

          <GlassCard className="p-3.5 border-slate-800/80 bg-slate-900/40">
            <div className="flex items-center gap-2 text-slate-400 mb-1">
              <ListTree className="w-3.5 h-3.5 text-violet-400" />
              <span className="text-[11px] uppercase tracking-wide">Syllabus Topics</span>
            </div>
            <p className="text-lg font-bold text-white">{kpis.syllabus_micro_topics ?? 0}</p>
          </GlassCard>

          <GlassCard className="p-3.5 border-slate-800/80 bg-slate-900/40">
            <div className="flex items-center gap-2 text-slate-400 mb-1">
              <Flame className="w-3.5 h-3.5 text-amber-400" />
              <span className="text-[11px] uppercase tracking-wide">Concept Walls</span>
            </div>
            <p className="text-lg font-bold text-amber-300">{kpis.active_concept_walls ?? 0}</p>
          </GlassCard>

          <GlassCard className="p-3.5 border-slate-800/80 bg-slate-900/40">
            <div className="flex items-center gap-2 text-slate-400 mb-1">
              <FileBarChart className="w-3.5 h-3.5 text-indigo-400" />
              <span className="text-[11px] uppercase tracking-wide">Custom Tests</span>
            </div>
            <p className="text-lg font-bold text-white">{kpis.custom_tests_generated ?? 0}</p>
          </GlassCard>

          <GlassCard className="p-3.5 border-slate-800/80 bg-slate-900/40">
            <div className="flex items-center gap-2 text-slate-400 mb-1">
              <ClipboardList className="w-3.5 h-3.5 text-pink-400" />
              <span className="text-[11px] uppercase tracking-wide">Assignments</span>
            </div>
            <p className="text-lg font-bold text-white">{kpis.homework_assignments ?? 0}</p>
          </GlassCard>

          <GlassCard className="p-3.5 border-slate-800/80 bg-slate-900/40">
            <div className="flex items-center gap-2 text-slate-400 mb-1">
              <Users className="w-3.5 h-3.5 text-cyan-400" />
              <span className="text-[11px] uppercase tracking-wide">Total Parents</span>
            </div>
            <p className="text-lg font-bold text-white">{kpis.total_parents ?? 0}</p>
          </GlassCard>

          <GlassCard className="p-3.5 border-slate-800/80 bg-slate-900/40">
            <div className="flex items-center gap-2 text-slate-400 mb-1">
              <Users className="w-3.5 h-3.5 text-teal-400" />
              <span className="text-[11px] uppercase tracking-wide">Total Students</span>
            </div>
            <p className="text-lg font-bold text-white">{kpis.total_students ?? 0}</p>
          </GlassCard>
        </div>
      </div>

      {/* 3. Distribution Bars */}
      <div className="grid grid-cols-1 lg:grid-cols-2 gap-6">
        <GlassCard className="p-5 border-slate-800 bg-slate-900/50">
          <h3 className="text-sm font-bold text-white mb-4">PYQ Distribution by Subject</h3>
          <div className="space-y-3">
            {Object.entries(distributions?.pyq_by_subject || {}).map(([subject, count]) => {
              const pct = Math.round((count / maxSubjectCount) * 100);
              return (
                <div key={subject}>
                  <div className="flex justify-between text-xs mb-1">
                    <span className="text-slate-300 font-medium">{subject}</span>
                    <span className="text-slate-400 font-mono">{count} Qs</span>
                  </div>
                  <div className="w-full h-2.5 rounded-full bg-slate-800 overflow-hidden">
                    <div
                      className="h-full rounded-full bg-gradient-to-r from-sky-500 to-indigo-500 transition-all duration-500"
                      style={{ width: `${pct}%` }}
                    />
                  </div>
                </div>
              );
            })}
          </div>
        </GlassCard>

        <GlassCard className="p-5 border-slate-800 bg-slate-900/50">
          <h3 className="text-sm font-bold text-white mb-4">PYQ Distribution by Exam</h3>
          <div className="space-y-3">
            {Object.entries(distributions?.pyq_by_exam || {}).map(([exam, count]) => {
              const pct = Math.round((count / maxExamCount) * 100);
              return (
                <div key={exam}>
                  <div className="flex justify-between text-xs mb-1">
                    <span className="text-slate-300 font-medium">{exam}</span>
                    <span className="text-slate-400 font-mono">{count} Qs</span>
                  </div>
                  <div className="w-full h-2.5 rounded-full bg-slate-800 overflow-hidden">
                    <div
                      className="h-full rounded-full bg-gradient-to-r from-emerald-500 to-teal-500 transition-all duration-500"
                      style={{ width: `${pct}%` }}
                    />
                  </div>
                </div>
              );
            })}
          </div>
        </GlassCard>
      </div>

      {/* 4. Active Concept Walls */}
      <GlassCard className="p-5 border-slate-800 bg-slate-900/50">
        <div className="flex items-center gap-2 mb-4">
          <Flame className="w-4 h-4 text-amber-400" />
          <h3 className="text-sm font-bold text-white">Active Concept Walls</h3>
        </div>
        {(!active_concept_walls || active_concept_walls.length === 0) ? (
          <p className="text-xs text-slate-400 italic py-2">No active Concept Walls</p>
        ) : (
          <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 gap-3">
            {active_concept_walls.map((wall, idx) => (
              <div
                key={idx}
                className="p-3 rounded-xl border border-amber-500/30 bg-amber-950/20 text-xs space-y-1"
              >
                <div className="flex items-center justify-between">
                  <span className="font-bold text-amber-200">{wall.student_name}</span>
                  <StatusPill status="FAILED" label="LOCKED" />
                </div>
                <p className="text-slate-300 font-medium">{wall.topic_name}</p>
                <p className="text-[10px] text-slate-500 font-mono">ID: {wall.child_id}</p>
              </div>
            ))}
          </div>
        )}
      </GlassCard>

      {/* 5. System Health Row */}
      <GlassCard className="p-5 border-slate-800 bg-slate-900/50">
        <div className="flex items-center gap-2 mb-4">
          <Activity className="w-4 h-4 text-emerald-400" />
          <h3 className="text-sm font-bold text-white">System Health &amp; Subsystems</h3>
        </div>
        <div className="flex flex-wrap gap-3">
          {system_health &&
            Object.entries(system_health).map(([service, status]) => (
              <div
                key={service}
                className="flex items-center gap-2 px-3 py-2 rounded-xl border border-slate-800 bg-slate-950/60"
              >
                <span className="text-xs text-slate-300 font-mono">{service}</span>
                <StatusPill
                  status={status.includes('healthy') || status.includes('connected') || status.includes('operational') ? 'COMPLETED' : 'INFO'}
                  label={status}
                />
              </div>
            ))}
        </div>
      </GlassCard>

      {/* 6. Recent Audit Logs */}
      <GlassCard className="p-5 border-slate-800 bg-slate-900/50">
        <h3 className="text-sm font-bold text-white mb-4">Recent Server Audit Trail</h3>
        <div className="overflow-x-auto rounded-xl border border-slate-800">
          <table className="w-full text-left text-xs text-slate-300">
            <thead className="bg-slate-950/80 text-slate-400 uppercase tracking-wider">
              <tr>
                <th scope="col" className="px-4 py-3">Timestamp</th>
                <th scope="col" className="px-4 py-3">Actor</th>
                <th scope="col" className="px-4 py-3">Action</th>
                <th scope="col" className="px-4 py-3">Detail</th>
              </tr>
            </thead>
            <tbody className="divide-y divide-slate-800">
              {(!recent_audit_logs || recent_audit_logs.length === 0) ? (
                <tr>
                  <td colSpan={4} className="px-4 py-6 text-center text-slate-500 italic">
                    No recent audit entries
                  </td>
                </tr>
              ) : (
                recent_audit_logs.map((log, idx) => (
                  <tr key={idx} className="hover:bg-slate-900/40">
                    <td className="px-4 py-2.5 font-mono text-slate-400 whitespace-nowrap">
                      {new Date(log.timestamp).toLocaleString()}
                    </td>
                    <td className="px-4 py-2.5 font-medium text-slate-200">{log.actor}</td>
                    <td className="px-4 py-2.5 whitespace-nowrap">
                      <StatusPill status="INFO" label={log.action} />
                    </td>
                    <td className="px-4 py-2.5 text-slate-300">{log.detail}</td>
                  </tr>
                ))
              )}
            </tbody>
          </table>
        </div>
      </GlassCard>
    </div>
  );
};

export default SuperAdminDashboard;
