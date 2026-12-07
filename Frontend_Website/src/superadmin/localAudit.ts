export interface LocalAuditEntry {
  ts: string;
  actor: string;
  action: string;
  targetId: string;
  detail: string;
}

/**
 * Appends a local audit trail entry to localStorage key `eklavya_superadmin_audit`.
 * Caps history at 500 entries (newest first).
 */
export function logLocalAudit(
  action: string,
  targetId: string,
  detail: string,
  actorOverride?: string
): LocalAuditEntry {
  let actor = actorOverride || 'admin@eklavya.ai';
  if (!actorOverride) {
    try {
      const userStr = localStorage.getItem('eklavya_user');
      if (userStr) {
        const u = JSON.parse(userStr);
        actor = u.email || u.name || u.username || actor;
      }
    } catch {
      // fallback
    }
  }

  const entry: LocalAuditEntry = {
    ts: new Date().toISOString(),
    actor,
    action,
    targetId,
    detail,
  };

  try {
    const raw = localStorage.getItem('eklavya_superadmin_audit');
    const existing: LocalAuditEntry[] = raw ? JSON.parse(raw) : [];
    const updated = [entry, ...existing].slice(0, 500);
    localStorage.setItem('eklavya_superadmin_audit', JSON.stringify(updated));
  } catch {
    // LocalStorage quota or parsing fallback
  }

  return entry;
}

/**
 * Returns current local audit log list from localStorage.
 */
export function getLocalAuditLogs(): LocalAuditEntry[] {
  try {
    const raw = localStorage.getItem('eklavya_superadmin_audit');
    return raw ? JSON.parse(raw) : [];
  } catch {
    return [];
  }
}
