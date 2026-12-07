import React, { useState } from 'react';
import { BlockingNotice } from '../../components/BlockingNotice';
import { DataTable } from '../../../components/glass/DataTable';
import { FilterBar } from '../../../components/glass/FilterBar';
import {
  ANALYTICS_COLUMNS,
  ANALYTICS_FILTERS,
  PROPOSED_ANALYTICS_ENDPOINT,
} from './spec';

export const AiResultsMonitoring: React.FC = () => {
  const [filters, setFilters] = useState(ANALYTICS_FILTERS);

  const handleFilterChange = (filterId: string, value: string) => {
    setFilters((prev) =>
      prev.map((f) => (f.id === filterId ? { ...f, selectedValue: value } : f))
    );
  };

  const handleReset = () => {
    setFilters(ANALYTICS_FILTERS);
  };

  return (
    <div className="space-y-6">
      <BlockingNotice
        gapCitation="phase-01 text.md §11 gap #8"
        explanation="AI diagnostic results & analytics monitoring is currently blocked awaiting backend implementation of analytics inspection endpoints. Per Phase 12 & 13 specifications, zero network calls are made and zero fake records are fabricated. The table below displays the ready-to-light-up schema specification."
        proposedEndpoints={[PROPOSED_ANALYTICS_ENDPOINT]}
      />

      <div className="p-6 rounded-2xl border border-slate-800 bg-slate-900/50 backdrop-blur-md space-y-4">
        <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-4 pb-2 border-b border-slate-800">
          <div>
            <h2 className="text-lg font-bold text-white">AI Diagnostic &amp; Insights Pipeline</h2>
            <p className="text-xs text-slate-400">
              Workflow monitoring surface — awaiting backend endpoint implementation
            </p>
          </div>
          <FilterBar
            filters={filters}
            onFilterChange={handleFilterChange}
            onReset={handleReset}
          />
        </div>

        <DataTable
          columns={ANALYTICS_COLUMNS}
          rows={[]}
          caption="AI Diagnostic Reports Observation Table"
          emptyTitle="Waiting for backend endpoint"
          emptyMessage="This monitoring surface will display AI diagnostic reports once GET /api/superadmin/analytics is implemented."
        />
      </div>
    </div>
  );
};

export default AiResultsMonitoring;
