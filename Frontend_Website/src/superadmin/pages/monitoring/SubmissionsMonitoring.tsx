import React, { useState } from 'react';
import { BlockingNotice } from '../../components/BlockingNotice';
import { DataTable } from '../../../components/glass/DataTable';
import { FilterBar } from '../../../components/glass/FilterBar';
import {
  SUBMISSIONS_COLUMNS,
  SUBMISSIONS_FILTERS,
  PROPOSED_SUBMISSIONS_ENDPOINT,
} from './spec';

export const SubmissionsMonitoring: React.FC = () => {
  const [filters, setFilters] = useState(SUBMISSIONS_FILTERS);

  const handleFilterChange = (filterId: string, value: string) => {
    setFilters((prev) =>
      prev.map((f) => (f.id === filterId ? { ...f, selectedValue: value } : f))
    );
  };

  const handleReset = () => {
    setFilters(SUBMISSIONS_FILTERS);
  };

  return (
    <div className="space-y-6">
      <BlockingNotice
        gapCitation="phase-01 text.md §11 gap #8"
        explanation="Diagnostic test submissions monitoring is currently blocked awaiting backend implementation of persisted test submission inspection endpoints. Per Phase 12 & 13 specifications, zero network calls are made and zero fake records are fabricated. The table below displays the ready-to-light-up schema specification."
        proposedEndpoints={[PROPOSED_SUBMISSIONS_ENDPOINT]}
      />

      <div className="p-6 rounded-2xl border border-slate-800 bg-slate-900/50 backdrop-blur-md space-y-4">
        <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-4 pb-2 border-b border-slate-800">
          <div>
            <h2 className="text-lg font-bold text-white">Diagnostic Submissions Ingestion</h2>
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
          columns={SUBMISSIONS_COLUMNS}
          rows={[]}
          caption="Diagnostic Submissions Ingestion Table"
          emptyTitle="Waiting for backend endpoint"
          emptyMessage="This monitoring surface will display student submissions once GET /api/superadmin/submissions is implemented."
        />
      </div>
    </div>
  );
};

export default SubmissionsMonitoring;
