import axios, { AxiosError, AxiosRequestConfig } from 'axios';

export const API_BASE_URL =
  (import.meta as any).env?.VITE_API_BASE_URL ||
  (typeof window !== 'undefined' ? '' : 'http://localhost:8000');

export const api = axios.create({
  baseURL: API_BASE_URL,
  headers: {
    'Content-Type': 'application/json',
  },
});

api.interceptors.request.use((config) => {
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

function persistRotatedTokens(newToken: string, newRefreshToken: string): void {
  localStorage.setItem('eklavya_token', newToken);
  try {
    const raw = localStorage.getItem('eklavya_user');
    if (raw) {
      const session = JSON.parse(raw);
      session.token = newToken;
      session.refresh_token = newRefreshToken;
      localStorage.setItem('eklavya_user', JSON.stringify(session));
      const roleKey = ROLE_SESSION_KEYS[session.role];
      if (roleKey) localStorage.setItem(roleKey, JSON.stringify(session));
    }
  } catch {
    // storage shape unexpected; active token is already rotated
  }
}

let refreshInFlight: Promise<boolean> | null = null;

export function refreshAccessToken(): Promise<boolean> {
  if (refreshInFlight) return refreshInFlight;
  refreshInFlight = (async () => {
    try {
      const raw = localStorage.getItem('eklavya_user');
      if (!raw) return false;
      const session = JSON.parse(raw);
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
      });
      if (!res.ok) return false;
      const data = await res.json();
      const newToken = data.token || data.access_token;
      const newRefreshToken = data.refresh_token || refreshToken;
      if (!newToken) return false;
      persistRotatedTokens(newToken, newRefreshToken);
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
      !String(original.url || '').includes('/token/refresh')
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

export async function apiFetch<T = any>(
  endpoint: string,
  options: RequestInit = {}
): Promise<T> {
  const buildHeaders = (): Record<string, string> => {
    const token = getActiveToken();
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
  let res = await fetch(url, { ...options, headers: buildHeaders() });
  if (res.status === 401 && !endpoint.includes('/token/refresh')) {
    const refreshed = await refreshAccessToken();
    if (refreshed) {
      res = await fetch(url, { ...options, headers: buildHeaders() });
    }
  }
  if (!res.ok) {
    const errText = await res.text().catch(() => '');
    throw new Error(errText || `HTTP ${res.status}`);
  }
  return res.json();
}

export default api;
