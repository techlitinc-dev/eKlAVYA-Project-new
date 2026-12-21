import React, { useCallback, useEffect, useState } from 'react';
import {
  CheckCircle2,
  CreditCard,
  Crown,
  RefreshCw,
  Cpu,
  Calendar,
  ShieldCheck,
  AlertTriangle,
} from 'lucide-react';
import { useAuth } from '../../context/AuthContext';
import { apiFetch } from '../../lib/api';
import { loadRazorpayCheckout } from '../../lib/razorpay';
import { Soft3DIcon } from '../Soft3DIcon';

interface SubscriptionPlansPanelProps {
  role: 'student' | 'parent';
  accountId: string;
  onPlanChange?: () => void | Promise<void>;
  childName?: string;
}

const STUDENT_PREMIUM_FEATURES = [
  'AI All-India Rank & Percentile Prediction',
  'AI Similar-Question Generator from PYQs',
  'Hermes Daily AI Briefings & Score Prediction',
  '11-Language Socratic Mentor & Voice Summaries',
  'Advanced Diagnostic Analytics & Study Schedules',
];

const PARENT_PREMIUM_FEATURES = [
  "Daily Hermes AI Briefings for your child's activity",
  'Voice Briefing Readout (English, Hindi, Marathi)',
  "AI Weekly Insights (7-day mentor & quiz breakdown)",
  "Child's Score Prediction & Similar Question Practice",
  'Priority Concept Wall & learning-gap alerts',
];

function formatDate(raw?: string | null): string {
  if (!raw) return '—';
  const d = new Date(raw);
  if (Number.isNaN(d.getTime())) return '—';
  return d.toLocaleDateString('en-IN', { day: 'numeric', month: 'short', year: 'numeric' });
}

export const SubscriptionPlansPanel: React.FC<SubscriptionPlansPanelProps> = ({
  role,
  accountId,
  onPlanChange,
  childName,
}) => {
  const { session } = useAuth();
  const [plans, setPlans] = useState<any[]>([]);
  const [subscription, setSubscription] = useState<any>(null);
  const [transactions, setTransactions] = useState<any[]>([]);
  const [loading, setLoading] = useState(true);
  const [loadError, setLoadError] = useState<string | null>(null);
  const [checkoutBusy, setCheckoutBusy] = useState(false);
  const [checkoutEnabled, setCheckoutEnabled] = useState(true);
  const [paymentMessage, setPaymentMessage] = useState('');
  const [pendingOrderId, setPendingOrderId] = useState('');

  const refresh = useCallback(async () => {
    if (!accountId) return;
    setLoadError(null);
    try {
      const [plansRes, subRes, txnRes, cfgRes] = await Promise.all([
        apiFetch('/api/payment/plans'),
        apiFetch(`/api/payment/subscription/${encodeURIComponent(accountId)}`),
        apiFetch(`/api/payment/transactions/${encodeURIComponent(accountId)}`),
        apiFetch('/api/payment/checkout-config').catch(() => ({ checkout_enabled: true })),
      ]);
      setPlans(Array.isArray(plansRes) ? plansRes : plansRes?.plans || []);
      setSubscription(subRes);
      setTransactions(Array.isArray(txnRes) ? txnRes : []);
      if (typeof cfgRes?.checkout_enabled === 'boolean') {
        setCheckoutEnabled(cfgRes.checkout_enabled);
      }
    } catch (err: any) {
      setLoadError(String(err?.message || 'Unable to load subscription details.').replace(/^HTTP \d+:\s*/, ''));
    } finally {
      setLoading(false);
    }
  }, [accountId]);

  useEffect(() => {
    setLoading(true);
    void refresh();
  }, [refresh]);

  const isPaidActive = Boolean(
    subscription?.is_active && subscription?.plan_id && subscription.plan_id !== 'free'
  );

  const handleCheckout = async (plan: any) => {
    if (checkoutBusy || !accountId) return;
    if (!checkoutEnabled) {
      setPaymentMessage(
        'Online payment checkout is not configured in this environment. Set valid RAZORPAY_KEY_ID and RAZORPAY_KEY_SECRET in Backend/.env to enable Razorpay checkout.'
      );
      return;
    }
    setCheckoutBusy(true);
    setPaymentMessage(`Creating Razorpay order for ${plan.name} (₹${Math.round(plan.price / 100)})...`);
    try {
      const authHeaders = session?.token ? { Authorization: `Bearer ${session.token}` } : undefined;
      const order = await apiFetch('/api/payment/create-order', {
        method: 'POST',
        headers: authHeaders,
        body: JSON.stringify({ parent_id: accountId, plan_id: plan.plan_id }),
      });
      if (!order?.order_id) {
        setPaymentMessage('Order creation failed — please try again.');
        return;
      }
      const keyId = order.key_id;
      const sdkReady = keyId ? await loadRazorpayCheckout() : false;
      if (!keyId || !sdkReady || !(window as any).Razorpay) {
        setPendingOrderId(order.order_id);
        setPaymentMessage(
          `Order ${order.order_id} created (₹${(order.amount / 100).toFixed(0)} ${order.currency}), but online checkout is unavailable in this environment. No payment was taken.`
        );
        return;
      }

      setPaymentMessage(`Order ${order.order_id} created — complete checkout securely in the Razorpay window…`);
      const rz = new (window as any).Razorpay({
        key: keyId,
        order_id: order.order_id,
        amount: order.amount,
        currency: order.currency,
        name: 'eKlAVYA — Mentor AI',
        description: `${plan.name} subscription`,
        prefill: { email: session?.email || '', name: session?.name || '' },
        handler: async (response: any) => {
          setPaymentMessage('Verifying your payment signature on the server…');
          try {
            const verified = await apiFetch('/api/payment/verify', {
              method: 'POST',
              body: JSON.stringify({
                order_id: response.razorpay_order_id || order.order_id,
                payment_id: response.razorpay_payment_id,
                razorpay_signature: response.razorpay_signature,
              }),
            });
            setPaymentMessage(
              `Payment verified and Premium activated! Active until ${formatDate(verified?.end_date)}.`
            );
            setPendingOrderId('');
            await refresh();
            await onPlanChange?.();
          } catch (verifyErr: any) {
            setPendingOrderId(order.order_id);
            setPaymentMessage(
              `Payment submitted, but server verification is pending (${verifyErr?.message || 'verification error'}). Use "Reconcile pending payment" below — do not pay again.`
            );
          }
        },
        modal: {
          ondismiss: () => {
            setPendingOrderId(order.order_id);
            setPaymentMessage(
              `Checkout closed for order ${order.order_id}. If you completed the payment, use "Reconcile pending payment" below.`
            );
          },
        },
      });
      rz.open();
    } catch (err: any) {
      setPaymentMessage(String(err?.message || 'Could not reach the billing service. Please retry.').replace(/^HTTP \d+:\s*/, ''));
    } finally {
      setCheckoutBusy(false);
    }
  };

  const handleReconcile = async () => {
    if (!pendingOrderId || checkoutBusy) return;
    setCheckoutBusy(true);
    try {
      const res = await apiFetch(`/api/payment/reconcile/${encodeURIComponent(pendingOrderId)}`, { method: 'POST' });
      if (res?.reconciled) {
        setPaymentMessage('Pending payment reconciled and Premium activated!');
        setPendingOrderId('');
        await refresh();
        await onPlanChange?.();
      } else {
        setPaymentMessage(res?.message || 'No captured payment found yet for that order.');
      }
    } catch (err: any) {
      setPaymentMessage(`Reconciliation failed: ${String(err?.message || 'provider unreachable').replace(/^HTTP \d+:\s*/, '')}`);
    } finally {
      setCheckoutBusy(false);
    }
  };

  const handleCancel = async () => {
    if (checkoutBusy || !accountId) return;
    setCheckoutBusy(true);
    try {
      await apiFetch(`/api/payment/cancel/${encodeURIComponent(accountId)}`, { method: 'POST' });
      setPaymentMessage(`Subscription renewal cancelled. Premium remains active until ${formatDate(subscription?.expires_at)}.`);
      await refresh();
      await onPlanChange?.();
    } catch (err: any) {
      setPaymentMessage(`Could not cancel: ${String(err?.message || 'no active subscription found').replace(/^HTTP \d+:\s*/, '')}`);
    } finally {
      setCheckoutBusy(false);
    }
  };

  const premiumFeatures = role === 'parent' ? PARENT_PREMIUM_FEATURES : STUDENT_PREMIUM_FEATURES;

  return (
    <div className="space-y-6" data-testid="subscription-plans-panel">
      {loadError && (
        <div role="alert" className="p-4 rounded-xl bg-rose-500/10 border border-rose-500/30 flex flex-wrap items-center justify-between gap-3 text-xs text-rose-300">
          <span>{loadError}</span>
          <button onClick={() => void refresh()} className="px-3 py-1.5 rounded-lg bg-slate-800 hover:bg-slate-700 text-white font-bold cursor-pointer">
            Retry
          </button>
        </div>
      )}

      {paymentMessage && (
        <div
          role="status"
          aria-live="polite"
          className={`p-4 rounded-xl border text-xs font-bold ${
            /could not|failed|unavailable|pending|not configured|error/i.test(paymentMessage)
              ? 'bg-amber-950/60 border-amber-500/40 text-amber-200'
              : 'bg-emerald-950/60 border-emerald-500/40 text-emerald-300'
          }`}
        >
          {paymentMessage}
        </div>
      )}

      {!checkoutEnabled && !isPaidActive && (
        <div
          role="status"
          className="p-4 rounded-xl bg-amber-950/50 border border-amber-500/35 text-xs text-amber-200 flex items-start gap-2.5"
        >
          <AlertTriangle className="w-4 h-4 text-amber-400 shrink-0 mt-0.5" />
          <div>
            Online Razorpay checkout is disabled in this environment because <code className="font-mono">RAZORPAY_KEY_ID</code> / <code className="font-mono">RAZORPAY_KEY_SECRET</code> are unset or placeholder values in <code className="font-mono">Backend/.env</code>. Set valid Razorpay test/live keys and restart the backend to test checkout.
          </div>
        </div>
      )}

      {/* Current subscription status & management */}
      <div className="rounded-2xl glass-panel border-[var(--color-primary-variant)]/30 p-5 sm:p-6">
        <div className="flex flex-wrap items-start justify-between gap-4">
          <div className="space-y-2">
            <div className="flex items-center gap-2 text-[11px] uppercase tracking-wider text-purple-300 font-bold">
              <Crown className="w-4 h-4" /> Current Subscription
            </div>
            <div className="flex flex-wrap items-center gap-3">
              <h2 className="text-xl font-black text-white">
                {loading ? 'Loading…' : subscription?.plan_name || 'Free Plan'}
              </h2>
              <span
                className={`px-2.5 py-0.5 rounded-full text-[10px] font-bold uppercase border ${
                  isPaidActive
                    ? 'bg-emerald-500/15 text-emerald-300 border-emerald-500/30'
                    : 'bg-slate-800 text-slate-300 border-slate-700'
                }`}
              >
                {subscription?.cancel_at_period_end
                  ? 'Cancelled · Active till expiry'
                  : isPaidActive
                  ? 'Active'
                  : subscription?.status === 'expired'
                  ? 'Expired'
                  : 'Free'}
              </span>
            </div>
            <div className="flex flex-wrap gap-x-5 gap-y-1 text-xs text-slate-300">
              <span className="flex items-center gap-1.5">
                <Calendar className="w-3.5 h-3.5 text-purple-300" />
                {isPaidActive
                  ? `${subscription?.cancel_at_period_end ? 'Access ends' : 'Expires'}: ${formatDate(subscription?.expires_at)} (${subscription?.days_remaining ?? 0} days left)`
                  : 'No expiry — Free plan'}
              </span>
              {role === 'student' && subscription?.plan_source === 'parent' && (
                <span className="text-emerald-300">Covered by your parent's Premium plan</span>
              )}
            </div>
            {role === 'parent' && (
              <p className="text-[11px] text-slate-400">
                Applies to {childName ? `${childName}'s` : "your linked child's"} Premium learning features. Entitlements activate only after server-side payment verification.
              </p>
            )}
          </div>

          <div className="flex flex-wrap items-center gap-2">
            <button
              type="button"
              onClick={() => void refresh()}
              disabled={loading || checkoutBusy}
              className="px-3.5 py-2 rounded-xl bg-slate-800/80 hover:bg-slate-700 border border-slate-700 text-slate-200 text-xs font-bold flex items-center gap-1.5 disabled:opacity-50 cursor-pointer"
            >
              <RefreshCw className={`w-3.5 h-3.5 ${loading ? 'animate-spin' : ''}`} /> Refresh
            </button>
            {pendingOrderId && (
              <button
                type="button"
                disabled={checkoutBusy}
                onClick={handleReconcile}
                className="px-3.5 py-2 rounded-xl bg-amber-500/20 hover:bg-amber-500/30 border border-amber-500/40 text-amber-200 text-xs font-bold disabled:opacity-50 cursor-pointer"
              >
                Reconcile pending payment
              </button>
            )}
            {isPaidActive && !subscription?.cancel_at_period_end && (
              <button
                type="button"
                disabled={checkoutBusy}
                onClick={handleCancel}
                className="px-3.5 py-2 rounded-xl bg-slate-800 hover:bg-rose-500/20 border border-slate-700 hover:border-rose-500/40 text-slate-300 hover:text-rose-300 text-xs font-bold disabled:opacity-50 cursor-pointer"
              >
                Manage Subscription · Cancel Renewal
              </button>
            )}
          </div>
        </div>
      </div>

      {/* Plan comparison */}
      <div className="grid grid-cols-1 md:grid-cols-3 gap-4">
        {plans.map((p: any) => {
          const isCurrent = isPaidActive && subscription?.plan_id === p.plan_id;
          const isFree = p.plan_id === 'free' || Number(p.price) === 0;
          const isYearly = p.plan_id === 'premium_yearly';
          const finalPaise = p.discount_percentage ? Math.round((p.price * (100 - p.discount_percentage)) / 100) : p.price;
          return (
            <div
              key={p.plan_id}
              className={`relative rounded-3xl p-6 flex flex-col justify-between gap-5 transition-all duration-250 hover:-translate-y-1.5 ${
                isYearly
                  ? 'soft-3d-card border-[var(--color-primary)]/60 shadow-glow-purple bg-gradient-to-b from-[var(--color-soft-pink)]/60 to-white/85'
                  : 'soft-3d-card hover:border-[var(--color-primary)]/50'
              }`}
            >
              {isYearly && (
                <span className="absolute -top-3 right-5 px-3 py-1 rounded-full bg-gradient-to-r from-[#A78BFA] to-[#6D45C6] text-white text-[10px] font-extrabold tracking-wider shadow-glow-purple">
                  BEST VALUE
                </span>
              )}
              <div className="space-y-3">
                <div className="flex items-center justify-between">
                  <span className="px-2.5 py-1 rounded-full bg-[var(--color-soft-pink)]/80 text-purple-600 text-[11px] font-bold border border-[var(--color-glass-border)]">
                    {p.duration_days} days
                  </span>
                  <Soft3DIcon size="sm" tone={isFree ? 'mint' : 'lavender'}>
                    {isFree ? <Cpu /> : <Crown />}
                  </Soft3DIcon>
                </div>
                <h3 className="text-lg font-extrabold text-white">{p.name}</h3>
                <div className="flex items-baseline gap-2">
                  <span className={`text-4xl font-black ${isFree ? 'text-white' : 'text-gradient-lavender'}`}>
                    {isFree ? 'Free' : `₹${(finalPaise / 100).toLocaleString('en-IN')}`}
                  </span>
                  {!isFree && p.discount_percentage > 0 && (
                    <>
                      <span className="text-sm text-slate-500 line-through">₹{(p.price / 100).toLocaleString('en-IN')}</span>
                      <span className="text-[10px] font-bold text-emerald-400">{p.discount_percentage}% OFF</span>
                    </>
                  )}
                </div>
                <div className="text-[11px] text-slate-400">
                  {isFree ? 'Forever · no card required' : `Billed every ${p.duration_days} days · incl. all Premium features`}
                </div>
                <ul className="space-y-2 pt-2 text-xs text-slate-300">
                  {(p.features || []).map((f: string, idx: number) => (
                    <li key={idx} className="flex items-start gap-2">
                      <CheckCircle2 className="w-4 h-4 text-emerald-400 shrink-0 mt-0.5" />
                      <span>{f}</span>
                    </li>
                  ))}
                </ul>
              </div>

              {isCurrent ? (
                <button
                  type="button"
                  disabled
                  className="w-full py-3 rounded-xl bg-emerald-600/20 border border-emerald-500/40 text-emerald-300 text-xs font-extrabold flex items-center justify-center gap-1.5 cursor-default"
                >
                  <CheckCircle2 className="w-4 h-4" /> Current Plan
                </button>
              ) : isFree ? (
                <button
                  type="button"
                  disabled
                  className="w-full py-3 rounded-xl bg-slate-800 text-slate-400 text-xs font-extrabold cursor-not-allowed"
                >
                  {!isPaidActive ? 'Current Plan' : 'Free Plan — No Payment Needed'}
                </button>
              ) : (
                <button
                  type="button"
                  disabled={checkoutBusy || !checkoutEnabled}
                  title={!checkoutEnabled ? 'Configure valid Razorpay keys in Backend/.env to enable online checkout' : undefined}
                  onClick={() => void handleCheckout(p)}
                  className="btn-glow w-full py-3 rounded-xl text-white text-xs font-extrabold cursor-pointer disabled:opacity-50 disabled:cursor-not-allowed flex items-center justify-center gap-1.5 transition-all"
                >
                  <Cpu className="w-4 h-4" />
                  {checkoutBusy ? 'Opening checkout…' : isPaidActive ? 'Renew / Switch Plan' : 'Upgrade to Premium'}
                </button>
              )}
            </div>
          );
        })}
      </div>

      {/* Role-aware Premium feature explanation */}
      <div className="rounded-2xl glass-panel p-5 sm:p-6">
        <div className="flex items-center gap-2 mb-3">
          <ShieldCheck className="w-4 h-4 text-purple-400" />
          <h3 className="text-sm font-bold text-white">
            {role === 'parent'
              ? `Child-related features that require Premium${childName ? ` (${childName})` : ''}`
              : 'Features that require Premium'}
          </h3>
        </div>
        <div className="grid grid-cols-1 sm:grid-cols-2 gap-2.5">
          {premiumFeatures.map((f) => (
            <div key={f} className="flex items-center gap-2 text-xs text-slate-300 p-2.5 rounded-lg bg-slate-950 border border-slate-800">
              <Crown className="w-3.5 h-3.5 text-purple-400 shrink-0" />
              <span>{f}</span>
            </div>
          ))}
        </div>
        {role === 'parent' && (
          <p className="text-[11px] text-slate-500 mt-3">
            Basic weekly metrics, child profile management, and PYQ browsing remain free. If your child purchases their own Premium plan, those entitlements apply to their account automatically.
          </p>
        )}
      </div>

      {/* Payment history */}
      <div className="rounded-2xl bg-slate-900 border border-slate-800 p-5 sm:p-6 space-y-3">
        <div className="flex items-center justify-between">
          <h3 className="text-sm font-bold text-white flex items-center gap-2">
            <CreditCard className="w-4 h-4 text-purple-400" /> Payment History
          </h3>
          <span className="text-[11px] text-slate-400">{transactions.length} transaction{transactions.length === 1 ? '' : 's'}</span>
        </div>
        {transactions.length === 0 ? (
          <div className="p-5 rounded-xl bg-slate-950 border border-slate-800 text-center text-xs text-slate-500">
            No payments yet. Completed, pending, and failed Razorpay orders will appear here after server verification.
          </div>
        ) : (
          <div className="overflow-x-auto">
            <table className="w-full text-left text-xs min-w-[560px]">
              <thead>
                <tr className="text-[10px] uppercase tracking-wider text-slate-500 border-b border-slate-800">
                  <th className="py-2 pr-3">Date</th>
                  <th className="py-2 pr-3">Plan</th>
                  <th className="py-2 pr-3">Order ID</th>
                  <th className="py-2 pr-3 text-right">Amount</th>
                  <th className="py-2 text-right">Status</th>
                </tr>
              </thead>
              <tbody>
                {transactions.map((t: any) => (
                  <tr key={t.transaction_id || t.order_id} className="border-b border-slate-800/60 last:border-0">
                    <td className="py-2.5 pr-3 text-slate-300">{formatDate(t.created_at)}</td>
                    <td className="py-2.5 pr-3 text-white font-semibold">{String(t.plan_id || '').replace(/_/g, ' ')}</td>
                    <td className="py-2.5 pr-3 text-slate-400 font-mono text-[10px]">{t.order_id}</td>
                    <td className="py-2.5 pr-3 text-right text-white font-bold">₹{((t.amount || 0) / 100).toLocaleString('en-IN')}</td>
                    <td className="py-2.5 text-right">
                      <span
                        className={`px-2 py-0.5 rounded-full text-[10px] font-bold uppercase ${
                          t.status === 'completed'
                            ? 'bg-emerald-500/15 text-emerald-300'
                            : t.status === 'failed'
                            ? 'bg-rose-500/15 text-rose-300'
                            : 'bg-amber-500/15 text-amber-300'
                        }`}
                      >
                        {t.status}
                      </span>
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        )}
      </div>
    </div>
  );
};

export default SubscriptionPlansPanel;
