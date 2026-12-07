import React, { useEffect, useState, useCallback, useMemo } from 'react';
import {
  Users,
  Award,
  Lock,
  Unlock,
  ShieldAlert,
  Flame,
  MessageSquare,
  KeyRound,
  RefreshCw,
  Search,
  CheckCircle2,
  X,
} from 'lucide-react';
import { getUsers, executeUserAction, toPanelError } from '../api';
import { logLocalAudit } from '../localAudit';
import type { UsersResponse, ParentRow, StudentRow } from '../types';
import { DataTable, type Column } from '../../components/glass/DataTable';
import { FilterBar, type FilterGroup } from '../../components/glass/FilterBar';
import { StatusPill } from '../../components/glass/StatusPill';
import { ConfirmDialog } from '../../components/glass/ConfirmDialog';
import { SkeletonLoader } from '../../components/glass/SkeletonLoader';
import { ErrorState } from '../../components/glass/ErrorState';

export const SuperAdminUsers: React.FC = () => {
  const [data, setData] = useState<UsersResponse | null>(null);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [statusBanner, setStatusBanner] = useState<{ message: string; isError?: boolean } | null>(null);

  // Filters
  const [roleFilter, setRoleFilter] = useState<'all' | 'parents' | 'students'>('all');
  const [searchQuery, setSearchQuery] = useState('');

  // Selected Row for Drawer
  const [selectedParent, setSelectedParent] = useState<ParentRow | null>(null);
  const [selectedStudent, setSelectedStudent] = useState<StudentRow | null>(null);

  // Action Dialog State
  const [dialogState, setDialogState] = useState<{
    isOpen: boolean;
    action: string;
    targetId: string;
    targetName: string;
    description: string;
    confirmTextRequired?: string;
    isDestructive?: boolean;
    customValue?: any;
  }>({
    isOpen: false,
    action: '',
    targetId: '',
    targetName: '',
    description: '',
  });

  // Award XP custom input
  const [awardXpAmount, setAwardXpAmount] = useState<number>(100);

  const fetchUsers = useCallback(async () => {
    setLoading(true);
    setError(null);
    try {
      const res = await getUsers();
      setData(res);
    } catch (err: unknown) {
      const panelErr = toPanelError(err);
      setError(panelErr.detail || panelErr.message);
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => {
    fetchUsers();
  }, [fetchUsers]);

  const handleActionConfirm = async () => {
    const { action, targetId, customValue } = dialogState;
    setDialogState((prev) => ({ ...prev, isOpen: false }));

    try {
      const res = await executeUserAction({
        action,
        target_id: targetId,
        value: customValue,
      });

      setStatusBanner({ message: res.message });
      logLocalAudit(action, targetId, res.message);
      await fetchUsers();
    } catch (err: unknown) {
      const panelErr = toPanelError(err);
      const detail = panelErr.detail || panelErr.message;
      setStatusBanner({ message: `Action failed: ${detail}`, isError: true });
      logLocalAudit(action, targetId, `FAILED: ${detail}`);
    }
  };

  // FilterBar setup
  const filterGroups: FilterGroup[] = useMemo(
    () => [
      {
        id: 'role',
        label: 'Role Segment',
        options: [
          { label: 'All Users', value: 'all' },
          { label: 'Parents', value: 'parents' },
          { label: 'Students', value: 'students' },
        ],
        selectedValue: roleFilter,
      },
    ],
    [roleFilter]
  );

  const handleFilterChange = (id: string, val: string) => {
    if (id === 'role') setRoleFilter(val as any);
  };

  const handleFilterReset = () => {
    setRoleFilter('all');
    setSearchQuery('');
  };

  // Filtered lists
  const filteredParents = useMemo(() => {
    if (!data?.parents) return [];
    if (roleFilter === 'students') return [];
    const q = searchQuery.toLowerCase().trim();
    if (!q) return data.parents;
    return data.parents.filter(
      (p) =>
        p.name.toLowerCase().includes(q) ||
        p.email.toLowerCase().includes(q) ||
        p.parent_id.toLowerCase().includes(q)
    );
  }, [data, roleFilter, searchQuery]);

  const filteredStudents = useMemo(() => {
    if (!data?.students) return [];
    if (roleFilter === 'parents') return [];
    const q = searchQuery.toLowerCase().trim();
    if (!q) return data.students;
    return data.students.filter(
      (s) =>
        s.name.toLowerCase().includes(q) ||
        s.username.toLowerCase().includes(q) ||
        s.child_id.toLowerCase().includes(q)
    );
  }, [data, roleFilter, searchQuery]);

  // Parent Columns
  const parentColumns: Column<ParentRow>[] = [
    {
      key: 'name',
      header: 'Parent Name',
      sortable: true,
      render: (p) => (
        <button
          type="button"
          onClick={() => setSelectedParent(p)}
          className="text-left font-bold text-white hover:text-sky-400 cursor-pointer"
        >
          {p.name}
          <span className="block text-[11px] text-slate-500 font-mono font-normal">
            {p.parent_id}
          </span>
        </button>
      ),
    },
    { key: 'email', header: 'Email', sortable: true },
    { key: 'phone', header: 'Phone', sortable: true },
    {
      key: 'plan_name',
      header: 'Subscription Plan',
      sortable: true,
      render: (p) => (
        <StatusPill
          status={p.subscription_status === 'active' ? 'COMPLETED' : 'INFO'}
          label={p.plan_name || 'Free Plan'}
        />
      ),
    },
    {
      key: 'subscription_status',
      header: 'Status',
      sortable: true,
      render: (p) => (
        <span
          className={`text-xs font-semibold uppercase ${
            p.subscription_status === 'active' ? 'text-emerald-400' : 'text-slate-400'
          }`}
        >
          {p.subscription_status}
        </span>
      ),
    },
    {
      key: 'created_at',
      header: 'Joined',
      sortable: true,
      render: (p) => (
        <span className="text-xs text-slate-400 font-mono">
          {new Date(p.created_at).toLocaleDateString()}
        </span>
      ),
    },
    {
      key: 'actions',
      header: 'Actions',
      render: (p) => (
        <div className="flex items-center gap-1.5">
          <button
            type="button"
            title="Grant Premium Yearly"
            onClick={() =>
              setDialogState({
                isOpen: true,
                action: 'grant_premium',
                targetId: p.parent_id,
                targetName: p.name,
                description: `Upgrade ${p.name} (${p.parent_id}) to Premium Yearly with 365 days access.`,
                isDestructive: false,
              })
            }
            className="px-2 py-1 text-xs font-bold rounded-lg bg-emerald-500/10 hover:bg-emerald-500/20 text-emerald-400 border border-emerald-500/30 cursor-pointer"
          >
            Grant
          </button>
          <button
            type="button"
            title="Revoke Premium (Downgrade to Free)"
            onClick={() =>
              setDialogState({
                isOpen: true,
                action: 'revoke_premium',
                targetId: p.parent_id,
                targetName: p.name,
                description: `Downgrade ${p.name} to the Free Plan. Type the parent ID to confirm.`,
                confirmTextRequired: p.parent_id,
                isDestructive: true,
              })
            }
            className="px-2 py-1 text-xs font-bold rounded-lg bg-rose-500/10 hover:bg-rose-500/20 text-rose-400 border border-rose-500/30 cursor-pointer"
          >
            Revoke
          </button>
        </div>
      ),
    },
  ];

  // Student Columns
  const studentColumns: Column<StudentRow>[] = [
    {
      key: 'name',
      header: 'Student Name',
      sortable: true,
      render: (s) => (
        <button
          type="button"
          onClick={() => setSelectedStudent(s)}
          className="text-left font-bold text-white hover:text-sky-400 cursor-pointer"
        >
          {s.name}
          <span className="block text-[11px] text-slate-500 font-mono font-normal">
            @{s.username} • {s.child_id}
          </span>
        </button>
      ),
    },
    {
      key: 'grade',
      header: 'Grade & Scope',
      render: (s) => (
        <span className="text-xs text-slate-300">
          Grade {s.grade} • {(s.exam_scope || []).join(', ')}
        </span>
      ),
    },
    {
      key: 'completion_pct',
      header: 'Progress',
      sortable: true,
      render: (s) => (
        <div className="w-24">
          <div className="flex justify-between text-[11px] text-slate-400 mb-1">
            <span>{s.completion_pct}%</span>
          </div>
          <div className="w-full h-1.5 rounded-full bg-slate-800 overflow-hidden">
            <div
              className="h-full rounded-full bg-sky-400"
              style={{ width: `${Math.min(s.completion_pct, 100)}%` }}
            />
          </div>
        </div>
      ),
    },
    {
      key: 'counts',
      header: 'Micro-Topics',
      render: (s) => (
        <div className="flex items-center gap-1 text-[10px] font-mono">
          <span className="px-1.5 py-0.5 rounded bg-slate-800 text-slate-400" title="Untouched">
            {s.counts?.UNTOUCHED ?? 0}
          </span>
          <span className="px-1.5 py-0.5 rounded bg-amber-500/20 text-amber-300" title="Learning">
            {s.counts?.LEARNING ?? 0}
          </span>
          <span className="px-1.5 py-0.5 rounded bg-emerald-500/20 text-emerald-300" title="Mastered">
            {s.counts?.MASTERED ?? 0}
          </span>
        </div>
      ),
    },
    {
      key: 'xp',
      header: 'XP / Streak',
      sortable: true,
      render: (s) => (
        <div className="text-xs">
          <span className="font-bold text-amber-300">{s.xp} XP</span>
          <span className="block text-[11px] text-slate-500">{s.streak_days}d streak • {s.badges?.length ?? 0} badges</span>
        </div>
      ),
    },
    {
      key: 'actions',
      header: 'Actions',
      render: (s) => {
        const hasLocked = (s.locked_topics?.length ?? 0) > 0;
        return (
          <div className="flex items-center gap-1.5 flex-wrap">
            {hasLocked ? (
              <button
                type="button"
                title="Unlock Concept Wall"
                onClick={() =>
                  setDialogState({
                    isOpen: true,
                    action: 'unlock_concept_wall',
                    targetId: s.child_id,
                    targetName: s.name,
                    description: `Clear all Concept Wall locks and reset failure counters for ${s.name}.`,
                    isDestructive: false,
                  })
                }
                className="px-2 py-1 text-xs font-bold rounded-lg bg-emerald-500/10 hover:bg-emerald-500/20 text-emerald-400 border border-emerald-500/30 cursor-pointer"
              >
                Unlock Wall
              </button>
            ) : (
              <button
                type="button"
                title="Trigger Concept Wall Lock"
                onClick={() =>
                  setDialogState({
                    isOpen: true,
                    action: 'trigger_concept_wall',
                    targetId: s.child_id,
                    targetName: s.name,
                    description: `Trigger an emergency Concept Wall lock on ${s.name}. Type child ID to confirm.`,
                    confirmTextRequired: s.child_id,
                    isDestructive: true,
                  })
                }
                className="px-2 py-1 text-xs font-bold rounded-lg bg-amber-500/10 hover:bg-amber-500/20 text-amber-400 border border-amber-500/30 cursor-pointer"
              >
                Trigger Wall
              </button>
            )}

            <button
              type="button"
              title="Award XP Points"
              onClick={() => {
                const pts = prompt('Enter XP amount to award:', '100');
                if (pts && !isNaN(Number(pts)) && Number(pts) > 0) {
                  setDialogState({
                    isOpen: true,
                    action: 'award_xp',
                    targetId: s.child_id,
                    targetName: s.name,
                    description: `Award +${Number(pts)} XP points to ${s.name} (${s.child_id}).`,
                    customValue: Number(pts),
                    isDestructive: false,
                  });
                }
              }}
              className="px-2 py-1 text-xs font-bold rounded-lg bg-violet-500/10 hover:bg-violet-500/20 text-violet-400 border border-violet-500/30 cursor-pointer"
            >
              +XP
            </button>

            <button
              type="button"
              title="Reset Daily Chat Cap"
              onClick={() =>
                setDialogState({
                  isOpen: true,
                  action: 'reset_chat_cap',
                  targetId: s.child_id,
                  targetName: s.name,
                  description: `Reset daily Hermes AI chat turns to 0 for ${s.name}.`,
                  isDestructive: false,
                })
              }
              className="px-2 py-1 text-xs font-bold rounded-lg bg-sky-500/10 hover:bg-sky-500/20 text-sky-400 border border-sky-500/30 cursor-pointer"
            >
              Reset Cap
            </button>

            {/* Always disabled child credentials reset with mandatory Gap #2 tooltip */}
            <button
              type="button"
              disabled
              title="BACKEND CHANGE REQUIRED (phase-01 §11 gap #2) — POST /api/superadmin/users/action action=reset_child_credentials is PROPOSED, not implemented."
              className="px-2 py-1 text-xs font-bold rounded-lg bg-slate-800/40 text-slate-600 border border-slate-700/30 cursor-not-allowed opacity-50"
            >
              Reset Credentials
            </button>
          </div>
        );
      },
    },
  ];

  if (loading) {
    return (
      <div className="space-y-6">
        <SkeletonLoader height={80} className="w-full rounded-2xl" />
        <SkeletonLoader height={240} className="w-full rounded-2xl" />
      </div>
    );
  }

  if (error || !data) {
    return (
      <ErrorState
        title="Failed to Load Users"
        message={error || 'An unexpected error occurred while fetching platform users directory.'}
        onRetry={fetchUsers}
        retryLabel="Retry Users Directory"
      />
    );
  }

  return (
    <div className="space-y-6">
      {statusBanner && (
        <div
          role="status"
          className={`p-4 rounded-xl border text-xs flex items-center justify-between ${
            statusBanner.isError
              ? 'border-rose-500/40 bg-rose-950/20 text-rose-300'
              : 'border-emerald-500/40 bg-emerald-950/20 text-emerald-300'
          }`}
        >
          <span>{statusBanner.message}</span>
          <button
            type="button"
            onClick={() => setStatusBanner(null)}
            className="p-1 text-slate-400 hover:text-white cursor-pointer"
          >
            <X className="w-4 h-4" />
          </button>
        </div>
      )}

      {/* Filter and Search Bar */}
      <div className="p-4 rounded-2xl border border-slate-800 bg-slate-900/60 backdrop-blur-md flex flex-col sm:flex-row items-center justify-between gap-4">
        <div className="flex items-center gap-3 w-full sm:w-auto">
          <FilterBar
            filters={filterGroups}
            onFilterChange={handleFilterChange}
            onReset={handleFilterReset}
          />
        </div>

        <div className="relative w-full sm:w-64">
          <div className="absolute inset-y-0 left-0 pl-3 flex items-center pointer-events-none text-slate-500">
            <Search className="w-3.5 h-3.5" />
          </div>
          <input
            type="text"
            value={searchQuery}
            onChange={(e) => setSearchQuery(e.target.value)}
            placeholder="Search name, email, id..."
            className="w-full pl-9 pr-3 py-1.5 rounded-xl border border-slate-700 bg-slate-950/80 text-xs text-slate-200 focus:outline-none focus:ring-2 focus:ring-sky-500/50"
          />
        </div>
      </div>

      {/* Parents Section */}
      {(roleFilter === 'all' || roleFilter === 'parents') && (
        <div className="space-y-3">
          <div className="flex items-center justify-between px-1">
            <h3 className="text-sm font-bold text-white flex items-center gap-2">
              <Users className="w-4 h-4 text-sky-400" />
              Parents Directory ({filteredParents.length})
            </h3>
          </div>
          <DataTable
            columns={parentColumns}
            rows={filteredParents}
            caption="Parents Directory"
          />
        </div>
      )}

      {/* Students Section */}
      {(roleFilter === 'all' || roleFilter === 'students') && (
        <div className="space-y-3 pt-4">
          <div className="flex items-center justify-between px-1">
            <h3 className="text-sm font-bold text-white flex items-center gap-2">
              <Award className="w-4 h-4 text-amber-400" />
              Students Directory ({filteredStudents.length})
            </h3>
          </div>
          <DataTable
            columns={studentColumns}
            rows={filteredStudents}
            caption="Students Directory"
          />
        </div>
      )}

      {/* Detail Drawer (Parent) */}
      {selectedParent && (
        <div
          role="dialog"
          aria-modal="true"
          className="fixed inset-0 z-50 bg-slate-950/80 backdrop-blur-sm flex justify-end"
        >
          <div className="w-full max-w-md bg-slate-900 border-l border-slate-800 p-6 h-full overflow-y-auto space-y-6">
            <div className="flex items-center justify-between pb-4 border-b border-slate-800">
              <div>
                <h3 className="text-lg font-bold text-white">{selectedParent.name}</h3>
                <p className="text-xs text-slate-400 font-mono">{selectedParent.parent_id}</p>
              </div>
              <button
                type="button"
                onClick={() => setSelectedParent(null)}
                className="p-2 text-slate-400 hover:text-white rounded-lg hover:bg-slate-800 cursor-pointer"
              >
                <X className="w-5 h-5" />
              </button>
            </div>

            <div className="space-y-4 text-xs">
              <div>
                <label className="text-slate-500 font-semibold uppercase">Email</label>
                <p className="text-slate-200 mt-0.5">{selectedParent.email}</p>
              </div>
              <div>
                <label className="text-slate-500 font-semibold uppercase">Phone</label>
                <p className="text-slate-200 mt-0.5">{selectedParent.phone}</p>
              </div>
              <div>
                <label className="text-slate-500 font-semibold uppercase">Language</label>
                <p className="text-slate-200 mt-0.5">{selectedParent.language}</p>
              </div>
              <div>
                <label className="text-slate-500 font-semibold uppercase">Subscription Plan</label>
                <p className="text-slate-200 mt-0.5">{selectedParent.plan_name} ({selectedParent.plan_id})</p>
              </div>
              <div>
                <label className="text-slate-500 font-semibold uppercase">Status</label>
                <p className="text-slate-200 mt-0.5 uppercase font-bold text-emerald-400">{selectedParent.subscription_status}</p>
              </div>
              <div>
                <label className="text-slate-500 font-semibold uppercase">Account Created</label>
                <p className="text-slate-200 mt-0.5 font-mono">{selectedParent.created_at}</p>
              </div>
            </div>
          </div>
        </div>
      )}

      {/* Detail Drawer (Student) */}
      {selectedStudent && (
        <div
          role="dialog"
          aria-modal="true"
          className="fixed inset-0 z-50 bg-slate-950/80 backdrop-blur-sm flex justify-end"
        >
          <div className="w-full max-w-md bg-slate-900 border-l border-slate-800 p-6 h-full overflow-y-auto space-y-6">
            <div className="flex items-center justify-between pb-4 border-b border-slate-800">
              <div>
                <h3 className="text-lg font-bold text-white">{selectedStudent.name}</h3>
                <p className="text-xs text-slate-400 font-mono">@{selectedStudent.username} • {selectedStudent.child_id}</p>
              </div>
              <button
                type="button"
                onClick={() => setSelectedStudent(null)}
                className="p-2 text-slate-400 hover:text-white rounded-lg hover:bg-slate-800 cursor-pointer"
              >
                <X className="w-5 h-5" />
              </button>
            </div>

            <div className="space-y-4 text-xs">
              <div>
                <label className="text-slate-500 font-semibold uppercase">Grade &amp; Age</label>
                <p className="text-slate-200 mt-0.5">Grade {selectedStudent.grade} • Age {selectedStudent.age}</p>
              </div>
              <div>
                <label className="text-slate-500 font-semibold uppercase">Parent ID</label>
                <p className="text-slate-200 mt-0.5 font-mono">{selectedStudent.parent_id}</p>
              </div>
              <div>
                <label className="text-slate-500 font-semibold uppercase">Exam Scope</label>
                <p className="text-slate-200 mt-0.5 font-bold text-sky-400">{(selectedStudent.exam_scope || []).join(', ')}</p>
              </div>
              <div>
                <label className="text-slate-500 font-semibold uppercase">Completion Rate</label>
                <p className="text-slate-200 mt-0.5">{selectedStudent.completion_pct}%</p>
              </div>
              <div>
                <label className="text-slate-500 font-semibold uppercase">Gamification Metrics</label>
                <p className="text-slate-200 mt-0.5 font-bold text-amber-300">
                  {selectedStudent.xp} XP • {selectedStudent.streak_days} Days Streak • {selectedStudent.weekly_league_points} League Pts
                </p>
              </div>
              <div>
                <label className="text-slate-500 font-semibold uppercase">Locked Concept Wall Topics</label>
                <div className="mt-1 space-y-1">
                  {(!selectedStudent.locked_topics || selectedStudent.locked_topics.length === 0) ? (
                    <span className="text-slate-400 italic">None locked</span>
                  ) : (
                    selectedStudent.locked_topics.map((t) => (
                      <span key={t} className="inline-block mr-1 mb-1 px-2 py-0.5 rounded bg-rose-500/20 text-rose-300 font-mono text-[11px]">
                        {t}
                      </span>
                    ))
                  )}
                </div>
              </div>
              <div>
                <label className="text-slate-500 font-semibold uppercase">Earned Badges</label>
                <div className="mt-1 flex flex-wrap gap-1">
                  {(!selectedStudent.badges || selectedStudent.badges.length === 0) ? (
                    <span className="text-slate-400 italic">No badges earned</span>
                  ) : (
                    selectedStudent.badges.map((b) => (
                      <span key={b} className="px-2 py-0.5 rounded-full bg-violet-500/20 text-violet-300 text-[11px] font-medium">
                        {b}
                      </span>
                    ))
                  )}
                </div>
              </div>

              {/* Disabled Credential Reset in Drawer */}
              <div className="pt-4 border-t border-slate-800">
                <button
                  type="button"
                  disabled
                  title="BACKEND CHANGE REQUIRED (phase-01 §11 gap #2) — POST /api/superadmin/users/action action=reset_child_credentials is PROPOSED, not implemented."
                  className="w-full py-2 px-3 rounded-xl bg-slate-800/40 text-slate-500 border border-slate-700/40 text-xs font-semibold cursor-not-allowed opacity-50"
                >
                  Reset Child Credentials (Backend Change Required)
                </button>
              </div>
            </div>
          </div>
        </div>
      )}

      {/* Confirm Action Dialog */}
      <ConfirmDialog
        isOpen={dialogState.isOpen}
        title={`Confirm Admin Action: ${dialogState.action.toUpperCase()}`}
        description={dialogState.description}
        confirmTextRequired={dialogState.confirmTextRequired}
        isDestructive={dialogState.isDestructive}
        confirmLabel="Confirm Action"
        onConfirm={handleActionConfirm}
        onCancel={() => setDialogState((prev) => ({ ...prev, isOpen: false }))}
      />
    </div>
  );
};

export default SuperAdminUsers;
