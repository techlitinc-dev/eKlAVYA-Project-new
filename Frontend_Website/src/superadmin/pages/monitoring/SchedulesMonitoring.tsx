import React, { useState } from 'react';
import { getMonitoringSchedules } from '../../api';
import type { DurabilityClass, WorkflowStatsResponse } from '../../types';
import { MonitoringShell } from './MonitoringShell';
import { useMonitoringFeed } from './useMonitoringFeed';
import { SCHEDULES_COLUMNS, SCHEDULES_FILTERS } from './spec';

export interface MonitoringPageProps {
  initialData?: {
    rows?: any[];
    total?: number;
    generatedAt?: string | null;
    durability?: DurabilityClass | null;
    workflowStats?: WorkflowStatsResponse | null;
  } | null;
}

export const SchedulesMonitoring: React.FC<MonitoringPageProps> = ({ initialData = null }) => {
  const [filters, setFilters] = useState(SCHEDULES_FILTERS);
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
  } = useMonitoringFeed(getMonitoringSchedules, 'schedules', filterMap, { initialData });

  return (
    <MonitoringShell
      title="Personalized Study Schedules"
      endpointPath="GET /api/superadmin/schedules"
      columns={SCHEDULES_COLUMNS}
      filters={filters}
      onFilterChange={(id, value) =>
        setFilters((prev) => prev.map((f) => (f.id === id ? { ...f, selectedValue: value } : f)))
      }
      onReset={() => setFilters(SCHEDULES_FILTERS)}
      rows={rows}
      total={total}
      generatedAt={generatedAt}
      durability={durability}
      workflowStats={workflowStats}
      loading={loading}
      error={error}
      onRefresh={refresh}
      caption="Study Schedules Observation Table"
      emptyTitle="No study schedules recorded"
      emptyMessage="Generated personalized study schedules will appear here."
    />
  );
};

export default SchedulesMonitoring;
