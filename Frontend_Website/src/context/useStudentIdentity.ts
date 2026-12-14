import { useAuth } from './AuthContext';

/**
 * GAP-029: the authenticated student's identity, or null when the active
 * session is not a coherent student session.
 *
 * Pages must gate every data fetch on a non-null value and never substitute a
 * demo child ID. An explicit demo student session carries its own studentId
 * (established only through the demo-session adapter), so the 1-click demo
 * experience keeps working; a missing/incoherent real session yields null.
 */
export const useStudentIdentity = (): string | null => {
  const { session } = useAuth();
  if (!session || session.role !== 'student') return null;
  return session.studentId ?? null;
};
