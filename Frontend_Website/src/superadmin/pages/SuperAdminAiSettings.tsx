import React, { useCallback, useEffect, useState } from 'react';
import {
  Activity,
  Check,
  Copy,
  Cpu,
  Eye,
  FileText,
  Power,
  RefreshCw,
  Save,
  ShieldAlert,
} from 'lucide-react';
import { getSystemConfig, toPanelError, updateSystemConfig } from '../api';
import {
  formatAbsoluteIso,
  formatApiErrorBanner,
  formatRelativeTime,
} from '../format';
import { logLocalAudit } from '../localAudit';
import type {
  AuditLogEntry,
  PanelError,
  SoulPromptMeta,
  SystemConfigResponse,
  SystemConfigUpdateRequest,
} from '../types';
import { ConfirmDialog } from '../../components/glass/ConfirmDialog';
import { GlassCard } from '../../components/glass/GlassCard';
import { StatusPill } from '../../components/glass/StatusPill';
import { SkeletonLoader } from '../../components/glass/SkeletonLoader';
import { ErrorState } from '../../components/glass/ErrorState';

export const AI_CONFIG_BOUNDS = {
  hermes_free_daily_turns: { min: 1, max: 500 },
  hermes_premium_daily_turns: { min: 1, max: 5000 },
  mastery_threshold_pct: { min: 50, max: 100 },
  rate_limit_per_minute: { min: 30, max: 5000 },
  concept_wall_max_locked: { min: 0, max: 20 },
} as const;

export interface AiConfigFormState {
  hermes_free_daily_turns: number;
  hermes_premium_daily_turns: number;
  mastery_threshold_pct: number;
  rate_limit_per_minute: number;
  concept_wall_max_locked: number;
}

export function validateSystemConfigDraft(draft: AiConfigFormState): string[] {
  const errs: string[] = [];
  const checkInt = (val: number, name: string, bounds: { min: number; max: number }) => {
    if (!Number.isInteger(val) || val < bounds.min || val > bounds.max) {
      errs.push(`${name} must be an integer between ${bounds.min} and ${bounds.max}.`);
    }
  };

  checkInt(
    draft.hermes_free_daily_turns,
    'Free Daily Turns',
    AI_CONFIG_BOUNDS.hermes_free_daily_turns
  );
  checkInt(
    draft.hermes_premium_daily_turns,
    'Premium Daily Turns',
    AI_CONFIG_BOUNDS.hermes_premium_daily_turns
  );
  if (
    !Number.isFinite(draft.mastery_threshold_pct) ||
    draft.mastery_threshold_pct < AI_CONFIG_BOUNDS.mastery_threshold_pct.min ||
    draft.mastery_threshold_pct > AI_CONFIG_BOUNDS.mastery_threshold_pct.max
  ) {
    errs.push(
      `Mastery Threshold must be between ${AI_CONFIG_BOUNDS.mastery_threshold_pct.min}% and ${AI_CONFIG_BOUNDS.mastery_threshold_pct.max}%.`
    );
  }
  checkInt(
    draft.rate_limit_per_minute,
    'API Rate Limit',
    AI_CONFIG_BOUNDS.rate_limit_per_minute
  );
  checkInt(
    draft.concept_wall_max_locked,
    'Concept Wall Max Locked',
    AI_CONFIG_BOUNDS.concept_wall_max_locked
  );

  return errs;
}

export function normalizeAuditLogs(
  raw: SystemConfigResponse['audit_logs'] | undefined
): { items: AuditLogEntry[]; total: number; limit: number; offset: number } {
  if (Array.isArray(raw)) {
    return { items: raw, total: raw.length, limit: 100, offset: 0 };
  }
  if (raw && Array.isArray(raw.items)) {
    return {
      items: raw.items,
      total: raw.total ?? raw.items.length,
      limit: raw.limit ?? 100,
      offset: raw.offset ?? 0,
    };
  }
  return { items: [], total: 0, limit: 100, offset: 0 };
}

export function normalizeSoulMeta(
  raw: SoulPromptMeta | string | undefined
): { meta: SoulPromptMeta | null; text: string } {
  if (typeof raw === 'string') {
    return { meta: null, text: raw };
  }
  if (raw && typeof raw === 'object') {
    return { meta: raw, text: raw.text || '' };
  }
  return { meta: null, text: '' };
}

export interface SuperAdminAiSettingsProps {
  initialData?: SystemConfigResponse | null;
  initialError?: PanelError | null;
  configFetcher?: (params?: { reveal?: 'full'; audit_offset?: number }) => Promise<SystemConfigResponse>;
  configUpdater?: (
    req: SystemConfigUpdateRequest
  ) => Promise<SystemConfigResponse & { status: boolean; message: string }>;
}

export const SuperAdminAiSettings: React.FC<SuperAdminAiSettingsProps> = ({
  initialData = null,
  initialError = null,
  configFetcher = getSystemConfig,
  configUpdater = updateSystemConfig,
}) => {
  const [data, setData] = useState<SystemConfigResponse | null>(initialData);
  const [loading, setLoading] = useState<boolean>(!initialData && !initialError);
  const [saving, setSaving] = useState(false);
  const [error, setError] = useState<PanelError | null>(initialError);

  const [auditOffset, setAuditOffset] = useState(0);
  const [promptRevealed, setPromptRevealed] = useState(false);
  const [revealingPrompt, setRevealingPrompt] = useState(false);
  const [copiedPrompt, setCopiedPrompt] = useState(false);

  const [maintenanceConfirmOpen, setMaintenanceConfirmOpen] = useState(false);
  const [togglingMaintenance, setTogglingMaintenance] = useState(false);

  const [toast, setToast] = useState<string | null>(null);
  const [saveError, setSaveError] = useState<string | null>(null);

  const [formState, setFormState] = useState<AiConfigFormState>(() => ({
    hermes_free_daily_turns:
      initialData?.config?.hermes_free_daily_turns ??
      initialData?.config?.free_daily_chat_cap ??
      5,
    hermes_premium_daily_turns:
      initialData?.config?.hermes_premium_daily_turns ??
      initialData?.config?.premium_daily_chat_cap ??
      50,
    mastery_threshold_pct: initialData?.config?.mastery_threshold_pct ?? 80,
    rate_limit_per_minute: initialData?.config?.rate_limit_per_minute ?? 200,
    concept_wall_max_locked: initialData?.config?.concept_wall_max_locked ?? 3,
  }));

  const syncFormFromResponse = (res: SystemConfigResponse) => {
    if (!res.config) return;
    setFormState({
      hermes_free_daily_turns:
        res.config.hermes_free_daily_turns ?? res.config.free_daily_chat_cap ?? 5,
      hermes_premium_daily_turns:
        res.config.hermes_premium_daily_turns ?? res.config.premium_daily_chat_cap ?? 50,
      mastery_threshold_pct: res.config.mastery_threshold_pct ?? 80,
      rate_limit_per_minute: res.config.rate_limit_per_minute ?? 200,
      concept_wall_max_locked: res.config.concept_wall_max_locked ?? 3,
    });
  };

  const fetchConfig = useCallback(
    async (opts?: { reveal?: 'full'; nextAuditOffset?: number }) => {
      const targetOffset = opts?.nextAuditOffset ?? auditOffset;
      setLoading(true);
      setError(null);
      try {
        const res = await configFetcher({
          reveal: opts?.reveal,
          audit_offset: targetOffset,
        });
        setData(res);
        syncFormFromResponse(res);
        if (opts?.reveal === 'full') {
          setPromptRevealed(true);
        }
      } catch (err: unknown) {
        setError(toPanelError(err));
      } finally {
        setLoading(false);
      }
    },
    [configFetcher, auditOffset]
  );

  useEffect(() => {
    if (initialData || initialError) return;
    void fetchConfig();
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [auditOffset]);

  const validationErrors = validateSystemConfigDraft(formState);

  const handleSaveConfig = async (e: React.FormEvent) => {
    e.preventDefault();
    if (validationErrors.length > 0) return;

    setSaving(true);
    setSaveError(null);
    setToast(null);
    try {
      const res = await configUpdater({
        hermes_free_daily_turns: formState.hermes_free_daily_turns,
        free_daily_chat_cap: formState.hermes_free_daily_turns,
        hermes_premium_daily_turns: formState.hermes_premium_daily_turns,
        premium_daily_chat_cap: formState.hermes_premium_daily_turns,
        mastery_threshold_pct: formState.mastery_threshold_pct,
        rate_limit_per_minute: formState.rate_limit_per_minute,
        concept_wall_max_locked: formState.concept_wall_max_locked,
        expected_updated_at: data?.config?.updated_at,
      });
      setData(res);
      syncFormFromResponse(res);
      setToast(res.message || 'System configuration updated.');
      logLocalAudit('update_system_config', 'system', res.message || 'Updated config');
    } catch (err: unknown) {
      const panelErr = toPanelError(err);
      setSaveError(formatApiErrorBanner(panelErr));
    } finally {
      setSaving(false);
    }
  };

  const handleConfirmMaintenanceToggle = async () => {
    const currentMode = Boolean(data?.config?.maintenance_mode);
    const nextMode = !currentMode;
    setTogglingMaintenance(true);
    setSaveError(null);
    setToast(null);
    try {
      const res = await configUpdater({
        maintenance_mode: nextMode,
        expected_updated_at: data?.config?.updated_at,
      });
      setData(res);
      syncFormFromResponse(res);
      setMaintenanceConfirmOpen(false);
      setToast(
        nextMode
          ? 'Maintenance mode ENABLED. Non-admin traffic is now gated (HTTP 503).'
          : 'Maintenance mode DISABLED. Student & Parent portals restored.'
      );
      logLocalAudit('maintenance_mode', 'system', `maintenance_mode=${nextMode}`);
    } catch (err: unknown) {
      setSaveError(formatApiErrorBanner(toPanelError(err)));
      setMaintenanceConfirmOpen(false);
    } finally {
      setTogglingMaintenance(false);
    }
  };

  const handleRevealSoulPrompt = async () => {
    setRevealingPrompt(true);
    setSaveError(null);
    await fetchConfig({ reveal: 'full' });
    setRevealingPrompt(false);
  };

  const { meta: soulMeta, text: soulText } = normalizeSoulMeta(data?.soul_prompt);
  const auditPage = normalizeAuditLogs(data?.audit_logs);
  const runtime = data?.runtime;
  const config = data?.config;

  const handleCopyPrompt = async () => {
    if (!soulText) return;
    try {
      await navigator.clipboard.writeText(soulText);
      setCopiedPrompt(true);
      setTimeout(() => setCopiedPrompt(false), 2000);
    } catch {}
  };

  if (loading && !data) {
    return (
      <div className="space-y-4" data-testid="ai-settings-skeletons">
        <SkeletonLoader height={90} className="w-full rounded-2xl" />
        <SkeletonLoader height={220} className="w-full rounded-2xl" />
        <SkeletonLoader height={200} className="w-full rounded-2xl" />
      </div>
    );
  }

  if (error && !data) {
    return (
      <GlassCard className="p-6 soft-3d-card">
        <ErrorState
          title="Failed to Load System Config"
          message={formatApiErrorBanner(error)}
          onRetry={() => void fetchConfig()}
          retryLabel="Retry System Config Fetch"
        />
      </GlassCard>
    );
  }

  const maintenanceOn = Boolean(runtime?.maintenance_mode ?? config?.maintenance_mode);

  return (
    <div className="space-y-6" data-testid="superadmin-ai-settings">
      {/* Header */}
      <div className="flex flex-wrap items-center justify-between gap-4">
        <div>
          <h2 className="text-xl font-extrabold text-[var(--color-text-primary)] flex items-center gap-2">
            <Cpu className="w-5 h-5 text-[#7C3AED]" aria-hidden="true" />
            <span>AI Guardrails &amp; System Configuration</span>
          </h2>
          <p className="text-xs text-[var(--color-text-secondary)] mt-0.5">
            Runtime quotas, optimistic concurrency locks, SOUL prompt inspection, and server audit trail
          </p>
        </div>

        <button
          type="button"
          onClick={() => void fetchConfig()}
          disabled={loading}
          className="min-h-[40px] inline-flex items-center gap-1.5 px-3.5 py-2 rounded-xl border border-[var(--color-glass-border)] bg-white/80 hover:bg-white text-xs font-bold text-[var(--color-text-primary)] cursor-pointer"
        >
          <RefreshCw className={`w-3.5 h-3.5 ${loading ? 'animate-spin' : ''}`} />
          <span>Refresh</span>
        </button>
      </div>

      {/* Runtime Enforcement Status Chips */}
      <GlassCard className="p-4 soft-3d-card flex flex-wrap items-center justify-between gap-3">
        <div className="flex flex-wrap items-center gap-2.5 text-xs">
          <StatusPill
            status="INFO"
            label={`Hermes Turns Today: ${(runtime?.hermes_turns_consumed_today ?? 0).toLocaleString('en-IN')}`}
          />
          <StatusPill
            status="SCHEDULED"
            label={`Rate Limiter: ${runtime?.rate_limiter_current_limit ?? formState.rate_limit_per_minute} req/min`}
          />
          <StatusPill
            status={maintenanceOn ? 'FAILED' : 'COMPLETED'}
            label={maintenanceOn ? 'Maintenance: ACTIVE' : 'Maintenance: Operational'}
          />
        </div>

        <button
          type="button"
          onClick={() => setMaintenanceConfirmOpen(true)}
          className={`min-h-[38px] inline-flex items-center gap-1.5 px-3.5 py-1.5 rounded-xl border text-xs font-bold cursor-pointer ${
            maintenanceOn
              ? 'border-emerald-500/35 bg-emerald-500/12 text-emerald-900 hover:bg-emerald-500/20'
              : 'border-rose-500/35 bg-rose-500/10 text-rose-900 hover:bg-rose-500/18'
          }`}
        >
          <Power className="w-3.5 h-3.5" aria-hidden="true" />
          <span>{maintenanceOn ? 'Disable Maintenance Mode' : 'Enable Maintenance Mode'}</span>
        </button>
      </GlassCard>

      {toast && (
        <div
          role="status"
          aria-live="polite"
          className="p-3.5 rounded-2xl border border-emerald-500/35 bg-emerald-500/10 flex items-center justify-between gap-2"
        >
          <div className="flex items-center gap-2">
            <StatusPill status="COMPLETED" label="Applied" />
            <span className="text-xs font-semibold text-emerald-950">{toast}</span>
          </div>
          <button type="button" onClick={() => setToast(null)} className="text-xs font-bold cursor-pointer">
            ✕
          </button>
        </div>
      )}

      {saveError && (
        <div
          role="alert"
          className="p-3.5 rounded-2xl border border-rose-500/35 bg-rose-500/10 text-rose-900 text-xs flex flex-wrap items-center justify-between gap-2"
        >
          <span>{saveError}</span>
          <button
            type="button"
            onClick={() => void fetchConfig()}
            className="px-3 py-1 rounded-lg border border-rose-500/40 bg-white font-bold text-rose-800 cursor-pointer"
          >
            Reload Latest Config
          </button>
        </div>
      )}

      {/* Config Form */}
      <GlassCard className="p-5 sm:p-6 soft-3d-card space-y-5">
        <div className="flex flex-wrap items-center justify-between gap-2">
          <h3 className="text-sm font-extrabold text-[var(--color-text-primary)]">
            Runtime Guardrails Configuration
          </h3>
          {config?.updated_at && (
            <span
              className="text-[11px] font-mono text-[var(--color-text-secondary)]"
              title={formatAbsoluteIso(config.updated_at)}
            >
              {`Lock token: ${formatRelativeTime(config.updated_at)}`}
            </span>
          )}
        </div>

        {validationErrors.length > 0 && (
          <div role="alert" className="p-3 rounded-xl border border-rose-500/35 bg-rose-500/10 text-rose-900 text-xs space-y-1">
            {validationErrors.map((msg, i) => (
              <p key={i}>{msg}</p>
            ))}
          </div>
        )}

        <form onSubmit={(e) => void handleSaveConfig(e)} className="space-y-5 text-xs">
          <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 gap-4">
            <label className="block font-bold text-[var(--color-text-primary)]">
              {`Free Daily Chat Turns (${AI_CONFIG_BOUNDS.hermes_free_daily_turns.min}–${AI_CONFIG_BOUNDS.hermes_free_daily_turns.max})`}
              <input
                type="number"
                min={AI_CONFIG_BOUNDS.hermes_free_daily_turns.min}
                max={AI_CONFIG_BOUNDS.hermes_free_daily_turns.max}
                value={formState.hermes_free_daily_turns}
                onChange={(e) =>
                  setFormState({
                    ...formState,
                    hermes_free_daily_turns: Number.parseInt(e.target.value, 10) || 0,
                  })
                }
                className="mt-1 w-full min-h-[40px] px-3 py-1.5 rounded-xl border border-[var(--color-glass-border)] bg-white/85 font-mono"
              />
            </label>

            <label className="block font-bold text-[var(--color-text-primary)]">
              {`Premium Daily Chat Turns (${AI_CONFIG_BOUNDS.hermes_premium_daily_turns.min}–${AI_CONFIG_BOUNDS.hermes_premium_daily_turns.max})`}
              <input
                type="number"
                min={AI_CONFIG_BOUNDS.hermes_premium_daily_turns.min}
                max={AI_CONFIG_BOUNDS.hermes_premium_daily_turns.max}
                value={formState.hermes_premium_daily_turns}
                onChange={(e) =>
                  setFormState({
                    ...formState,
                    hermes_premium_daily_turns: Number.parseInt(e.target.value, 10) || 0,
                  })
                }
                className="mt-1 w-full min-h-[40px] px-3 py-1.5 rounded-xl border border-[var(--color-glass-border)] bg-white/85 font-mono"
              />
            </label>

            <label className="block font-bold text-[var(--color-text-primary)]">
              {`Mastery Threshold % (${AI_CONFIG_BOUNDS.mastery_threshold_pct.min}–${AI_CONFIG_BOUNDS.mastery_threshold_pct.max})`}
              <input
                type="number"
                step="0.5"
                min={AI_CONFIG_BOUNDS.mastery_threshold_pct.min}
                max={AI_CONFIG_BOUNDS.mastery_threshold_pct.max}
                value={formState.mastery_threshold_pct}
                onChange={(e) =>
                  setFormState({
                    ...formState,
                    mastery_threshold_pct: Number.parseFloat(e.target.value) || 0,
                  })
                }
                className="mt-1 w-full min-h-[40px] px-3 py-1.5 rounded-xl border border-[var(--color-glass-border)] bg-white/85 font-mono"
              />
            </label>

            <label className="block font-bold text-[var(--color-text-primary)]">
              {`Rate Limit Req/Min (${AI_CONFIG_BOUNDS.rate_limit_per_minute.min}–${AI_CONFIG_BOUNDS.rate_limit_per_minute.max})`}
              <input
                type="number"
                min={AI_CONFIG_BOUNDS.rate_limit_per_minute.min}
                max={AI_CONFIG_BOUNDS.rate_limit_per_minute.max}
                value={formState.rate_limit_per_minute}
                onChange={(e) =>
                  setFormState({
                    ...formState,
                    rate_limit_per_minute: Number.parseInt(e.target.value, 10) || 0,
                  })
                }
                className="mt-1 w-full min-h-[40px] px-3 py-1.5 rounded-xl border border-[var(--color-glass-border)] bg-white/85 font-mono"
              />
            </label>

            <label className="block font-bold text-[var(--color-text-primary)]">
              {`Max Concept Wall Locks (${AI_CONFIG_BOUNDS.concept_wall_max_locked.min}–${AI_CONFIG_BOUNDS.concept_wall_max_locked.max})`}
              <input
                type="number"
                min={AI_CONFIG_BOUNDS.concept_wall_max_locked.min}
                max={AI_CONFIG_BOUNDS.concept_wall_max_locked.max}
                value={formState.concept_wall_max_locked}
                onChange={(e) =>
                  setFormState({
                    ...formState,
                    concept_wall_max_locked: Number.parseInt(e.target.value, 10) || 0,
                  })
                }
                className="mt-1 w-full min-h-[40px] px-3 py-1.5 rounded-xl border border-[var(--color-glass-border)] bg-white/85 font-mono"
              />
            </label>
          </div>

          <div className="grid grid-cols-1 sm:grid-cols-3 gap-3 pt-2 border-t border-[var(--color-glass-border)]">
            <div className="p-3 rounded-xl border border-[var(--color-glass-border)] bg-white/65">
              <span className="text-[10px] font-bold uppercase text-[var(--color-text-secondary)] block">
                Active Gemini Model
              </span>
              <span className="font-mono font-bold text-[#6D28D9] mt-0.5 block">
                {config?.gemini_model ?? 'gemini-2.5-flash-lite'}
              </span>
            </div>
            <div className="p-3 rounded-xl border border-[var(--color-glass-border)] bg-white/65">
              <span className="text-[10px] font-bold uppercase text-[var(--color-text-secondary)] block">
                Passes for Mastery
              </span>
              <span className="font-mono font-bold text-[var(--color-text-primary)] mt-0.5 block">
                {`${config?.passes_for_mastery ?? 2} consecutive passes`}
              </span>
            </div>
            <div className="p-3 rounded-xl border border-[var(--color-glass-border)] bg-white/65">
              <span className="text-[10px] font-bold uppercase text-[var(--color-text-secondary)] block">
                Failures for Concept Wall
              </span>
              <span className="font-mono font-bold text-rose-700 mt-0.5 block">
                {`${config?.failures_for_concept_wall ?? 3} consecutive fails`}
              </span>
            </div>
          </div>

          <div className="flex justify-end">
            <button
              type="submit"
              disabled={saving || validationErrors.length > 0}
              className="btn-glow min-h-[42px] inline-flex items-center gap-2 px-5 py-2 rounded-xl text-xs font-bold text-white cursor-pointer disabled:opacity-50"
            >
              <Save className="w-4 h-4" aria-hidden="true" />
              <span>{saving ? 'Saving Configuration…' : 'Save Configuration'}</span>
            </button>
          </div>
        </form>
      </GlassCard>

      {/* Hermes SOUL Prompt Card (Hash + Length, Audit-Logged Reveal) */}
      <GlassCard className="p-5 sm:p-6 soft-3d-card space-y-4">
        <div className="flex flex-wrap items-center justify-between gap-3">
          <div>
            <h3 className="text-sm font-extrabold text-[var(--color-text-primary)] flex items-center gap-2">
              <FileText className="w-4 h-4 text-[#7C3AED]" aria-hidden="true" />
              <span>Hermes SOUL Prompt Governance</span>
            </h3>
            {soulMeta && (
              <p className="text-[11px] font-mono text-[var(--color-text-secondary)] mt-1">
                {`Length: ${soulMeta.length_chars} chars · SHA-256: ${soulMeta.hash_sha256}`}
              </p>
            )}
          </div>

          <div className="flex items-center gap-2">
            {!soulText && (
              <button
                type="button"
                disabled={revealingPrompt}
                onClick={() => void handleRevealSoulPrompt()}
                className="min-h-[38px] inline-flex items-center gap-1.5 px-3.5 py-1.5 rounded-xl border border-[#8B5CF6]/35 bg-[#8B5CF6]/10 hover:bg-[#8B5CF6]/18 text-[#5B21B6] text-xs font-bold cursor-pointer disabled:opacity-50"
              >
                <Eye className="w-3.5 h-3.5" aria-hidden="true" />
                <span>{revealingPrompt ? 'Revealing…' : 'Reveal full prompt'}</span>
              </button>
            )}

            {soulText && (
              <button
                type="button"
                onClick={() => void handleCopyPrompt()}
                className="min-h-[38px] inline-flex items-center gap-1.5 px-3.5 py-1.5 rounded-xl border border-[var(--color-glass-border)] bg-white/80 hover:bg-white text-xs font-bold text-[var(--color-text-primary)] cursor-pointer"
              >
                {copiedPrompt ? (
                  <>
                    <Check className="w-3.5 h-3.5 text-emerald-700" aria-hidden="true" />
                    <span>Copied</span>
                  </>
                ) : (
                  <>
                    <Copy className="w-3.5 h-3.5" aria-hidden="true" />
                    <span>Copy Prompt</span>
                  </>
                )}
              </button>
            )}
          </div>
        </div>

        {(promptRevealed || Boolean(soulText)) && (
          <div className="p-2.5 rounded-xl border border-amber-500/35 bg-amber-500/10 text-amber-950 text-xs flex items-center gap-2">
            <ShieldAlert className="w-4 h-4 shrink-0 text-amber-700" aria-hidden="true" />
            <span>Audit Notice: Revealing the full Hermes SOUL prompt is logged to the immutable audit trail.</span>
          </div>
        )}

        <pre className="p-4 rounded-xl border border-[var(--color-glass-border)] bg-white/75 text-[var(--color-text-primary)] font-mono text-xs whitespace-pre-wrap leading-relaxed max-h-80 overflow-y-auto">
          {soulText ||
            (soulMeta
              ? `SOUL prompt redacted by default (${soulMeta.length_chars} chars, hash: ${soulMeta.hash_sha256}). Click "Reveal full prompt" to inspect full text.`
              : 'No SOUL prompt metadata returned.')}
        </pre>
      </GlassCard>

      {/* Paginated Server Audit Trail Table */}
      <GlassCard className="p-5 sm:p-6 soft-3d-card space-y-4">
        <div className="flex flex-wrap items-center justify-between gap-2">
          <h3 className="text-sm font-extrabold text-[var(--color-text-primary)] flex items-center gap-2">
            <Activity className="w-4 h-4 text-emerald-700" aria-hidden="true" />
            <span>{`Server Audit Trail (${auditPage.total} total)`}</span>
          </h3>

          <div className="flex items-center gap-2 text-xs">
            <button
              type="button"
              disabled={auditOffset <= 0 || loading}
              onClick={() => setAuditOffset(Math.max(0, auditOffset - auditPage.limit))}
              className="min-h-[34px] px-3 py-1 rounded-xl border border-[var(--color-glass-border)] bg-white/80 font-bold disabled:opacity-40 cursor-pointer"
            >
              Previous
            </button>
            <span className="font-mono text-[11px] text-[var(--color-text-secondary)]">
              {`offset ${auditOffset}`}
            </span>
            <button
              type="button"
              disabled={auditOffset + auditPage.items.length >= auditPage.total || loading}
              onClick={() => setAuditOffset(auditOffset + auditPage.limit)}
              className="min-h-[34px] px-3 py-1 rounded-xl border border-[var(--color-glass-border)] bg-white/80 font-bold disabled:opacity-40 cursor-pointer"
            >
              Next
            </button>
          </div>
        </div>

        <div className="overflow-x-auto rounded-xl border border-[var(--color-glass-border)] bg-white/65">
          <table className="w-full text-left text-xs text-[var(--color-text-primary)]">
            <thead className="bg-[#8B5CF6]/8 text-[var(--color-text-secondary)] uppercase tracking-wider">
              <tr>
                <th scope="col" className="px-4 py-3 font-bold">When</th>
                <th scope="col" className="px-4 py-3 font-bold">Actor</th>
                <th scope="col" className="px-4 py-3 font-bold">Action</th>
                <th scope="col" className="px-4 py-3 font-bold">Detail</th>
              </tr>
            </thead>
            <tbody className="divide-y divide-[var(--color-glass-border)]">
              {auditPage.items.length === 0 ? (
                <tr>
                  <td colSpan={4} className="px-4 py-6 text-center text-[var(--color-text-secondary)] italic">
                    No server audit entries recorded
                  </td>
                </tr>
              ) : (
                auditPage.items.map((log, idx) => (
                  <tr key={log.event_id || log.id || idx} className="hover:bg-[#8B5CF6]/5">
                    <td
                      className="px-4 py-2.5 font-mono text-[var(--color-text-secondary)] whitespace-nowrap"
                      title={formatAbsoluteIso(log.timestamp)}
                    >
                      {formatRelativeTime(log.timestamp)}
                    </td>
                    <td className="px-4 py-2.5 font-semibold">{log.actor}</td>
                    <td className="px-4 py-2.5 whitespace-nowrap">
                      <StatusPill status="INFO" label={log.action} />
                    </td>
                    <td className="px-4 py-2.5 text-[var(--color-text-secondary)]">{log.detail}</td>
                  </tr>
                ))
              )}
            </tbody>
          </table>
        </div>
      </GlassCard>

      {/* Dedicated Maintenance Toggle ConfirmDialog */}
      <ConfirmDialog
        isOpen={maintenanceConfirmOpen}
        title={maintenanceOn ? 'Disable Maintenance Mode?' : 'Enable Maintenance Mode?'}
        description={
          maintenanceOn
            ? 'Restores normal traffic across Student and Parent portals immediately.'
            : 'All non-SuperAdmin student and parent requests will receive HTTP 503 Maintenance Mode until disabled.'
        }
        confirmLabel={maintenanceOn ? 'Restore Operations' : 'Activate Maintenance Mode'}
        isDestructive={!maintenanceOn}
        isLoading={togglingMaintenance}
        onCancel={() => setMaintenanceConfirmOpen(false)}
        onConfirm={() => void handleConfirmMaintenanceToggle()}
      />
    </div>
  );
};

export default SuperAdminAiSettings;
