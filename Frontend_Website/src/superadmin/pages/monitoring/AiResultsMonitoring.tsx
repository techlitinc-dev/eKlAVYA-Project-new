import React, { useState } from 'react';
import { getMonitoringAnalytics } from '../../api';
import { MonitoringShell } from './MonitoringShell';
import { useMonitoringFeed } from './useMonitoringFeed';
import { ANALYTICS_COLUMNS, ANALYTICS_FILTERS } from './spec';

export const AiResultsMonitoring: React.FC = () => {
  const [filters, setFilters] = useState(ANALYTICS_FILTERS);
  const filterMap: Record<string, string> = Object.fromEntries(
    filters.map((f) => [f.id, f.selectedValue])
  );
  const { rows, total, loading, error, refresh } = useMonitoringFeed(
    getMonitoringAnalytics,
    'reports',
    filterMap
  );

  return (
    <MonitoringShell
      title="AI Results & Analytics Pipeline"
      endpointPath="GET /api/superadmin/analytics"
      columns={ANALYTICS_COLUMNS}
      filters={filters}
      onFilterChange={(id, value) =>
        setFilters((prev) => prev.map((f) => (f.id === id ? { ...f, selectedValue: value } : f)))
      }
      onReset={() => setFilters(ANALYTICS_FILTERS)}
      rows={rows}
      total={total}
      loading={loading}
      error={error}
      onRefresh={refresh}
      caption="AI Analytics Observation Table"
      emptyTitle="No AI analytics reports recorded"
      emptyMessage="AI-generated diagnostic analysis reports will appear here."
    />
  );
};

export default AiResultsMonitoring;
