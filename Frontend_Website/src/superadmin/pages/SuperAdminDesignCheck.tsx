import React, { useState } from 'react';
import { Cpu, Search, ShieldCheck, Layers } from 'lucide-react';
import {
  GlassCard,
  GlassButton,
  GlassTextField,
  GlassChip,
  GlassDialog,
  GlassBottomSheet,
  StatusPill,
  DataTable,
  FilterBar,
  SkeletonLoader,
  EmptyState,
  ErrorState,
  ConfirmDialog,
  Column,
  FilterGroup,
} from '../../components/glass';

interface SampleRow {
  id: string;
  name: string;
  role: string;
  status: 'COMPLETED' | 'IN_PROGRESS' | 'PENDING';
}

const SAMPLE_ROWS: SampleRow[] = [
  { id: 'usr_01', name: 'Dr. Rajesh Sharma', role: 'Parent', status: 'COMPLETED' },
  { id: 'usr_02', name: 'Aarav Sharma', role: 'Student', status: 'IN_PROGRESS' },
  { id: 'usr_03', name: 'Meera Iyer', role: 'Student', status: 'PENDING' },
];

export const SuperAdminDesignCheck: React.FC = () => {
  const [searchValue, setSearchValue] = useState('');
  const [chipSelected, setChipSelected] = useState(true);
  const [dialogOpen, setDialogOpen] = useState(false);
  const [sheetOpen, setSheetOpen] = useState(false);
  const [confirmOpen, setConfirmOpen] = useState(false);
  const [sortKey, setSortKey] = useState<string>('name');
  const [sortDir, setSortDir] = useState<'asc' | 'desc'>('asc');
  const [page, setPage] = useState(1);
  const [filters, setFilters] = useState<FilterGroup[]>([
    {
      id: 'role',
      label: 'Role',
      options: [
        { label: 'All Roles', value: 'all' },
        { label: 'Parent', value: 'parent' },
        { label: 'Student', value: 'student' },
      ],
      selectedValue: 'all',
    },
  ]);

  const columns: Column<SampleRow>[] = [
    { key: 'id', header: 'ID', sortable: true },
    { key: 'name', header: 'Account Name', sortable: true },
    { key: 'role', header: 'Role' },
    {
      key: 'status',
      header: 'Status',
      render: (row) => <StatusPill status={row.status} label={row.status} />,
    },
  ];

  return (
    <div className="glass-page-bg bg-abstract-grid min-h-screen p-6 md:p-10 text-[var(--color-text-primary)]">
      <div className="max-w-6xl mx-auto space-y-6 animate-page-enter">
        {/* Header Surface: soft-3d-card + gradient CTA */}
        <div className="soft-3d-card rounded-3xl p-6 flex flex-col md:flex-row md:items-center justify-between gap-4">
          <div className="space-y-1">
            <div className="inline-flex items-center gap-2 text-xs font-bold uppercase tracking-wider text-[var(--color-primary-strong)]">
              <ShieldCheck className="w-4 h-4" />
              <span>SuperAdmin Design Binding Check (Phase 01 · Task 1.3)</span>
            </div>
            <h1 className="text-2xl font-extrabold text-gradient-lavender">
              Light Lavender Glass Primitives
            </h1>
            <p className="text-sm text-[var(--color-text-secondary)]">
              Temporary verification route mounting all 13 bound primitives on{' '}
              <code className="font-mono text-xs text-[var(--color-primary-deep)]">
                .glass-page-bg .bg-abstract-grid
              </code>
              .
            </p>
          </div>
          <div className="flex flex-wrap items-center gap-2">
            <GlassButton
              label="Open Dialog"
              kind="primary"
              icon={<Cpu className="w-4 h-4" />}
              onClick={() => setDialogOpen(true)}
            />
            <GlassButton
              label="Open Bottom Sheet"
              kind="secondary"
              icon={<Layers className="w-4 h-4" />}
              onClick={() => setSheetOpen(true)}
            />
            <GlassButton
              label="Open Confirm"
              kind="danger"
              onClick={() => setConfirmOpen(true)}
            />
          </div>
        </div>

        {/* Controls: GlassCard, GlassTextField, GlassChip, StatusPill, FilterBar */}
        <GlassCard strong className="space-y-4">
          <h2 className="text-lg font-semibold text-[var(--color-text-primary)]">
            Inputs, Chips &amp; Status Tokens
          </h2>
          <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
            <GlassTextField
              label="Search Registry"
              value={searchValue}
              onChange={(e) => setSearchValue(e.target.value)}
              placeholder="Search parent or student…"
              helperText="Uses .glass-well surface and --color-focus-ring"
              prefixIcon={<Search className="w-4 h-4" />}
            />
            <div className="flex flex-col justify-center gap-3">
              <div className="flex flex-wrap items-center gap-2">
                <GlassChip
                  label="Verified SuperAdmin"
                  selected={chipSelected}
                  onSelect={setChipSelected}
                />
                <StatusPill status="COMPLETED" label="Success" />
                <StatusPill status="PENDING" label="Warning" />
                <StatusPill status="FAILED" label="Error" />
                <StatusPill status="IN_PROGRESS" label="Active" />
              </div>
              <div className="flex items-center gap-2 text-xs text-[var(--color-text-muted)]">
                <span>Brand tokens:</span>
                <span className="inline-block w-4 h-4 rounded-full bg-[var(--color-primary)]" />
                <span className="inline-block w-4 h-4 rounded-full bg-[var(--color-primary-mid)]" />
                <span className="inline-block w-4 h-4 rounded-full bg-[var(--color-primary-strong)]" />
                <span className="inline-block w-4 h-4 rounded-full bg-[var(--color-primary-deep)]" />
                <span className="inline-block w-4 h-4 rounded-full bg-[var(--color-accent-orchid)]" />
              </div>
            </div>
          </div>

          <FilterBar
            filters={filters}
            onFilterChange={(id, value) =>
              setFilters((prev) =>
                prev.map((f) => (f.id === id ? { ...f, selectedValue: value } : f))
              )
            }
            onReset={() =>
              setFilters((prev) => prev.map((f) => ({ ...f, selectedValue: 'all' })))
            }
          />
        </GlassCard>

        {/* DataTable */}
        <GlassCard className="space-y-3">
          <h2 className="text-lg font-semibold text-[var(--color-text-primary)]">
            DataTable Primitive
          </h2>
          <DataTable
            columns={columns}
            rows={SAMPLE_ROWS}
            caption="Design check sample table"
            sortKey={sortKey}
            sortDirection={sortDir}
            onSort={(key) => {
              if (sortKey === key) {
                setSortDir((d) => (d === 'asc' ? 'desc' : 'asc'));
              } else {
                setSortKey(key);
                setSortDir('asc');
              }
            }}
            page={page}
            pageSize={3}
            totalRows={3}
            onPageChange={setPage}
          />
        </GlassCard>

        {/* Loading / Empty / Error States */}
        <div className="grid grid-cols-1 md:grid-cols-3 gap-6">
          <GlassCard className="space-y-3">
            <h3 className="text-sm font-semibold text-[var(--color-text-primary)]">
              SkeletonLoader
            </h3>
            <SkeletonLoader height={20} width="70%" />
            <SkeletonLoader height={16} width="100%" />
            <SkeletonLoader height={16} width="85%" />
          </GlassCard>

          <GlassCard>
            <EmptyState
              title="EmptyState"
              message="Zero-data placeholder with primary CTA."
              actionLabel="Seed Item"
              onAction={() => {}}
            />
          </GlassCard>

          <GlassCard>
            <ErrorState
              title="ErrorState"
              message="Error envelope presentation with retry action."
              retryLabel="Retry Probe"
              onRetry={() => {}}
            />
          </GlassCard>
        </div>

        {/* Modals / Sheets */}
        <GlassDialog
          isOpen={dialogOpen}
          title="GlassDialog Primitive"
          description="Pearl-glass modal dialog bound to --color-scrim and --color-glass-surface-strong."
          confirmLabel="Acknowledge"
          onConfirm={() => setDialogOpen(false)}
          onCancel={() => setDialogOpen(false)}
        >
          <p className="text-sm text-[var(--color-text-secondary)]">
            All SuperAdmin confirmation flows reuse shared glass dialogs.
          </p>
        </GlassDialog>

        <GlassBottomSheet
          isOpen={sheetOpen}
          onClose={() => setSheetOpen(false)}
          title="GlassBottomSheet Primitive"
        >
          <p className="text-sm text-[var(--color-text-secondary)]">
            Responsive bottom sheet for mobile filters and detail drawers.
          </p>
        </GlassBottomSheet>

        <ConfirmDialog
          isOpen={confirmOpen}
          title="ConfirmDialog Primitive"
          description="Destructive-action gate with typed confirmation."
          confirmTextRequired="CONFIRM"
          requireCheckbox
          onConfirm={() => setConfirmOpen(false)}
          onCancel={() => setConfirmOpen(false)}
        />
      </div>
    </div>
  );
};

export default SuperAdminDesignCheck;
