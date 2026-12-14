import React from 'react';
import { RefreshCw } from 'lucide-react';
import { DataTable } from '../../../components/glass/DataTable';
import type { Column } from '../../../components/glass/DataTable';
import { FilterBar } from '../../../components/glass/FilterBar';
import type { FilterGroup } from '../../../components/glass/FilterBar';

interface MonitoringShellProps {
  title: string;
  endpointPath: string;
  columns: Column<any>[];
  filters: FilterGroup[];
  onFilterChange: (filterId: string, value: string) => void;
  onReset: () => void;
  rows: any[];
  total: number;
  loading: boolean;
  error: string | null;
  onRefresh: () => void;
  caption: string;
  emptyTitle: string;
  emptyMessage: string;
}

/**
 * GAP-025: shared live-monitoring page shell — live banner, refresh, filters,
 * honest loading/empty/error states, and server-side totals.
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
  loading,
  error,
  onRefresh,
  caption,
  emptyTitle,
  emptyMessage,
}) => {
  return (
    <div className="space-y-6">
      <div className="p-6 rounded-2xl border border-slate-800 bg-slate-900/50 backdrop-blur-md space-y-4">
        <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-4 pb-2 border-b border-slate-800">
          <div>
            <div className="flex items-center gap-2">
              <h2 className="text-lg font-bold text-white">{title}</h2>
              <span className="px-2 py-0.5 rounded-full bg-emerald-500/15 text-emerald-300 text-[10px] font-bold border border-emerald-500/30">
                LIVE MONITORING ACTIVE
              </span>
            </div>
            <p className="text-xs text-slate-400">
              Source: <code className="text-slate-300">{endpointPath}</code> — showing {rows.length} of{' '}
              {total} record{total === 1 ? '' : 's'}
            </p>
          </div>
          <div className="flex items-center gap-3">
            <FilterBar filters={filters} onFilterChange={onFilterChange} onReset={onReset} />
            <button
              type="button"
              onClick={onRefresh}
              disabled={loading}
              className="flex items-center gap-1.5 px-3 py-1.5 rounded-lg bg-slate-800 hover:bg-slate-700 text-xs font-semibold text-white disabled:opacity-50"
            >
              <RefreshCw className={`w-3.5 h-3.5 ${loading ? 'animate-spin' : ''}`} />
              {loading ? 'Refreshing...' : 'Refresh'}
            </button>
          </div>
        </div>

        {error && (
          <div role="alert" className="p-3 rounded-xl border border-rose-500/40 bg-rose-500/10 text-xs text-rose-300">
            {error}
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
      </div>
    </div>
  );
};

export default MonitoringShell;
