import type { Column } from '../../../components/glass/DataTable';
import type { FilterGroup } from '../../../components/glass/FilterBar';
import type { ProposedEndpoint } from '../../components/BlockingNotice';

// P1 — Diagnostic Tests Monitoring
export const PROPOSED_TESTS_ENDPOINT: ProposedEndpoint = {
  method: 'GET',
  path: '/api/superadmin/tests',
  auth: 'JWT, superadmin role',
  description: 'Lists all student diagnostic tests and test configurations from diagnostic_tests collection.',
  responseShape: '{ "status": true, "total": number, "tests": TestMetadata[] }',
};

export const TESTS_COLUMNS: Column<any>[] = [
  { key: 'test_id', header: 'Test ID', sortable: true },
  { key: 'child_id', header: 'Student ID', sortable: true },
  { key: 'exam_type', header: 'Exam Type', sortable: true },
  { key: 'scheduled_date', header: 'Scheduled Date', sortable: true },
  { key: 'duration_minutes', header: 'Duration (Min)', sortable: true },
  { key: 'total_questions', header: 'Questions', sortable: true },
  { key: 'status', header: 'Status', sortable: true },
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
export const PROPOSED_SUBMISSIONS_ENDPOINT: ProposedEndpoint = {
  method: 'GET',
  path: '/api/superadmin/submissions',
  auth: 'JWT, superadmin role',
  description: 'Lists persisted diagnostic test submissions from test_submissions collection.',
  responseShape: '{ "status": true, "total": number, "submissions": TestSubmission[] }',
};

export const SUBMISSIONS_COLUMNS: Column<any>[] = [
  { key: 'test_id', header: 'Test ID', sortable: true },
  { key: 'student_id', header: 'Student ID', sortable: true },
  { key: 'submission_time', header: 'Submitted At', sortable: true },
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
export const PROPOSED_ANALYTICS_ENDPOINT: ProposedEndpoint = {
  method: 'GET',
  path: '/api/superadmin/analytics',
  auth: 'JWT, superadmin role',
  description: 'Lists AI diagnostic analysis reports from analytics_reports collection with filter support.',
  responseShape: '{ "status": true, "total": number, "reports": AnalyticsReport[] }',
};

export const ANALYTICS_COLUMNS: Column<any>[] = [
  { key: 'analytics_id', header: 'Analytics ID', sortable: true },
  { key: 'student_id', header: 'Student ID', sortable: true },
  { key: 'exam_type', header: 'Exam Type', sortable: true },
  { key: 'percentage', header: 'Accuracy %', sortable: true },
  { key: 'generated_at', header: 'Generated At', sortable: true },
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

// P4 & P5 — Personalized Study Schedules & Workflow Stats Monitoring
export const PROPOSED_SCHEDULES_ENDPOINTS: ProposedEndpoint[] = [
  {
    method: 'GET',
    path: '/api/superadmin/schedules',
    auth: 'JWT, superadmin role',
    description: 'Lists personalized study schedules from schedules collection.',
    responseShape: '{ "status": true, "total": number, "schedules": Schedule[] }',
  },
  {
    method: 'GET',
    path: '/api/superadmin/workflow-stats',
    auth: 'JWT, superadmin role',
    description: 'Aggregate KPIs across tests, submissions, analytics, and schedules pipelines.',
    responseShape: '{ "status": true, "tests_by_status": {...}, "submissions_24h": number, "pipeline_lag_seconds": {...} }',
  },
];

export const SCHEDULES_COLUMNS: Column<any>[] = [
  { key: 'schedule_id', header: 'Schedule ID', sortable: true },
  { key: 'student_id', header: 'Student ID', sortable: true },
  { key: 'exam_type', header: 'Exam Type', sortable: true },
  { key: 'exam_date', header: 'Exam Date', sortable: true },
  { key: 'generated_date', header: 'Generated', sortable: true },
  { key: 'total_days', header: 'Total Days', sortable: true },
  { key: 'daily_study_hours', header: 'Hours/Day', sortable: true },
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
