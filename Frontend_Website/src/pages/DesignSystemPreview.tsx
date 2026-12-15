import React, { useState } from 'react';
import {
  GlassCard,
  GlassButton,
  GlassIconButton,
  GlassTextField,
  GlassChip,
  GlassFilterChip,
  GlassDialog,
  GlassBottomSheet,
  GlassProgress,
  StatusPill,
  TestQuestionCard,
  ResultCard,
  AnalysisCard,
  ScheduleCard,
  EmptyState,
  ErrorState,
  SkeletonLoader,
  DataTable,
  FilterBar,
  ConfirmDialog,
  PermissionDeniedState,
} from '../components/glass';
import { RefreshCw, Search, Eye, Sparkles } from 'lucide-react';

export const DesignSystemPreview: React.FC = () => {
  // Visual state toggles strictly for catalog verification
  const [chipSelected, setChipSelected] = useState(true);
  const [filterChipSelected, setFilterChipSelected] = useState(true);
  const [isDialogOpen, setIsDialogOpen] = useState(false);
  const [isSheetOpen, setIsSheetOpen] = useState(false);
  const [isConfirmOpen, setIsConfirmOpen] = useState(false);
  const [selectedQuestionOption, setSelectedQuestionOption] = useState<number | null>(1);
  const [tableLoading, setTableLoading] = useState(false);
  const [tableSortKey, setTableSortKey] = useState<string>('name');
  const [tableSortDir, setTableSortDir] = useState<'asc' | 'desc'>('asc');
  const [tablePage, setTablePage] = useState(1);

  // Filter state
  const [filters, setFilters] = useState([
    {
      id: 'subject',
      label: 'Subject',
      options: [
        { label: 'All Subjects', value: 'all' },
        { label: 'Physics', value: 'physics' },
        { label: 'Chemistry', value: 'chemistry' },
        { label: 'Mathematics', value: 'math' },
      ],
      selectedValue: 'all',
    },
    {
      id: 'status',
      label: 'Status',
      options: [
        { label: 'All Statuses', value: 'all' },
        { label: 'Active', value: 'active' },
        { label: 'Completed', value: 'completed' },
      ],
      selectedValue: 'all',
    },
  ]);

  const handleFilterChange = (id: string, value: string) => {
    setFilters((prev) =>
      prev.map((f) => (f.id === id ? { ...f, selectedValue: value } : f))
    );
  };

  const handleFilterReset = () => {
    setFilters((prev) => prev.map((f) => ({ ...f, selectedValue: 'all' })));
  };

  // Sample table visual fixture
  const tableColumns = [
    { key: 'id', header: 'ID', sortable: true, className: 'w-24' },
    { key: 'name', header: 'Student Name', sortable: true },
    { key: 'exam', header: 'Exam Target', sortable: true },
    {
      key: 'status',
      header: 'Status',
      render: (row: { status: string }) => (
        <StatusPill
          status={row.status === 'ACTIVE' ? 'IN_PROGRESS' : 'COMPLETED'}
          label={row.status}
        />
      ),
    },
  ];

  const tableRows = [
    { id: 'ST-101', name: 'Aarav Sharma', exam: 'JEE_MAIN', status: 'ACTIVE' },
    { id: 'ST-102', name: 'Diya Patel', exam: 'NEET', status: 'COMPLETED' },
    { id: 'ST-103', name: 'Rohan Gupta', exam: 'JEE_ADVANCED', status: 'ACTIVE' },
    { id: 'ST-104', name: 'Ananya Verma', exam: 'JEE_COMBO', status: 'COMPLETED' },
  ];

  return (
    <div className="glass-page-bg text-[var(--color-text-primary)] min-h-screen py-10 px-4 sm:px-8 max-w-7xl mx-auto">
      {/* Header Banner */}
      <header className="mb-10 flex flex-col gap-3">
        <div className="flex items-center gap-3">
          <span className="p-2.5 rounded-xl bg-[var(--color-primary)]/24 border border-[var(--color-primary-variant)] text-[var(--color-primary-variant)]">
            <Sparkles className="w-6 h-6" aria-hidden="true" />
          </span>
          <div>
            <h1 className="text-3xl font-bold tracking-tight text-[var(--color-text-primary)]">
              Superadmin Design System
            </h1>
            <p className="text-sm text-[var(--color-text-secondary)]">
              Glassmorphism 2.0 component catalog &amp; visual token verification
            </p>
          </div>
        </div>

        <div className="p-3 rounded-xl glass-strong border border-[var(--color-primary-variant)]/50 text-xs text-[var(--color-primary-variant)]">
          DEVELOPMENT ONLY: Visual state fixtures displayed here are for token and component verification. They are strictly excluded from production domain data.
        </div>
      </header>

      <div className="flex flex-col gap-12">
        {/* 1. Surfaces */}
        <section aria-labelledby="sec-surfaces">
          <h2 id="sec-surfaces" className="text-xl font-semibold text-[var(--color-primary-variant)] mb-4">
            1. Glass Surfaces
          </h2>
          <div className="grid grid-cols-1 md:grid-cols-3 gap-4">
            <GlassCard>
              <h3 className="font-semibold text-[var(--color-text-primary)] mb-1">Default GlassCard</h3>
              <p className="text-xs text-[var(--color-text-secondary)]">
                Frosted white glass (58% white, 16px blur) with soft lavender border and purple shadow.
              </p>
            </GlassCard>

            <GlassCard strong>
              <h3 className="font-semibold text-[var(--color-text-primary)] mb-1">Strong GlassCard</h3>
              <p className="text-xs text-[var(--color-text-secondary)]">
                Elevated frosted white glass (80% white, 24px blur) for modals, chips, and menus.
              </p>
            </GlassCard>

            <GlassCard fallback>
              <h3 className="font-semibold text-[var(--color-text-primary)] mb-1">Fallback GlassCard</h3>
              <p className="text-xs text-[var(--color-text-secondary)]">
                Opaque solid var(--color-glass-fallback-solid) for environments without backdrop-filter support.
              </p>
            </GlassCard>
          </div>
        </section>

        {/* 2. Buttons */}
        <section aria-labelledby="sec-buttons">
          <h2 id="sec-buttons" className="text-xl font-semibold text-[var(--color-primary-variant)] mb-4">
            2. Buttons &amp; Icon Buttons
          </h2>
          <div className="flex flex-wrap items-center gap-3">
            <GlassButton label="Primary Button" kind="primary" />
            <GlassButton label="Secondary Button" kind="secondary" />
            <GlassButton label="Ghost Button" kind="ghost" />
            <GlassButton label="Danger Button" kind="danger" />
            <GlassButton label="Disabled Button" disabled />
            <GlassButton label="Loading Button" loading />
            <GlassIconButton
              icon={<RefreshCw className="w-5 h-5" />}
              aria-label="Refresh view"
              onClick={() => {}}
            />
          </div>
        </section>

        {/* 3. Status Pills */}
        <section aria-labelledby="sec-status">
          <h2 id="sec-status" className="text-xl font-semibold text-[var(--color-primary-variant)] mb-4">
            3. Status Pills (Mandatory Icon + Text)
          </h2>
          <div className="flex flex-wrap items-center gap-3">
            <StatusPill status="SCHEDULED" label="SCHEDULED" />
            <StatusPill status="IN_PROGRESS" label="IN PROGRESS" />
            <StatusPill status="COMPLETED" label="COMPLETED" />
            <StatusPill status="FAILED" label="FAILED" />
            <StatusPill status="PENDING" label="PENDING" />
            <StatusPill status="INFO" label="INFO" />
          </div>
        </section>

        {/* 4. Chips */}
        <section aria-labelledby="sec-chips">
          <h2 id="sec-chips" className="text-xl font-semibold text-[var(--color-primary-variant)] mb-4">
            4. Chips &amp; Filter Chips
          </h2>
          <div className="flex flex-wrap items-center gap-3">
            <GlassChip
              label="Selectable Chip"
              selected={chipSelected}
              onSelect={setChipSelected}
            />
            <GlassFilterChip
              label="Physics Filter"
              selected={filterChipSelected}
              onSelect={setFilterChipSelected}
              onClear={() => setFilterChipSelected(false)}
            />
            <GlassChip label="Disabled Chip" disabled />
          </div>
        </section>

        {/* 5. Inputs */}
        <section aria-labelledby="sec-inputs">
          <h2 id="sec-inputs" className="text-xl font-semibold text-[var(--color-primary-variant)] mb-4">
            5. Text Fields
          </h2>
          <div className="grid grid-cols-1 sm:grid-cols-3 gap-4">
            <GlassTextField
              label="Search Query"
              placeholder="Search students..."
              prefixIcon={<Search className="w-4 h-4" />}
            />
            <GlassTextField
              label="Password"
              type="password"
              defaultValue="password123"
              suffixIcon={<Eye className="w-4 h-4 cursor-pointer" />}
            />
            <GlassTextField
              label="Field with Error"
              defaultValue="Invalid Student ID"
              error="ID must follow format ST-XXXX"
            />
          </div>
        </section>

        {/* 6. Dialogs & Sheets */}
        <section aria-labelledby="sec-dialogs">
          <h2 id="sec-dialogs" className="text-xl font-semibold text-[var(--color-primary-variant)] mb-4">
            6. Dialogs &amp; Bottom Sheets
          </h2>
          <div className="flex flex-wrap items-center gap-3">
            <GlassButton
              label="Open GlassDialog"
              kind="secondary"
              onClick={() => setIsDialogOpen(true)}
            />
            <GlassButton
              label="Open BottomSheet"
              kind="ghost"
              onClick={() => setIsSheetOpen(true)}
            />
            <GlassButton
              label="Open ConfirmDialog"
              kind="danger"
              onClick={() => setIsConfirmOpen(true)}
            />
          </div>

          <GlassDialog
            isOpen={isDialogOpen}
            title="Exam Submission"
            description="Are you sure you want to finish and submit this test session?"
            confirmLabel="Submit Test"
            onConfirm={() => setIsDialogOpen(false)}
            onCancel={() => setIsDialogOpen(false)}
            preventScrimClose={false}
          />

          <GlassBottomSheet
            isOpen={isSheetOpen}
            onClose={() => setIsSheetOpen(false)}
            title="Session Instructions"
          >
            <p className="text-sm text-[var(--color-text-secondary)] leading-relaxed py-2">
              All questions have equal weighting. Marking scheme applies: +4 for correct, -1 for incorrect. Review answers before final submission.
            </p>
          </GlassBottomSheet>

          <ConfirmDialog
            isOpen={isConfirmOpen}
            title="Delete Student Record"
            description="This will permanently delete the student account and test history."
            confirmTextRequired="DELETE"
            requireCheckbox={true}
            confirmLabel="Delete Permanently"
            onConfirm={() => setIsConfirmOpen(false)}
            onCancel={() => setIsConfirmOpen(false)}
          />
        </section>

        {/* 7. Progress */}
        <section aria-labelledby="sec-progress">
          <h2 id="sec-progress" className="text-xl font-semibold text-[var(--color-primary-variant)] mb-4">
            7. Progress Bars
          </h2>
          <div className="grid grid-cols-1 sm:grid-cols-2 gap-6">
            <GlassProgress value={0.72} label="Determinate Progress (72%)" />
            <GlassProgress value={null} label="Indeterminate Indicator" />
          </div>
        </section>

        {/* 8. Feature Cards */}
        <section aria-labelledby="sec-feature-cards">
          <h2 id="sec-feature-cards" className="text-xl font-semibold text-[var(--color-primary-variant)] mb-4">
            8. Endpoint-Backed Feature Cards
          </h2>
          <div className="grid grid-cols-1 lg:grid-cols-2 gap-6">
            <TestQuestionCard
              questionNumber={2}
              stem="Find the angular momentum $L = \frac{n h}{2\pi}$ for $n=3$ in Bohr orbit."
              options={[
                '$\\frac{3h}{2\\pi}$',
                '$\\frac{h}{2\\pi}$',
                '$\\frac{2h}{3\\pi}$',
                '$\\frac{3h}{\\pi}$',
              ]}
              selectedOptionIndex={selectedQuestionOption}
              onSelectOption={setSelectedQuestionOption}
            />

            <ResultCard
              percentage={82.5}
              score={247.5}
              totalMarks={300}
              examType="JEE_MAIN"
            />
          </div>

          <div className="grid grid-cols-1 lg:grid-cols-2 gap-6 mt-6">
            <AnalysisCard
              title="Subject Mastery Analysis"
              rows={[
                { topic: 'Physics: Modern Physics', accuracy: 88, priority: 'LOW', performance: 'strong' },
                { topic: 'Chemistry: Thermodynamics', accuracy: 64, priority: 'MEDIUM', performance: 'moderate' },
                { topic: 'Math: Coordinate Geometry', accuracy: 42, priority: 'HIGH', performance: 'weak' },
              ]}
            />

            <ScheduleCard
              dayNumber={18}
              date="Thursday, Nov 13"
              completedHours={3.5}
              totalHours={5.0}
              progress={0.7}
              status="active"
              topics={[
                { name: 'Wave Optics Practice Problems', allocatedHours: 2.0, isCompleted: true },
                { name: 'Coordination Chemistry Quiz', allocatedHours: 1.5, isCompleted: true },
                { name: 'Probability Mock Test', allocatedHours: 1.5, isCompleted: false },
              ]}
            />
          </div>
        </section>

        {/* 9. Data Table & Filter Bar */}
        <section aria-labelledby="sec-data-table">
          <h2 id="sec-data-table" className="text-xl font-semibold text-[var(--color-primary-variant)] mb-4">
            9. Superadmin DataTable &amp; FilterBar
          </h2>
          <div className="flex flex-col gap-4">
            <FilterBar
              filters={filters}
              onFilterChange={handleFilterChange}
              onReset={handleFilterReset}
            />

            <div className="flex items-center gap-2 self-end text-xs">
              <button
                type="button"
                onClick={() => setTableLoading(!tableLoading)}
                className="px-2.5 py-1 rounded-lg glass-strong text-[var(--color-text-secondary)] hover:text-[var(--color-text-primary)] cursor-pointer"
              >
                Toggle Loading State ({tableLoading ? 'ON' : 'OFF'})
              </button>
            </div>

            <DataTable
              caption="Student Enrollment List"
              columns={tableColumns}
              rows={tableRows}
              loading={tableLoading}
              sortKey={tableSortKey}
              sortDirection={tableSortDir}
              onSort={(key) => {
                if (tableSortKey === key) {
                  setTableSortDir(tableSortDir === 'asc' ? 'desc' : 'asc');
                } else {
                  setTableSortKey(key);
                  setTableSortDir('asc');
                }
              }}
              page={tablePage}
              pageSize={10}
              totalRows={tableRows.length}
              onPageChange={setTablePage}
            />
          </div>
        </section>

        {/* 10. States & Skeletons */}
        <section aria-labelledby="sec-states">
          <h2 id="sec-states" className="text-xl font-semibold text-[var(--color-primary-variant)] mb-4">
            10. Loading, Empty, Error, &amp; Permission States
          </h2>
          <div className="grid grid-cols-1 md:grid-cols-2 gap-6">
            <GlassCard>
              <h3 className="text-sm font-semibold text-[var(--color-primary-variant)] mb-4">Skeleton Loaders</h3>
              <div className="flex flex-col gap-3">
                <SkeletonLoader height={28} width="60%" />
                <SkeletonLoader height={18} width="90%" />
                <SkeletonLoader height={18} width="75%" />
              </div>
            </GlassCard>

            <GlassCard>
              <EmptyState
                title="No Assignments Due"
                message="You're all caught up with your study targets for this week."
                actionLabel="View Archive"
                onAction={() => {}}
              />
            </GlassCard>

            <GlassCard>
              <ErrorState
                title="Connection Error"
                message="Unable to reach the question bank service. Please check your network."
                onRetry={() => {}}
                retryLabel="Retry Connection"
              />
            </GlassCard>

            <GlassCard>
              <PermissionDeniedState
                title="Restricted Superadmin Access"
                message="Your current account lacks permissions to view user administration records."
                onBack={() => {}}
                backLabel="Return to Dashboard"
              />
            </GlassCard>
          </div>
        </section>
      </div>
    </div>
  );
};

