import React, { useEffect, useState, useCallback } from 'react';
import {
  Cpu,
  Save,
  Copy,
  Check,
  RefreshCw,
  X,
  AlertCircle,
  FileText,
  Activity,
} from 'lucide-react';
import { getSystemConfig, updateSystemConfig, toPanelError } from '../api';
import { logLocalAudit } from '../localAudit';
import type { SystemConfigResponse, SystemConfigUpdateRequest } from '../types';
import { GlassCard } from '../../components/glass/GlassCard';
import { StatusPill } from '../../components/glass/StatusPill';
import { SkeletonLoader } from '../../components/glass/SkeletonLoader';
import { ErrorState } from '../../components/glass/ErrorState';

export const SuperAdminAiSettings: React.FC = () => {
  const [data, setData] = useState<SystemConfigResponse | null>(null);
  const [loading, setLoading] = useState(true);
  const [saving, setSaving] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [statusBanner, setStatusBanner] = useState<{ message: string; isError?: boolean } | null>(null);
  const [copiedPrompt, setCopiedPrompt] = useState(false);

  // Editable Form State (only 5 PUT-eligible fields per text.md §2.9)
  const [formState, setFormState] = useState<SystemConfigUpdateRequest>({
    free_daily_chat_cap: 5,
    premium_daily_chat_cap: 50,
    mastery_threshold_pct: 70.0,
    rate_limit_per_minute: 200,
    maintenance_mode: false,
  });

  const fetchConfig = useCallback(async () => {
    setLoading(true);
    setError(null);
    try {
      const res = await getSystemConfig();
      setData(res);
      if (res.config) {
        setFormState({
          free_daily_chat_cap: res.config.free_daily_chat_cap ?? 5,
          premium_daily_chat_cap: res.config.premium_daily_chat_cap ?? 50,
          mastery_threshold_pct: res.config.mastery_threshold_pct ?? 70.0,
          rate_limit_per_minute: res.config.rate_limit_per_minute ?? 200,
          maintenance_mode: res.config.maintenance_mode ?? false,
        });
      }
    } catch (err: unknown) {
      const panelErr = toPanelError(err);
      setError(panelErr.detail || panelErr.message);
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => {
    fetchConfig();
  }, [fetchConfig]);

  const handleSaveConfig = async (e: React.FormEvent) => {
    e.preventDefault();
    setSaving(true);

    try {
      const res = await updateSystemConfig(formState);
      setStatusBanner({ message: res.message });
      logLocalAudit('update_system_config', 'system', res.message);
      await fetchConfig();
    } catch (err: unknown) {
      const panelErr = toPanelError(err);
      const detail = panelErr.detail || panelErr.message;
      setStatusBanner({ message: `Update failed: ${detail}`, isError: true });
      logLocalAudit('update_system_config', 'system', `FAILED: ${detail}`);
    } finally {
      setSaving(false);
    }
  };

  const handleCopySoulPrompt = async () => {
    if (!data?.soul_prompt) return;
    try {
      await navigator.clipboard.writeText(data.soul_prompt);
      setCopiedPrompt(true);
      setTimeout(() => setCopiedPrompt(false), 2000);
    } catch {
      // fallback
    }
  };

  if (loading && !data) {
    return (
      <div className="space-y-6">
        <SkeletonLoader height={120} className="w-full rounded-2xl" />
        <SkeletonLoader height={200} className="w-full rounded-2xl" />
        <SkeletonLoader height={240} className="w-full rounded-2xl" />
      </div>
    );
  }

  if (error && !data) {
    return (
      <ErrorState
        title="Failed to Load System Config"
        message={error}
        onRetry={fetchConfig}
        retryLabel="Retry System Config Fetch"
      />
    );
  }

  const config = data?.config;
  const auditLogs = (data?.audit_logs || []).slice(0, 100);

  return (
    <div className="space-y-8">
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

      {/* Top Header */}
      <div className="flex items-center justify-between pb-2 border-b border-slate-800">
        <div>
          <h2 className="text-xl font-bold text-white flex items-center gap-2">
            <Cpu className="w-5 h-5 text-amber-400" />
            AI Engine &amp; Platform System Configuration
          </h2>
          <p className="text-xs text-slate-400 mt-0.5">
            Configure Hermes AI agent chat quotas, mastery thresholds, and inspect prompt architecture
          </p>
        </div>
        <button
          type="button"
          onClick={fetchConfig}
          className="inline-flex items-center gap-2 px-3 py-1.5 rounded-xl border border-slate-700 bg-slate-900/60 hover:bg-slate-800 text-slate-300 text-xs font-semibold cursor-pointer"
        >
          <RefreshCw className="w-3.5 h-3.5" />
          <span>Refresh</span>
        </button>
      </div>

      {/* 1. Configuration Form (5 editable, 3 read-only) */}
      <GlassCard className="p-6 border-slate-800 bg-slate-900/60">
        <h3 className="text-sm font-bold text-white mb-4">Runtime Governance Parameters</h3>
        <form onSubmit={handleSaveConfig} className="space-y-6">
          <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 gap-5 text-xs">
            {/* Free Chat Cap */}
            <div>
              <label htmlFor="cfg-free-cap" className="text-slate-300 font-semibold uppercase block mb-1">
                Free Daily Chat Cap (Turns)
              </label>
              <input
                id="cfg-free-cap"
                type="number"
                min="0"
                required
                value={formState.free_daily_chat_cap ?? 5}
                onChange={(e) =>
                  setFormState({ ...formState, free_daily_chat_cap: parseInt(e.target.value) || 0 })
                }
                className="w-full px-3 py-2 rounded-xl bg-slate-950 border border-slate-700 text-white font-mono text-sm focus:border-amber-500 focus:outline-none"
              />
              <span className="text-[11px] text-slate-500 mt-1 block">Daily turns for free student tier</span>
            </div>

            {/* Premium Chat Cap */}
            <div>
              <label htmlFor="cfg-prem-cap" className="text-slate-300 font-semibold uppercase block mb-1">
                Premium Daily Chat Cap (Turns)
              </label>
              <input
                id="cfg-prem-cap"
                type="number"
                min="0"
                required
                value={formState.premium_daily_chat_cap ?? 50}
                onChange={(e) =>
                  setFormState({ ...formState, premium_daily_chat_cap: parseInt(e.target.value) || 0 })
                }
                className="w-full px-3 py-2 rounded-xl bg-slate-950 border border-slate-700 text-white font-mono text-sm focus:border-amber-500 focus:outline-none"
              />
              <span className="text-[11px] text-slate-500 mt-1 block">Daily turns for subscribed students</span>
            </div>

            {/* Mastery Threshold % */}
            <div>
              <label htmlFor="cfg-mastery-pct" className="text-slate-300 font-semibold uppercase block mb-1">
                Mastery Threshold Percentage (%)
              </label>
              <input
                id="cfg-mastery-pct"
                type="number"
                step="0.1"
                min="0"
                max="100"
                required
                value={formState.mastery_threshold_pct ?? 70.0}
                onChange={(e) =>
                  setFormState({ ...formState, mastery_threshold_pct: parseFloat(e.target.value) || 0 })
                }
                className="w-full px-3 py-2 rounded-xl bg-slate-950 border border-slate-700 text-white font-mono text-sm focus:border-amber-500 focus:outline-none"
              />
              <span className="text-[11px] text-slate-500 mt-1 block">Score % to transition state to MASTERED</span>
            </div>

            {/* Rate Limit per Minute */}
            <div>
              <label htmlFor="cfg-rate-limit" className="text-slate-300 font-semibold uppercase block mb-1">
                API Rate Limit (Req/Min)
              </label>
              <input
                id="cfg-rate-limit"
                type="number"
                min="1"
                required
                value={formState.rate_limit_per_minute ?? 200}
                onChange={(e) =>
                  setFormState({ ...formState, rate_limit_per_minute: parseInt(e.target.value) || 1 })
                }
                className="w-full px-3 py-2 rounded-xl bg-slate-950 border border-slate-700 text-white font-mono text-sm focus:border-amber-500 focus:outline-none"
              />
              <span className="text-[11px] text-slate-500 mt-1 block">Global gateway throttle limit</span>
            </div>

            {/* Maintenance Mode Toggle */}
            <div className="flex flex-col justify-center">
              <label htmlFor="cfg-maintenance" className="text-slate-300 font-semibold uppercase block mb-1.5">
                Maintenance Mode
              </label>
              <div className="flex items-center gap-3">
                <input
                  id="cfg-maintenance"
                  type="checkbox"
                  checked={formState.maintenance_mode ?? false}
                  onChange={(e) =>
                    setFormState({ ...formState, maintenance_mode: e.target.checked })
                  }
                  className="w-5 h-5 rounded border-slate-700 text-amber-500 focus:ring-amber-500 bg-slate-950 cursor-pointer"
                />
                <span className={`text-xs font-bold uppercase ${formState.maintenance_mode ? 'text-rose-400' : 'text-emerald-400'}`}>
                  {formState.maintenance_mode ? 'Active (Maintenance)' : 'Disabled (Operational)'}
                </span>
              </div>
            </div>
          </div>

          {/* 3 Read-only parameters */}
          <div className="pt-4 border-t border-slate-800">
            <h4 className="text-xs font-semibold uppercase tracking-wider text-slate-400 mb-3">
              Fixed Architectural Constants (Read-Only)
            </h4>
            <div className="grid grid-cols-1 sm:grid-cols-3 gap-4 text-xs">
              <div className="p-3 rounded-xl border border-slate-800 bg-slate-950/60">
                <span className="text-slate-500 block uppercase font-mono text-[10px]">Active Gemini Model</span>
                <span className="font-bold text-amber-300 font-mono text-sm mt-0.5 block">
                  {config?.gemini_model ?? 'gemini-2.5-flash-lite'}
                </span>
              </div>
              <div className="p-3 rounded-xl border border-slate-800 bg-slate-950/60">
                <span className="text-slate-500 block uppercase font-mono text-[10px]">Passes for Mastery</span>
                <span className="font-bold text-slate-200 font-mono text-sm mt-0.5 block">
                  {config?.passes_for_mastery ?? 2} consecutive passes
                </span>
              </div>
              <div className="p-3 rounded-xl border border-slate-800 bg-slate-950/60">
                <span className="text-slate-500 block uppercase font-mono text-[10px]">Failures for Concept Wall</span>
                <span className="font-bold text-rose-300 font-mono text-sm mt-0.5 block">
                  {config?.failures_for_concept_wall ?? 3} consecutive fails
                </span>
              </div>
            </div>
          </div>

          <div className="flex justify-end pt-2">
            <button
              type="submit"
              disabled={saving}
              className="inline-flex items-center gap-2 px-5 py-2.5 rounded-xl bg-amber-500 hover:bg-amber-400 text-slate-950 font-bold text-xs shadow-md transition-all cursor-pointer disabled:opacity-50"
            >
              <Save className="w-4 h-4" />
              <span>{saving ? 'Saving System Config...' : 'Save Configuration'}</span>
            </button>
          </div>
        </form>
      </GlassCard>

      {/* 2. Hermes Socratic Soul Prompt (Read-only + Copy) */}
      <GlassCard className="p-6 border-slate-800 bg-slate-900/60">
        <div className="flex items-center justify-between mb-4">
          <div className="flex items-center gap-2">
            <FileText className="w-4 h-4 text-sky-400" />
            <h3 className="text-sm font-bold text-white">Hermes AI Mentor — Cognitive Socratic Prompt Architecture</h3>
          </div>
          <button
            type="button"
            onClick={handleCopySoulPrompt}
            className="inline-flex items-center gap-1.5 px-3 py-1.5 rounded-lg border border-slate-700 bg-slate-800/80 hover:bg-slate-700 text-slate-200 text-xs font-semibold cursor-pointer"
          >
            {copiedPrompt ? (
              <>
                <Check className="w-3.5 h-3.5 text-emerald-400" />
                <span className="text-emerald-400">Copied!</span>
              </>
            ) : (
              <>
                <Copy className="w-3.5 h-3.5" />
                <span>Copy Prompt</span>
              </>
            )}
          </button>
        </div>

        <pre className="p-4 rounded-xl border border-slate-800 bg-slate-950 text-slate-300 font-mono text-xs whitespace-pre-wrap leading-relaxed max-h-96 overflow-y-auto">
          {data?.soul_prompt || 'No soul prompt returned by server.'}
        </pre>
      </GlassCard>

      {/* 3. Server-side Audit Trail Table */}
      <GlassCard className="p-6 border-slate-800 bg-slate-900/60">
        <div className="flex items-center gap-2 mb-4">
          <Activity className="w-4 h-4 text-emerald-400" />
          <h3 className="text-sm font-bold text-white">Server Audit Trail ({auditLogs.length} Entries)</h3>
        </div>

        <div className="overflow-x-auto rounded-xl border border-slate-800">
          <table className="w-full text-left text-xs text-slate-300">
            <thead className="bg-slate-950/80 text-slate-400 uppercase tracking-wider">
              <tr>
                <th scope="col" className="px-4 py-3">Timestamp</th>
                <th scope="col" className="px-4 py-3">Actor</th>
                <th scope="col" className="px-4 py-3">Action</th>
                <th scope="col" className="px-4 py-3">Detail</th>
              </tr>
            </thead>
            <tbody className="divide-y divide-slate-800">
              {auditLogs.length === 0 ? (
                <tr>
                  <td colSpan={4} className="px-4 py-6 text-center text-slate-500 italic">
                    No server audit entries recorded
                  </td>
                </tr>
              ) : (
                auditLogs.map((log, idx) => (
                  <tr key={idx} className="hover:bg-slate-900/40">
                    <td className="px-4 py-2.5 font-mono text-slate-400 whitespace-nowrap">
                      {new Date(log.timestamp).toLocaleString()}
                    </td>
                    <td className="px-4 py-2.5 font-medium text-slate-200">{log.actor}</td>
                    <td className="px-4 py-2.5 whitespace-nowrap">
                      <StatusPill status="INFO" label={log.action} />
                    </td>
                    <td className="px-4 py-2.5 text-slate-300">{log.detail}</td>
                  </tr>
                ))
              )}
            </tbody>
          </table>
        </div>
      </GlassCard>
    </div>
  );
};

export default SuperAdminAiSettings;
