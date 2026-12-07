/**
 * AuthProvider component (component-only module for Vite Fast Refresh).
 * Shared context object, types, and helpers live in ./AuthContext.tsx.
 */
import React, { useState, useEffect } from 'react';
import api from '../lib/api';
import {
  AuthContext,
  AuthContextType,
  UserRole,
  UserSession,
  getStorageKeyForRole,
  normalizeSession,
} from './AuthContext';

const decodeTokenClaims = (token?: string): any | null => {
  try {
    if (!token) return null;
    const part = token.split('.')[1];
    if (!part) return null;
    return JSON.parse(atob(part.replace(/-/g, '+').replace(/_/g, '/')));
  } catch {
    return null;
  }
};

/**
 * A stored session is restorable only if its token is a real, unexpired JWT
 * whose identity matches the session's ids. Otherwise a stale session (e.g.
 * a leftover demo-parent session next to another account's token) would
 * render one identity while every API call authenticates as someone else —
 * the source of recurring 401/403 loops.
 */
const isSessionCoherent = (s: UserSession | null): boolean => {
  if (!s?.token) return false;
  const claims = decodeTokenClaims(s.token);
  if (!claims) return false; // legacy fabricated tokens are not restorable
  if (claims.exp && claims.exp * 1000 < Date.now()) return false;
  // Overlap check: student sessions also carry their parent's id, so a
  // fixed field order would compare the wrong identity. The session is
  // coherent when ANY of its identity fields matches ANY token claim.
  const claimIds = [claims.parent_id, claims.student_id, claims.child_id, claims.admin_id]
    .filter(Boolean)
    .map(String);
  const sessionIds = [s.parent_id, s.student_id, s.child_id, s.admin_id, s.userId]
    .filter(Boolean)
    .map(String);
  if (claimIds.length && sessionIds.length === 0) return false; // corrupt: no identity
  if (claimIds.length && !claimIds.some((id) => sessionIds.includes(id))) return false;
  return true;
};

export const AuthProvider: React.FC<{ children: React.ReactNode }> = ({ children }) => {
  const [parentSession, setParentSession] = useState<UserSession | null>(null);
  const [childSession, setChildSession] = useState<UserSession | null>(null);
  const [superadminSession, setSuperadminSession] = useState<UserSession | null>(null);
  const [activeRole, setActiveRole] = useState<UserRole>('student');
  const [loading, setLoading] = useState<boolean>(true);
  const [selectedExam, setSelectedExamState] = useState<'jee_main' | 'jee_advanced' | 'neet' | 'mht_cet'>(
    () => (localStorage.getItem('eklavya_exam') as any) || 'jee_main'
  );

  const setSelectedExam = (exam: 'jee_main' | 'jee_advanced' | 'neet' | 'mht_cet') => {
    setSelectedExamState(exam);
    localStorage.setItem('eklavya_exam', exam);
    if (childSession) {
      setChildSession(normalizeSession(childSession, exam));
    }
  };

  const getSessionForRole = (role: UserRole): UserSession | null => {
    switch (role) {
      case 'parent':
        return parentSession;
      case 'student':
        return childSession;
      case 'superadmin':
        return superadminSession;
    }
  };

  const activeSession = getSessionForRole(activeRole);

  const syncActiveToken = (session: UserSession | null) => {
    if (session?.token) {
      localStorage.setItem('eklavya_token', session.token);
      localStorage.setItem('eklavya_user', JSON.stringify(session));
      localStorage.setItem('eklavya_role', session.role);
      // Per-tab active-role pointer: API token resolution
      // (getActiveToken in lib/api) follows THIS tab's role, so a Parent
      // tab and a Student tab can coexist without token fights.
      try {
        sessionStorage.setItem('eklavya_tab_role', session.role);
      } catch {}
    } else {
      localStorage.removeItem('eklavya_token');
      localStorage.removeItem('eklavya_user');
      try {
        sessionStorage.removeItem('eklavya_tab_role');
      } catch {}
    }
  };

  const loginRole = (role: UserRole, sessionData: UserSession) => {
    const norm = normalizeSession({ ...sessionData, role }, selectedExam);
    const key = getStorageKeyForRole(role);
    localStorage.setItem(key, JSON.stringify(norm));

    if (role === 'parent') setParentSession(norm);
    else if (role === 'student') setChildSession(norm);
    else if (role === 'superadmin') setSuperadminSession(norm);

    setActiveRole(role);
    syncActiveToken(norm);
  };

  const loginWithSession = (sessionData: UserSession) => {
    loginRole(sessionData.role || 'student', sessionData);
  };

  const switchActiveRole = (role: UserRole) => {
    setActiveRole(role);
    const existing = getSessionForRole(role);
    syncActiveToken(existing);
  };

  const switchDemoRole = async (role: UserRole): Promise<UserSession> => {
    try {
      // The backend demo-session endpoint prohibits superadmin tokens
      // (auth-bypass guard) — use the real SuperAdmin login instead.
      // The development demo credentials below are compiled out of
      // production bundles (import.meta.env.DEV is statically replaced).
      if (role === 'superadmin') {
        if (!(import.meta as any).env?.DEV) {
          throw new Error('Demo SuperAdmin sign-in is disabled in production builds.');
        }
        const res = await api.post('/api/superadmin/login', {
          email: 'admin@eklavya.ai',
          password: 'SuperAdmin123!',
        });
        const active = normalizeSession(
          { ...res.data, name: res.data.name || 'eKlAVYA SuperAdmin' },
          selectedExam
        );
        loginRole('superadmin', active);
        return active;
      }

      const res = await api.post('/api/superadmin/demo-session', { role });
      const active: UserSession = normalizeSession(res.data.active_session, selectedExam);
      loginRole(role, active);

      if (res.data.all_sessions) {
        const all = res.data.all_sessions;
        if (all.parent) {
          const pNorm = normalizeSession(all.parent, selectedExam);
          setParentSession(pNorm);
          localStorage.setItem(getStorageKeyForRole('parent'), JSON.stringify(pNorm));
        }
        if (all.student) {
          const sNorm = normalizeSession(all.student, selectedExam);
          setChildSession(sNorm);
          localStorage.setItem(getStorageKeyForRole('student'), JSON.stringify(sNorm));
        }
        if (all.superadmin) {
          const aNorm = normalizeSession(all.superadmin, selectedExam);
          setSuperadminSession(aNorm);
          localStorage.setItem(getStorageKeyForRole('superadmin'), JSON.stringify(aNorm));
        }
        localStorage.setItem('eklavya_all_demo_sessions', JSON.stringify(all));
      }
      return active;
    } catch (err) {
      // No fabricated fallback identity: with verified backend auth a fake
      // token can only 401, while the UI would still render a demo persona.
      // Surface the failure so callers can show an honest error instead.
      console.error('Demo-session request failed:', err);
      throw err;
    }
  };

  /**
   * Role-isolated logout:
   * - If role is 'student', child session is purged from storage; parent session stays completely intact.
   * - If role is 'parent', parent session is purged; child session stays completely intact.
   * - If role is omitted, purges the current active role session.
   */
  const clearUserScopedCaches = () => {
    // Cached API payloads (e.g. schedules) must not leak across accounts.
    try {
      Object.keys(localStorage)
        .filter((k) => k.startsWith('last_schedule_'))
        .forEach((k) => localStorage.removeItem(k));
    } catch {}
  };

  const logoutRole = (role: UserRole) => {
    localStorage.removeItem(getStorageKeyForRole(role));
    clearUserScopedCaches();
    if (role === 'parent') {
      setParentSession(null);
      if (activeRole === 'parent') {
        const fallback = childSession ? 'student' : 'student';
        setActiveRole(fallback);
        syncActiveToken(childSession);
      }
    } else if (role === 'student') {
      setChildSession(null);
      if (activeRole === 'student') {
        const fallback = parentSession ? 'parent' : 'student';
        setActiveRole(fallback);
        syncActiveToken(parentSession);
      }
    } else if (role === 'superadmin') {
      setSuperadminSession(null);
      if (activeRole === 'superadmin') {
        setActiveRole('student');
        syncActiveToken(childSession);
      }
    }
  };

  const logout = (role?: UserRole) => {
    if (role) {
      logoutRole(role);
    } else {
      logoutRole(activeRole);
    }
  };

  useEffect(() => {
    const init = async () => {
      // 1. Restore isolated sessions if they exist in localStorage
      let p: UserSession | null = null;
      let c: UserSession | null = null;
      let a: UserSession | null = null;

      try {
        const pRaw = localStorage.getItem(getStorageKeyForRole('parent'));
        if (pRaw) p = normalizeSession(JSON.parse(pRaw), selectedExam);
        const cRaw = localStorage.getItem(getStorageKeyForRole('student'));
        if (cRaw) c = normalizeSession(JSON.parse(cRaw), selectedExam);
        const aRaw = localStorage.getItem(getStorageKeyForRole('superadmin'));
        if (aRaw) a = normalizeSession(JSON.parse(aRaw), selectedExam);
      } catch {
        // parsing fallback
      }

      // Purge stale/incoherent sessions instead of restoring a broken identity.
      if (p && !isSessionCoherent(p)) {
        localStorage.removeItem(getStorageKeyForRole('parent'));
        p = null;
      }
      if (c && !isSessionCoherent(c)) {
        localStorage.removeItem(getStorageKeyForRole('student'));
        c = null;
      }
      if (a && !isSessionCoherent(a)) {
        localStorage.removeItem(getStorageKeyForRole('superadmin'));
        a = null;
      }

      setParentSession(p);
      setChildSession(c);
      setSuperadminSession(a);

      // Per-tab active role wins (sessionStorage); the shared pointer is the
      // fallback for a tab's first load.
      const savedActiveRole =
        (sessionStorage.getItem('eklavya_tab_role') as UserRole) ||
        (localStorage.getItem('eklavya_role') as UserRole) ||
        'student';
      setActiveRole(savedActiveRole);

      // Check legacy single-session if isolated not found
      if (!p && !c && !a) {
        const saved = localStorage.getItem('eklavya_user');
        if (saved) {
          try {
            const parsed = normalizeSession(JSON.parse(saved) as UserSession, selectedExam);
            if (isSessionCoherent(parsed)) {
              loginRole(parsed.role || 'student', parsed);
              setLoading(false);
              return;
            }
            localStorage.removeItem('eklavya_user');
          } catch {
            // fallback
          }
        }
        // No stored session: the visitor stays signed OUT. Demo accounts are
        // never installed automatically — only through the explicit demo
        // shortcuts (development builds) or the role switcher.
        setLoading(false);
      } else {
        const target = savedActiveRole === 'parent' ? p : savedActiveRole === 'superadmin' ? a : c;
        const effective = target || c || p || a;
        syncActiveToken(effective);
        // Keep the active role consistent with the session whose token was
        // synced — a student view holding a parent token 403s every
        // student-role API (hermes/today, score-prediction, ...).
        if (!target && effective) {
          setActiveRole(effective.role);
        }
        setLoading(false);
      }
    };
    init();
  }, []);

  // Cross-tab coherence: if another tab logs in/out (localStorage changes),
  // re-read the role sessions so this tab never keeps rendering — or sending
  // requests for — a previous account's identity.
  useEffect(() => {
    const onStorage = (e: StorageEvent) => {
      if (!e.key || !e.key.startsWith('eklavya_')) return;
      const read = (role: UserRole): UserSession | null => {
        try {
          const raw = localStorage.getItem(getStorageKeyForRole(role));
          if (!raw) return null;
          const parsed = normalizeSession(JSON.parse(raw), selectedExam);
          // Cross-tab restores get the same coherence validation as startup —
          // an expired or identity-mismatched session is purged, not adopted.
          if (!isSessionCoherent(parsed)) {
            localStorage.removeItem(getStorageKeyForRole(role));
            return null;
          }
          return parsed;
        } catch {
          return null;
        }
      };
      const p = read('parent');
      const c = read('student');
      const a = read('superadmin');
      // Refresh the shared session OBJECTS only. The active role and API
      // token are per-tab (sessionStorage pointer + getActiveToken), so a
      // login/logout in another tab must not hijack this tab's identity.
      setParentSession(p);
      setChildSession(c);
      setSuperadminSession(a);
      // If THIS tab's active role's session was removed elsewhere (logout),
      // drop the tab pointer so guards redirect instead of using stale state.
      const tabRole = sessionStorage.getItem('eklavya_tab_role') as UserRole | null;
      if (tabRole) {
        const stillThere = tabRole === 'parent' ? p : tabRole === 'superadmin' ? a : c;
        if (!stillThere) {
          try {
            sessionStorage.removeItem('eklavya_tab_role');
          } catch {}
        }
      }
    };
    window.addEventListener('storage', onStorage);
    return () => window.removeEventListener('storage', onStorage);
  }, [selectedExam]);

  const value: AuthContextType = {
    user: activeSession,
    session: activeSession,
    parentSession,
    childSession,
    superadminSession,
    activeRole,
    loading,
    selectedExam,
    setSelectedExam,
    loginWithSession,
    loginRole,
    switchActiveRole,
    switchDemoRole,
    logout,
    logoutRole,
  };

  return <AuthContext.Provider value={value}>{children}</AuthContext.Provider>;
};
