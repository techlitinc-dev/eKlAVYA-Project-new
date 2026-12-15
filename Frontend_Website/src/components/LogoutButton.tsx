import React, { useState } from 'react';
import { useNavigate } from 'react-router-dom';
import { LogOut, AlertTriangle } from 'lucide-react';
import { useAuth, UserRole, UserSession } from '../context/AuthContext';
import { API_BASE_URL } from '../lib/api';

/**
 * Canonical logout control for all three portals.
 * - Confirmation dialog before anything happens.
 * - Best-effort backend session revocation (parent/student endpoints; the
 *   superadmin JWT is stateless and simply discarded client-side).
 * - Clears ONLY the current role's session (role-isolated design) plus the
 *   per-tab pointer and user-scoped caches, then redirects to that role's
 *   login page with a success notice.
 */

const REVOKE_ENDPOINT: Partial<Record<UserRole, string>> = {
  parent: '/api/auth/logout',
  student: '/api/auth/logout/child',
};

async function revokeBackendSession(role: UserRole, session: UserSession | null): Promise<void> {
  const endpoint = REVOKE_ENDPOINT[role];
  if (!endpoint || !session?.token) return;
  try {
    await fetch(`${API_BASE_URL}${endpoint}`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${session.token}`,
      },
    });
  } catch {
    // Best-effort: local session is cleared regardless.
  }
}

export const LogoutButton: React.FC<{ role: UserRole; className?: string }> = ({
  role,
  className = '',
}) => {
  const { logout, parentSession, childSession, superadminSession } = useAuth();
  const navigate = useNavigate();
  const [confirming, setConfirming] = useState(false);
  const [busy, setBusy] = useState(false);

  const roleSession =
    role === 'parent' ? parentSession : role === 'student' ? childSession : superadminSession;

  const handleConfirm = async () => {
    setBusy(true);
    await revokeBackendSession(role, roleSession);
    // Survives any redirect chain (the route guard may also navigate to the
    // login page when the session disappears mid-render, dropping router state).
    try {
      sessionStorage.setItem('eklavya_logout_notice', role);
    } catch {}
    logout(role); // role-isolated: other roles' sessions stay intact
    setBusy(false);
    setConfirming(false);
    const target = role === 'superadmin' ? '/superadmin/login' : '/login';
    navigate(target, { state: { loggedOut: true, tab: role }, replace: true });
  };

  return (
    <>
      <button
        type="button"
        onClick={() => setConfirming(true)}
        className={
          className ||
          'w-full flex items-center justify-center gap-2 py-2 px-3 rounded-xl bg-slate-900 hover:bg-rose-500/20 border border-slate-800 hover:border-rose-500/30 text-xs font-semibold text-slate-300 hover:text-rose-400 transition-colors cursor-pointer'
        }
      >
        <LogOut className="w-4 h-4" />
        Logout
      </button>

      {confirming && (
        <div
          className="fixed inset-0 z-50 flex items-center justify-center bg-[var(--color-scrim)] backdrop-blur-md p-4 animate-fadeIn"
          role="dialog"
          aria-modal="true"
          aria-label="Confirm logout"
        >
          <div className="w-full max-w-sm rounded-3xl glass-strong bg-[var(--color-glass-fallback-solid)]/95 border-[var(--color-glass-border)] p-6 space-y-4 shadow-2xl animate-scaleUp">
            <div className="flex items-center gap-3">
              <div className="p-2 rounded-xl bg-rose-500/15 border border-rose-500/30 text-rose-400 shrink-0">
                <AlertTriangle className="w-5 h-5" />
              </div>
              <div>
                <h3 className="text-sm font-bold text-white">Log out?</h3>
                <p className="text-xs text-slate-400 mt-0.5">
                  Are you sure you want to log out of the{' '}
                  {role === 'superadmin' ? 'SuperAdmin' : role} portal?
                </p>
              </div>
            </div>
            <div className="flex gap-2 pt-1">
              <button
                type="button"
                onClick={() => setConfirming(false)}
                disabled={busy}
                className="flex-1 py-2 rounded-xl bg-slate-800 hover:bg-slate-700 text-slate-200 text-xs font-bold cursor-pointer disabled:opacity-50"
              >
                Cancel
              </button>
              <button
                type="button"
                onClick={handleConfirm}
                disabled={busy}
                className="flex-1 py-2 rounded-xl bg-rose-500 hover:bg-rose-400 text-white text-xs font-bold cursor-pointer disabled:opacity-50"
              >
                {busy ? 'Logging out…' : 'Yes, Logout'}
              </button>
            </div>
          </div>
        </div>
      )}
    </>
  );
};
