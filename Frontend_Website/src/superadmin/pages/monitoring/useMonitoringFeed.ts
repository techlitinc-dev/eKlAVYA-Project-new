import { useCallback, useEffect, useRef, useState } from 'react';

export interface MonitoringFeedResult<T> {
  rows: T[];
  total: number;
  loading: boolean;
  error: string | null;
  refresh: () => void;
}

/**
 * GAP-025: shared live-feed hook for the SuperAdmin monitoring pages.
 *
 * Fetches on mount and whenever the filter map changes; exposes refresh,
 * loading, and honest error/empty states. The fetcher must return the
 * paginated backend payload; `itemsKey` selects the record list.
 */
export function useMonitoringFeed<T>(
  fetcher: (params: Record<string, string>) => Promise<any>,
  itemsKey: 'tests' | 'submissions' | 'reports' | 'schedules',
  filters: Record<string, string>
): MonitoringFeedResult<T> {
  const [rows, setRows] = useState<T[]>([]);
  const [total, setTotal] = useState(0);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const requestSeq = useRef(0);

  const load = useCallback(async () => {
    const seq = ++requestSeq.current;
    setLoading(true);
    setError(null);
    try {
      const params: Record<string, string> = { limit: '50' };
      for (const [k, v] of Object.entries(filters)) {
        if (v && v !== 'all') params[k] = v;
      }
      const res = await fetcher(params);
      if (seq !== requestSeq.current) return; // stale response
      setRows(Array.isArray(res?.[itemsKey]) ? res[itemsKey] : []);
      setTotal(typeof res?.total === 'number' ? res.total : 0);
    } catch (err: any) {
      if (seq !== requestSeq.current) return;
      setRows([]);
      setTotal(0);
      setError(err?.message || 'Failed to load monitoring data.');
    } finally {
      if (seq === requestSeq.current) setLoading(false);
    }
  }, [fetcher, itemsKey, JSON.stringify(filters)]);

  useEffect(() => {
    load();
  }, [load]);

  return { rows, total, loading, error, refresh: load };
}
