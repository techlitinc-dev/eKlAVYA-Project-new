import React from 'react';
import type { Column } from '../../../components/glass/DataTable';
import type { FilterGroup } from '../../../components/glass/FilterBar';
import { StatusPill } from '../../../components/glass/StatusPill';
import { formatAbsoluteIso, formatRelativeTime } from '../../format';

function renderSourceOrProviderBadge(value: any): React.ReactNode {
  const norm = String(value || 'live').toLowerCase();
  const isFallback =
    norm === 'fallback' || norm === 'mock' || norm === 'unavailable' || norm === 'rule_based';
  return React.createElement(StatusPill, {
    status: isFallback ? 'PENDING' : 'COMPLETED',
    label: String(value || 'live'),
  });
}

function renderRelDate(raw: any): React.ReactNode {
  if (!raw) return '—';
  const s = String(raw);
  return React.createElement(
    'span',
    { className: 'font-mono text-xs', title: formatAbsoluteIso(s) },
    formatRelativeTime(s)
  );
}

// P1 — Diagnostic Tests Monitoring
export const TESTS_COLUMNS: Column<any>[] = [
  { key: 'test_id', header: 'Test ID', sortable: true },
  { key: 'child_id', header: 'Student ID', sortable: true },
  { key: 'exam_type', header: 'Exam Type', sortable: true },
  {
    key: 'scheduled_date',
    header: 'Scheduled Date',
    sortable: true,
    render: (r) => renderRelDate(r?.scheduled_date),
  },
  { key: 'duration_minutes', header: 'Duration (Min)', sortable: true },
  { key: 'total_questions', header: 'Questions', sortable: true },
  {
    key: 'status',
    header: 'Status',
    sortable: true,
    render: (r) =>
      React.createElement(StatusPill, {
        status: r?.status === 'completed' ? 'COMPLETED' : r?.status === 'abandoned' ? 'FAILED' : 'INFO',
        label: String(r?.status || 'scheduled'),
      }),
  },
];

export const TESTS_FILTERS: FilterGroup[] = [
  {
    id: 'status',
    label: 'Status',
    options: [
      { label: 'All Statuses', value: 'all' },
      { label: 'Scheduled', value: 'scheduled' },
      { label: 'In Progress', value: 'in_progress' },
      { label: 'Completed', value: 'completed' },
      { label: 'Abandoned', value: 'abandoned' },
    ],
    selectedValue: 'all',
  },
  {
    id: 'exam_type',
    label: 'Exam Type',
    options: [
      { label: 'All Exams', value: 'all' },
      { label: 'JEE Main', value: 'JEE_MAIN' },
      { label: 'JEE Advanced', value: 'JEE_ADVANCED' },
      { label: 'NEET', value: 'NEET' },
    ],
    selectedValue: 'all',
  },
];

// P2 — Test Submissions Monitoring
export const SUBMISSIONS_COLUMNS: Column<any>[] = [
  { key: 'test_id', header: 'Test ID', sortable: true },
  { key: 'student_id', header: 'Student ID', sortable: true },
  {
    key: 'submission_time',
    header: 'Submitted At',
    sortable: true,
    render: (r) => renderRelDate(r?.submission_time),
  },
  { key: 'time_taken', header: 'Time Taken', sortable: true },
  { key: 'attempted_count', header: 'Attempted', sortable: true },
  { key: 'percentage', header: 'Score %', sortable: true },
];

export const SUBMISSIONS_FILTERS: FilterGroup[] = [
  {
    id: 'exam_type',
    label: 'Exam Type',
    options: [
      { label: 'All Exams', value: 'all' },
      { label: 'JEE Main', value: 'JEE_MAIN' },
      { label: 'JEE Advanced', value: 'JEE_ADVANCED' },
      { label: 'NEET', value: 'NEET' },
    ],
    selectedValue: 'all',
  },
];

// P3 — AI Results & Analytics Monitoring
export const ANALYTICS_COLUMNS: Column<any>[] = [
  { key: 'analytics_id', header: 'Analytics ID', sortable: true },
  { key: 'student_id', header: 'Student ID', sortable: true },
  { key: 'exam_type', header: 'Exam Type', sortable: true },
  { key: 'percentage', header: 'Accuracy %', sortable: true },
  {
    key: 'provider_status',
    header: 'Provider',
    sortable: true,
    render: (r) => renderSourceOrProviderBadge(r?.provider_status ?? 'live'),
  },
  {
    key: 'generated_at',
    header: 'Generated At',
    sortable: true,
    render: (r) => renderRelDate(r?.generated_at),
  },
  { key: 'priority_topics_count', header: 'Priority Topics', sortable: true },
];

export const ANALYTICS_FILTERS: FilterGroup[] = [
  {
    id: 'exam_type',
    label: 'Exam Type',
    options: [
      { label: 'All Exams', value: 'all' },
      { label: 'JEE Main', value: 'JEE_MAIN' },
      { label: 'JEE Advanced', value: 'JEE_ADVANCED' },
      { label: 'NEET', value: 'NEET' },
    ],
    selectedValue: 'all',
  },
];

// P4 — Personalized Study Schedules
export const SCHEDULES_COLUMNS: Column<any>[] = [
  { key: 'schedule_id', header: 'Schedule ID', sortable: true },
  { key: 'student_id', header: 'Student ID', sortable: true },
  { key: 'exam_type', header: 'Exam Type', sortable: true },
  { key: 'exam_date', header: 'Exam Date', sortable: true },
  {
    key: 'generated_date',
    header: 'Generated',
    sortable: true,
    render: (r) => renderRelDate(r?.generated_date),
  },
  { key: 'total_days', header: 'Total Days', sortable: true },
  { key: 'daily_study_hours', header: 'Hours/Day', sortable: true },
  {
    key: 'source',
    header: 'Source',
    sortable: true,
    render: (r) => renderSourceOrProviderBadge(r?.source ?? 'ai'),
  },
  { key: 'status', header: 'Status', sortable: true },
  { key: 'days_count', header: 'Days Built', sortable: true },
];

export const SCHEDULES_FILTERS: FilterGroup[] = [
  {
    id: 'status',
    label: 'Status',
    options: [
      { label: 'All Statuses', value: 'all' },
      { label: 'Active', value: 'active' },
      { label: 'Completed', value: 'completed' },
      { label: 'Abandoned', value: 'abandoned' },
    ],
    selectedValue: 'all',
  },
  {
    id: 'exam_type',
    label: 'Exam Type',
    options: [
      { label: 'All Exams', value: 'all' },
      { label: 'JEE Main', value: 'JEE_MAIN' },
      { label: 'JEE Advanced', value: 'JEE_ADVANCED' },
      { label: 'NEET', value: 'NEET' },
    ],
    selectedValue: 'all',
  },
];
