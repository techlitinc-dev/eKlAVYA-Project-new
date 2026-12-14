import React, { useState } from 'react';
import { getMonitoringTests } from '../../api';
import { MonitoringShell } from './MonitoringShell';
import { useMonitoringFeed } from './useMonitoringFeed';
import { TESTS_COLUMNS, TESTS_FILTERS } from './spec';

export const TestsMonitoring: React.FC = () => {
  const [filters, setFilters] = useState(TESTS_FILTERS);
  const filterMap: Record<string, string> = Object.fromEntries(
    filters.map((f) => [f.id, f.selectedValue])
  );
  const { rows, total, loading, error, refresh } = useMonitoringFeed(
    getMonitoringTests,
    'tests',
    filterMap
  );

  return (
    <MonitoringShell
      title="Diagnostic Tests Pipeline"
      endpointPath="GET /api/superadmin/tests"
      columns={TESTS_COLUMNS}
      filters={filters}
      onFilterChange={(id, value) =>
        setFilters((prev) => prev.map((f) => (f.id === id ? { ...f, selectedValue: value } : f)))
      }
      onReset={() => setFilters(TESTS_FILTERS)}
      rows={rows}
      total={total}
      loading={loading}
      error={error}
      onRefresh={refresh}
      caption="Diagnostic Tests Observation Table"
      emptyTitle="No diagnostic tests recorded"
      emptyMessage="Diagnostic tests created or assigned on the platform will appear here."
    />
  );
};

export default TestsMonitoring;
