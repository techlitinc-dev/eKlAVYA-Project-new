import React, { useCallback, useEffect, useRef, useState } from 'react';
import { Link } from 'react-router-dom';
import {
  Activity,
  Award,
  BookOpen,
  Building2,
  ClipboardList,
  Database,
  FileBarChart,
  Flame,
  IndianRupee,
  Layers,
  ListTree,
  RefreshCw,
  Users,
  Zap,
} from 'lucide-react';
import {
  createDemoSession,
  getOverview,
  toPanelError,
} from '../api';
import {
  formatAbsoluteIso,
  formatInr,
  formatRelativeTime,
} from '../format';
import type {
  DemoSessionRequest,
  DemoSessionResponse,
  OverviewResponse,
  PanelError,
} from '../types';
import {
  normalizeSession,
  useAuth,
  type UserRole,
  type UserSession,
} from '../../context/AuthContext';
import { GlassCard } from '../../components/glass/GlassCard';
import { StatusPill, type StatusPillType } from '../../components/glass/StatusPill';
import { SkeletonLoader } from '../../components/glass/SkeletonLoader';
import { ErrorState } from '../../components/glass/ErrorState';
import { Soft3DIcon } from '../../components/Soft3DIcon';

export const OVERVIEW_POLL_INTERVAL_MS = 60_000;

export type OverviewFetcher = (options?: {
  signal?: AbortSignal;
}) => Promise<OverviewResponse>;

export type DemoSessionCreator = (
  req: DemoSessionRequest
) => Promise<DemoSessionResponse>;

/**
 * Counts up smoothly on client mounts/updates while rendering exact target
 * values immediately during SSR and when reduced motion is preferred.
 */
export function useCountUp(target: number, durationMs = 550): number {
  const safeTarget = Number.isFinite(target) ? target : 0;
  const isBrowserWithRaf =
    typeof window !== 'undefined' && typeof window.requestAnimationFrame === 'function';

  const [display, setDisplay] = useState<number>(() => (isBrowserWithRaf ? 0 : safeTarget));
  const prevRef = useRef<number>(isBrowserWithRaf ? 0 : safeTarget);

  useEffect(() => {
    if (!isBrowserWithRaf) {
      setDisplay(safeTarget);
      prevRef.current = safeTarget;
      return;
    }

    const reducedMotion = window.matchMedia?.('(prefers-reduced-motion: reduce)')?.matches;
    if (reducedMotion || durationMs <= 0) {
      setDisplay(safeTarget);
      prevRef.current = safeTarget;
      return;
    }

    const from = prevRef.current;
    if (from === safeTarget) {
      setDisplay(safeTarget);
      return;
    }

    const startTime = performance.now();
    let rafId = 0;

    const step = (now: number) => {
      const progress = Math.min(1, (now - startTime) / durationMs);
      const eased = 1 - Math.pow(1 - progress, 3);
      const next = from + (safeTarget - from) * eased;
      setDisplay(next);
      if (progress < 1) {
        rafId = window.requestAnimationFrame(step);
      } else {
        setDisplay(safeTarget);
        prevRef.current = safeTarget;
      }
    };

    rafId = window.requestAnimationFrame(step);
    return () => {
      if (rafId) window.cancelAnimationFrame(rafId);
    };
  }, [safeTarget, durationMs, isBrowserWithRaf]);

  return display;
}

const CountUpValue: React.FC<{
  value: number;
  formatter?: (val: number) => string;
}> = ({ value, formatter }) => {
  const animated = useCountUp(value);
  if (formatter) {
    return <>{formatter(animated)}</>;
  }
  return <>{Math.round(animated).toLocaleString('en-IN')}</>;
};

export function mapHealthStatusToPill(rawStatus: string): StatusPillType {
  const normalized = String(rawStatus || '').toLowerCase();
  if (
    normalized.includes('healthy') ||
    normalized.includes('connected') ||
    normalized.includes('operational') ||
    normalized.includes('ready') ||
    normalized === 'ok' ||
    normalized === 'up'
  ) {
    return 'COMPLETED';
  }
  if (
    normalized.includes('degraded') ||
    normalized.includes('warming') ||
    normalized.includes('fallback') ||
    normalized.includes('memory')
  ) {
    return 'PENDING';
  }
  if (
    normalized.includes('down') ||
    normalized.includes('error') ||
    normalized.includes('unhealthy') ||
    normalized.includes('disconnected') ||
    normalized.includes('failed')
  ) {
    return 'FAILED';
  }
  return 'INFO';
}

export function formatErrorBannerMessage(err: PanelError): string {
  const codeParts = [err.code, err.status ? `HTTP ${err.status}` : null]
    .filter(Boolean)
    .join(' · ');
  const detail = err.detail || err.message || 'Unable to load executive overview telemetry.';
  return codeParts ? `[${codeParts}] ${detail}` : detail;
}

export interface DemoActivationDeps {
  creator: DemoSessionCreator;
  selectedExam: string;
  loginRole: (role: UserRole, session: UserSession) => void;
  switchActiveRole?: (role: UserRole) => void;
  preserveSuperadminTabRole?: boolean;
}

export interface DemoActivationResult {
  ok: boolean;
  role: 'student' | 'parent';
  message: string;
  targetPath: string;
}

/**
 * Triggers POST /api/superadmin/demo-session and stores the activated demo
 * role session in AuthContext while keeping the active SuperAdmin tab session intact.
 */
export async function activateDemoSession(
  role: 'student' | 'parent',
  deps: DemoActivationDeps
): Promise<DemoActivationResult> {
  const res = await deps.creator({ role });
  const rawSession = res.active_session as UserSession | undefined;
  if (rawSession && rawSession.token) {
    const normalized = normalizeSession({ ...rawSession, role }, deps.selectedExam);
    deps.loginRole(role, normalized);
    if (deps.preserveSuperadminTabRole && deps.switchActiveRole) {
      deps.switchActiveRole('superadmin');
    }
  }
  const accountId =
    res.active_session?.student_id ||
    res.active_session?.child_id ||
    res.active_session?.parent_id ||
    'active';
  const label = role === 'student' ? 'Student' : 'Parent';
  const targetPath = role === 'student' ? '/dashboard' : '/parent';
  return {
    ok: true,
    role,
    message: `Demo ${label} role activated (ID: ${accountId}).`,
    targetPath,
  };
}

/**
 * Starts a 60-second AbortController-managed polling interval and returns a cleanup fn.
 */
export function startOverviewPolling(
  onPoll: (signal: AbortSignal) => Promise<void> | void,
  intervalMs: number = OVERVIEW_POLL_INTERVAL_MS
): () => void {
  let controller = new AbortController();

  const runTick = () => {
    controller.abort();
    controller = new AbortController();
    void onPoll(controller.signal);
  };

  runTick();
  const timer = setInterval(runTick, intervalMs);

  return () => {
    clearInterval(timer);
    controller.abort();
  };
}

export interface SuperAdminDashboardProps {
  initialData?: OverviewResponse | null;
  initialError?: PanelError | null;
  initialLoading?: boolean;
  overviewFetcher?: OverviewFetcher;
  demoSessionCreator?: DemoSessionCreator;
  pollIntervalMs?: number;
}

export const SuperAdminDashboard: React.FC<SuperAdminDashboardProps> = ({
  initialData = null,
  initialError = null,
  initialLoading,
  overviewFetcher = getOverview,
  demoSessionCreator = createDemoSession,
  pollIntervalMs = OVERVIEW_POLL_INTERVAL_MS,
}) => {
  const { loginRole, switchActiveRole, superadminSession, selectedExam } = useAuth();

  const [data, setData] = useState<OverviewResponse | null>(initialData);
  const [loading, setLoading] = useState<boolean>(
    initialLoading ?? (!initialData && !initialError)
  );
  const [error, setError] = useState<PanelError | null>(initialError);
  const [refreshing, setRefreshing] = useState<boolean>(false);
  const [demoLoadingRole, setDemoLoadingRole] = useState<'student' | 'parent' | null>(null);
  const [demoToast, setDemoToast] = useState<DemoActivationResult | null>(null);
  const [demoError, setDemoError] = useState<string | null>(null);
  const manualControllerRef = useRef<AbortController | null>(null);
  const toastTimerRef = useRef<ReturnType<typeof setTimeout> | null>(null);

  const loadOverview = useCallback(
    async (signal?: AbortSignal, options?: { silent?: boolean }) => {
      if (!options?.silent) {
        setLoading((prev) => (data ? prev : true));
      }
      setRefreshing(true);
      try {
        const res = await overviewFetcher({ signal });
        if (signal?.aborted) return;
        setData(res);
        setError(null);
      } catch (err: unknown) {
        if (signal?.aborted || (err as any)?.name === 'CanceledError') return;
        const panelErr = toPanelError(err);
        setError(panelErr);
      } finally {
        if (!signal?.aborted) {
          setLoading(false);
          setRefreshing(false);
        }
      }
    },
    [overviewFetcher, data]
  );

  const handleManualRefresh = useCallback(() => {
    manualControllerRef.current?.abort();
    const controller = new AbortController();
    manualControllerRef.current = controller;
    void loadOverview(controller.signal, { silent: false });
  }, [loadOverview]);

  useEffect(() => {
    if (initialData || initialError) {
      return undefined;
    }
    const stopPolling = startOverviewPolling(
      (signal) => loadOverview(signal, { silent: Boolean(data) }),
      pollIntervalMs
    );
    return () => {
      stopPolling();
      manualControllerRef.current?.abort();
      if (toastTimerRef.current) clearTimeout(toastTimerRef.current);
    };
    // Run once on mount cleanly without tearing down polling when data state updates.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [overviewFetcher, pollIntervalMs]);

  const handleDemoTrigger = async (role: 'student' | 'parent') => {
    setDemoLoadingRole(role);
    setDemoError(null);
    if (toastTimerRef.current) clearTimeout(toastTimerRef.current);

    try {
      const outcome = await activateDemoSession(role, {
        creator: demoSessionCreator,
        selectedExam,
        loginRole,
        switchActiveRole,
        preserveSuperadminTabRole: Boolean(superadminSession?.token),
      });
      setDemoToast(outcome);
      void handleManualRefresh();
      toastTimerRef.current = setTimeout(() => setDemoToast(null), 8000);
    } catch (err: unknown) {
      const panelErr = toPanelError(err);
      setDemoError(formatErrorBannerMessage(panelErr));
    } finally {
      setDemoLoadingRole(null);
    }
  };

  if (loading && !data) {
    return (
      <div className="space-y-6" data-testid="dashboard-skeletons">
        <div className="flex flex-wrap items-center justify-between gap-3">
          <SkeletonLoader height={44} className="w-64 rounded-xl" />
          <SkeletonLoader height={44} className="w-72 rounded-xl" />
        </div>
        <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 gap-4">
          {Array.from({ length: 8 }).map((_, i) => (
            <SkeletonLoader key={i} height={108} className="w-full rounded-2xl" />
          ))}
        </div>
        <div className="grid grid-cols-1 lg:grid-cols-2 gap-6">
          <SkeletonLoader height={220} className="w-full rounded-2xl" />
          <SkeletonLoader height={220} className="w-full rounded-2xl" />
        </div>
        <SkeletonLoader height={130} className="w-full rounded-2xl" />
        <SkeletonLoader height={240} className="w-full rounded-2xl" />
      </div>
    );
  }

  if (error && !data) {
    return (
      <GlassCard className="p-6 soft-3d-card">
        <ErrorState
          title={
            error.status
              ? `Overview Unavailable (HTTP ${error.status})`
              : 'Failed to Load Overview'
          }
          message={formatErrorBannerMessage(error)}
          onRetry={handleManualRefresh}
          retryLabel="Retry Overview Request"
        />
      </GlassCard>
    );
  }

  if (!data) {
    return (
      <GlassCard className="p-6 soft-3d-card">
        <ErrorState
          title="Overview Telemetry Missing"
          message="No executive overview snapshot was returned by the server."
          onRetry={handleManualRefresh}
          retryLabel="Retry Overview Request"
        />
      </GlassCard>
    );
  }

  const { kpis, distributions, active_concept_walls, system_health, recent_audit_logs, timestamp } =
    data;

  const subjectEntries = Object.entries(distributions?.pyq_by_subject || {});
  const examEntries = Object.entries(distributions?.pyq_by_exam || {});
  const maxSubjectCount = Math.max(...subjectEntries.map(([, v]) => Number(v) || 0), 1);
  const maxExamCount = Math.max(...examEntries.map(([, v]) => Number(v) || 0), 1);

  const healthDeps = Object.entries(system_health || {}).filter(
    ([key]) => key !== 'storage_backend'
  );
  const auditTail = (recent_audit_logs || []).slice(0, 20);

  const kpiCards: Array<{
    key: string;
    label: string;
    value: number;
    formatter?: (n: number) => string;
    subtext: string;
    tone: 'lavender' | 'mint' | 'amber' | 'rose';
    icon: React.ReactNode;
  }> = [
    {
      key: 'total_students',
      label: 'Total Students',
      value: kpis.total_students ?? 0,
      subtext: 'Registered learners',
      tone: 'lavender',
      icon: <Users />,
    },
    {
      key: 'total_parents',
      label: 'Total Parents',
      value: kpis.total_parents ?? 0,
      subtext: 'Linked guardians',
      tone: 'lavender',
      icon: <Users />,
    },
    {
      key: 'active_premium',
      label: 'Active Premium',
      value: kpis.active_premium_subscriptions ?? 0,
      subtext: 'Paid subscriptions',
      tone: 'mint',
      icon: <Award />,
    },
    {
      key: 'total_revenue',
      label: 'Total Revenue',
      value: kpis.total_revenue_inr ?? 0,
      formatter: formatInr,
      subtext: 'Cumulative INR billed',
      tone: 'amber',
      icon: <IndianRupee />,
    },
    {
      key: 'total_pyq',
      label: 'PYQ Questions',
      value: kpis.total_pyq_questions ?? 0,
      subtext: 'Indexed bank items',
      tone: 'rose',
      icon: <BookOpen />,
    },
    {
      key: 'total_flashcards',
      label: 'Flashcards',
      value: kpis.total_flashcards ?? 0,
      subtext: 'Active study deck cards',
      tone: 'mint',
      icon: <Layers />,
    },
    {
      key: 'custom_tests',
      label: 'Custom Tests',
      value: kpis.custom_tests_generated ?? 0,
      subtext: 'AI & mock assessments',
      tone: 'lavender',
      icon: <FileBarChart />,
    },
    {
      key: 'concept_walls',
      label: 'Concept Walls',
      value: kpis.active_concept_walls ?? 0,
      subtext: 'Active intervention locks',
      tone: 'amber',
      icon: <Flame />,
    },
  ];

  return (
    <div className="space-y-6">
      {/* Top Action Header */}
      <div className="flex flex-wrap items-center justify-between gap-4">
        <div>
          <h2 className="text-xl font-extrabold text-[var(--color-text-primary)] tracking-tight">
            Executive Telemetry Overview
          </h2>
          <p className="text-xs text-[var(--color-text-secondary)] mt-0.5 flex items-center gap-2">
            <span>Auto-refreshes every 60s</span>
            {timestamp && (
              <>
                <span aria-hidden="true">•</span>
                <span title={formatAbsoluteIso(timestamp)}>
                  Snapshot updated {formatRelativeTime(timestamp)}
                </span>
              </>
            )}
          </p>
        </div>

        <div className="flex flex-wrap items-center gap-2">
          <button
            type="button"
            onClick={() => handleDemoTrigger('student')}
            disabled={demoLoadingRole !== null}
            className="min-h-[44px] inline-flex items-center gap-2 px-3.5 py-2 rounded-xl border border-[#8B5CF6]/35 bg-[#8B5CF6]/10 hover:bg-[#8B5CF6]/18 text-[#5B21B6] text-xs font-bold transition-colors cursor-pointer disabled:opacity-50"
          >
            <Zap className={`w-3.5 h-3.5 ${demoLoadingRole === 'student' ? 'animate-pulse' : ''}`} />
            <span>{demoLoadingRole === 'student' ? 'Activating…' : '1-Click Demo Student'}</span>
          </button>

          <button
            type="button"
            onClick={() => handleDemoTrigger('parent')}
            disabled={demoLoadingRole !== null}
            className="min-h-[44px] inline-flex items-center gap-2 px-3.5 py-2 rounded-xl border border-[#059669]/40 bg-[#10B981]/12 hover:bg-[#10B981]/20 text-[#065F46] text-xs font-bold transition-colors cursor-pointer disabled:opacity-50"
          >
            <Zap className={`w-3.5 h-3.5 ${demoLoadingRole === 'parent' ? 'animate-pulse' : ''}`} />
            <span>{demoLoadingRole === 'parent' ? 'Activating…' : '1-Click Demo Parent'}</span>
          </button>

          <button
            type="button"
            onClick={handleManualRefresh}
            disabled={refreshing}
            className="min-h-[44px] inline-flex items-center gap-2 px-3.5 py-2 rounded-xl border border-[var(--color-glass-border)] bg-white/75 hover:bg-white text-[var(--color-text-primary)] text-xs font-bold transition-colors cursor-pointer disabled:opacity-60"
          >
            <RefreshCw className={`w-3.5 h-3.5 ${refreshing ? 'animate-spin' : ''}`} />
            <span>Refresh</span>
          </button>
        </div>
      </div>

      {/* Inline Background Refresh Warning Banner (when stale data exists) */}
      {error && data && (
        <div
          role="alert"
          className="p-3.5 rounded-xl border border-rose-500/35 bg-rose-500/10 text-rose-900 text-xs flex flex-wrap items-center justify-between gap-2"
        >
          <span>Refresh warning: {formatErrorBannerMessage(error)}</span>
          <button
            type="button"
            onClick={handleManualRefresh}
            className="px-2.5 py-1 rounded-lg border border-rose-500/40 bg-white/70 text-rose-800 font-bold cursor-pointer"
          >
            Retry
          </button>
        </div>
      )}

      {/* Demo Activation Toast */}
      {demoToast && (
        <div
          role="status"
          aria-live="polite"
          className="p-3.5 rounded-xl border border-emerald-500/35 bg-emerald-500/10 text-emerald-900 text-xs flex flex-wrap items-center justify-between gap-3"
        >
          <span className="font-semibold">{demoToast.message}</span>
          <div className="flex items-center gap-3">
            <Link
              to={demoToast.targetPath}
              className="font-bold underline text-emerald-800 hover:text-emerald-950"
            >
              Open {demoToast.role === 'student' ? 'Student' : 'Parent'} Portal
            </Link>
            <button
              type="button"
              onClick={() => setDemoToast(null)}
              aria-label="Dismiss demo notice"
              className="font-bold text-emerald-800 hover:text-emerald-950 cursor-pointer"
            >
              ✕
            </button>
          </div>
        </div>
      )}

      {demoError && (
        <div
          role="alert"
          className="p-3.5 rounded-xl border border-rose-500/35 bg-rose-500/10 text-rose-900 text-xs"
        >
          Demo activation failed: {demoError}
        </div>
      )}

      {/* 1. Primary 8-Card KPI Strip (Count-Up Animated) */}
      <div
        data-testid="kpi-strip"
        className="grid grid-cols-1 sm:grid-cols-2 xl:grid-cols-4 gap-4"
      >
        {kpiCards.map((card) => (
          <GlassCard
            key={card.key}
            className="p-5 soft-3d-card flex items-center justify-between gap-3"
          >
            <div className="min-w-0 flex-1">
              <p className="text-[11px] font-bold uppercase tracking-wider text-[var(--color-text-secondary)]">
                {card.label}
              </p>
              <p className="text-xl xl:text-2xl font-black text-[var(--color-text-primary)] mt-1 tabular-nums truncate">
                <CountUpValue value={card.value} formatter={card.formatter} />
              </p>
              <p className="text-[11px] text-[var(--color-text-secondary)] mt-0.5">
                {card.subtext}
              </p>
            </div>
            <div className="shrink-0">
              <Soft3DIcon size="lg" tone={card.tone}>
                {card.icon}
              </Soft3DIcon>
            </div>
          </GlassCard>
        ))}
      </div>

      {/* 2. Secondary Curriculum & Domain Metrics */}
      <div className="grid grid-cols-2 lg:grid-cols-4 gap-3">
        <GlassCard className="p-4 soft-3d-card">
          <div className="flex items-center gap-2 text-[var(--color-text-secondary)] mb-1">
            <Layers className="w-4 h-4 text-sky-600" aria-hidden="true" />
            <span className="text-[11px] font-bold uppercase tracking-wider">NCERT Modules</span>
          </div>
          <p className="text-xl font-extrabold text-[var(--color-text-primary)] tabular-nums">
            <CountUpValue value={kpis.total_ncert_modules ?? 0} />
          </p>
        </GlassCard>

        <GlassCard className="p-4 soft-3d-card">
          <div className="flex items-center gap-2 text-[var(--color-text-secondary)] mb-1">
            <Building2 className="w-4 h-4 text-emerald-600" aria-hidden="true" />
            <span className="text-[11px] font-bold uppercase tracking-wider">Colleges Tracked</span>
          </div>
          <p className="text-xl font-extrabold text-[var(--color-text-primary)] tabular-nums">
            <CountUpValue value={kpis.total_colleges_tracked ?? 0} />
          </p>
        </GlassCard>

        <GlassCard className="p-4 soft-3d-card">
          <div className="flex items-center gap-2 text-[var(--color-text-secondary)] mb-1">
            <ListTree className="w-4 h-4 text-[#7C3AED]" aria-hidden="true" />
            <span className="text-[11px] font-bold uppercase tracking-wider">Syllabus Topics</span>
          </div>
          <p className="text-xl font-extrabold text-[var(--color-text-primary)] tabular-nums">
            <CountUpValue value={kpis.syllabus_micro_topics ?? 0} />
          </p>
        </GlassCard>

        <GlassCard className="p-4 soft-3d-card">
          <div className="flex items-center gap-2 text-[var(--color-text-secondary)] mb-1">
            <ClipboardList className="w-4 h-4 text-rose-600" aria-hidden="true" />
            <span className="text-[11px] font-bold uppercase tracking-wider">Assignments</span>
          </div>
          <p className="text-xl font-extrabold text-[var(--color-text-primary)] tabular-nums">
            <CountUpValue value={kpis.homework_assignments ?? 0} />
          </p>
        </GlassCard>
      </div>

      {/* 3. Distribution Bars (Subject & Exam) */}
      <div className="grid grid-cols-1 lg:grid-cols-2 gap-6">
        <GlassCard className="p-5 soft-3d-card">
          <h3 className="text-sm font-extrabold text-[var(--color-text-primary)] mb-4">
            PYQ Distribution by Subject
          </h3>
          {subjectEntries.length === 0 ? (
            <p className="text-xs text-[var(--color-text-secondary)] italic">
              No subject distribution metrics reported.
            </p>
          ) : (
            <div className="space-y-3">
              {subjectEntries.map(([subject, count]) => {
                const numeric = Number(count) || 0;
                const pct = Math.min(100, Math.round((numeric / maxSubjectCount) * 100));
                return (
                  <div key={subject}>
                    <div className="flex justify-between text-xs mb-1">
                      <span className="font-semibold text-[var(--color-text-primary)]">
                        {subject}
                      </span>
                      <span className="font-mono text-[var(--color-text-secondary)]">
                        {`${numeric.toLocaleString('en-IN')} Qs`}
                      </span>
                    </div>
                    <div
                      role="progressbar"
                      aria-label={`${subject} question distribution`}
                      aria-valuenow={numeric}
                      aria-valuemin={0}
                      aria-valuemax={maxSubjectCount}
                      className="w-full h-2.5 rounded-full bg-[#8B5CF6]/12 overflow-hidden"
                    >
                      <div
                        className="h-full rounded-full bg-gradient-to-r from-[#8B5CF6] to-[#6D28D9] transition-all duration-500"
                        style={{ width: `${pct}%` }}
                      />
                    </div>
                  </div>
                );
              })}
            </div>
          )}
        </GlassCard>

        <GlassCard className="p-5 soft-3d-card">
          <h3 className="text-sm font-extrabold text-[var(--color-text-primary)] mb-4">
            PYQ Distribution by Exam
          </h3>
          {examEntries.length === 0 ? (
            <p className="text-xs text-[var(--color-text-secondary)] italic">
              No exam distribution metrics reported.
            </p>
          ) : (
            <div className="space-y-3">
              {examEntries.map(([exam, count]) => {
                const numeric = Number(count) || 0;
                const pct = Math.min(100, Math.round((numeric / maxExamCount) * 100));
                return (
                  <div key={exam}>
                    <div className="flex justify-between text-xs mb-1">
                      <span className="font-semibold text-[var(--color-text-primary)]">
                        {exam}
                      </span>
                      <span className="font-mono text-[var(--color-text-secondary)]">
                        {`${numeric.toLocaleString('en-IN')} Qs`}
                      </span>
                    </div>
                    <div
                      role="progressbar"
                      aria-label={`${exam} question distribution`}
                      aria-valuenow={numeric}
                      aria-valuemin={0}
                      aria-valuemax={maxExamCount}
                      className="w-full h-2.5 rounded-full bg-emerald-500/12 overflow-hidden"
                    >
                      <div
                        className="h-full rounded-full bg-gradient-to-r from-emerald-500 to-teal-600 transition-all duration-500"
                        style={{ width: `${pct}%` }}
                      />
                    </div>
                  </div>
                );
              })}
            </div>
          )}
        </GlassCard>
      </div>

      {/* 4. System Health Panel & Active Concept Walls */}
      <div className="grid grid-cols-1 lg:grid-cols-2 gap-6">
        <GlassCard className="p-5 soft-3d-card">
          <div className="flex flex-wrap items-center justify-between gap-2 mb-4">
            <div className="flex items-center gap-2">
              <Activity className="w-4 h-4 text-emerald-600" aria-hidden="true" />
              <h3 className="text-sm font-extrabold text-[var(--color-text-primary)]">
                System Health &amp; Dependencies
              </h3>
            </div>
            <div className="inline-flex items-center gap-1.5 px-2.5 py-1 rounded-lg bg-[#8B5CF6]/10 border border-[#8B5CF6]/25 text-xs font-semibold text-[#5B21B6]">
              <Database className="w-3.5 h-3.5" aria-hidden="true" />
              <span>{`Storage: ${system_health?.storage_backend || 'unreported'}`}</span>
            </div>
          </div>

          <div className="flex flex-wrap gap-2.5">
            {healthDeps.length === 0 ? (
              <p className="text-xs text-[var(--color-text-secondary)] italic">
                No dependency heartbeats reported.
              </p>
            ) : (
              healthDeps.map(([service, statusValue]) => (
                <div
                  key={service}
                  className="flex items-center gap-2 px-3 py-2 rounded-xl border border-[var(--color-glass-border)] bg-white/65"
                >
                  <span className="text-xs font-mono font-semibold text-[var(--color-text-primary)]">
                    {service}
                  </span>
                  <StatusPill
                    status={mapHealthStatusToPill(String(statusValue))}
                    label={String(statusValue)}
                  />
                </div>
              ))
            )}
          </div>
        </GlassCard>

        <GlassCard className="p-5 soft-3d-card">
          <div className="flex items-center gap-2 mb-4">
            <Flame className="w-4 h-4 text-amber-600" aria-hidden="true" />
            <h3 className="text-sm font-extrabold text-[var(--color-text-primary)]">
              Active Concept Walls
            </h3>
          </div>
          {!active_concept_walls || active_concept_walls.length === 0 ? (
            <p className="text-xs text-[var(--color-text-secondary)] italic py-2">
              No active Concept Walls
            </p>
          ) : (
            <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
              {active_concept_walls.map((wall, idx) => (
                <div
                  key={`${wall.child_id}-${wall.micro_topic_id}-${idx}`}
                  className="p-3 rounded-xl border border-amber-500/30 bg-amber-500/8 text-xs space-y-1"
                >
                  <div className="flex items-center justify-between gap-2">
                    <span className="font-bold text-[var(--color-text-primary)]">
                      {wall.student_name}
                    </span>
                    <StatusPill status="FAILED" label="LOCKED" />
                  </div>
                  <p className="text-[var(--color-text-secondary)] font-medium">
                    {wall.topic_name}
                  </p>
                  <p className="text-[10px] text-[var(--color-text-secondary)] font-mono">
                    ID: {wall.child_id}
                  </p>
                </div>
              ))}
            </div>
          )}
        </GlassCard>
      </div>

      {/* 5. Recent Server Audit Trail (Last 20, Relative Timestamps) */}
      <GlassCard className="p-5 soft-3d-card">
        <div className="flex items-center justify-between gap-2 mb-4">
          <h3 className="text-sm font-extrabold text-[var(--color-text-primary)]">
            Recent Server Audit Trail
          </h3>
          <span className="text-[11px] font-semibold text-[var(--color-text-secondary)]">
            {`Showing latest ${auditTail.length} events (max 20)`}
          </span>
        </div>

        <div className="overflow-x-auto rounded-xl border border-[var(--color-glass-border)] bg-white/60">
          <table className="w-full text-left text-xs text-[var(--color-text-primary)]">
            <thead className="bg-[#8B5CF6]/8 text-[var(--color-text-secondary)] uppercase tracking-wider">
              <tr>
                <th scope="col" className="px-4 py-3 font-bold">When</th>
                <th scope="col" className="px-4 py-3 font-bold">Actor</th>
                <th scope="col" className="px-4 py-3 font-bold">Action</th>
                <th scope="col" className="px-4 py-3 font-bold">Detail</th>
              </tr>
            </thead>
            <tbody className="divide-y divide-[var(--color-glass-border)]">
              {auditTail.length === 0 ? (
                <tr>
                  <td
                    colSpan={4}
                    className="px-4 py-6 text-center text-[var(--color-text-secondary)] italic"
                  >
                    No recent audit entries
                  </td>
                </tr>
              ) : (
                auditTail.map((log, idx) => (
                  <tr key={log.event_id || log.id || idx} className="hover:bg-[#8B5CF6]/5">
                    <td
                      className="px-4 py-2.5 font-mono text-[var(--color-text-secondary)] whitespace-nowrap"
                      title={formatAbsoluteIso(log.timestamp)}
                    >
                      {formatRelativeTime(log.timestamp)}
                    </td>
                    <td className="px-4 py-2.5 font-semibold text-[var(--color-text-primary)]">
                      {log.actor}
                    </td>
                    <td className="px-4 py-2.5 whitespace-nowrap">
                      <StatusPill status="INFO" label={log.action} />
                    </td>
                    <td className="px-4 py-2.5 text-[var(--color-text-secondary)]">{log.detail}</td>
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
