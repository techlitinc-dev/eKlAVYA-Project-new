import React, { useEffect, useState } from 'react';
import { Link, useLocation, useNavigate } from 'react-router-dom';
import {
  AlertCircle,
  ArrowLeft,
  ArrowRight,
  Eye,
  EyeOff,
  Loader2,
  Lock,
  Mail,
  ShieldCheck,
} from 'lucide-react';
import { useAuth } from '../../context/AuthContext';
import { loginSuperAdmin, toApiError } from '../api';
import type { SuperAdminLoginRequest, SuperAdminLoginResponse } from '../types';
import { EMAIL_ERROR_MESSAGE, isValidEmail, normalizeEmail } from '../../lib/validation';
import { SuperadminSecurityNotice } from '../components/SuperadminSecurityNotice';
import { GlassCard } from '../../components/glass/GlassCard';
import { GlassTextField } from '../../components/glass/GlassTextField';

export const GENERIC_401_MESSAGE =
  'Invalid administrator credentials. Please verify your email and password.';

export function parseRetryAfterSeconds(err: unknown): number {
  const axiosErr = err as any;
  const headerVal =
    axiosErr?.response?.headers?.['retry-after'] ??
    axiosErr?.response?.headers?.['Retry-After'];
  if (headerVal !== undefined && headerVal !== null) {
    const parsed = Number.parseInt(String(headerVal), 10);
    if (Number.isFinite(parsed) && parsed > 0) return parsed;
  }
  const apiErr = toApiError(err);
  const detailSec = Number(
    apiErr.details?.retry_after_seconds ?? apiErr.details?.retry_after
  );
  if (Number.isFinite(detailSec) && detailSec > 0) return Math.ceil(detailSec);
  return 60;
}

export interface ExecuteLoginDeps {
  loginFn: (req: SuperAdminLoginRequest) => Promise<SuperAdminLoginResponse>;
  persistSession: (session: {
    token: string;
    role: 'superadmin';
    name: string;
    email: string;
    userId: string;
    admin_id: string;
  }) => void;
  navigateFn: (to: string) => void;
}

export interface ExecuteLoginResult {
  ok: boolean;
  errorMessage: string | null;
  retryAfterSeconds: number;
}

export async function performSuperAdminLogin(
  email: string,
  password: string,
  deps: ExecuteLoginDeps
): Promise<ExecuteLoginResult> {
  try {
    const res = await deps.loginFn({
      email: normalizeEmail(email),
      password,
    });
    deps.persistSession({
      token: res.token,
      role: 'superadmin',
      name: res.name,
      email: res.email,
      userId: res.admin_id,
      admin_id: res.admin_id,
    });
    deps.navigateFn('/superadmin/dashboard');
    return { ok: true, errorMessage: null, retryAfterSeconds: 0 };
  } catch (err: unknown) {
    const apiErr = toApiError(err);
    if (apiErr.status === 401) {
      return {
        ok: false,
        errorMessage: GENERIC_401_MESSAGE,
        retryAfterSeconds: 0,
      };
    }
    if (apiErr.status === 429) {
      const waitSec = parseRetryAfterSeconds(err);
      return {
        ok: false,
        errorMessage: `Too many login attempts. Please wait ${waitSec}s before trying again.`,
        retryAfterSeconds: waitSec,
      };
    }
    return {
      ok: false,
      errorMessage: apiErr.message || 'Unable to sign in right now. Please try again.',
      retryAfterSeconds: 0,
    };
  }
}

export interface SuperAdminLoginProps {
  loginApi?: (req: SuperAdminLoginRequest) => Promise<SuperAdminLoginResponse>;
}

export const SuperAdminLogin: React.FC<SuperAdminLoginProps> = ({
  loginApi = loginSuperAdmin,
}) => {
  const { loginWithSession } = useAuth();
  const navigate = useNavigate();
  const location = useLocation();

  const [loggedOutNotice, setLoggedOutNotice] = useState<boolean>(() => {
    if ((location.state as any)?.loggedOut) return true;
    try {
      return sessionStorage.getItem('eklavya_logout_notice') === 'superadmin';
    } catch {
      return false;
    }
  });

  useEffect(() => {
    try {
      sessionStorage.removeItem('eklavya_logout_notice');
    } catch {}
  }, []);

  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const [showPassword, setShowPassword] = useState(false);
  const [showForgotNotice, setShowForgotNotice] = useState(false);
  const [emailTouched, setEmailTouched] = useState(false);
  const [submitAttempted, setSubmitAttempted] = useState(false);
  const [submitting, setSubmitting] = useState(false);
  const [errorMessage, setErrorMessage] = useState<string | null>(null);
  const [retryCountdown, setRetryCountdown] = useState(0);

  useEffect(() => {
    if (retryCountdown <= 0) return;
    const timer = window.setInterval(() => {
      setRetryCountdown((prev) => (prev <= 1 ? 0 : prev - 1));
    }, 1000);
    return () => window.clearInterval(timer);
  }, [retryCountdown]);

  const emailInvalid = !isValidEmail(email);
  const showEmailError = (emailTouched || submitAttempted) && emailInvalid;
  const passwordMissing = submitAttempted && password.trim().length === 0;

  const handleSubmit = async (e: React.FormEvent) => {
    e.preventDefault();
    setSubmitAttempted(true);
    setEmailTouched(true);

    if (emailInvalid || password.trim().length === 0 || retryCountdown > 0) {
      return;
    }

    setSubmitting(true);
    setErrorMessage(null);

    const outcome = await performSuperAdminLogin(email, password, {
      loginFn: loginApi,
      persistSession: (session) => loginWithSession(session),
      navigateFn: (to) => navigate(to),
    });

    if (!outcome.ok) {
      setErrorMessage(outcome.errorMessage);
      if (outcome.retryAfterSeconds > 0) {
        setRetryCountdown(outcome.retryAfterSeconds);
      }
    }
    setSubmitting(false);
  };

  return (
    <div className="min-h-screen glass-page-bg text-[var(--color-text-primary)] flex flex-col justify-center items-center px-4 py-8 relative">
      <div className="w-full max-w-xl relative z-10 space-y-5">
        <SuperadminSecurityNotice />

        <GlassCard className="p-8 sm:p-10 soft-3d-card">
          <div className="flex items-center gap-3 mb-6">
            <div className="p-2.5 rounded-xl bg-[#8B5CF6]/12 border border-[#8B5CF6]/30 text-[#6D28D9]">
              <ShieldCheck className="w-6 h-6" aria-hidden="true" />
            </div>
            <div>
              <h1 className="text-2xl font-extrabold text-[var(--color-text-primary)] tracking-tight">
                SuperAdmin Governance Login
              </h1>
              <p className="text-xs text-[var(--color-text-secondary)]">
                Platform administration &amp; AI monitoring control plane
              </p>
            </div>
          </div>

          {loggedOutNotice && (
            <div
              role="status"
              className="mb-5 p-3.5 rounded-xl border border-emerald-500/35 bg-emerald-500/10 text-emerald-800 text-xs flex items-center justify-between gap-2.5"
            >
              <span>Logged out successfully.</span>
              <button
                type="button"
                aria-label="Dismiss logout notice"
                onClick={() => setLoggedOutNotice(false)}
                className="text-emerald-700 hover:text-emerald-900 font-bold cursor-pointer"
              >
                ✕
              </button>
            </div>
          )}

          {(errorMessage || retryCountdown > 0) && (
            <div
              role="alert"
              aria-live="assertive"
              className="mb-5 p-3.5 rounded-xl border border-rose-500/35 bg-rose-500/10 text-rose-800 text-xs flex items-center gap-2.5"
            >
              <AlertCircle className="w-4 h-4 shrink-0 text-rose-600" aria-hidden="true" />
              <span>
                {retryCountdown > 0
                  ? `Too many login attempts. Retry allowed in ${retryCountdown}s.`
                  : errorMessage}
              </span>
            </div>
          )}

          <form onSubmit={handleSubmit} noValidate className="space-y-5">
            <GlassTextField
              id="admin-email"
              label="Admin Email"
              type="email"
              autoComplete="username"
              required
              value={email}
              onChange={(e) => setEmail(e.target.value)}
              onBlur={() => setEmailTouched(true)}
              placeholder="admin@eklavya.ai"
              prefixIcon={<Mail className="w-4 h-4" aria-hidden="true" />}
              aria-invalid={showEmailError || Boolean(errorMessage && retryCountdown === 0)}
              error={showEmailError ? EMAIL_ERROR_MESSAGE : undefined}
            />

            <div>
              <div className="flex items-center justify-between mb-1">
                <span className="text-xs font-medium text-[var(--color-text-secondary)]">
                  Administrator credentials
                </span>
                <button
                  type="button"
                  onClick={() => setShowForgotNotice((prev) => !prev)}
                  className="text-xs font-semibold text-[#6D28D9] hover:text-[#5B21B6] cursor-pointer"
                >
                  Forgot password?
                </button>
              </div>
              <GlassTextField
                id="admin-password"
                label="Password"
                type={showPassword ? 'text' : 'password'}
                autoComplete="current-password"
                required
                value={password}
                onChange={(e) => setPassword(e.target.value)}
                placeholder="••••••••••••"
                prefixIcon={<Lock className="w-4 h-4" aria-hidden="true" />}
                error={passwordMissing ? 'Password is required' : undefined}
                suffixIcon={
                  <button
                    type="button"
                    onClick={() => setShowPassword((prev) => !prev)}
                    aria-label={showPassword ? 'Hide password' : 'Show password'}
                    className="text-[var(--color-text-secondary)] hover:text-[var(--color-text-primary)] cursor-pointer"
                  >
                    {showPassword ? <EyeOff className="w-4 h-4" /> : <Eye className="w-4 h-4" />}
                  </button>
                }
              />
            </div>

            {showForgotNotice && (
              <div
                role="status"
                className="p-3.5 rounded-xl border border-amber-500/35 bg-amber-500/10 text-amber-900 text-xs leading-relaxed"
              >
                <strong className="font-bold block mb-1">Password Recovery Unavailable</strong>
                SuperAdmin credentials are provisioned by the platform operator — contact your
                deployment administrator to rotate credentials.
              </div>
            )}

            <div className="pt-2">
              <button
                type="submit"
                disabled={submitting || retryCountdown > 0}
                aria-busy={submitting}
                className="btn-glow w-full min-h-[44px] py-3 px-4 rounded-xl font-bold text-sm text-white flex items-center justify-center gap-2 transition-all cursor-pointer disabled:opacity-50 disabled:cursor-not-allowed"
              >
                {submitting ? (
                  <>
                    <Loader2 className="w-4 h-4 animate-spin" aria-hidden="true" />
                    <span>Signing in to SuperAdmin…</span>
                  </>
                ) : retryCountdown > 0 ? (
                  <span>Retry in {retryCountdown}s</span>
                ) : (
                  <>
                    <span>Sign in to SuperAdmin</span>
                    <ArrowRight className="w-4 h-4" aria-hidden="true" />
                  </>
                )}
              </button>
            </div>
          </form>

          <div className="mt-6 pt-5 border-t border-[var(--color-glass-border)] flex items-center justify-between gap-3">
            <Link
              to="/login"
              className="flex items-center gap-1.5 text-xs font-semibold text-[var(--color-text-secondary)] hover:text-[var(--color-text-primary)] transition-colors"
            >
              <ArrowLeft className="w-3.5 h-3.5" aria-hidden="true" />
              Back to Main Login
            </Link>
            <span className="text-[10px] uppercase tracking-wider text-[var(--color-text-secondary)] font-bold">
              Restricted Area
            </span>
          </div>
        </GlassCard>
      </div>
    </div>
  );
};

export default SuperAdminLogin;
