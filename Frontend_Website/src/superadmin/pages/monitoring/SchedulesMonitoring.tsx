import React, { useState } from 'react';
import { getMonitoringSchedules } from '../../api';
import { MonitoringShell } from './MonitoringShell';
import { useMonitoringFeed } from './useMonitoringFeed';
import { SCHEDULES_COLUMNS, SCHEDULES_FILTERS } from './spec';

export const SchedulesMonitoring: React.FC = () => {
  const [filters, setFilters] = useState(SCHEDULES_FILTERS);
  const filterMap: Record<string, string> = Object.fromEntries(
    filters.map((f) => [f.id, f.selectedValue])
  );
  const { rows, total, loading, error, refresh } = useMonitoringFeed(
    getMonitoringSchedules,
    'schedules',
    filterMap
  );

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
