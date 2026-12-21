import { useCallback, useEffect, useRef, useState } from 'react';
import { getWorkflowStats } from '../../api';
import type { DurabilityClass, WorkflowStatsResponse } from '../../types';

export const MONITORING_POLL_INTERVAL_MS = 30_000;

export interface MonitoringFeedResult<T> {
  rows: T[];
  total: number;
  generatedAt: string | null;
  durability: DurabilityClass | null;
  workflowStats: WorkflowStatsResponse | null;
  loading: boolean;
  error: string | null;
  refresh: () => void;
}

export function startMonitoringPolling(
  onTick: (signal: AbortSignal) => Promise<void> | void,
  intervalMs: number = MONITORING_POLL_INTERVAL_MS
): () => void {
  let controller = new AbortController();

  const fire = () => {
    controller.abort();
    controller = new AbortController();
    void onTick(controller.signal);
  };

  fire();
  const timer = setInterval(fire, intervalMs);

  return () => {
    clearInterval(timer);
    controller.abort();
  };
}

/**
 * GAP-025 + Task 9.6: shared live-feed hook for the SuperAdmin monitoring pages.
 * Polls every 30s with AbortController cleanup, captures `generated_at` / `durability`,
 * and fetches aggregate `workflow-stats`.
 */
export function useMonitoringFeed<T>(
  fetcher: (params: Record<string, string>, options?: { signal?: AbortSignal }) => Promise<any>,
  itemsKey: 'tests' | 'submissions' | 'reports' | 'schedules',
  filters: Record<string, string>,
  options?: {
    pollIntervalMs?: number;
    statsFetcher?: (opts?: { signal?: AbortSignal }) => Promise<WorkflowStatsResponse>;
    initialData?: {
      rows?: T[];
      total?: number;
      generatedAt?: string | null;
      durability?: DurabilityClass | null;
      workflowStats?: WorkflowStatsResponse | null;
    } | null;
  }
): MonitoringFeedResult<T> {
  const initial = options?.initialData;
  const statsFetcher = options?.statsFetcher ?? getWorkflowStats;
  const pollIntervalMs = options?.pollIntervalMs ?? MONITORING_POLL_INTERVAL_MS;

  const [rows, setRows] = useState<T[]>(initial?.rows ?? []);
  const [total, setTotal] = useState<number>(initial?.total ?? 0);
  const [generatedAt, setGeneratedAt] = useState<string | null>(initial?.generatedAt ?? null);
  const [durability, setDurability] = useState<DurabilityClass | null>(
    initial?.durability ?? null
  );
  const [workflowStats, setWorkflowStats] = useState<WorkflowStatsResponse | null>(
    initial?.workflowStats ?? null
  );
  const [loading, setLoading] = useState<boolean>(!initial);
  const [error, setError] = useState<string | null>(null);

  const requestSeq = useRef(0);
  const manualControllerRef = useRef<AbortController | null>(null);
  const filterKey = JSON.stringify(filters);

  const load = useCallback(
    async (signal?: AbortSignal) => {
      const seq = ++requestSeq.current;
      setLoading(true);
      setError(null);
      try {
        const params: Record<string, string> = { limit: '50' };
        for (const [k, v] of Object.entries(filters)) {
          if (v && v !== 'all') params[k] = v;
        }
        const [res, statsRes] = await Promise.all([
          fetcher(params, { signal }),
          statsFetcher({ signal }).catch(() => null),
        ]);
        if (signal?.aborted || seq !== requestSeq.current) return;

        const list = Array.isArray(res?.[itemsKey])
          ? res[itemsKey]
          : Array.isArray(res?.items)
          ? res.items
          : [];
        setRows(list);
        setTotal(typeof res?.total === 'number' ? res.total : list.length);
        setGeneratedAt(typeof res?.generated_at === 'string' ? res.generated_at : null);
        setDurability(
          res?.durability === 'volatile' || res?.durability === 'durable'
            ? res.durability
            : null
        );
        if (statsRes) {
          setWorkflowStats(statsRes);
        }
      } catch (err: any) {
        if (signal?.aborted || err?.name === 'CanceledError' || seq !== requestSeq.current) {
          return;
        }
        setRows([]);
        setTotal(0);
        setError(err?.message || 'Failed to load monitoring data.');
      } finally {
        if (!signal?.aborted && seq === requestSeq.current) {
          setLoading(false);
        }
      }
    },
    // eslint-disable-next-line react-hooks/exhaustive-deps
    [fetcher, statsFetcher, itemsKey, filterKey]
  );

  useEffect(() => {
    if (initial) return undefined;
    const stop = startMonitoringPolling((signal) => load(signal), pollIntervalMs);
    return () => {
      stop();
      manualControllerRef.current?.abort();
    };
  }, [load, pollIntervalMs, initial]);

  const manualRefresh = useCallback(() => {
    manualControllerRef.current?.abort();
    const ctrl = new AbortController();
    manualControllerRef.current = ctrl;
    void load(ctrl.signal);
  }, [load]);

  return {
    rows,
    total,
    generatedAt,
    durability,
    workflowStats,
    loading,
    error,
    refresh: manualRefresh,
  };
}
