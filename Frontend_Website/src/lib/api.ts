import axios, { AxiosError, AxiosRequestConfig } from 'axios';

export const API_BASE_URL =
  (import.meta as any).env?.VITE_API_BASE_URL ||
  (typeof window !== 'undefined' ? '' : 'http://localhost:8000');

const AUTH_NO_REFRESH_PATHS = [
  '/api/superadmin/login',
  '/api/auth/login',
  '/api/auth/register',
  '/token/refresh',
];

function isAuthNoRefreshEndpoint(url?: string): boolean {
  const path = String(url || '');
  return AUTH_NO_REFRESH_PATHS.some((p) => path.includes(p));
}

export const api = axios.create({
  baseURL: API_BASE_URL,
  headers: {
    'Content-Type': 'application/json',
  },
});

api.interceptors.request.use((config) => {
  if (isAuthNoRefreshEndpoint(config.url)) {
    return config;
  }
  const token = getActiveToken();
  // Respect an explicitly-provided Authorization header (e.g. login flows
  // that authenticate a follow-up request with the just-issued token before
  // the new session has been installed in storage).
  if (token && config.headers && !config.headers.Authorization) {
    config.headers.Authorization = `Bearer ${token}`;
  }
  return config;
});

// ---------------------------------------------------------------------------
// Token refresh pipeline (design.md §5): on 401, rotate the session tokens
// via the backend refresh endpoint, persist them, and retry the original
// request once. SuperAdmin / demo sessions carry no refresh token, so their
// 401s propagate unchanged (callers handle re-login).
// ---------------------------------------------------------------------------

const ROLE_SESSION_KEYS: Record<string, string> = {
  parent: 'eklavya_parent_session',
  student: 'eklavya_child_session',
  superadmin: 'eklavya_superadmin_session',
};

/**
 * Resolve the API token for THIS TAB's active role.
 *
 * The active role pointer lives in sessionStorage (per-tab), while sessions
 * live in localStorage (shared). This lets a Parent tab and a Student tab
 * coexist in one browser without fighting over the single global
 * eklavya_token pointer — the root cause of recurring 403s where a parent
 * request carried a student token (and vice versa).
 */
export function getActiveToken(): string | null {
  try {
    const tabRole = sessionStorage.getItem('eklavya_tab_role');
    if (tabRole && ROLE_SESSION_KEYS[tabRole]) {
      const raw = localStorage.getItem(ROLE_SESSION_KEYS[tabRole]);
      if (raw) {
        const token = JSON.parse(raw)?.token;
        if (token) return token;
      }
    }
  } catch {
    // fall through to the global pointer
  }
  return localStorage.getItem('eklavya_token');
}

function getTabScopedSession(): { session: any; roleKey: string | null } {
  try {
    const tabRole = sessionStorage.getItem('eklavya_tab_role');
    const roleKey = tabRole && ROLE_SESSION_KEYS[tabRole] ? ROLE_SESSION_KEYS[tabRole] : null;
    if (roleKey) {
      const raw = localStorage.getItem(roleKey);
      if (raw) return { session: JSON.parse(raw), roleKey };
    }
  } catch {
    // fall through to the shared pointer
  }
  try {
    const raw = localStorage.getItem('eklavya_user');
    if (raw) {
      const session = JSON.parse(raw);
      return { session, roleKey: ROLE_SESSION_KEYS[session?.role] || null };
    }
  } catch {
    // ignore malformed storage
  }
  return { session: null, roleKey: null };
}

function persistRotatedTokens(roleKey: string | null, newToken: string, newRefreshToken: string): void {
  try {
    if (roleKey) {
      const raw = localStorage.getItem(roleKey);
      if (raw) {
        const session = JSON.parse(raw);
        session.token = newToken;
        session.refresh_token = newRefreshToken;
        localStorage.setItem(roleKey, JSON.stringify(session));
        const activeRaw = localStorage.getItem('eklavya_user');
        const active = activeRaw ? JSON.parse(activeRaw) : null;
        if (!active || active.role === session.role) {
          localStorage.setItem('eklavya_user', JSON.stringify(session));
          localStorage.setItem('eklavya_token', newToken);
        }
        return;
      }
    }
  } catch {
    // fall back to updating the shared pointer below
  }
  localStorage.setItem('eklavya_token', newToken);
}

let refreshInFlight: Promise<boolean> | null = null;

export function refreshAccessToken(): Promise<boolean> {
  if (refreshInFlight) return refreshInFlight;
  refreshInFlight = (async () => {
    try {
      const { session, roleKey } = getTabScopedSession();
      const refreshToken = session?.refresh_token;
      if (!refreshToken) return false;
      const endpoint =
        session.role === 'student'
          ? '/api/auth/token/refresh/child'
          : session.role === 'parent'
            ? '/api/auth/token/refresh'
            : null;
      if (!endpoint) return false;
      const res = await fetch(`${API_BASE_URL}${endpoint}`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ refresh_token: refreshToken }),
        signal: AbortSignal.timeout(15000),
      });
      if (!res.ok) return false;
      const data = await res.json();
      const newToken = data.token || data.access_token;
      const newRefreshToken = data.refresh_token || refreshToken;
      if (!newToken) return false;
      persistRotatedTokens(roleKey, newToken, newRefreshToken);
      return true;
    } catch {
      return false;
    } finally {
      refreshInFlight = null;
    }
  })();
  return refreshInFlight;
}

api.interceptors.response.use(
  (response) => response,
  async (error: AxiosError) => {
    const original = error.config as (AxiosRequestConfig & { _retried?: boolean }) | undefined;
    const status = error.response?.status;
    if (
      status === 401 &&
      original &&
      !original._retried &&
      !isAuthNoRefreshEndpoint(original.url)
    ) {
      original._retried = true;
      const refreshed = await refreshAccessToken();
      if (refreshed) {
        const token = getActiveToken();
        original.headers = {
          ...original.headers,
          Authorization: `Bearer ${token}`,
        } as any;
        return api(original);
      }
    }
    return Promise.reject(error);
  }
);

/**
 * GAP-043: convert a FastAPI error body into a clean, human-readable message
 * instead of surfacing raw JSON envelopes in the UI.
 */
export function extractErrorMessage(status: number, errText: string): string {
  const prefix = `HTTP ${status}`;
  if (!errText) return `${prefix}: Request failed`;
  try {
    const parsed = JSON.parse(errText);
    const fieldErrors = parsed?.error?.details?.errors;
    if (Array.isArray(fieldErrors) && fieldErrors.length > 0) {
      const joined = fieldErrors
        .map((d: any) => {
          const field = Array.isArray(d?.loc) ? d.loc[d.loc.length - 1] : 'field';
          return `${field}: ${d?.msg || 'invalid value'}`;
        })
        .join(', ');
      return `${prefix}: ${joined}`;
    }
    const envelopeMsg = parsed?.error?.message;
    if (typeof envelopeMsg === 'string' && envelopeMsg.trim()) return `${prefix}: ${envelopeMsg}`;
    const detail = parsed?.detail;
    if (typeof detail === 'string' && detail.trim()) return `${prefix}: ${detail}`;
    if (Array.isArray(detail) && detail.length > 0) {
      const joined = detail
        .map((d: any) => {
          const field = Array.isArray(d?.loc) ? d.loc[d.loc.length - 1] : 'field';
          return `${field}: ${d?.msg || 'invalid value'}`;
        })
        .join(', ');
      return `${prefix}: ${joined}`;
    }
    if (typeof parsed?.message === 'string' && parsed.message.trim()) {
      return `${prefix}: ${parsed.message}`;
    }
  } catch {
    if (!errText.trimStart().startsWith('{') && errText.length < 240) return `${prefix}: ${errText}`;
  }
  return `${prefix}: The request could not be completed.`;
}

export async function apiFetch<T = any>(
  endpoint: string,
  options: RequestInit = {}
): Promise<T> {
  const buildHeaders = (): Record<string, string> => {
    const token = isAuthNoRefreshEndpoint(endpoint) ? null : getActiveToken();
    const headers: Record<string, string> = {
      'Content-Type': 'application/json',
      ...((options.headers as Record<string, string>) || {}),
    };
    if (token && !headers.Authorization) {
      headers.Authorization = `Bearer ${token}`;
    }
    return headers;
  };
  const url = endpoint.startsWith('http') ? endpoint : `${API_BASE_URL}${endpoint}`;
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), 30000);
  const callerSignal = options.signal;
  const onCallerAbort = () => controller.abort();
  if (callerSignal) {
    if (callerSignal.aborted) controller.abort();
    else callerSignal.addEventListener('abort', onCallerAbort, { once: true });
  }
  const send = () => fetch(url, { ...options, headers: buildHeaders(), signal: controller.signal });
  try {
    let res = await send();
    if (res.status === 401 && !isAuthNoRefreshEndpoint(endpoint) && !controller.signal.aborted) {
      const refreshed = await refreshAccessToken();
      if (refreshed) {
        res = await send();
      }
    }
    if (!res.ok) {
      const errText = await res.text().catch(() => '');
      const err: any = new Error(extractErrorMessage(res.status, errText));
      err.status = res.status;
      throw err;
    }
    return await res.json();
  } finally {
    clearTimeout(timer);
    callerSignal?.removeEventListener('abort', onCallerAbort);
  }
}

export default api;
