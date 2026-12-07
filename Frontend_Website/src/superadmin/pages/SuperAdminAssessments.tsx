import React, { useEffect, useState, useCallback } from 'react';
import {
  ClipboardCheck,
  FileBarChart,
  CheckCircle2,
  RefreshCw,
} from 'lucide-react';
import { getAssessments, toPanelError } from '../api';
import type { AssessmentsResponse } from '../types';
import { DataTable, type Column } from '../../components/glass/DataTable';
import { SkeletonLoader } from '../../components/glass/SkeletonLoader';
import { ErrorState } from '../../components/glass/ErrorState';

export const SuperAdminAssessments: React.FC = () => {
  const [data, setData] = useState<AssessmentsResponse | null>(null);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);

  const fetchAssessments = useCallback(async () => {
    setLoading(true);
    setError(null);
    try {
      const res = await getAssessments();
      setData(res);
    } catch (err: unknown) {
      const panelErr = toPanelError(err);
      setError(panelErr.detail || panelErr.message);
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => {
    fetchAssessments();
  }, [fetchAssessments]);

  // Defensive Custom Tests Columns
  const customTestsColumns: Column<any>[] = [
    {
      key: 'test_id',
      header: 'Test ID',
      sortable: true,
      render: (t) => <span className="font-mono text-xs font-bold text-sky-400">{t?.test_id ?? t?.id ?? '—'}</span>,
    },
    {
      key: 'title',
      header: 'Title / Subject',
      render: (t) => <span className="font-medium text-white">{t?.title ?? t?.subject ?? 'Custom Test'}</span>,
    },
    {
      key: 'total_questions',
      header: 'Questions',
      render: (t) => <span className="text-xs text-slate-300">{t?.total_questions ?? t?.questions?.length ?? 0}</span>,
    },
    {
      key: 'duration_minutes',
      header: 'Duration',
      render: (t) => <span className="text-xs text-slate-400">{t?.duration_minutes ?? t?.duration ?? '—'} min</span>,
    },
    {
      key: 'created_at',
      header: 'Created At',
      render: (t) => (
        <span className="text-xs text-slate-400 font-mono">
          {t?.created_at ? new Date(t.created_at).toLocaleDateString() : '—'}
        </span>
      ),
    },
  ];

  // Defensive Custom Attempts Columns
  const customAttemptsColumns: Column<any>[] = [
    {
      key: 'attempt_id',
      header: 'Attempt ID / Student',
      render: (a) => (
        <div>
          <span className="font-mono text-xs font-bold text-emerald-400">{a?.attempt_id ?? a?.id ?? '—'}</span>
          {a?.student_id && <span className="block text-[11px] text-slate-500 font-mono">{a.student_id}</span>}
        </div>
      ),
    },
    {
      key: 'test_id',
      header: 'Test Ref',
      render: (a) => <span className="font-mono text-xs text-slate-300">{a?.test_id ?? '—'}</span>,
    },
    {
      key: 'score',
      header: 'Score / Accuracy',
      render: (a) => (
        <span className="font-bold text-amber-300">
          {a?.score ?? a?.total_score ?? '—'} {a?.accuracy !== undefined ? `(${a.accuracy}%)` : ''}
        </span>
      ),
    },
    {
      key: 'time_taken',
      header: 'Time Taken',
      render: (a) => <span className="text-xs text-slate-400">{a?.time_taken ?? '—'}</span>,
    },
    {
      key: 'submitted_at',
      header: 'Submitted',
      render: (a) => (
        <span className="text-xs text-slate-400 font-mono">
          {a?.submitted_at ? new Date(a.submitted_at).toLocaleDateString() : '—'}
        </span>
      ),
    },
  ];

  // Defensive Assignments Columns
  const assignmentColumns: Column<any>[] = [
    {
      key: 'assignment_id',
      header: 'Assignment ID',
      render: (asgn) => <span className="font-mono text-xs font-bold text-violet-400">{asgn?.id ?? asgn?.assignment_id ?? '—'}</span>,
    },
    {
      key: 'title',
      header: 'Assignment Title',
      render: (asgn) => <span className="font-medium text-white">{asgn?.title ?? 'Homework Assignment'}</span>,
    },
    {
      key: 'target',
      header: 'Target / Student',
      render: (asgn) => <span className="text-xs text-slate-300 font-mono">{asgn?.target_student ?? asgn?.child_id ?? 'All In-Scope'}</span>,
    },
    {
      key: 'status',
      header: 'Status',
      render: (asgn) => (
        <span className="px-2 py-0.5 rounded bg-slate-800 text-slate-300 text-xs font-medium uppercase">
          {asgn?.status ?? 'active'}
        </span>
      ),
    },
  ];

  if (loading) {
    return (
      <div className="space-y-6">
        <SkeletonLoader height={80} className="w-full rounded-2xl" />
        <SkeletonLoader height={160} className="w-full rounded-2xl" />
        <SkeletonLoader height={160} className="w-full rounded-2xl" />
      </div>
    );
  }

  if (error || !data) {
    return (
      <ErrorState
        title="Failed to Load Assessments"
        message={error || 'An error occurred fetching platform assessments.'}
        onRetry={fetchAssessments}
        retryLabel="Retry Assessments Request"
      />
    );
  }

  const customTests = Array.isArray(data.custom_tests) ? data.custom_tests : [];
  const customAttempts = Array.isArray(data.custom_attempts) ? data.custom_attempts : [];
  const assignments = Array.isArray(data.assignments) ? data.assignments : [];

  return (
    <div className="space-y-8">
      <div className="flex items-center justify-between pb-2 border-b border-slate-800">
        <div>
          <h2 className="text-xl font-bold text-white flex items-center gap-2">
            <ClipboardCheck className="w-5 h-5 text-indigo-400" />
            Platform Assessments &amp; Assignments (Read-Only)
          </h2>
          <p className="text-xs text-slate-400 mt-0.5">
            CPYQB generated tests, attempt logs, and ecosystem homework assignments
          </p>
        </div>
        <button
          type="button"
          onClick={fetchAssessments}
          className="inline-flex items-center gap-2 px-3 py-1.5 rounded-xl border border-slate-700 bg-slate-900/60 hover:bg-slate-800 text-slate-300 text-xs font-semibold cursor-pointer"
        >
          <RefreshCw className="w-3.5 h-3.5" />
          <span>Refresh</span>
        </button>
      </div>

      {/* 1. Custom Tests Section */}
      <div className="space-y-3">
        <h3 className="text-sm font-bold text-white flex items-center gap-2">
          <FileBarChart className="w-4 h-4 text-sky-400" />
          Generated Custom Tests ({customTests.length})
        </h3>
        <DataTable
          columns={customTestsColumns}
          rows={customTests}
          caption="Generated Custom Tests Table"
        />
      </div>

      {/* 2. Custom Attempts Section */}
      <div className="space-y-3 pt-4">
        <h3 className="text-sm font-bold text-white flex items-center gap-2">
          <CheckCircle2 className="w-4 h-4 text-emerald-400" />
          Custom Test Attempts ({customAttempts.length})
        </h3>
        <DataTable
          columns={customAttemptsColumns}
          rows={customAttempts}
          caption="Custom Test Attempts Table"
        />
      </div>

      {/* 3. Assignments Section */}
      <div className="space-y-3 pt-4">
        <h3 className="text-sm font-bold text-white flex items-center gap-2">
          <ClipboardCheck className="w-4 h-4 text-violet-400" />
          Homework Assignments ({assignments.length})
        </h3>
        <DataTable
          columns={assignmentColumns}
          rows={assignments}
          caption="Homework Assignments Table"
        />
      </div>
    </div>
  );
};

export default SuperAdminAssessments;
