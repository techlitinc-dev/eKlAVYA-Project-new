import React, { useState } from 'react';
import { getMonitoringSubmissions } from '../../api';
import { MonitoringShell } from './MonitoringShell';
import { useMonitoringFeed } from './useMonitoringFeed';
import { SUBMISSIONS_COLUMNS, SUBMISSIONS_FILTERS } from './spec';

export const SubmissionsMonitoring: React.FC = () => {
  const [filters, setFilters] = useState(SUBMISSIONS_FILTERS);
  const filterMap: Record<string, string> = Object.fromEntries(
    filters.map((f) => [f.id, f.selectedValue])
  );
  const { rows, total, loading, error, refresh } = useMonitoringFeed(
    getMonitoringSubmissions,
    'submissions',
    filterMap
  );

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
