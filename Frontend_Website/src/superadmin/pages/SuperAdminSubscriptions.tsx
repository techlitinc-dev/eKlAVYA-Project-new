import React, { useCallback, useEffect, useState } from 'react';
import { Crown, CreditCard, RefreshCw, Save, TrendingUp, Users } from 'lucide-react';
import { apiFetch } from '../../lib/api';

const STATUS_TABS = ['all', 'active', 'pending', 'cancelled', 'expired', 'free'] as const;

function fmtDate(raw?: string | null): string {
  if (!raw || raw === 'None') return '—';
  const d = new Date(raw);
  return Number.isNaN(d.getTime()) ? '—' : d.toLocaleDateString('en-IN', { day: 'numeric', month: 'short', year: 'numeric' });
}

export const SuperAdminSubscriptions: React.FC = () => {
  const [tab, setTab] = useState<(typeof STATUS_TABS)[number]>('all');
  const [subs, setSubs] = useState<any>(null);
  const [plans, setPlans] = useState<any[]>([]);
  const [drafts, setDrafts] = useState<Record<string, { price_inr: string; discount_percentage: string; is_active: boolean }>>({});
  const [report, setReport] = useState<any>(null);
  const [loading, setLoading] = useState(true);
  const [busy, setBusy] = useState<string | null>(null);
  const [message, setMessage] = useState('');
  const [error, setError] = useState('');

  const load = useCallback(async () => {
    setLoading(true);
    setError('');
    try {
      const [subsRes, plansRes, reportRes] = await Promise.all([
        apiFetch(`/api/superadmin/subscriptions?limit=200${tab === 'all' ? '' : `&status=${tab}`}`),
        apiFetch('/api/superadmin/plans/manage'),
        apiFetch('/api/superadmin/payments/report?limit=20'),
      ]);
      setSubs(subsRes);
      const list = plansRes?.plans || [];
      setPlans(list);
      const nextDrafts: Record<string, any> = {};
      for (const p of list) {
        nextDrafts[p.plan_id] = {
          price_inr: String((p.price ?? 0) / 100),
          discount_percentage: String(p.discount_percentage ?? 0),
          is_active: Boolean(p.is_active),
        };
      }
      setDrafts(nextDrafts);
      setReport(reportRes);
    } catch (err: any) {
      setError(String(err?.message || 'Failed to load subscription governance data.').replace(/^HTTP \d+:\s*/, ''));
    } finally {
      setLoading(false);
    }
  }, [tab]);

  useEffect(() => {
    void load();
  }, [load]);

  const savePlan = async (planId: string) => {
    const d = drafts[planId];
    if (!d || busy) return;
    setBusy(`plan:${planId}`);
    setMessage('');
    setError('');
    try {
      await apiFetch(`/api/superadmin/plans/${encodeURIComponent(planId)}`, {
        method: 'PUT',
        body: JSON.stringify({
          price_inr: Number(d.price_inr),
          discount_percentage: Number(d.discount_percentage),
          is_active: d.is_active,
        }),
      });
      setMessage(`Plan ${planId} updated and live across portals.`);
      await load();
    } catch (err: any) {
      setError(String(err?.message || 'Failed to update plan.').replace(/^HTTP \d+:\s*/, ''));
    } finally {
      setBusy(null);
    }
  };

  const runAction = async (accountId: string, action: 'grant_premium' | 'revoke_premium') => {
    if (busy) return;
    setBusy(`${action}:${accountId}`);
    setMessage('');
    setError('');
    try {
      await apiFetch('/api/superadmin/users/action', {
        method: 'POST',
        body: JSON.stringify({ action, target_id: accountId }),
      });
      setMessage(`${action === 'grant_premium' ? 'Granted Premium to' : 'Revoked Premium from'} ${accountId}.`);
      await load();
    } catch (err: any) {
      setError(String(err?.message || 'Action failed.').replace(/^HTTP \d+:\s*/, ''));
    } finally {
      setBusy(null);
    }
  };

  const counts = subs?.status_counts || {};
  const payCounts = report?.status_counts || {};

  return (
    <div className="space-y-6" data-testid="superadmin-subscriptions">
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div>
          <h1 className="text-2xl font-extrabold text-white flex items-center gap-2">
            <Crown className="w-6 h-6 text-purple-400" /> Subscriptions &amp; Payments
          </h1>
          <p className="text-xs text-slate-400 mt-1">
            Manage plan pricing and availability, monitor parent &amp; student subscriptions, and audit Razorpay transactions.
          </p>
        </div>
        <button
          onClick={() => void load()}
          disabled={loading}
          className="px-3.5 py-2 rounded-xl bg-slate-800 hover:bg-slate-700 border border-slate-700 text-xs font-bold text-white flex items-center gap-1.5 disabled:opacity-50 cursor-pointer"
        >
          <RefreshCw className={`w-3.5 h-3.5 ${loading ? 'animate-spin' : ''}`} /> Refresh
        </button>
      </div>

      {message && <div role="status" className="p-3 rounded-xl bg-emerald-500/10 border border-emerald-500/30 text-xs text-emerald-300">{message}</div>}
      {error && <div role="alert" className="p-3 rounded-xl bg-rose-500/10 border border-rose-500/30 text-xs text-rose-300">{error}</div>}

      {/* Report KPIs */}
      <div className="grid grid-cols-2 md:grid-cols-4 gap-3">
        <div className="p-4 rounded-2xl bg-gradient-to-br from-purple-900/40 to-slate-900 border border-purple-500/30">
          <div className="text-[11px] text-purple-300 font-bold flex items-center gap-1.5"><TrendingUp className="w-3.5 h-3.5" /> Collected Revenue</div>
          <div className="text-2xl font-black text-white mt-1">₹{(report?.total_collected_inr ?? 0).toLocaleString('en-IN')}</div>
          <div className="text-[10px] text-slate-400">Pending: ₹{(report?.total_pending_inr ?? 0).toLocaleString('en-IN')}</div>
        </div>
        <div className="p-4 rounded-2xl bg-slate-900 border border-slate-800">
          <div className="text-[11px] text-emerald-400 font-bold">Active Subscriptions</div>
          <div className="text-2xl font-black text-white mt-1">{counts.active ?? 0}</div>
          <div className="text-[10px] text-slate-400">of {subs?.total_accounts ?? 0} registered accounts</div>
        </div>
        <div className="p-4 rounded-2xl bg-slate-900 border border-slate-800">
          <div className="text-[11px] text-amber-400 font-bold">Pending / Expired / Cancelled</div>
          <div className="text-2xl font-black text-white mt-1">
            {counts.pending ?? 0} / {counts.expired ?? 0} / {counts.cancelled ?? 0}
          </div>
          <div className="text-[10px] text-slate-400">Free accounts: {counts.free ?? 0}</div>
        </div>
        <div className="p-4 rounded-2xl bg-slate-900 border border-slate-800">
          <div className="text-[11px] text-sky-400 font-bold">Payments (Done / Pend / Fail)</div>
          <div className="text-2xl font-black text-white mt-1">
            {payCounts.completed ?? 0} / {payCounts.pending ?? 0} / {payCounts.failed ?? 0}
          </div>
          <div className="text-[10px] text-slate-400">Total transactions: {report?.total_transactions ?? 0}</div>
        </div>
      </div>

      {/* Plan pricing & availability editor */}
      <div className="rounded-2xl bg-slate-900 border border-slate-800 p-5 space-y-4">
        <h2 className="text-sm font-bold text-white flex items-center gap-2">
          <CreditCard className="w-4 h-4 text-purple-400" /> Plan Availability &amp; Pricing
        </h2>
        <div className="grid grid-cols-1 lg:grid-cols-3 gap-4">
          {plans.map((p) => {
            const d = drafts[p.plan_id];
            if (!d) return null;
            const isFree = p.plan_id === 'free';
            return (
              <div key={p.plan_id} className="p-4 rounded-xl bg-slate-950 border border-slate-800 space-y-3">
                <div className="flex items-center justify-between">
                  <div className="font-bold text-white text-sm">{p.name}</div>
                  <span className={`text-[10px] font-bold px-2 py-0.5 rounded-full ${d.is_active ? 'bg-emerald-500/15 text-emerald-300' : 'bg-rose-500/15 text-rose-300'}`}>
                    {d.is_active ? 'Available' : 'Disabled'}
                  </span>
                </div>
                <div className="grid grid-cols-2 gap-2">
                  <label className="text-[11px] text-slate-400">
                    Price (₹)
                    <input
                      type="number"
                      min={0}
                      max={100000}
                      disabled={isFree}
                      value={d.price_inr}
                      onChange={(e) => setDrafts((prev) => ({ ...prev, [p.plan_id]: { ...d, price_inr: e.target.value } }))}
                      className="mt-1 w-full px-2.5 py-1.5 rounded-lg bg-slate-900 border border-slate-700 text-xs text-white disabled:opacity-50"
                    />
                  </label>
                  <label className="text-[11px] text-slate-400">
                    Discount (%)
                    <input
                      type="number"
                      min={0}
                      max={90}
                      value={d.discount_percentage}
                      onChange={(e) => setDrafts((prev) => ({ ...prev, [p.plan_id]: { ...d, discount_percentage: e.target.value } }))}
                      className="mt-1 w-full px-2.5 py-1.5 rounded-lg bg-slate-900 border border-slate-700 text-xs text-white"
                    />
                  </label>
                </div>
                <div className="flex items-center justify-between gap-2">
                  <label className="flex items-center gap-2 text-xs text-slate-300">
                    <input
                      type="checkbox"
                      disabled={isFree}
                      checked={d.is_active}
                      onChange={(e) => setDrafts((prev) => ({ ...prev, [p.plan_id]: { ...d, is_active: e.target.checked } }))}
                      className="accent-purple-500"
                    />
                    Available for purchase
                  </label>
                  <button
                    onClick={() => void savePlan(p.plan_id)}
                    disabled={busy !== null}
                    className="px-3 py-1.5 rounded-lg bg-purple-600 hover:bg-purple-500 text-white text-xs font-bold flex items-center gap-1 disabled:opacity-50 cursor-pointer"
                  >
                    <Save className="w-3.5 h-3.5" /> {busy === `plan:${p.plan_id}` ? 'Saving…' : 'Save'}
                  </button>
                </div>
              </div>
            );
          })}
        </div>
      </div>

      {/* User subscriptions */}
      <div className="rounded-2xl bg-slate-900 border border-slate-800 p-5 space-y-4">
        <div className="flex flex-wrap items-center justify-between gap-3">
          <h2 className="text-sm font-bold text-white flex items-center gap-2">
            <Users className="w-4 h-4 text-purple-400" /> Registered Accounts &amp; Subscriptions
          </h2>
          <div className="flex flex-wrap gap-1.5">
            {STATUS_TABS.map((s) => (
              <button
                key={s}
                onClick={() => setTab(s)}
                className={`px-2.5 py-1 rounded-lg text-[11px] font-bold capitalize cursor-pointer ${
                  tab === s ? 'bg-purple-600 text-white' : 'bg-slate-800 text-slate-400 hover:text-white'
                }`}
              >
                {s}{s !== 'all' ? ` (${counts[s] ?? 0})` : ''}
              </button>
            ))}
          </div>
        </div>
        <div className="overflow-x-auto">
          <table className="w-full text-left text-xs min-w-[760px]">
            <thead>
              <tr className="text-[10px] uppercase tracking-wider text-slate-500 border-b border-slate-800">
                <th className="py-2 pr-3">Account</th>
                <th className="py-2 pr-3">Role</th>
                <th className="py-2 pr-3">Plan</th>
                <th className="py-2 pr-3">Status</th>
                <th className="py-2 pr-3">Expiry</th>
                <th className="py-2 text-right">Actions</th>
              </tr>
            </thead>
            <tbody>
              {(subs?.items || []).map((row: any) => (
                <tr key={`${row.account_role}:${row.account_id}`} className="border-b border-slate-800/60 last:border-0">
                  <td className="py-2.5 pr-3">
                    <div className="text-white font-semibold">{row.name}</div>
                    <div className="text-[10px] text-slate-500">{row.email || row.account_id}</div>
                  </td>
                  <td className="py-2.5 pr-3 capitalize text-slate-300">{row.account_role}</td>
                  <td className="py-2.5 pr-3 text-slate-300">{row.plan_name}</td>
                  <td className="py-2.5 pr-3">
                    <span
                      className={`px-2 py-0.5 rounded-full text-[10px] font-bold uppercase ${
                        row.status === 'active'
                          ? 'bg-emerald-500/15 text-emerald-300'
                          : row.status === 'pending'
                          ? 'bg-amber-500/15 text-amber-300'
                          : row.status === 'free'
                          ? 'bg-slate-800 text-slate-400'
                          : 'bg-rose-500/15 text-rose-300'
                      }`}
                    >
                      {row.cancel_at_period_end && row.status === 'active' ? 'active · no renew' : row.status}
                    </span>
                  </td>
                  <td className="py-2.5 pr-3 text-slate-400">{fmtDate(row.end_date)}</td>
                  <td className="py-2.5 text-right space-x-1.5 whitespace-nowrap">
                    <button
                      onClick={() => void runAction(row.account_id, 'grant_premium')}
                      disabled={busy !== null}
                      className="px-2.5 py-1 rounded-lg bg-purple-600/20 hover:bg-purple-600/30 border border-purple-500/40 text-purple-300 text-[11px] font-bold disabled:opacity-50 cursor-pointer"
                    >
                      Grant Premium
                    </button>
                    {row.status !== 'free' && (
                      <button
                        onClick={() => void runAction(row.account_id, 'revoke_premium')}
                        disabled={busy !== null}
                        className="px-2.5 py-1 rounded-lg bg-slate-800 hover:bg-rose-500/20 border border-slate-700 text-slate-300 hover:text-rose-300 text-[11px] font-bold disabled:opacity-50 cursor-pointer"
                      >
                        Revoke
                      </button>
                    )}
                  </td>
                </tr>
              ))}
              {!loading && (subs?.items || []).length === 0 && (
                <tr><td colSpan={6} className="py-6 text-center text-slate-500">No accounts in this status.</td></tr>
              )}
            </tbody>
          </table>
        </div>
      </div>

      {/* Recent transactions */}
      <div className="rounded-2xl bg-slate-900 border border-slate-800 p-5 space-y-3">
        <h2 className="text-sm font-bold text-white">Recent Payment Transactions</h2>
        <div className="overflow-x-auto">
          <table className="w-full text-left text-xs min-w-[680px]">
            <thead>
              <tr className="text-[10px] uppercase tracking-wider text-slate-500 border-b border-slate-800">
                <th className="py-2 pr-3">Date</th>
                <th className="py-2 pr-3">Account</th>
                <th className="py-2 pr-3">Order</th>
                <th className="py-2 pr-3">Plan</th>
                <th className="py-2 pr-3 text-right">Amount</th>
                <th className="py-2 text-right">Status</th>
              </tr>
            </thead>
            <tbody>
              {(report?.recent_transactions || []).map((t: any) => (
                <tr key={t.transaction_id} className="border-b border-slate-800/60 last:border-0">
                  <td className="py-2 pr-3 text-slate-300">{fmtDate(t.created_at)}</td>
                  <td className="py-2 pr-3 text-slate-400 font-mono text-[10px]">{String(t.account_id || '').slice(0, 14)}…</td>
                  <td className="py-2 pr-3 text-slate-400 font-mono text-[10px]">{t.order_id}</td>
                  <td className="py-2 pr-3 text-slate-300">{t.plan_id}</td>
                  <td className="py-2 pr-3 text-right text-white font-bold">₹{(t.amount_inr ?? 0).toLocaleString('en-IN')}</td>
                  <td className="py-2 text-right">
                    <span className={`px-2 py-0.5 rounded-full text-[10px] font-bold uppercase ${
                      t.status === 'completed' ? 'bg-emerald-500/15 text-emerald-300' : t.status === 'failed' ? 'bg-rose-500/15 text-rose-300' : 'bg-amber-500/15 text-amber-300'
                    }`}>{t.status}</span>
                  </td>
                </tr>
              ))}
              {!loading && (report?.recent_transactions || []).length === 0 && (
                <tr><td colSpan={6} className="py-6 text-center text-slate-500">No payment transactions recorded yet.</td></tr>
              )}
            </tbody>
          </table>
        </div>
      </div>
    </div>
  );
};

export default SuperAdminSubscriptions;
