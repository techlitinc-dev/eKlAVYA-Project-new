/**
 * Authentication context core (component-free module).
 *
 * This file intentionally exports NO React components. Vite's Fast Refresh
 * requires component files to export only components; mixing the
 * AuthProvider component with the useAuth hook in one file made every HMR
 * update invalidate the module and instantiate a SECOND AuthContext in the
 * browser — provider and consumers ended up on different context objects,
 * producing "useAuth must be used within AuthProvider". The AuthProvider
 * component lives in ./AuthProvider.tsx; this module holds the shared
 * context object, session types, helpers, and the useAuth hook.
 */
import { createContext, useContext } from 'react';

export type UserRole = 'student' | 'parent' | 'superadmin';

export interface UserSession {
  token: string;
  refresh_token?: string;
  role: UserRole;
  name: string;
  email?: string;
  username?: string;
  userId?: string;
  studentId?: string;
  examType?: string;
  student_id?: string;
  child_id?: string;
  parent_id?: string;
  target_exam?: string;
  phone?: string;
  admin_id?: string;
}

export interface AuthContextType {
  user: UserSession | null;
  session: UserSession | null;
  parentSession: UserSession | null;
  childSession: UserSession | null;
  superadminSession: UserSession | null;
  activeRole: UserRole;
  loading: boolean;
  selectedExam: 'jee_main' | 'jee_advanced' | 'neet' | 'mht_cet';
  setSelectedExam: (exam: 'jee_main' | 'jee_advanced' | 'neet' | 'mht_cet') => void;
  loginWithSession: (session: UserSession) => void;
  loginRole: (role: UserRole, session: UserSession) => void;
  switchActiveRole: (role: UserRole) => void;
  switchDemoRole: (role: UserRole) => Promise<UserSession>;
  logout: (role?: UserRole) => void;
  logoutRole: (role: UserRole) => void;
}

export const AuthContext = createContext<AuthContextType | undefined>(undefined);

export const normalizeSession = (raw: UserSession, selectedExam: string): UserSession => ({
  ...raw,
  // Identity comes only from the authenticated session payload — never a
  // placeholder account. Absent ids stay undefined.
  userId: raw.userId || raw.parent_id || raw.student_id || raw.child_id,
  // Only ids actually present in the session payload are used. The seeded
  // demo student session carries child_demo_aarav explicitly; inventing it
  // here would substitute a demo identity for a real user's missing one.
  studentId: raw.studentId || raw.student_id || raw.child_id,
  examType: (raw.examType || raw.target_exam || selectedExam || 'JEE_MAIN').toUpperCase(),
});

export const getStorageKeyForRole = (role: UserRole): string => {
  switch (role) {
    case 'parent':
      return 'eklavya_parent_session';
    case 'student':
      return 'eklavya_child_session';
    case 'superadmin':
      return 'eklavya_superadmin_session';
  }
};

export const useAuth = (): AuthContextType => {
  const ctx = useContext(AuthContext);
  if (!ctx) throw new Error('useAuth must be used within AuthProvider');
  return ctx;
};
