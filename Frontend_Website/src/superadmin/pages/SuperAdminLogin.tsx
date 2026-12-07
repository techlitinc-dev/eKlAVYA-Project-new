import React, { useState } from 'react';
import { Link, useNavigate, useLocation } from 'react-router-dom';
import {
  ShieldCheck,
  Mail,
  Lock,
  ArrowRight,
  ArrowLeft,
  Loader2,
  AlertCircle,
  Eye,
  EyeOff,
} from 'lucide-react';
import { useAuth } from '../../context/AuthContext';
import { loginSuperAdmin, toPanelError } from '../api';
import { isValidEmail, normalizeEmail, EMAIL_ERROR_MESSAGE } from '../../lib/validation';
import { SuperadminSecurityNotice } from '../components/SuperadminSecurityNotice';
import { GlassCard } from '../../components/glass/GlassCard';
import { GlassButton } from '../../components/glass/GlassButton';

export const SuperAdminLogin: React.FC = () => {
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
  React.useEffect(() => {
    try {
      sessionStorage.removeItem('eklavya_logout_notice');
    } catch {}
  }, []);

  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const [showPassword, setShowPassword] = useState(false);
  const [showForgotNotice, setShowForgotNotice] = useState(false);
  const [emailTouched, setEmailTouched] = useState(false);
  const [submitting, setSubmitting] = useState(false);
  const [errorMessage, setErrorMessage] = useState<string | null>(null);
  const emailInvalid = !isValidEmail(email);
  const showEmailError = emailTouched && emailInvalid;

  const handleSubmit = async (e: React.FormEvent) => {
    e.preventDefault();
    if (emailInvalid) {
      setEmailTouched(true);
      return;
    }
    setSubmitting(true);
    setErrorMessage(null);

    try {
      const res = await loginSuperAdmin({ email: normalizeEmail(email), password });
      loginWithSession({
        token: res.token,
        role: 'superadmin',
        name: res.name,
        email: res.email,
        userId: res.admin_id,
      });
      navigate('/superadmin/dashboard');
    } catch (err: unknown) {
      const panelErr = toPanelError(err);
      setErrorMessage(panelErr.detail || panelErr.message || 'Invalid SuperAdmin credentials');
    } finally {
      setSubmitting(false);
    }
  };

  return (
    <div className="min-h-screen bg-slate-950 text-slate-100 flex flex-col justify-center items-center px-4 py-8 relative">
      {/* Background ambient lighting */}
      <div className="absolute inset-0 bg-[radial-gradient(ellipse_at_top,_var(--tw-gradient-stops))] from-amber-900/10 via-slate-950 to-slate-950 pointer-events-none" />

      <div className="w-full max-w-xl relative z-10">
        {/* Security Notice must be rendered ABOVE the form per text.md §5.1 */}
        <SuperadminSecurityNotice />

        <GlassCard className="p-8 sm:p-10 border-slate-800 bg-slate-900/60 shadow-2xl">
          <div className="flex items-center gap-3 mb-6">
            <div className="p-2.5 rounded-xl bg-amber-500/10 border border-amber-500/30 text-amber-400">
              <ShieldCheck className="w-6 h-6" aria-hidden="true" />
            </div>
            <div>
              <h1 className="text-2xl font-extrabold text-white tracking-tight">
                SuperAdmin Governance Login
              </h1>
              <p className="text-xs text-slate-400">
                Platform administration &amp; AI monitoring control plane
              </p>
            </div>
          </div>

          {loggedOutNotice && (
            <div className="mb-6 p-3.5 rounded-xl border border-emerald-500/40 bg-emerald-950/20 text-emerald-300 text-xs flex items-center justify-between gap-2.5">
              <span>Logged out successfully.</span>
              <button
                type="button"
                onClick={() => setLoggedOutNotice(false)}
                className="text-emerald-400 hover:text-emerald-200 cursor-pointer"
              >
                ✕
              </button>
            </div>
          )}

          {errorMessage && (
            <div
              role="alert"
              className="mb-6 p-3.5 rounded-xl border border-rose-500/40 bg-rose-950/20 text-rose-300 text-xs flex items-center gap-2.5"
            >
              <AlertCircle className="w-4 h-4 shrink-0 text-rose-400" />
              <span>{errorMessage}</span>
            </div>
          )}

          <form onSubmit={handleSubmit} className="space-y-5">
            <div>
              <label
                htmlFor="admin-email"
                className="block text-xs font-semibold uppercase tracking-wider text-slate-300 mb-2"
              >
                Admin Email
              </label>
              <div className="relative">
                <div className="absolute inset-y-0 left-0 pl-3.5 flex items-center pointer-events-none text-slate-500">
                  <Mail className="w-4 h-4" />
                </div>
                <input
                  id="admin-email"
                  type="email"
                  required
                  value={email}
                  onChange={(e) => setEmail(e.target.value)}
                  onBlur={() => setEmailTouched(true)}
                  placeholder="admin@example.com"
                  className={`w-full pl-10 pr-4 py-2.5 rounded-xl border bg-slate-950/70 text-slate-100 text-sm focus:outline-none focus:ring-2 transition-colors ${
                    showEmailError
                      ? 'border-rose-500 focus:ring-rose-500/50 focus:border-rose-500'
                      : 'border-slate-700 focus:ring-amber-500/50 focus:border-amber-500'
                  }`}
                />
              </div>
              {showEmailError && (
                <p className="text-[11px] text-rose-400 mt-1.5">{EMAIL_ERROR_MESSAGE}</p>
              )}
            </div>

            <div>
              <div className="flex items-center justify-between mb-2">
                <label
                  htmlFor="admin-password"
                  className="block text-xs font-semibold uppercase tracking-wider text-slate-300"
                >
                  Password
                </label>
                <button
                  type="button"
                  onClick={() => setShowForgotNotice((prev) => !prev)}
                  className="text-xs text-amber-400 hover:text-amber-300 cursor-pointer"
                >
                  Forgot password?
                </button>
              </div>
              <div className="relative">
                <div className="absolute inset-y-0 left-0 pl-3.5 flex items-center pointer-events-none text-slate-500">
                  <Lock className="w-4 h-4" />
                </div>
                <input
                  id="admin-password"
                  type={showPassword ? 'text' : 'password'}
                  required
                  value={password}
                  onChange={(e) => setPassword(e.target.value)}
                  placeholder="••••••••••••"
                  className="w-full pl-10 pr-11 py-2.5 rounded-xl border border-slate-700 bg-slate-950/70 text-slate-100 text-sm focus:outline-none focus:ring-2 focus:ring-amber-500/50 focus:border-amber-500 transition-colors"
                />
                <button
                  type="button"
                  onClick={() => setShowPassword(!showPassword)}
                  aria-label={showPassword ? 'Hide password' : 'Show password'}
                  className="absolute inset-y-0 right-0 pr-3.5 flex items-center text-slate-500 hover:text-slate-300"
                >
                  {showPassword ? <EyeOff className="w-4 h-4" /> : <Eye className="w-4 h-4" />}
                </button>
              </div>
            </div>

            {showForgotNotice && (
              <div
                role="alert"
                className="p-3.5 rounded-xl border border-amber-500/40 bg-amber-950/20 text-amber-200 text-xs leading-relaxed"
              >
                <strong className="font-bold text-amber-300 block mb-1">
                  Password Recovery Unavailable
                </strong>
                No self-service reset endpoint exists in the current backend. SuperAdmin
                credentials are provisioned by the platform operator — contact your
                deployment administrator to rotate the password.
                <button
                  type="button"
                  onClick={() => setShowForgotNotice(false)}
                  className="block mt-1.5 underline text-amber-400 hover:text-amber-300 cursor-pointer"
                >
                  Dismiss
                </button>
              </div>
            )}

            {/* Credentials are verified by the backend; the SuperAdmin role is
                enforced on every /api/superadmin/* endpoint via JWT. */}
            <p className="text-xs text-slate-400 leading-relaxed pt-1">
              Credentials are verified against the backend and the SuperAdmin role is
              enforced on every governance endpoint. Student and parent accounts cannot
              sign in here.
            </p>

            <div className="pt-2">
              <button
                type="submit"
                disabled={submitting || emailInvalid}
                className="w-full py-3 px-4 rounded-xl font-bold text-sm bg-gradient-to-r from-amber-500 to-amber-600 hover:from-amber-400 hover:to-amber-500 text-slate-950 flex items-center justify-center gap-2 shadow-lg shadow-amber-950/40 transition-all disabled:opacity-50 disabled:cursor-not-allowed"
              >
                {submitting ? (
                  <>
                    <Loader2 className="w-4 h-4 animate-spin" />
                    <span>Signing in to SuperAdmin...</span>
                  </>
                ) : (
                  <>
                    <span>Sign in to SuperAdmin</span>
                    <ArrowRight className="w-4 h-4" />
                  </>
                )}
              </button>
            </div>
          </form>

          <div className="mt-6 pt-5 border-t border-slate-800 flex items-center justify-between gap-3">
            <Link
              to="/login"
              className="flex items-center gap-1.5 text-xs font-semibold text-slate-400 hover:text-white transition-colors"
            >
              <ArrowLeft className="w-3.5 h-3.5" />
              Back to Main Login
            </Link>
            <span className="text-[10px] uppercase tracking-wider text-slate-500 font-bold">
              Restricted Area
            </span>
          </div>
        </GlassCard>
      </div>
    </div>
  );
};

export default SuperAdminLogin;
