import React, { useState } from 'react';
import { getMonitoringSubmissions } from '../../api';
import type { DurabilityClass, WorkflowStatsResponse } from '../../types';
import { MonitoringShell } from './MonitoringShell';
import { useMonitoringFeed } from './useMonitoringFeed';
import { SUBMISSIONS_COLUMNS, SUBMISSIONS_FILTERS } from './spec';

export interface MonitoringPageProps {
  initialData?: {
    rows?: any[];
    total?: number;
    generatedAt?: string | null;
    durability?: DurabilityClass | null;
    workflowStats?: WorkflowStatsResponse | null;
  } | null;
}

export const SubmissionsMonitoring: React.FC<MonitoringPageProps> = ({ initialData = null }) => {
  const [filters, setFilters] = useState(SUBMISSIONS_FILTERS);
  const filterMap: Record<string, string> = Object.fromEntries(
    filters.map((f) => [f.id, f.selectedValue || 'all'])
  );
  const {
    rows,
    total,
    generatedAt,
    durability,
    workflowStats,
    loading,
    error,
    refresh,
  } = useMonitoringFeed(getMonitoringSubmissions, 'submissions', filterMap, { initialData });

  return (
    <MonitoringShell
      title="Test Submissions Pipeline"
      endpointPath="GET /api/superadmin/submissions"
      columns={SUBMISSIONS_COLUMNS}
      filters={filters}
      onFilterChange={(id, value) =>
        setFilters((prev) => prev.map((f) => (f.id === id ? { ...f, selectedValue: value } : f)))
      }
      onReset={() => setFilters(SUBMISSIONS_FILTERS)}
      rows={rows}
      total={total}
      generatedAt={generatedAt}
      durability={durability}
      workflowStats={workflowStats}
      loading={loading}
      error={error}
      onRefresh={refresh}
      caption="Test Submissions Observation Table"
      emptyTitle="No submissions recorded"
      emptyMessage="Student diagnostic test submissions will appear here."
    />
  );
};

export default SubmissionsMonitoring;
