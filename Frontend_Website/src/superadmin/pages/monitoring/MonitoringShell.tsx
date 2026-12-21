import React from 'react';
import { Activity, AlertTriangle, Clock, RefreshCw } from 'lucide-react';
import { DataTable, type Column } from '../../../components/glass/DataTable';
import { FilterBar, type FilterGroup } from '../../../components/glass/FilterBar';
import { GlassCard } from '../../../components/glass/GlassCard';
import { StatusPill } from '../../../components/glass/StatusPill';
import { formatAbsoluteIso, formatRelativeTime } from '../../format';
import type { DurabilityClass, WorkflowStatsResponse } from '../../types';

export interface MonitoringShellProps {
  title: string;
  endpointPath: string;
  columns: Column<any>[];
  filters: FilterGroup[];
  onFilterChange: (filterId: string, value: string) => void;
  onReset: () => void;
  rows: any[];
  total: number;
  generatedAt?: string | null;
  durability?: DurabilityClass | null;
  workflowStats?: WorkflowStatsResponse | null;
  loading: boolean;
  error: string | null;
  onRefresh: () => void;
  caption: string;
  emptyTitle: string;
  emptyMessage: string;
}

export function countFallbackOrMockRows(rows: any[]): number {
  let count = 0;
  for (const r of rows) {
    const prov = String(r?.provider_status || '').toLowerCase();
    const src = String(r?.source || '').toLowerCase();
    if (
      prov === 'fallback' ||
      prov === 'mock' ||
      prov === 'unavailable' ||
      src === 'fallback' ||
      src === 'mock' ||
      src === 'rule_based'
    ) {
      count += 1;
    }
  }
  return count;
}

/**
 * GAP-025 + Task 9.6: shared live-monitoring shell in Light Lavender glassmorphism
 * with 30s auto-refresh, generated_at freshness, volatility/fallback badges,
 * and workflow-stats KPI cards.
 */
export const MonitoringShell: React.FC<MonitoringShellProps> = ({
  title,
  endpointPath,
  columns,
  filters,
  onFilterChange,
  onReset,
  rows,
  total,
  generatedAt,
  durability,
  workflowStats,
  loading,
  error,
  onRefresh,
  caption,
  emptyTitle,
  emptyMessage,
}) => {
  const fallbackCount = countFallbackOrMockRows(rows);
  const stats = workflowStats;

  return (
    <div className="space-y-6">
      {/* Workflow Stats Strip */}
      {stats && (
        <div
          data-testid="workflow-stats-strip"
          className="grid grid-cols-2 lg:grid-cols-5 gap-3"
        >
          <GlassCard className="p-3.5 soft-3d-card">
            <span className="text-[10px] font-bold uppercase tracking-wider text-[var(--color-text-secondary)]">
              Pending Analysis
            </span>
            <p className="text-xl font-black text-[#6D28D9] mt-0.5 tabular-nums">
              {stats.pending_analysis ?? 0}
            </p>
          </GlassCard>
          <GlassCard className="p-3.5 soft-3d-card">
            <span className="text-[10px] font-bold uppercase tracking-wider text-[var(--color-text-secondary)]">
              Analyses (24h)
            </span>
            <p className="text-xl font-black text-emerald-700 mt-0.5 tabular-nums">
              {stats.analyses_last_24h ?? 0}
            </p>
          </GlassCard>
          <GlassCard className="p-3.5 soft-3d-card">
            <span className="text-[10px] font-bold uppercase tracking-wider text-[var(--color-text-secondary)]">
              Submissions (24h)
            </span>
            <p className="text-xl font-black text-[var(--color-text-primary)] mt-0.5 tabular-nums">
              {stats.submissions_last_24h ?? stats.submissions_24h ?? 0}
            </p>
          </GlassCard>
          <GlassCard className="p-3.5 soft-3d-card">
            <span className="text-[10px] font-bold uppercase tracking-wider text-[var(--color-text-secondary)]">
              Schedules Running
            </span>
            <p className="text-xl font-black text-sky-700 mt-0.5 tabular-nums">
              {stats.schedules_generating_now ?? 0}
            </p>
          </GlassCard>
          <GlassCard className="p-3.5 soft-3d-card">
            <span className="text-[10px] font-bold uppercase tracking-wider text-[var(--color-text-secondary)]">
              Pipeline Lag
            </span>
            <p className="text-xl font-black text-[var(--color-text-primary)] mt-0.5 tabular-nums">
              {stats.pipeline_lag_seconds !== null && stats.pipeline_lag_seconds !== undefined
                ? `${stats.pipeline_lag_seconds}s`
                : '—'}
            </p>
          </GlassCard>
        </div>
      )}

      <GlassCard className="p-5 sm:p-6 soft-3d-card space-y-4">
        <div className="flex flex-col lg:flex-row lg:items-center justify-between gap-4 pb-3 border-b border-[var(--color-glass-border)]">
          <div className="space-y-1">
            <div className="flex flex-wrap items-center gap-2">
              <h2 className="text-lg font-extrabold text-[var(--color-text-primary)] flex items-center gap-2">
                <Activity className="w-4 h-4 text-[#7C3AED]" aria-hidden="true" />
                <span>{title}</span>
              </h2>
              <span className="px-2.5 py-0.5 rounded-full bg-emerald-500/12 text-emerald-800 text-[10px] font-bold border border-emerald-500/35">
                LIVE MONITORING ACTIVE
              </span>
              {durability === 'volatile' && (
                <StatusPill status="PENDING" label="Volatile Store" />
              )}
              {fallbackCount > 0 && (
                <StatusPill
                  status="PENDING"
                  label={`${fallbackCount} Fallback/Mock Row${fallbackCount === 1 ? '' : 's'}`}
                />
              )}
            </div>

            <div className="text-xs text-[var(--color-text-secondary)] flex flex-wrap items-center gap-2">
              <span>
                Source: <code className="font-mono text-[#5B21B6]">{endpointPath}</code>
              </span>
              <span aria-hidden="true">·</span>
              <span>{`showing ${rows.length} of ${total} record${total === 1 ? '' : 's'}`}</span>
              {generatedAt && (
                <>
                  <span aria-hidden="true">·</span>
                  <span
                    className="inline-flex items-center gap-1 font-medium text-[var(--color-text-primary)]"
                    title={formatAbsoluteIso(generatedAt)}
                  >
                    <Clock className="w-3 h-3 text-[#7C3AED]" aria-hidden="true" />
                    <span>{`updated ${formatRelativeTime(generatedAt)}`}</span>
                  </span>
                </>
              )}
            </div>
          </div>

          <div className="flex flex-wrap items-center gap-3">
            <FilterBar filters={filters} onFilterChange={onFilterChange} onReset={onReset} />
            <button
              type="button"
              onClick={onRefresh}
              disabled={loading}
              className="min-h-[40px] inline-flex items-center gap-1.5 px-3.5 py-1.5 rounded-xl border border-[var(--color-glass-border)] bg-white/80 hover:bg-white text-xs font-bold text-[var(--color-text-primary)] disabled:opacity-50 cursor-pointer"
            >
              <RefreshCw className={`w-3.5 h-3.5 ${loading ? 'animate-spin' : ''}`} />
              <span>{loading ? 'Refreshing...' : 'Refresh'}</span>
            </button>
          </div>
        </div>

        {error && (
          <div
            role="alert"
            className="p-3 rounded-xl border border-rose-500/35 bg-rose-500/10 text-xs text-rose-900 flex items-center gap-2"
          >
            <AlertTriangle className="w-4 h-4 shrink-0 text-rose-700" aria-hidden="true" />
            <span>{error}</span>
          </div>
        )}

        <DataTable
          columns={columns}
          rows={rows}
          loading={loading}
          caption={caption}
          emptyTitle={error ? 'Monitoring feed unavailable' : emptyTitle}
          emptyMessage={error ? 'The request failed. Use Refresh to retry.' : emptyMessage}
        />
      </GlassCard>
    </div>
  );
};

export default MonitoringShell;
