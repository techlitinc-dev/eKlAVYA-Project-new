import React, { useCallback, useEffect, useMemo, useState } from 'react';
import {
  Award,
  Flame,
  Lock,
  MessageSquare,
  RefreshCw,
  Search,
  ShieldCheck,
  SlidersHorizontal,
  Unlock,
  Users,
} from 'lucide-react';
import { executeUserAction, getUsers, toPanelError } from '../api';
import {
  formatAbsoluteIso,
  formatApiErrorBanner,
  formatRelativeTime,
  generateIdempotencyKey,
} from '../format';
import { logLocalAudit } from '../localAudit';
import type {
  PanelError,
  ParentRow,
  StudentRow,
  UnifiedUserItem,
  UserActionRequest,
  UserActionResponse,
  UsersQueryParams,
  UsersResponse,
} from '../types';
import { DataTable, type Column } from '../../components/glass/DataTable';
import { FilterBar, type FilterGroup } from '../../components/glass/FilterBar';
import { GlassBottomSheet } from '../../components/glass/GlassBottomSheet';
import { GlassCard } from '../../components/glass/GlassCard';
import { GlassDialog } from '../../components/glass/GlassDialog';
import { StatusPill } from '../../components/glass/StatusPill';
import { SkeletonLoader } from '../../components/glass/SkeletonLoader';
import { ErrorState } from '../../components/glass/ErrorState';

export type UsersFetcher = (params?: UsersQueryParams) => Promise<UsersResponse>;
export type UserActionExecutor = (
  req: UserActionRequest,
  options?: { idempotencyKey?: string }
) => Promise<UserActionResponse>;

export interface UserActionAttemptResult {
  ok: boolean;
  idempotencyKey: string;
  response?: UserActionResponse;
  error?: PanelError;
  errorBanner?: string;
}

export function computePaginationOffset(page: number, limit: number): number {
  const safePage = Math.max(1, Math.floor(page || 1));
  const safeLimit = Math.max(1, Math.floor(limit || 20));
  return (safePage - 1) * safeLimit;
}

export function computeTotalPages(total: number, limit: number): number {
  const safeLimit = Math.max(1, Math.floor(limit || 20));
  return Math.max(1, Math.ceil(Math.max(0, total) / safeLimit));
}

export function isWallAction(action: string): boolean {
  return action === 'unlock_concept_wall' || action === 'trigger_concept_wall';
}

/**
 * Executes a governance action with a freshly generated Idempotency-Key
 * per invocation (including retries).
 */
export async function submitUserGovernanceAction(
  req: UserActionRequest,
  deps: {
    executor: UserActionExecutor;
    keyFactory?: () => string;
  }
): Promise<UserActionAttemptResult> {
  const keyFactory = deps.keyFactory ?? generateIdempotencyKey;
  const idempotencyKey = keyFactory();
  try {
    const response = await deps.executor(req, { idempotencyKey });
    return { ok: true, idempotencyKey, response };
  } catch (err: unknown) {
    const panelErr = toPanelError(err);
    return {
      ok: false,
      idempotencyKey,
      error: panelErr,
      errorBanner: formatApiErrorBanner(panelErr),
    };
  }
}

export function normalizeUsersToRows(data: UsersResponse): UnifiedUserItem[] {
  if (Array.isArray(data.items) && data.items.length > 0) {
    return data.items;
  }
  const parents: UnifiedUserItem[] = (data.parents || []).map((p) => ({
    user_id: p.parent_id,
    role: 'parent',
    name: p.name,
    email: p.email,
    plan: p.subscription_status === 'active' ? 'premium' : 'free',
    subscription_status: p.subscription_status,
    created_at: p.created_at,
  }));
  const students: UnifiedUserItem[] = (data.students || []).map((s) => ({
    user_id: s.child_id,
    role: 'student',
    name: s.name,
    username: s.username,
    plan: 'free',
    subscription_status: 'free',
  }));
  return [...parents, ...students];
}

export interface PendingDialogState {
  isOpen: boolean;
  action:
    | 'grant_premium'
    | 'revoke_premium'
    | 'unlock_concept_wall'
    | 'trigger_concept_wall'
    | 'award_xp'
    | 'reset_chat_cap'
    | '';
  targetId: string;
  targetRole: 'parent' | 'student';
  targetName: string;
  title: string;
  description: string;
  isDestructive: boolean;
}

const EMPTY_DIALOG: PendingDialogState = {
  isOpen: false,
  action: '',
  targetId: '',
  targetRole: 'parent',
  targetName: '',
  title: '',
  description: '',
  isDestructive: false,
};

export interface SuperAdminUsersProps {
  initialData?: UsersResponse | null;
  initialError?: PanelError | null;
  initialLoading?: boolean;
  usersFetcher?: UsersFetcher;
  actionExecutor?: UserActionExecutor;
  idempotencyKeyFactory?: () => string;
}

export const SuperAdminUsers: React.FC<SuperAdminUsersProps> = ({
  initialData = null,
  initialError = null,
  initialLoading,
  usersFetcher = getUsers,
  actionExecutor = executeUserAction,
  idempotencyKeyFactory = generateIdempotencyKey,
}) => {
  const [data, setData] = useState<UsersResponse | null>(initialData);
  const [loading, setLoading] = useState<boolean>(
    initialLoading ?? (!initialData && !initialError)
  );
  const [error, setError] = useState<PanelError | null>(initialError);

  // Server query filters & pagination state
  const [searchInput, setSearchInput] = useState('');
  const [appliedSearch, setAppliedSearch] = useState('');
  const [roleFilter, setRoleFilter] = useState<'all' | 'parent' | 'student'>('all');
  const [planFilter, setPlanFilter] = useState<'all' | 'free' | 'premium'>('all');
  const [page, setPage] = useState(1);
  const [limit, setLimit] = useState(20);

  // Bottom sheet & confirmation dialog state
  const [selectedUser, setSelectedUser] = useState<UnifiedUserItem | null>(null);
  const [dialogState, setDialogState] = useState<PendingDialogState>(EMPTY_DIALOG);
  const [wallReason, setWallReason] = useState('');
  const [wallTopicId, setWallTopicId] = useState('');
  const [awardXpAmount, setAwardXpAmount] = useState('100');
  const [actionBusy, setActionBusy] = useState(false);

  // Toast & retryable error state
  const [toast, setToast] = useState<{
    message: string;
    detail?: string;
    idempotencyKey?: string;
  } | null>(null);
  const [actionFailure, setActionFailure] = useState<{
    banner: string;
    lastRequest: UserActionRequest;
  } | null>(null);

  const offset = computePaginationOffset(page, limit);

  const fetchUsers = useCallback(async () => {
    setLoading(true);
    setError(null);
    try {
      const res = await usersFetcher({
        q: appliedSearch.trim() || undefined,
        role: roleFilter,
        plan: planFilter,
        limit,
        offset,
      });
      setData(res);
    } catch (err: unknown) {
      setError(toPanelError(err));
    } finally {
      setLoading(false);
    }
  }, [usersFetcher, appliedSearch, roleFilter, planFilter, limit, offset]);

  useEffect(() => {
    if (initialData || initialError) {
      return;
    }
    void fetchUsers();
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [appliedSearch, roleFilter, planFilter, limit, offset, usersFetcher]);

  const rows = useMemo(() => (data ? normalizeUsersToRows(data) : []), [data]);
  const totalRows = data?.total ?? rows.length;

  const parentMetaMap = useMemo(() => {
    const map = new Map<string, ParentRow>();
    for (const p of data?.parents || []) map.set(p.parent_id, p);
    return map;
  }, [data]);

  const studentMetaMap = useMemo(() => {
    const map = new Map<string, StudentRow>();
    for (const s of data?.students || []) map.set(s.child_id, s);
    return map;
  }, [data]);

  const openActionDialog = (
    user: UnifiedUserItem,
    action: PendingDialogState['action']
  ) => {
    const labelMap: Record<Exclude<PendingDialogState['action'], ''>, { title: string; desc: string; destructive: boolean }> = {
      grant_premium: {
        title: `Grant Premium — ${user.name}`,
        desc: `Activate Premium access for ${user.name} (${user.user_id}).`,
        destructive: false,
      },
      revoke_premium: {
        title: `Revoke Premium — ${user.name}`,
        desc: `Downgrade ${user.name} (${user.user_id}) back to Free plan immediately.`,
        destructive: true,
      },
      unlock_concept_wall: {
        title: `Unlock Concept Wall — ${user.name}`,
        desc: `Clear active Concept Wall locks and failure counters for ${user.name}.`,
        destructive: false,
      },
      trigger_concept_wall: {
        title: `Trigger Concept Wall — ${user.name}`,
        desc: `Enforce a remedial Concept Wall lock on ${user.name}. Provide an audit reason below.`,
        destructive: true,
      },
      award_xp: {
        title: `Award XP — ${user.name}`,
        desc: `Credit bonus XP points to ${user.name} (${user.user_id}).`,
        destructive: false,
      },
      reset_chat_cap: {
        title: `Reset Daily Chat Cap — ${user.name}`,
        desc: `Reset Hermes AI daily turn usage counter for ${user.name}.`,
        destructive: false,
      },
    };
    if (!action) return;
    const meta = labelMap[action];
    setWallReason('');
    setWallTopicId('');
    setActionFailure(null);
    setDialogState({
      isOpen: true,
      action,
      targetId: user.user_id,
      targetRole: user.role,
      targetName: user.name,
      title: meta.title,
      description: meta.desc,
      isDestructive: meta.destructive,
    });
  };

  const executeAttempt = async (req: UserActionRequest) => {
    setActionBusy(true);
    setActionFailure(null);
    setToast(null);

    const outcome = await submitUserGovernanceAction(req, {
      executor: actionExecutor,
      keyFactory: idempotencyKeyFactory,
    });

    setActionBusy(false);

    if (outcome.ok && outcome.response) {
      setDialogState(EMPTY_DIALOG);
      setToast({
        message: outcome.response.message || `${req.action} completed`,
        idempotencyKey: outcome.idempotencyKey,
      });
      logLocalAudit(req.action, req.target_id, outcome.response.message);
      await fetchUsers();
      return;
    }

    const banner = outcome.errorBanner || 'Action failed.';
    setActionFailure({ banner, lastRequest: req });
    logLocalAudit(req.action, req.target_id, `FAILED: ${banner}`);
  };

  const handleConfirmDialog = async () => {
    if (!dialogState.action) return;
    if (dialogState.action === 'trigger_concept_wall' && !wallReason.trim()) {
      setActionFailure({
        banner: '[VALIDATION_ERROR] A reason is required when triggering a Concept Wall lock.',
        lastRequest: {
          action: dialogState.action,
          target_id: dialogState.targetId,
          target_role: dialogState.targetRole,
        },
      });
      return;
    }

    const parsedXp = Number.parseInt(awardXpAmount, 10);
    const req: UserActionRequest = {
      action: dialogState.action,
      target_id: dialogState.targetId,
      target_role: dialogState.targetRole,
      reason: wallReason.trim() || undefined,
      topic_id: wallTopicId.trim() || undefined,
      amount:
        dialogState.action === 'award_xp' && Number.isFinite(parsedXp) && parsedXp > 0
          ? parsedXp
          : undefined,
      value:
        dialogState.action === 'award_xp' && Number.isFinite(parsedXp) && parsedXp > 0
          ? parsedXp
          : undefined,
    };
    await executeAttempt(req);
  };

  const filterGroups: FilterGroup[] = useMemo(
    () => [
      {
        id: 'role',
        label: 'Role',
        options: [
          { label: 'All Roles', value: 'all' },
          { label: 'Parents', value: 'parent' },
          { label: 'Students', value: 'student' },
        ],
        selectedValue: roleFilter,
      },
      {
        id: 'plan',
        label: 'Plan Tier',
        options: [
          { label: 'All Plans', value: 'all' },
          { label: 'Free', value: 'free' },
          { label: 'Premium', value: 'premium' },
        ],
        selectedValue: planFilter,
      },
    ],
    [roleFilter, planFilter]
  );

  const columns: Column<UnifiedUserItem>[] = [
    {
      key: 'name',
      header: 'Account',
      render: (u) => (
        <div>
          <span className="font-bold text-[var(--color-text-primary)]">{u.name}</span>
          <span className="block text-[11px] font-mono text-[var(--color-text-secondary)]">
            {u.email || (u.username ? `@${u.username}` : '')} · {u.user_id}
          </span>
        </div>
      ),
    },
    {
      key: 'role',
      header: 'Role',
      render: (u) => (
        <StatusPill
          status={u.role === 'parent' ? 'INFO' : 'SCHEDULED'}
          label={u.role.toUpperCase()}
        />
      ),
    },
    {
      key: 'plan',
      header: 'Plan',
      render: (u) => (
        <StatusPill
          status={u.plan === 'premium' || u.subscription_status === 'active' ? 'COMPLETED' : 'PENDING'}
          label={`${String(u.plan || 'free').toUpperCase()} (${u.subscription_status || 'free'})`}
        />
      ),
    },
    {
      key: 'telemetry',
      header: 'Telemetry',
      render: (u) => {
        if (u.role === 'student') {
          const st = studentMetaMap.get(u.user_id);
          return (
            <div className="text-xs text-[var(--color-text-secondary)]">
              <span className="font-bold text-[var(--color-text-primary)]">
                {st ? `${st.xp} XP · ${st.streak_days}d streak` : 'Student Profile'}
              </span>
              {st && st.locked_topics?.length > 0 && (
                <span className="block text-[11px] text-amber-700 font-semibold">
                  {`${st.locked_topics.length} concept wall lock(s)`}
                </span>
              )}
            </div>
          );
        }
        const pr = parentMetaMap.get(u.user_id);
        return (
          <span className="text-xs text-[var(--color-text-secondary)]">
            {u.children?.length
              ? `${u.children.length} linked student(s)`
              : pr?.language
              ? `Lang: ${pr.language}`
              : 'Parent account'}
          </span>
        );
      },
    },
    {
      key: 'created_at',
      header: 'Joined',
      render: (u) =>
        u.created_at ? (
          <span
            className="text-xs font-mono text-[var(--color-text-secondary)] whitespace-nowrap"
            title={formatAbsoluteIso(u.created_at)}
          >
            {formatRelativeTime(u.created_at)}
          </span>
        ) : (
          <span className="text-xs text-[var(--color-text-secondary)]">—</span>
        ),
    },
    {
      key: 'actions',
      header: 'Governance',
      render: (u) => (
        <button
          type="button"
          onClick={() => {
            setSelectedUser(u);
            setActionFailure(null);
          }}
          className="min-h-[40px] inline-flex items-center gap-1.5 px-3 py-1.5 rounded-xl border border-[#8B5CF6]/35 bg-[#8B5CF6]/10 hover:bg-[#8B5CF6]/18 text-[#5B21B6] text-xs font-bold cursor-pointer"
        >
          <SlidersHorizontal className="w-3.5 h-3.5" aria-hidden="true" />
          <span>Actions</span>
        </button>
      ),
    },
  ];

  if (loading && !data) {
    return (
      <div className="space-y-4" data-testid="users-skeletons">
        <SkeletonLoader height={64} className="w-full rounded-2xl" />
        <SkeletonLoader height={320} className="w-full rounded-2xl" />
      </div>
    );
  }

  if (error && !data) {
    return (
      <GlassCard className="p-6 soft-3d-card">
        <ErrorState
          title={
            error.status
              ? `Users Directory Unavailable (HTTP ${error.status})`
              : 'Failed to Load Users'
          }
          message={formatApiErrorBanner(error)}
          onRetry={fetchUsers}
          retryLabel="Retry Users Directory"
        />
      </GlassCard>
    );
  }

  const selectedStudentMeta =
    selectedUser?.role === 'student' ? studentMetaMap.get(selectedUser.user_id) : undefined;
  const selectedParentMeta =
    selectedUser?.role === 'parent' ? parentMetaMap.get(selectedUser.user_id) : undefined;

  return (
    <div className="space-y-6" data-testid="superadmin-users">
      {/* Header */}
      <div className="flex flex-wrap items-center justify-between gap-4">
        <div>
          <h2 className="text-xl font-extrabold text-[var(--color-text-primary)] flex items-center gap-2">
            <Users className="w-5 h-5 text-[#7C3AED]" aria-hidden="true" />
            <span>User Governance Directory</span>
          </h2>
          <p className="text-xs text-[var(--color-text-secondary)] mt-0.5">
            {`Server-paginated directory · ${data?.total_parents ?? 0} parents · ${data?.total_students ?? 0} students · total matched: ${totalRows}`}
          </p>
        </div>

        <div className="flex items-center gap-2">
          <label className="text-xs font-semibold text-[var(--color-text-secondary)] flex items-center gap-1.5">
            <span>Page size:</span>
            <select
              aria-label="Users per page"
              value={limit}
              onChange={(e) => {
                setLimit(Number(e.target.value));
                setPage(1);
              }}
              className="min-h-[40px] px-2.5 py-1 rounded-xl border border-[var(--color-glass-border)] bg-white/80 text-xs font-bold text-[var(--color-text-primary)]"
            >
              <option value={10}>10</option>
              <option value={20}>20</option>
              <option value={50}>50</option>
            </select>
          </label>
          <button
            type="button"
            onClick={fetchUsers}
            disabled={loading}
            className="min-h-[40px] inline-flex items-center gap-1.5 px-3.5 py-2 rounded-xl border border-[var(--color-glass-border)] bg-white/80 hover:bg-white text-xs font-bold text-[var(--color-text-primary)] cursor-pointer disabled:opacity-50"
          >
            <RefreshCw className={`w-3.5 h-3.5 ${loading ? 'animate-spin' : ''}`} />
            <span>Refresh</span>
          </button>
        </div>
      </div>

      {/* StatusPill Success Toast */}
      {toast && (
        <div
          role="status"
          aria-live="polite"
          className="p-3.5 rounded-2xl border border-emerald-500/35 bg-emerald-500/10 flex flex-wrap items-center justify-between gap-3"
        >
          <div className="flex flex-wrap items-center gap-2.5">
            <StatusPill status="COMPLETED" label="Action Applied" />
            <span className="text-xs font-semibold text-emerald-950">{toast.message}</span>
            {toast.idempotencyKey && (
              <span className="text-[10px] font-mono text-emerald-800">
                Key: {toast.idempotencyKey}
              </span>
            )}
          </div>
          <button
            type="button"
            onClick={() => setToast(null)}
            aria-label="Dismiss notification"
            className="text-xs font-bold text-emerald-800 cursor-pointer"
          >
            ✕
          </button>
        </div>
      )}

      {/* Action Failure Alert with Retry */}
      {actionFailure && !dialogState.isOpen && (
        <div
          role="alert"
          className="p-3.5 rounded-2xl border border-rose-500/35 bg-rose-500/10 text-rose-900 text-xs flex flex-wrap items-center justify-between gap-3"
        >
          <span className="font-semibold">{actionFailure.banner}</span>
          <div className="flex items-center gap-2">
            <button
              type="button"
              onClick={() => void executeAttempt(actionFailure.lastRequest)}
              className="px-3 py-1.5 rounded-lg border border-rose-500/40 bg-white/80 font-bold text-rose-800 cursor-pointer"
            >
              Retry with New Key
            </button>
            <button
              type="button"
              onClick={() => setActionFailure(null)}
              className="font-bold text-rose-800 cursor-pointer"
            >
              ✕
            </button>
          </div>
        </div>
      )}

      {/* Search + FilterBar + Plan/Role Chips */}
      <GlassCard className="p-4 soft-3d-card space-y-3">
        <form
          onSubmit={(e) => {
            e.preventDefault();
            setPage(1);
            setAppliedSearch(searchInput);
          }}
          className="flex flex-wrap items-center gap-2"
        >
          <div className="relative flex-1 min-w-[220px]">
            <Search
              className="w-4 h-4 text-[var(--color-text-secondary)] absolute left-3 top-1/2 -translate-y-1/2"
              aria-hidden="true"
            />
            <input
              id="users-search"
              type="search"
              value={searchInput}
              onChange={(e) => setSearchInput(e.target.value)}
              placeholder="Search name, email, or username…"
              aria-label="Search users"
              className="w-full min-h-[42px] pl-9 pr-3 py-2 rounded-xl border border-[var(--color-glass-border)] bg-white/80 text-sm text-[var(--color-text-primary)] focus:outline-none focus:ring-2 focus:ring-[#8B5CF6]"
            />
          </div>
          <button
            type="submit"
            className="btn-glow min-h-[42px] px-4 py-2 rounded-xl text-xs font-bold text-white cursor-pointer"
          >
            Search
          </button>
        </form>

        <div className="flex flex-wrap items-center gap-2">
          <span className="text-xs font-semibold text-[var(--color-text-secondary)] mr-1">
            Plan chips:
          </span>
          {(['all', 'free', 'premium'] as const).map((tier) => (
            <button
              key={tier}
              type="button"
              aria-pressed={planFilter === tier}
              onClick={() => {
                setPlanFilter(tier);
                setPage(1);
              }}
              className={`min-h-[34px] px-3 py-1 rounded-full text-xs font-bold capitalize border transition-colors cursor-pointer ${
                planFilter === tier
                  ? 'bg-[#8B5CF6] text-white border-[#7C3AED]'
                  : 'bg-white/70 text-[var(--color-text-secondary)] border-[var(--color-glass-border)] hover:text-[var(--color-text-primary)]'
              }`}
            >
              {tier === 'all' ? 'All Plans' : tier}
            </button>
          ))}
        </div>

        <FilterBar
          filters={filterGroups}
          onFilterChange={(filterId, value) => {
            setPage(1);
            if (filterId === 'role') setRoleFilter(value as 'all' | 'parent' | 'student');
            if (filterId === 'plan') setPlanFilter(value as 'all' | 'free' | 'premium');
          }}
          onReset={() => {
            setSearchInput('');
            setAppliedSearch('');
            setRoleFilter('all');
            setPlanFilter('all');
            setPage(1);
          }}
        />
      </GlassCard>

      {/* Server-Paginated DataTable */}
      <DataTable
        caption="Platform Parents and Students Directory"
        columns={columns}
        rows={rows}
        loading={loading}
        page={page}
        pageSize={limit}
        totalRows={totalRows}
        onPageChange={(nextPage) => setPage(nextPage)}
        emptyTitle="No matching accounts"
        emptyMessage="Try clearing your search query or adjusting the role/plan filters."
      />

      {/* Row Actions GlassBottomSheet */}
      <GlassBottomSheet
        isOpen={Boolean(selectedUser)}
        onClose={() => setSelectedUser(null)}
        title={selectedUser ? `Governance Actions — ${selectedUser.name}` : 'Governance Actions'}
      >
        {selectedUser && (
          <div className="space-y-5 text-sm">
            <div className="p-4 rounded-2xl border border-[var(--color-glass-border)] bg-white/70 space-y-1.5">
              <div className="flex flex-wrap items-center justify-between gap-2">
                <span className="font-bold text-[var(--color-text-primary)]">
                  {selectedUser.name}
                </span>
                <StatusPill
                  status={selectedUser.role === 'parent' ? 'INFO' : 'SCHEDULED'}
                  label={selectedUser.role.toUpperCase()}
                />
              </div>
              <p className="text-xs font-mono text-[var(--color-text-secondary)]">
                ID: {selectedUser.user_id}
                {selectedUser.email ? ` · ${selectedUser.email}` : ''}
                {selectedUser.username ? ` · @${selectedUser.username}` : ''}
              </p>
              {selectedStudentMeta && (
                <p className="text-xs text-[var(--color-text-secondary)]">
                  Grade {selectedStudentMeta.grade} · {selectedStudentMeta.xp} XP ·{' '}
                  {selectedStudentMeta.streak_days}d streak ·{' '}
                  {selectedStudentMeta.completion_pct}% completion
                </p>
              )}
              {selectedParentMeta && (
                <p className="text-xs text-[var(--color-text-secondary)]">
                  Plan: {selectedParentMeta.plan_name} ({selectedParentMeta.subscription_status})
                </p>
              )}
            </div>

            <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
              <button
                type="button"
                onClick={() => openActionDialog(selectedUser, 'grant_premium')}
                className="min-h-[44px] flex items-center justify-center gap-2 px-4 py-2.5 rounded-xl border border-emerald-500/35 bg-emerald-500/10 hover:bg-emerald-500/18 text-emerald-900 text-xs font-bold cursor-pointer"
              >
                <ShieldCheck className="w-4 h-4" aria-hidden="true" />
                <span>Grant Premium</span>
              </button>

              <button
                type="button"
                onClick={() => openActionDialog(selectedUser, 'revoke_premium')}
                className="min-h-[44px] flex items-center justify-center gap-2 px-4 py-2.5 rounded-xl border border-rose-500/35 bg-rose-500/10 hover:bg-rose-500/18 text-rose-900 text-xs font-bold cursor-pointer"
              >
                <Lock className="w-4 h-4" aria-hidden="true" />
                <span>Revoke Premium</span>
              </button>

              <button
                type="button"
                onClick={() => openActionDialog(selectedUser, 'unlock_concept_wall')}
                className="min-h-[44px] flex items-center justify-center gap-2 px-4 py-2.5 rounded-xl border border-sky-500/35 bg-sky-500/10 hover:bg-sky-500/18 text-sky-900 text-xs font-bold cursor-pointer"
              >
                <Unlock className="w-4 h-4" aria-hidden="true" />
                <span>Unlock Concept Wall</span>
              </button>

              <button
                type="button"
                onClick={() => openActionDialog(selectedUser, 'trigger_concept_wall')}
                className="min-h-[44px] flex items-center justify-center gap-2 px-4 py-2.5 rounded-xl border border-amber-500/35 bg-amber-500/10 hover:bg-amber-500/18 text-amber-900 text-xs font-bold cursor-pointer"
              >
                <Flame className="w-4 h-4" aria-hidden="true" />
                <span>Trigger Concept Wall</span>
              </button>

              <button
                type="button"
                onClick={() => openActionDialog(selectedUser, 'award_xp')}
                className="min-h-[44px] flex items-center justify-center gap-2 px-4 py-2.5 rounded-xl border border-[#8B5CF6]/35 bg-[#8B5CF6]/10 hover:bg-[#8B5CF6]/18 text-[#5B21B6] text-xs font-bold cursor-pointer"
              >
                <Award className="w-4 h-4" aria-hidden="true" />
                <span>Award XP</span>
              </button>

              <button
                type="button"
                onClick={() => openActionDialog(selectedUser, 'reset_chat_cap')}
                className="min-h-[44px] flex items-center justify-center gap-2 px-4 py-2.5 rounded-xl border border-[var(--color-glass-border)] bg-white/80 hover:bg-white text-[var(--color-text-primary)] text-xs font-bold cursor-pointer"
              >
                <MessageSquare className="w-4 h-4" aria-hidden="true" />
                <span>Reset Chat Cap</span>
              </button>
            </div>
          </div>
        )}
      </GlassBottomSheet>

      {/* Action Confirmation GlassDialog */}
      <GlassDialog
        isOpen={dialogState.isOpen}
        title={dialogState.title}
        description={dialogState.description}
        confirmLabel="Confirm Action"
        cancelLabel="Cancel"
        isDestructive={dialogState.isDestructive}
        isLoading={actionBusy}
        onCancel={() => {
          setDialogState(EMPTY_DIALOG);
          setActionFailure(null);
        }}
        onConfirm={() => void handleConfirmDialog()}
      >
        <div className="space-y-3">
          {dialogState.action === 'award_xp' && (
            <div>
              <label
                htmlFor="award-xp-input"
                className="block text-xs font-bold text-[var(--color-text-primary)] mb-1"
              >
                XP Amount (1–10,000)
              </label>
              <input
                id="award-xp-input"
                type="number"
                min={1}
                max={10000}
                value={awardXpAmount}
                onChange={(e) => setAwardXpAmount(e.target.value)}
                className="w-full min-h-[40px] px-3 py-2 rounded-xl border border-[var(--color-glass-border)] bg-white/85 text-sm text-[var(--color-text-primary)]"
              />
            </div>
          )}

          {isWallAction(dialogState.action) && (
            <>
              <div>
                <label
                  htmlFor="wall-reason-input"
                  className="block text-xs font-bold text-[var(--color-text-primary)] mb-1"
                >
                  {dialogState.action === 'trigger_concept_wall'
                    ? 'Audit Reason (Required)'
                    : 'Audit Reason (Optional)'}
                </label>
                <input
                  id="wall-reason-input"
                  type="text"
                  value={wallReason}
                  onChange={(e) => setWallReason(e.target.value)}
                  placeholder="e.g. Repeated conceptual mistakes in Electrostatics"
                  className="w-full min-h-[40px] px-3 py-2 rounded-xl border border-[var(--color-glass-border)] bg-white/85 text-sm text-[var(--color-text-primary)]"
                />
              </div>
              <div>
                <label
                  htmlFor="wall-topic-input"
                  className="block text-xs font-bold text-[var(--color-text-primary)] mb-1"
                >
                  Micro-Topic ID (Optional)
                </label>
                <input
                  id="wall-topic-input"
                  type="text"
                  value={wallTopicId}
                  onChange={(e) => setWallTopicId(e.target.value)}
                  placeholder="e.g. phys_electrostatics_01"
                  className="w-full min-h-[40px] px-3 py-2 rounded-xl border border-[var(--color-glass-border)] bg-white/85 text-sm text-[var(--color-text-primary)] font-mono"
                />
              </div>
            </>
          )}

          {actionFailure && (
            <div
              role="alert"
              className="p-3 rounded-xl border border-rose-500/35 bg-rose-500/10 text-rose-900 text-xs flex flex-wrap items-center justify-between gap-2"
            >
              <span>{actionFailure.banner}</span>
              <button
                type="button"
                onClick={() => void executeAttempt(actionFailure.lastRequest)}
                className="px-2.5 py-1 rounded-lg border border-rose-500/40 bg-white font-bold text-rose-800 cursor-pointer"
              >
                Retry
              </button>
            </div>
          )}
        </div>
      </GlassDialog>
    </div>
  );
};

export default SuperAdminUsers;
