import React, { useCallback, useEffect, useMemo, useState } from 'react';
import {
  CreditCard,
  Crown,
  Edit3,
  IndianRupee,
  RefreshCw,
  ShieldCheck,
  TrendingUp,
  Users,
} from 'lucide-react';
import {
  executeUserAction,
  getManagedPlans,
  getPaymentsReport,
  getSubscriptions,
  toPanelError,
  updatePlan,
} from '../api';
import {
  formatAbsoluteIso,
  formatApiErrorBanner,
  formatInr,
  formatRelativeTime,
  generateIdempotencyKey,
} from '../format';
import { logLocalAudit } from '../localAudit';
import type {
  PanelError,
  PaymentsReportResponse,
  PlanUpdateRequest,
  SubscriptionListItem,
  SubscriptionPlanAdmin,
  SubscriptionsListResponse,
  SubscriptionsQueryParams,
  UserActionRequest,
  UserActionResponse,
} from '../types';
import { DataTable, type Column } from '../../components/glass/DataTable';
import { GlassBottomSheet } from '../../components/glass/GlassBottomSheet';
import { GlassCard } from '../../components/glass/GlassCard';
import { GlassDialog } from '../../components/glass/GlassDialog';
import { StatusPill, type StatusPillType } from '../../components/glass/StatusPill';
import { SkeletonLoader } from '../../components/glass/SkeletonLoader';
import { ErrorState } from '../../components/glass/ErrorState';

/**
 * Contract references:
 * - GET /api/superadmin/subscriptions
 * - GET /api/superadmin/plans/manage
 * - PUT /api/superadmin/plans/{planId} (method: 'PUT')
 * - GET /api/superadmin/payments/report
 * - POST /api/superadmin/users/action (grant_premium, revoke_premium)
 */

export const SUBSCRIPTION_STATUS_TABS = [
  'all',
  'active',
  'pending',
  'cancelled',
  'expired',
  'free',
] as const;

export type SubscriptionStatusTab = (typeof SUBSCRIPTION_STATUS_TABS)[number];

export interface PlanDraftState {
  price_inr: string;
  discount_percentage: string;
  is_active: boolean;
  badge: string;
}

export function resolvePlanPriceInr(plan: SubscriptionPlanAdmin): number {
  if (typeof plan.price_inr === 'number' && Number.isFinite(plan.price_inr)) {
    return plan.price_inr;
  }
  if (typeof plan.price === 'number' && Number.isFinite(plan.price)) {
    return plan.price / 100;
  }
  return 0;
}

export function resolvePlanDiscountPct(plan: SubscriptionPlanAdmin): number {
  return plan.discount_percentage ?? plan.discount_pct ?? 0;
}

export function resolvePlanMrrInr(plan: SubscriptionPlanAdmin): number {
  return plan.mrr_contribution_inr ?? plan.mrr_inr ?? 0;
}

export function buildPlanDraft(plan: SubscriptionPlanAdmin): PlanDraftState {
  return {
    price_inr: String(resolvePlanPriceInr(plan)),
    discount_percentage: String(resolvePlanDiscountPct(plan)),
    is_active: Boolean(plan.is_active),
    badge: String(plan.badge || ''),
  };
}

export function validatePlanDraft(
  planId: string,
  draft: PlanDraftState
): { ok: true; payload: PlanUpdateRequest } | { ok: false; message: string } {
  const price = Number(draft.price_inr);
  const discount = Number(draft.discount_percentage);

  if (planId !== 'free') {
    if (!Number.isFinite(price) || price < 0 || price > 100000) {
      return { ok: false, message: 'Price must be between ₹0 and ₹100,000.' };
    }
  }
  if (!Number.isFinite(discount) || discount < 0 || discount > 90) {
    return { ok: false, message: 'Discount percentage must be between 0% and 90%.' };
  }

  return {
    ok: true,
    payload: {
      ...(planId === 'free' ? {} : { price_inr: price, is_active: draft.is_active }),
      discount_percentage: Math.round(discount),
      badge: draft.badge.trim() || null,
    },
  };
}

export async function savePlanEdit(
  planId: string,
  draft: PlanDraftState,
  updater: (
    id: string,
    payload: PlanUpdateRequest
  ) => Promise<{ status: boolean; message: string; plan: SubscriptionPlanAdmin }>
): Promise<{
  ok: boolean;
  message?: string;
  plan?: SubscriptionPlanAdmin;
  errorBanner?: string;
}> {
  const validated = validatePlanDraft(planId, draft);
  if (validated.ok === false) {
    return { ok: false, errorBanner: validated.message };
  }
  try {
    const res = await updater(planId, validated.payload);
    return {
      ok: true,
      message: res.message || `Plan ${planId} updated.`,
      plan: res.plan,
    };
  } catch (err: unknown) {
    return {
      ok: false,
      errorBanner: formatApiErrorBanner(toPanelError(err)),
    };
  }
}

export function mapSubStatusToPill(rawStatus: string): StatusPillType {
  const norm = String(rawStatus || '').toLowerCase();
  if (norm === 'active' || norm === 'completed') return 'COMPLETED';
  if (norm === 'pending') return 'PENDING';
  if (norm === 'expired' || norm === 'cancelled' || norm === 'canceled' || norm === 'failed') {
    return 'FAILED';
  }
  return 'INFO';
}

export interface SuperAdminSubscriptionsProps {
  initialSubscriptions?: SubscriptionsListResponse | null;
  initialPlans?: SubscriptionPlanAdmin[] | null;
  initialReport?: PaymentsReportResponse | null;
  initialError?: PanelError | null;
  initialLoading?: boolean;
  subscriptionsFetcher?: (params?: SubscriptionsQueryParams) => Promise<SubscriptionsListResponse>;
  plansFetcher?: () => Promise<{ status: boolean; plans: SubscriptionPlanAdmin[] }>;
  planUpdater?: (
    planId: string,
    data: PlanUpdateRequest
  ) => Promise<{ status: boolean; message: string; plan: SubscriptionPlanAdmin }>;
  reportFetcher?: () => Promise<PaymentsReportResponse>;
  actionExecutor?: (
    req: UserActionRequest,
    options?: { idempotencyKey?: string }
  ) => Promise<UserActionResponse>;
}

export const SuperAdminSubscriptions: React.FC<SuperAdminSubscriptionsProps> = ({
  initialSubscriptions = null,
  initialPlans = null,
  initialReport = null,
  initialError = null,
  initialLoading,
  subscriptionsFetcher = getSubscriptions,
  plansFetcher = getManagedPlans,
  planUpdater = updatePlan,
  reportFetcher = getPaymentsReport,
  actionExecutor = executeUserAction,
}) => {
  const [statusTab, setStatusTab] = useState<SubscriptionStatusTab>('all');
  const [page, setPage] = useState(1);
  const [limit] = useState(20);

  const [subsData, setSubsData] = useState<SubscriptionsListResponse | null>(initialSubscriptions);
  const [plans, setPlans] = useState<SubscriptionPlanAdmin[]>(initialPlans || []);
  const [report, setReport] = useState<PaymentsReportResponse | null>(initialReport);
  const [loading, setLoading] = useState<boolean>(
    initialLoading ?? (!initialSubscriptions && !initialPlans && !initialReport && !initialError)
  );
  const [error, setError] = useState<PanelError | null>(initialError);

  // Plan edit drawer (GlassBottomSheet)
  const [editingPlan, setEditingPlan] = useState<SubscriptionPlanAdmin | null>(null);
  const [planDraft, setPlanDraft] = useState<PlanDraftState>({
    price_inr: '0',
    discount_percentage: '0',
    is_active: true,
    badge: '',
  });
  const [planSaving, setPlanSaving] = useState(false);
  const [planEditError, setPlanEditError] = useState<string | null>(null);

  // Grant/revoke dialog state
  const [grantDialog, setGrantDialog] = useState<{
    isOpen: boolean;
    accountId: string;
    accountName: string;
    action: 'grant_premium' | 'revoke_premium';
  }>({
    isOpen: false,
    accountId: '',
    accountName: '',
    action: 'grant_premium',
  });
  const [actionBusy, setActionBusy] = useState(false);

  // Toast & inline failure alert
  const [toastMessage, setToastMessage] = useState<string | null>(null);
  const [actionError, setActionError] = useState<string | null>(null);

  const offset = (page - 1) * limit;

  const loadAll = useCallback(async () => {
    setLoading(true);
    setError(null);
    try {
      const [subsRes, plansRes, reportRes] = await Promise.all([
        subscriptionsFetcher({
          status: statusTab === 'all' ? undefined : statusTab,
          limit,
          offset,
        }),
        plansFetcher(),
        reportFetcher(),
      ]);
      setSubsData(subsRes);
      setPlans(plansRes?.plans || []);
      setReport(reportRes);
    } catch (err: unknown) {
      setError(toPanelError(err));
    } finally {
      setLoading(false);
    }
  }, [subscriptionsFetcher, plansFetcher, reportFetcher, statusTab, limit, offset]);

  useEffect(() => {
    if (initialSubscriptions || initialPlans || initialReport || initialError) {
      return;
    }
    void loadAll();
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [statusTab, limit, offset, subscriptionsFetcher, plansFetcher, reportFetcher]);

  const openPlanEditor = (plan: SubscriptionPlanAdmin) => {
    setEditingPlan(plan);
    setPlanDraft(buildPlanDraft(plan));
    setPlanEditError(null);
  };

  const handleSavePlan = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!editingPlan) return;
    setPlanSaving(true);
    setPlanEditError(null);
    setToastMessage(null);

    const outcome = await savePlanEdit(editingPlan.plan_id, planDraft, planUpdater);
    setPlanSaving(false);

    if (!outcome.ok) {
      setPlanEditError(outcome.errorBanner || 'Unable to save plan.');
      return;
    }

    setToastMessage(outcome.message || `Plan ${editingPlan.plan_id} updated.`);
    logLocalAudit('update_plan', editingPlan.plan_id, outcome.message || 'Plan updated');
    setEditingPlan(null);
    await loadAll();
  };

  const handleConfirmAccountAction = async () => {
    setActionBusy(true);
    setActionError(null);
    setToastMessage(null);
    const idemKey = generateIdempotencyKey();

    try {
      const res = await actionExecutor(
        {
          action: grantDialog.action,
          target_id: grantDialog.accountId,
        },
        { idempotencyKey: idemKey }
      );
      setToastMessage(res.message || `${grantDialog.action} completed`);
      logLocalAudit(grantDialog.action, grantDialog.accountId, res.message);
      setGrantDialog((prev) => ({ ...prev, isOpen: false }));
      await loadAll();
    } catch (err: unknown) {
      setActionError(formatApiErrorBanner(toPanelError(err)));
    } finally {
      setActionBusy(false);
    }
  };

  const subItems: SubscriptionListItem[] = useMemo(
    () => subsData?.items || subsData?.subscriptions || [],
    [subsData]
  );
  const statusCounts = subsData?.status_counts || {};
  const payCounts = report?.status_counts || {};
  const collectedInr =
    report?.total_collected_inr ?? report?.totals?.collected_inr ?? report?.total_revenue_inr ?? 0;
  const pendingInr = report?.total_pending_inr ?? report?.totals?.pending_inr ?? 0;
  const recentTxns = report?.recent_transactions || [];

  const planColumns: Column<SubscriptionPlanAdmin>[] = [
    {
      key: 'name',
      header: 'Plan',
      render: (p) => (
        <div>
          <span className="font-bold text-[var(--color-text-primary)]">{p.name}</span>
          <span className="block text-[11px] font-mono text-[var(--color-text-secondary)]">
            {p.plan_id}
            {p.badge ? ` · ${p.badge}` : ''}
          </span>
        </div>
      ),
    },
    {
      key: 'price_inr',
      header: 'Price (INR)',
      render: (p) => (
        <span className="font-bold text-[var(--color-text-primary)] tabular-nums">
          {formatInr(resolvePlanPriceInr(p))}
        </span>
      ),
    },
    {
      key: 'discount',
      header: 'Discount',
      render: (p) => (
        <span className="text-xs font-semibold text-[var(--color-text-secondary)]">
          {resolvePlanDiscountPct(p)}%
        </span>
      ),
    },
    {
      key: 'duration_days',
      header: 'Duration',
      render: (p) => (
        <span className="text-xs text-[var(--color-text-secondary)]">{p.duration_days}d</span>
      ),
    },
    {
      key: 'active_subscribers',
      header: 'Active Subscribers',
      render: (p) => (
        <span className="font-bold text-[var(--color-text-primary)] tabular-nums">
          {(p.active_subscribers ?? 0).toLocaleString('en-IN')}
        </span>
      ),
    },
    {
      key: 'mrr_inr',
      header: 'MRR',
      render: (p) => (
        <span className="font-bold text-emerald-700 tabular-nums">
          {formatInr(resolvePlanMrrInr(p))}
        </span>
      ),
    },
    {
      key: 'is_active',
      header: 'Status',
      render: (p) => (
        <StatusPill
          status={p.is_active ? 'COMPLETED' : 'FAILED'}
          label={p.is_active ? 'Available' : 'Disabled'}
        />
      ),
    },
    {
      key: 'edit',
      header: 'Edit',
      render: (p) => (
        <button
          type="button"
          onClick={() => openPlanEditor(p)}
          className="min-h-[38px] inline-flex items-center gap-1.5 px-3 py-1.5 rounded-xl border border-[#8B5CF6]/35 bg-[#8B5CF6]/10 hover:bg-[#8B5CF6]/18 text-[#5B21B6] text-xs font-bold cursor-pointer"
        >
          <Edit3 className="w-3.5 h-3.5" aria-hidden="true" />
          <span>Edit Plan</span>
        </button>
      ),
    },
  ];

  const subscriptionColumns: Column<SubscriptionListItem>[] = [
    {
      key: 'account_id',
      header: 'Account',
      render: (row) => (
        <div>
          <span className="font-bold text-[var(--color-text-primary)]">
            {row.name || row.account_id}
          </span>
          <span className="block text-[11px] font-mono text-[var(--color-text-secondary)]">
            {row.email ? `${row.email} · ` : ''}
            {row.account_id}
          </span>
        </div>
      ),
    },
    {
      key: 'role',
      header: 'Role',
      render: (row) => (
        <span className="text-xs font-semibold uppercase text-[var(--color-text-secondary)]">
          {row.account_role || row.role || 'parent'}
        </span>
      ),
    },
    {
      key: 'plan_name',
      header: 'Plan',
      render: (row) => (
        <span className="text-xs font-semibold text-[var(--color-text-primary)]">
          {row.plan_name || row.plan_id}
        </span>
      ),
    },
    {
      key: 'status',
      header: 'Status',
      render: (row) => (
        <StatusPill
          status={mapSubStatusToPill(row.status)}
          label={row.status.toUpperCase()}
        />
      ),
    },
    {
      key: 'expiry',
      header: 'Renewal / Expiry',
      render: (row) => {
        const dt = row.expires_at || row.end_date || row.renews_at;
        return dt ? (
          <span
            className="text-xs font-mono text-[var(--color-text-secondary)]"
            title={formatAbsoluteIso(dt)}
          >
            {formatRelativeTime(dt)}
          </span>
        ) : (
          <span className="text-xs text-[var(--color-text-secondary)]">—</span>
        );
      },
    },
    {
      key: 'actions',
      header: 'Governance',
      render: (row) => {
        const isPremium = row.status === 'active' && row.plan_id !== 'free';
        return (
          <button
            type="button"
            onClick={() => {
              setActionError(null);
              setGrantDialog({
                isOpen: true,
                accountId: row.account_id,
                accountName: row.name || row.account_id,
                action: isPremium ? 'revoke_premium' : 'grant_premium',
              });
            }}
            className={`min-h-[38px] px-3 py-1.5 rounded-xl border text-xs font-bold cursor-pointer ${
              isPremium
                ? 'border-rose-500/35 bg-rose-500/10 hover:bg-rose-500/18 text-rose-800'
                : 'border-emerald-500/35 bg-emerald-500/10 hover:bg-emerald-500/18 text-emerald-800'
            }`}
          >
            {isPremium ? 'Revoke Premium' : 'Grant Premium'}
          </button>
        );
      },
    },
  ];

  if (loading && !subsData && plans.length === 0) {
    return (
      <div className="space-y-6" data-testid="subscriptions-skeletons">
        <div className="grid grid-cols-2 lg:grid-cols-4 gap-4">
          {Array.from({ length: 4 }).map((_, i) => (
            <SkeletonLoader key={i} height={96} className="w-full rounded-2xl" />
          ))}
        </div>
        <SkeletonLoader height={220} className="w-full rounded-2xl" />
        <SkeletonLoader height={260} className="w-full rounded-2xl" />
      </div>
    );
  }

  if (error && !subsData && plans.length === 0) {
    return (
      <GlassCard className="p-6 soft-3d-card">
        <ErrorState
          title={
            error.status
              ? `Subscriptions Unavailable (HTTP ${error.status})`
              : 'Failed to Load Subscriptions'
          }
          message={formatApiErrorBanner(error)}
          onRetry={loadAll}
          retryLabel="Retry Subscriptions"
        />
      </GlassCard>
    );
  }

  return (
    <div className="space-y-6" data-testid="superadmin-subscriptions">
      {/* Header */}
      <div className="flex flex-wrap items-center justify-between gap-4">
        <div>
          <h2 className="text-xl font-extrabold text-[var(--color-text-primary)] flex items-center gap-2">
            <Crown className="w-5 h-5 text-[#7C3AED]" aria-hidden="true" />
            <span>Subscriptions, Plans &amp; Payments</span>
          </h2>
          <p className="text-xs text-[var(--color-text-secondary)] mt-0.5">
            Govern catalog pricing, subscriber counts, MRR, and Razorpay transaction telemetry
          </p>
        </div>

        <button
          type="button"
          onClick={() => void loadAll()}
          disabled={loading}
          className="min-h-[40px] inline-flex items-center gap-1.5 px-3.5 py-2 rounded-xl border border-[var(--color-glass-border)] bg-white/80 hover:bg-white text-xs font-bold text-[var(--color-text-primary)] cursor-pointer disabled:opacity-50"
        >
          <RefreshCw className={`w-3.5 h-3.5 ${loading ? 'animate-spin' : ''}`} />
          <span>Refresh</span>
        </button>
      </div>

      {/* StatusPill Toast */}
      {toastMessage && (
        <div
          role="status"
          aria-live="polite"
          className="p-3.5 rounded-2xl border border-emerald-500/35 bg-emerald-500/10 flex flex-wrap items-center justify-between gap-3"
        >
          <div className="flex items-center gap-2.5">
            <StatusPill status="COMPLETED" label="Updated" />
            <span className="text-xs font-semibold text-emerald-950">{toastMessage}</span>
          </div>
          <button
            type="button"
            onClick={() => setToastMessage(null)}
            className="text-xs font-bold text-emerald-800 cursor-pointer"
          >
            ✕
          </button>
        </div>
      )}

      {actionError && !grantDialog.isOpen && (
        <div
          role="alert"
          className="p-3.5 rounded-2xl border border-rose-500/35 bg-rose-500/10 text-rose-900 text-xs"
        >
          {actionError}
        </div>
      )}

      {/* Payments Report Summary Cards */}
      <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 gap-4">
        <GlassCard className="p-4 soft-3d-card">
          <div className="flex items-center gap-1.5 text-xs font-bold text-[#6D28D9]">
            <TrendingUp className="w-4 h-4" aria-hidden="true" />
            <span>Collected Revenue</span>
          </div>
          <p className="text-2xl font-black text-[var(--color-text-primary)] mt-1 tabular-nums">
            {formatInr(collectedInr)}
          </p>
          <p className="text-[11px] text-[var(--color-text-secondary)] mt-0.5">
            {`Pending: ${formatInr(pendingInr)}`}
          </p>
        </GlassCard>

        <GlassCard className="p-4 soft-3d-card">
          <div className="flex items-center gap-1.5 text-xs font-bold text-emerald-700">
            <ShieldCheck className="w-4 h-4" aria-hidden="true" />
            <span>Active Subscriptions</span>
          </div>
          <p className="text-2xl font-black text-[var(--color-text-primary)] mt-1 tabular-nums">
            {(statusCounts.active ?? 0).toLocaleString('en-IN')}
          </p>
          <p className="text-[11px] text-[var(--color-text-secondary)] mt-0.5">
            {`of ${(subsData?.total_accounts ?? subsData?.total ?? 0).toLocaleString('en-IN')} accounts`}
          </p>
        </GlassCard>

        <GlassCard className="p-4 soft-3d-card">
          <div className="flex items-center gap-1.5 text-xs font-bold text-amber-700">
            <Users className="w-4 h-4" aria-hidden="true" />
            <span>Pending / Expired / Cancelled</span>
          </div>
          <p className="text-2xl font-black text-[var(--color-text-primary)] mt-1 tabular-nums">
            {`${statusCounts.pending ?? 0} / ${statusCounts.expired ?? 0} / ${statusCounts.cancelled ?? 0}`}
          </p>
          <p className="text-[11px] text-[var(--color-text-secondary)] mt-0.5">
            {`Free tier: ${statusCounts.free ?? 0}`}
          </p>
        </GlassCard>

        <GlassCard className="p-4 soft-3d-card">
          <div className="flex items-center gap-1.5 text-xs font-bold text-sky-700">
            <IndianRupee className="w-4 h-4" aria-hidden="true" />
            <span>Payments Breakdown</span>
          </div>
          <p className="text-2xl font-black text-[var(--color-text-primary)] mt-1 tabular-nums">
            {`${payCounts.completed ?? 0} / ${payCounts.pending ?? 0} / ${payCounts.failed ?? 0}`}
          </p>
          <p className="text-[11px] text-[var(--color-text-secondary)] mt-0.5">
            {`Total transactions: ${report?.total_transactions ?? recentTxns.length}`}
          </p>
        </GlassCard>
      </div>

      {/* Plan Catalog Table (with Active Subscribers + MRR + Inline Edit Drawer) */}
      <GlassCard className="p-5 soft-3d-card space-y-4">
        <div className="flex items-center justify-between gap-2">
          <h3 className="text-sm font-extrabold text-[var(--color-text-primary)] flex items-center gap-2">
            <CreditCard className="w-4 h-4 text-[#7C3AED]" aria-hidden="true" />
            <span>Plan Catalog, Subscribers &amp; MRR</span>
          </h3>
        </div>

        <DataTable
          caption="Subscription Plan Catalog"
          columns={planColumns}
          rows={plans}
          loading={loading && plans.length === 0}
          emptyTitle="No plans configured"
          emptyMessage="No subscription plans were returned by the catalog endpoint."
        />
      </GlassCard>

      {/* Subscriptions Directory with Status Filter Tabs */}
      <GlassCard className="p-5 soft-3d-card space-y-4">
        <div className="flex flex-wrap items-center justify-between gap-3">
          <h3 className="text-sm font-extrabold text-[var(--color-text-primary)]">
            Subscriber Directory
          </h3>

          <div role="tablist" aria-label="Subscription status filter" className="flex flex-wrap gap-1.5">
            {SUBSCRIPTION_STATUS_TABS.map((s) => {
              const active = statusTab === s;
              const badgeCount = s === 'all' ? subsData?.total : statusCounts[s];
              return (
                <button
                  key={s}
                  type="button"
                  role="tab"
                  aria-selected={active}
                  onClick={() => {
                    setStatusTab(s);
                    setPage(1);
                  }}
                  className={`min-h-[36px] px-3 py-1 rounded-xl text-xs font-bold capitalize border transition-colors cursor-pointer ${
                    active
                      ? 'bg-[#8B5CF6] text-white border-[#7C3AED]'
                      : 'bg-white/75 text-[var(--color-text-secondary)] border-[var(--color-glass-border)] hover:text-[var(--color-text-primary)]'
                  }`}
                >
                  {badgeCount !== undefined ? `${s} (${badgeCount})` : s}
                </button>
              );
            })}
          </div>
        </div>

        <DataTable
          caption="Account Subscriptions"
          columns={subscriptionColumns}
          rows={subItems}
          loading={loading}
          page={page}
          pageSize={limit}
          totalRows={subsData?.total ?? subItems.length}
          onPageChange={(nextPage) => setPage(nextPage)}
          emptyTitle="No matching subscriptions"
          emptyMessage={`No subscriptions match status "${statusTab}".`}
        />
      </GlassCard>

      {/* Recent Transactions Table */}
      <GlassCard className="p-5 soft-3d-card space-y-4">
        <h3 className="text-sm font-extrabold text-[var(--color-text-primary)]">
          Recent Razorpay Transactions
        </h3>

        <div className="overflow-x-auto rounded-xl border border-[var(--color-glass-border)] bg-white/65">
          <table className="w-full text-left text-xs text-[var(--color-text-primary)]">
            <thead className="bg-[#8B5CF6]/8 text-[var(--color-text-secondary)] uppercase tracking-wider">
              <tr>
                <th scope="col" className="px-4 py-3 font-bold">Transaction</th>
                <th scope="col" className="px-4 py-3 font-bold">Account</th>
                <th scope="col" className="px-4 py-3 font-bold">Plan</th>
                <th scope="col" className="px-4 py-3 font-bold">Amount</th>
                <th scope="col" className="px-4 py-3 font-bold">Status</th>
                <th scope="col" className="px-4 py-3 font-bold">When</th>
              </tr>
            </thead>
            <tbody className="divide-y divide-[var(--color-glass-border)]">
              {recentTxns.length === 0 ? (
                <tr>
                  <td
                    colSpan={6}
                    className="px-4 py-6 text-center text-[var(--color-text-secondary)] italic"
                  >
                    No recent transactions recorded
                  </td>
                </tr>
              ) : (
                recentTxns.map((tx, idx) => {
                  const amountInr =
                    typeof tx.amount_inr === 'number'
                      ? tx.amount_inr
                      : typeof tx.amount === 'number'
                      ? tx.amount / 100
                      : 0;
                  const ts = String(tx.completed_at || tx.created_at || '');
                  return (
                    <tr key={tx.transaction_id || tx.order_id || idx} className="hover:bg-[#8B5CF6]/5">
                      <td className="px-4 py-2.5 font-mono text-[var(--color-text-secondary)]">
                        {tx.transaction_id || tx.order_id || `txn_${idx + 1}`}
                      </td>
                      <td className="px-4 py-2.5 font-semibold">
                        {tx.account_id || tx.parent_id || '—'}
                      </td>
                      <td className="px-4 py-2.5">{tx.plan_id || '—'}</td>
                      <td className="px-4 py-2.5 font-bold tabular-nums">
                        {formatInr(amountInr)}
                      </td>
                      <td className="px-4 py-2.5">
                        <StatusPill
                          status={mapSubStatusToPill(String(tx.status || 'info'))}
                          label={String(tx.status || 'unknown').toUpperCase()}
                        />
                      </td>
                      <td
                        className="px-4 py-2.5 font-mono text-[var(--color-text-secondary)] whitespace-nowrap"
                        title={ts ? formatAbsoluteIso(ts) : undefined}
                      >
                        {ts ? formatRelativeTime(ts) : '—'}
                      </td>
                    </tr>
                  );
                })
              )}
            </tbody>
          </table>
        </div>
      </GlassCard>

      {/* Inline Plan Edit Drawer (GlassBottomSheet) */}
      <GlassBottomSheet
        isOpen={Boolean(editingPlan)}
        onClose={() => setEditingPlan(null)}
        title={editingPlan ? `Edit Plan — ${editingPlan.name}` : 'Edit Plan'}
      >
        {editingPlan && (
          <form onSubmit={(e) => void handleSavePlan(e)} className="space-y-4 text-sm">
            {planEditError && (
              <div
                role="alert"
                className="p-3 rounded-xl border border-rose-500/35 bg-rose-500/10 text-rose-900 text-xs"
              >
                {planEditError}
              </div>
            )}

            <div className="grid grid-cols-1 sm:grid-cols-2 gap-4">
              <div>
                <label
                  htmlFor="plan-price-input"
                  className="block text-xs font-bold text-[var(--color-text-primary)] mb-1"
                >
                  Price (₹ INR)
                </label>
                <input
                  id="plan-price-input"
                  type="number"
                  min={0}
                  max={100000}
                  step="0.01"
                  disabled={editingPlan.plan_id === 'free'}
                  value={planDraft.price_inr}
                  onChange={(e) =>
                    setPlanDraft((prev) => ({ ...prev, price_inr: e.target.value }))
                  }
                  className="w-full min-h-[42px] px-3 py-2 rounded-xl border border-[var(--color-glass-border)] bg-white/85 text-sm text-[var(--color-text-primary)] disabled:opacity-50"
                />
              </div>

              <div>
                <label
                  htmlFor="plan-discount-input"
                  className="block text-xs font-bold text-[var(--color-text-primary)] mb-1"
                >
                  Discount (%)
                </label>
                <input
                  id="plan-discount-input"
                  type="number"
                  min={0}
                  max={90}
                  value={planDraft.discount_percentage}
                  onChange={(e) =>
                    setPlanDraft((prev) => ({ ...prev, discount_percentage: e.target.value }))
                  }
                  className="w-full min-h-[42px] px-3 py-2 rounded-xl border border-[var(--color-glass-border)] bg-white/85 text-sm text-[var(--color-text-primary)]"
                />
              </div>
            </div>

            <div>
              <label
                htmlFor="plan-badge-input"
                className="block text-xs font-bold text-[var(--color-text-primary)] mb-1"
              >
                Promotional Badge (Optional)
              </label>
              <input
                id="plan-badge-input"
                type="text"
                maxLength={64}
                value={planDraft.badge}
                onChange={(e) =>
                  setPlanDraft((prev) => ({ ...prev, badge: e.target.value }))
                }
                placeholder="e.g. Most Popular"
                className="w-full min-h-[42px] px-3 py-2 rounded-xl border border-[var(--color-glass-border)] bg-white/85 text-sm text-[var(--color-text-primary)]"
              />
            </div>

            <label className="flex items-center gap-2 text-xs font-semibold text-[var(--color-text-primary)]">
              <input
                type="checkbox"
                disabled={editingPlan.plan_id === 'free'}
                checked={planDraft.is_active}
                onChange={(e) =>
                  setPlanDraft((prev) => ({ ...prev, is_active: e.target.checked }))
                }
                className="accent-[#8B5CF6]"
              />
              <span>Available for checkout across portals</span>
            </label>

            <div className="flex justify-end gap-3 pt-2">
              <button
                type="button"
                onClick={() => setEditingPlan(null)}
                className="min-h-[42px] px-4 py-2 rounded-xl border border-[var(--color-glass-border)] bg-white/75 text-xs font-bold text-[var(--color-text-primary)] cursor-pointer"
              >
                Cancel
              </button>
              <button
                type="submit"
                disabled={planSaving}
                className="btn-glow min-h-[42px] px-5 py-2 rounded-xl text-xs font-bold text-white cursor-pointer disabled:opacity-50"
              >
                {planSaving ? 'Saving Plan…' : 'Save Plan Changes'}
              </button>
            </div>
          </form>
        )}
      </GlassBottomSheet>

      {/* Grant/Revoke Confirmation Dialog */}
      <GlassDialog
        isOpen={grantDialog.isOpen}
        title={
          grantDialog.action === 'grant_premium'
            ? `Grant Premium — ${grantDialog.accountName}`
            : `Revoke Premium — ${grantDialog.accountName}`
        }
        description={
          grantDialog.action === 'grant_premium'
            ? `Upgrade ${grantDialog.accountId} to active Premium status.`
            : `Revoke active Premium entitlements for ${grantDialog.accountId}.`
        }
        isDestructive={grantDialog.action === 'revoke_premium'}
        isLoading={actionBusy}
        confirmLabel={grantDialog.action === 'grant_premium' ? 'Grant Premium' : 'Revoke Premium'}
        onCancel={() => setGrantDialog((prev) => ({ ...prev, isOpen: false }))}
        onConfirm={() => void handleConfirmAccountAction()}
      />
    </div>
  );
};

export default SuperAdminSubscriptions;
