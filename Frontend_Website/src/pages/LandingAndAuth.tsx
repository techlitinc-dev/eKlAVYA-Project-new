import React, { useState, useEffect, useRef } from 'react';
import { useNavigate, Link, useLocation } from 'react-router-dom';
import {
  GraduationCap,
  Bot,
  BookOpen,
  ClipboardCheck,
  ShieldCheck,
  Cpu,
  ArrowRight,
  CheckCircle2,
  UserCheck,
  Users,
  Lock,
  Flame,
  TrendingUp,
  AlertTriangle,
  UserPlus,
  Eye,
  EyeOff,
  Copy,
  Calendar,
  Clock,
  FileText,
} from 'lucide-react';
import api from '../lib/api';
import { useAuth } from '../context/AuthContext';
import {
  isValidEmail,
  normalizeEmail,
  EMAIL_ERROR_MESSAGE,
  getPasswordStrength,
  STRONG_PASSWORD_MESSAGE,
} from '../lib/validation';
import { PublicShell } from '../components/PublicShell';
import { AuthSplitLayout } from '../components/auth/AuthSplitLayout';

export const LandingPage: React.FC = () => {
  const { switchDemoRole } = useAuth();
  const navigate = useNavigate();
  const [kpis, setKpis] = useState<any>(null);
  const [demoEnabled, setDemoEnabled] = useState(false);
  const [loadingRole, setLoadingRole] = useState<string | null>(null);

  useEffect(() => {
    // Public stats endpoint — works for unauthenticated landing visitors.
    // Authenticated SuperAdmin sessions can still use /overview via the CMS.
    api
      .get('/api/superadmin/public-stats')
      .then((res) => {
        setKpis(res.data.kpis);
        setDemoEnabled(Boolean(res.data?.demo_enabled));
      })
      .catch(() => {});
  }, []);

  const launchRole = async (role: 'student' | 'parent', target: string) => {
    setLoadingRole(role);
    try {
      await switchDemoRole(role).catch((err) => {
        console.warn('switchDemoRole error:', err);
      });
      navigate(target);
    } catch (err) {
      console.error('launchRole navigation error:', err);
      navigate(target);
    } finally {
      setLoadingRole(null);
    }
  };

  return (
    <PublicShell>
      <div className="space-y-10">
      {/* Hero Banner */}
      <div className="relative overflow-hidden rounded-3xl glass-panel p-8 sm:p-12">
        <div className="max-w-3xl space-y-5">
          <h1 className="text-3xl sm:text-5xl font-extrabold tracking-tight text-white leading-tight">
            One-to-One Socratic AI Mentorship & CBT Preparation for{' '}
            <span className="text-gradient-lavender">
              JEE Main, JEE Advanced, NEET & MHT-CET
            </span>
          </h1>
          <p className="text-slate-300 text-base sm:text-lg leading-relaxed">
            Powered by real syllabus micro-topic state machines, 20+ years of LaTeX PYQs,
            Vision OCR, Server-Sent Events (SSE) doubt streaming, automated Error Notebooks,
            Bilingual Parent Insights, and a live SuperAdmin Governance CMS.
          </p>

          {/* Role-based login entrances — credentials are verified by the
              backend; no account is ever logged in automatically. */}
          <div className="pt-3 flex flex-wrap gap-3">
            <Link
              to="/login?role=student"
              className="flex items-center gap-2 px-5 py-3 rounded-xl bg-sky-500 hover:bg-sky-400 text-slate-950 font-bold text-sm shadow-lg shadow-sky-500/20 transition-all cursor-pointer"
            >
              <GraduationCap className="w-4 h-4" />
              Student Login
              <ArrowRight className="w-4 h-4" />
            </Link>

            <Link
              to="/login?role=parent"
              className="flex items-center gap-2 px-5 py-3 rounded-xl bg-emerald-500 hover:bg-emerald-400 text-slate-950 font-bold text-sm shadow-lg shadow-emerald-500/20 transition-all cursor-pointer"
            >
              <Users className="w-4 h-4" />
              Parent Login
            </Link>

            <Link
              to="/superadmin/login"
              className="flex items-center gap-2 px-5 py-3 rounded-xl bg-amber-500 hover:bg-amber-400 text-slate-950 font-bold text-sm shadow-lg shadow-amber-500/20 transition-all cursor-pointer"
            >
              <ShieldCheck className="w-4 h-4" />
              SuperAdmin Login
            </Link>
          </div>

          {/* Demo shortcuts exist only in development builds when backend demo seeding
              is enabled — Vite drops this block from production bundles. */}
          {Boolean((import.meta as any).env?.DEV) && demoEnabled && (
            <div className="pt-2 flex flex-wrap items-center gap-2 text-xs">
              <span className="text-slate-500 font-semibold uppercase tracking-wider text-[10px]">
                Dev demo access:
              </span>
              <button
                onClick={() => launchRole('student', '/student/dashboard')}
                disabled={!!loadingRole}
                className="px-3 py-1.5 rounded-lg bg-slate-800 hover:bg-slate-700 text-sky-300 font-semibold disabled:opacity-50 cursor-pointer"
              >
                {loadingRole === 'student' ? 'Loading…' : 'Demo Student'}
              </button>
              <button
                onClick={() => launchRole('parent', '/parent/dashboard')}
                disabled={!!loadingRole}
                className="px-3 py-1.5 rounded-lg bg-slate-800 hover:bg-slate-700 text-emerald-300 font-semibold disabled:opacity-50 cursor-pointer"
              >
                {loadingRole === 'parent' ? 'Loading…' : 'Demo Parent'}
              </button>
            </div>
          )}
        </div>
      </div>

      {/* Live Telemetry Bar from Backend */}
      <div className="grid grid-cols-2 sm:grid-cols-3 lg:grid-cols-6 gap-4">
        {[
          { label: 'Syllabus Micro-Topics', value: kpis?.syllabus_micro_topics ?? '—', accent: 'text-sky-400' },
          { label: 'Curated LaTeX PYQs', value: kpis?.total_pyq_questions ?? '—', accent: 'text-emerald-400' },
          { label: 'Formula Flashcards', value: kpis?.total_flashcards ?? '—', accent: 'text-indigo-400' },
          { label: 'NCERT Line Modules', value: kpis?.total_ncert_modules ?? '—', accent: 'text-amber-400' },
          { label: 'IIT/NIT/AIIMS Cutoffs', value: kpis?.total_colleges_tracked ?? 17, accent: 'text-purple-400' },
          { label: 'Active Students', value: kpis?.total_students ?? 10, accent: 'text-rose-400' },
        ].map((stat) => (
          <div
            key={stat.label}
            className="p-4 rounded-2xl glass-panel text-center"
          >
            <div className={`text-2xl font-extrabold font-mono ${stat.accent}`}>
              {stat.value}
            </div>
            <div className="text-xs text-slate-400 mt-1 font-medium">{stat.label}</div>
          </div>
        ))}
      </div>

      {/* 3 Role Portals Breakdown */}
      <div className="grid md:grid-cols-3 gap-6">
        <div className="p-6 rounded-2xl glass-panel flex flex-col justify-between space-y-4 transition-all duration-200 hover:-translate-y-1 hover:border-[var(--color-primary-variant)]/40">
          <div className="space-y-3">
            <div className="w-10 h-10 rounded-xl bg-sky-500/15 border border-sky-500/30 flex items-center justify-center text-sky-400">
              <Bot className="w-5 h-5" />
            </div>
            <h3 className="text-lg font-bold text-white">Student Portal</h3>
            <ul className="space-y-2 text-xs text-slate-300">
              <li className="flex items-center gap-2">
                <CheckCircle2 className="w-3.5 h-3.5 text-sky-400 shrink-0" />
                Hermes 1-to-1 Socratic AI Mentor (11 Indian languages) & Concept Wall
              </li>
              <li className="flex items-center gap-2">
                <CheckCircle2 className="w-3.5 h-3.5 text-sky-400 shrink-0" />
                Chapter-wise PYQ Bank (MCQ + Virtual NAT Keypad) & NEET NCERT Hub
              </li>
              <li className="flex items-center gap-2">
                <CheckCircle2 className="w-3.5 h-3.5 text-sky-400 shrink-0" />
                2-Step Custom Test Generator & Fullscreen NTA CBT Exam Interface
              </li>
              <li className="flex items-center gap-2">
                <CheckCircle2 className="w-3.5 h-3.5 text-sky-400 shrink-0" />
                3D Flip Flashcards, Smart/Error Notebooks & Rank Predictor
              </li>
            </ul>
          </div>
          <Link
            to="/login?role=student"
            className="block w-full py-2.5 rounded-xl bg-sky-500/15 hover:bg-sky-500/25 border border-sky-500/30 text-sky-300 text-xs font-bold text-center"
          >
            Student Login →
          </Link>
        </div>

        <div className="p-6 rounded-2xl glass-panel flex flex-col justify-between space-y-4 transition-all duration-200 hover:-translate-y-1 hover:border-[var(--color-primary-variant)]/40">
          <div className="space-y-3">
            <div className="w-10 h-10 rounded-xl bg-emerald-500/15 border border-emerald-500/30 flex items-center justify-center text-emerald-400">
              <Users className="w-5 h-5" />
            </div>
            <h3 className="text-lg font-bold text-white">Parent Portal</h3>
            <ul className="space-y-2 text-xs text-slate-300">
              <li className="flex items-center gap-2">
                <CheckCircle2 className="w-3.5 h-3.5 text-emerald-400 shrink-0" />
                7-Day Consistency Overview & Real-Time Attention Flags
              </li>
              <li className="flex items-center gap-2">
                <CheckCircle2 className="w-3.5 h-3.5 text-emerald-400 shrink-0" />
                Bilingual Daily & Weekly Progress Summaries (English / हिंदी / मराठी)
              </li>
              <li className="flex items-center gap-2">
                <CheckCircle2 className="w-3.5 h-3.5 text-emerald-400 shrink-0" />
                Child Assignment Tracking with 6-Character Join Codes
              </li>
              <li className="flex items-center gap-2">
                <CheckCircle2 className="w-3.5 h-3.5 text-emerald-400 shrink-0" />
                Progress Analytics, Results Viewer & Razorpay Subscription Billing
              </li>
            </ul>
          </div>
          <Link
            to="/login?role=parent"
            className="block w-full py-2.5 rounded-xl bg-emerald-500/15 hover:bg-emerald-500/25 border border-emerald-500/30 text-emerald-300 text-xs font-bold text-center"
          >
            Parent Login →
          </Link>
        </div>

        <div className="p-6 rounded-2xl glass-panel flex flex-col justify-between space-y-4 transition-all duration-200 hover:-translate-y-1 hover:border-[var(--color-primary-variant)]/40">
          <div className="space-y-3">
            <div className="w-10 h-10 rounded-xl bg-amber-500/15 border border-amber-500/30 flex items-center justify-center text-amber-400">
              <ShieldCheck className="w-5 h-5" />
            </div>
            <h3 className="text-lg font-bold text-white">SuperAdmin Governance</h3>
            <ul className="space-y-2 text-xs text-slate-300">
              <li className="flex items-center gap-2">
                <CheckCircle2 className="w-3.5 h-3.5 text-amber-400 shrink-0" />
                Platform-Wide Telemetry, Revenue & Service Health Monitoring
              </li>
              <li className="flex items-center gap-2">
                <CheckCircle2 className="w-3.5 h-3.5 text-amber-400 shrink-0" />
                User & Subscription Directory + 1-Click Concept Wall Unlock
              </li>
              <li className="flex items-center gap-2">
                <CheckCircle2 className="w-3.5 h-3.5 text-amber-400 shrink-0" />
                Live PYQ Question Bank CMS with KaTeX Equation Preview
              </li>
              <li className="flex items-center gap-2">
                <CheckCircle2 className="w-3.5 h-3.5 text-amber-400 shrink-0" />
                JoSAA/MCC Cutoff Editor, Syllabus Seeding & Audit Trail
              </li>
            </ul>
          </div>
          <Link
            to="/superadmin/login"
            className="block w-full py-2.5 rounded-xl bg-amber-500/15 hover:bg-amber-500/25 border border-amber-500/30 text-amber-300 text-xs font-bold text-center"
          >
            SuperAdmin Login →
          </Link>
        </div>
      </div>
      </div>
    </PublicShell>
  );
};

interface AvailableExamOption {
  examType: string;
  label: string;
  subjects: string[];
  availableDates: string[];
}

const FALLBACK_EXAMS: AvailableExamOption[] = [
  {
    examType: 'JEE_MAIN',
    label: 'JEE MAIN',
    subjects: ['Physics', 'Chemistry', 'Mathematics'],
    availableDates: ['2027-01-24', '2027-04-15'],
  },
  {
    examType: 'JEE_ADVANCED',
    label: 'JEE ADVANCED',
    subjects: ['Physics', 'Chemistry', 'Mathematics'],
    availableDates: ['2027-05-25'],
  },
  {
    examType: 'NEET',
    label: 'NEET',
    subjects: ['Physics', 'Chemistry', 'Biology'],
    availableDates: ['2027-05-05'],
  },
  {
    examType: 'MHT_CET',
    label: 'MHT-CET',
    subjects: ['Physics', 'Chemistry', 'Mathematics'],
    availableDates: ['2027-05-10', '2027-05-15'],
  },
];

/**
 * Distributes 100% across a exam's subjects in slider-compatible (5% step)
 * weights. Biology-heavy exams (NEET) weight Biology at 50%; the classic
 * PCM pattern uses 35/30/35.
 */
function weightsForSubjects(subjects: string[]): Record<string, number> {
  const prefs: Record<string, number> = { Physics: 35, Chemistry: 30, Mathematics: 35, Biology: 50 };
  if (subjects.length === 0) return { Physics: 35, Chemistry: 30, Mathematics: 35 };
  if (subjects.length === 3 && subjects.some((s) => s.toLowerCase() === 'biology')) {
    return { Physics: 25, Chemistry: 25, Biology: 50 };
  }
  const known = subjects.filter((s) => prefs[s] !== undefined);
  const unknown = subjects.filter((s) => prefs[s] === undefined);
  if (known.length === 0) {
    const w: Record<string, number> = {};
    const base = Math.floor(100 / subjects.length / 5) * 5;
    subjects.forEach((s) => {
      w[s] = base;
    });
    w[subjects[0]] += 100 - base * subjects.length;
    return w;
  }
  const weights: Record<string, number> = {};
  unknown.forEach((s) => {
    weights[s] = 5;
  });
  const remaining = 100 - unknown.length * 5;
  const prefSum = known.reduce((acc, s) => acc + prefs[s], 0);
  known.forEach((s) => {
    weights[s] = Math.round(((prefs[s] / prefSum) * remaining) / 5) * 5;
  });
  const total = Object.values(weights).reduce((a, b) => a + b, 0);
  weights[known[0]] += 100 - total;
  return weights;
}

/** Valid Indian mobile: exactly 10 digits starting 6-9 (the +91 part is fixed). */
const isValidIndianMobile = (digits: string): boolean => /^[6-9]\d{9}$/.test(digits);

/** Formats FastAPI error envelopes, including 422 field-level validation details. */
function extractApiError(err: any, fallback: string): string {  const data = err?.response?.data;
  const fieldErrors = data?.error?.details?.errors;
  if (Array.isArray(fieldErrors) && fieldErrors.length > 0) {
    return fieldErrors
      .map((fe: any) => {
        const field = Array.isArray(fe?.loc) ? String(fe.loc[fe.loc.length - 1]) : 'field';
        return `${field}: ${fe?.msg || 'invalid value'}`;
      })
      .join(' • ');
  }
  return data?.error?.message || data?.detail || data?.message || fallback;
}

const PasswordStrengthPopup: React.FC<{ password: string; visible: boolean; label?: string }> = ({
  password,
  visible,
  label = 'Set strong password',
}) => {
  if (!visible) return null;
  const s = getPasswordStrength(password);
  const badgeStyle = s.isStrong
    ? 'bg-emerald-500/20 text-emerald-300 border-emerald-500/40'
    : s.label === 'Fair'
    ? 'bg-amber-500/20 text-amber-300 border-amber-500/40'
    : 'bg-rose-500/20 text-rose-300 border-rose-500/40';
  const rules = [
    { ok: s.minLength, text: 'At least 8 characters' },
    { ok: s.uppercase, text: 'At least 1 uppercase letter (A–Z)' },
    { ok: s.lowercase, text: 'At least 1 lowercase letter (a–z)' },
    { ok: s.number, text: 'At least 1 number (0–9)' },
    { ok: s.special, text: 'At least 1 special character (!@#$%)' },
  ];
  return (
    <div
      role="status"
      aria-live="polite"
      className="mt-2 p-3 rounded-xl bg-slate-900/95 border border-sky-500/40 shadow-xl text-[11px] space-y-1.5 z-20"
    >
      <div className="flex items-center justify-between gap-2">
        <span className="font-bold text-sky-300">{label}</span>
        <span className={`px-2 py-0.5 rounded-full text-[10px] font-bold border ${badgeStyle}`}>
          {s.label}
        </span>
      </div>
      <div className="grid grid-cols-1 sm:grid-cols-2 gap-1">
        {rules.map((r) => (
          <div key={r.text} className={r.ok ? 'text-emerald-400' : 'text-slate-400'}>
            {r.ok ? '✓' : '•'} {r.text}
          </div>
        ))}
      </div>
    </div>
  );
};

export const AuthAndOnboardingPage: React.FC<{ initialTab?: 'login' | 'register' | 'onboarding' }> = ({  initialTab = 'login',
}) => {
  const { session, loginWithSession } = useAuth();
  const navigate = useNavigate();
  const location = useLocation();
  const logoutState = (location.state || {}) as { loggedOut?: boolean; tab?: string };
  // Role deep-link from the landing page (?role=student|parent) — selects
  // the matching login tab; the role itself is never taken from the URL,
  // only which form to display.
  const roleParam = new URLSearchParams(location.search).get('role');
  const logoutNoticeRole = (() => {
    try {
      return sessionStorage.getItem('eklavya_logout_notice');
    } catch {
      return null;
    }
  })();
  const [mode, setMode] = useState<'student_login' | 'parent_login' | 'parent_register' | 'verification' | 'onboarding'>(
    roleParam === 'parent'
      ? 'parent_login'
      : roleParam === 'student'
      ? 'student_login'
      : logoutState.tab === 'parent' || logoutNoticeRole === 'parent'
      ? 'parent_login'
      : initialTab === 'register'
      ? 'parent_register'
      : initialTab === 'onboarding'
      ? 'onboarding'
      : 'student_login'
  );

  // Landing-page role buttons navigate to /login?role=X while this page may
  // already be mounted — follow the param when it changes.
  useEffect(() => {
    if (roleParam === 'parent') setMode('parent_login');
    else if (roleParam === 'student') setMode('student_login');
  }, [roleParam]);

  // Form states
  const [username, setUsername] = useState('');
  const [studentDisplayName, setStudentDisplayName] = useState('');
  const [showPassword, setShowPassword] = useState(false);
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const [name, setName] = useState('');
  const [phone, setPhone] = useState('');

  // Verification state (Phase 05 §3.3 & §7.3)
  const [verifyType, setVerifyType] = useState<'email' | 'phone'>('email');
  const [verifyTarget, setVerifyTarget] = useState('');
  const [verifyCode, setVerifyCode] = useState('');
  const [devCode, setDevCode] = useState<string | null>(null);
  const [verifyCooldown, setVerifyCooldown] = useState(0);
  // Register ↔ Verify linking: where to send the user after a successful
  // verification, and whether the verify screen was reached via registration.
  const [postVerifyAction, setPostVerifyAction] = useState<
    { type: 'onboarding' } | { type: 'dashboard' } | { type: 'login' } | null
  >(null);
  const [verificationFromRegister, setVerificationFromRegister] = useState(false);

  useEffect(() => {
    if (verifyCooldown > 0) {
      const timer = setTimeout(() => setVerifyCooldown((c) => c - 1), 1000);
      return () => clearTimeout(timer);
    }
  }, [verifyCooldown]);

  const sendVerificationCode = async (type: 'email' | 'phone', target: string) => {
    setSubmitting(true);
    setErrorMsg(null);
    setStatusMsg(null);
    try {
      if (type === 'email') {
        const res = await api.post('/api/verify/email/send', { email: normalizeEmail(target) });
        setStatusMsg(res.data?.message || 'Verification email sent!');
        if (res.data?.code) setDevCode(res.data.code);
      } else {
        const res = await api.post('/api/verify/phone/send', { phone: target.trim() });
        setStatusMsg(res.data?.message || 'OTP sent successfully!');
        if (res.data?.otp) setDevCode(res.data.otp);
      }
      setVerifyCooldown(60);
    } catch (err: any) {
      setErrorMsg(
        err?.response?.data?.error?.message ||
        err?.response?.data?.detail ||
        err?.response?.data?.message ||
        'Failed to send verification code'
      );
    } finally {
      setSubmitting(false);
    }
  };

  const handleSendVerification = () => sendVerificationCode(verifyType, verifyTarget);

  // Routes a freshly registered parent into the linked verification step,
  // auto-sending the email code so register and verify work as one flow.
  const startLinkedVerification = (action: { type: 'onboarding' } | { type: 'dashboard' }) => {
    setVerifyType('email');
    setVerifyTarget(email);
    setVerifyCode('');
    setDevCode(null);
    setVerificationFromRegister(true);
    setPostVerifyAction(action);
    setMode('verification');
    void sendVerificationCode('email', email);
  };

  const handleSkipVerification = () => {
    const action = postVerifyAction;
    setPostVerifyAction(null);
    setVerificationFromRegister(false);
    if (action?.type === 'dashboard') {
      navigate('/parent/dashboard');
    } else if (action?.type === 'onboarding') {
      setMode('onboarding');
      setStep(1);
    } else {
      setMode('parent_login');
    }
  };

  const handleConfirmVerification = async (e: React.FormEvent) => {
    e.preventDefault();
    setSubmitting(true);
    setErrorMsg(null);
    setStatusMsg(null);
    try {
      if (verifyType === 'email') {
        const res = await api.post('/api/verify/email/confirm', { email: normalizeEmail(verifyTarget), code: verifyCode.trim().toUpperCase() });
        setStatusMsg(res.data?.message || 'Email verified successfully!');
      } else {
        const res = await api.post('/api/verify/phone/confirm', { phone: verifyTarget.trim(), otp: verifyCode.trim() });
        setStatusMsg(res.data?.message || 'Phone verified successfully!');
      }
      if (postVerifyAction) {
        const action = postVerifyAction;
        setPostVerifyAction(null);
        setVerificationFromRegister(false);
        setTimeout(() => {
          if (action.type === 'onboarding') {
            setStatusMsg('Verified! Continuing to 3-Step Onboarding...');
            setMode('onboarding');
            setStep(1);
          } else if (action.type === 'dashboard') {
            navigate('/parent/dashboard');
          } else {
            setStatusMsg('Verified! Please sign in with your credentials.');
            setMode('parent_login');
          }
        }, 900);
      }
    } catch (err: any) {
      setErrorMsg(
        err?.response?.data?.error?.message ||
        err?.response?.data?.detail ||
        err?.response?.data?.message ||
        'Invalid or expired verification code — request a fresh code and try again.'
      );
    } finally {
      setSubmitting(false);
    }
  };

  // Onboarding 3-Step state — ids come from registration or the authenticated
  // session; never a hardcoded demo identity.
  const [step, setStep] = useState(1);
  const [parentId, setParentId] = useState('');
  const [childId, setChildId] = useState('');

  // When a real parent is logged in, the onboarding wizard operates on THEIR
  // account — never the demo parent (ownership checks would 403 every call).
  useEffect(() => {
    if (session?.role === 'parent' && session?.parent_id) {
      setParentId(session.parent_id);
      if (session?.child_id || session?.studentId) {
        setChildId(session.child_id || session.studentId || '');
      }
    }
  }, [session?.role, session?.parent_id]);

  // GAP-022: resume exactly at the first incomplete onboarding step from the
  // server's persisted status — a refresh must not reset wizard progress.
  // Runs once per parent identity; later step navigation is user-driven.
  const onboardingResumeAttempted = useRef<string | null>(null);
  useEffect(() => {
    if (mode !== 'onboarding' || !parentId) return;
    if (onboardingResumeAttempted.current === parentId) return;
    onboardingResumeAttempted.current = parentId;
    let cancelled = false;
    api
      .get(`/api/onboarding/status?parent_id=${encodeURIComponent(parentId)}`)
      .then((res) => {
        if (cancelled) return;
        const s = res.data || {};
        if (s.onboarding_complete) {
          setStep(3);
          setStatusMsg('Onboarding is already complete for this account.');
        } else if (!s.preferences_completed) {
          setStep(1);
        } else if (!s.child_profile_completed) {
          setStep(2);
        } else {
          setStep(3);
        }
      })
      .catch(() => {
        // Status is a convenience — the wizard still works from local state.
      });
    return () => {
      cancelled = true;
    };
  }, [mode, parentId]);
  const [language, setLanguage] = useState('en');
  const [childName, setChildName] = useState('');
  const [childEmail, setChildEmail] = useState('');
  const [childEmailTouched, setChildEmailTouched] = useState(false);
  const [parentPasswordFocused, setParentPasswordFocused] = useState(false);
  const [childPasswordFocused, setChildPasswordFocused] = useState(false);
  const [childGrade, setChildGrade] = useState(12);
  const [examType, setExamType] = useState('JEE_MAIN');  const [onboardingExamDate, setOnboardingExamDate] = useState(() => {
    const d = new Date(Date.now() + 35 * 86400000);
    return d.toISOString().split('T')[0];
  });
  const [onboardingWeights, setOnboardingWeights] = useState<Record<string, number>>({
    Physics: 35,
    Chemistry: 30,
    Mathematics: 35,
  });
  const [onboardingSuccessResponse, setOnboardingSuccessResponse] = useState<any | null>(null);

  // Available target exams loaded from GET /api/onboarding/exams/available
  // (FR-J1-5). Falls back to a static list if the endpoint is unreachable.
  const [availableExams, setAvailableExams] = useState<AvailableExamOption[]>(FALLBACK_EXAMS);

  useEffect(() => {
    if (mode !== 'onboarding') return;
    let cancelled = false;
    api
      .get('/api/onboarding/exams/available')
      .then((res) => {
        const exams = res.data?.exams;
        if (cancelled || !Array.isArray(exams) || exams.length === 0) return;
        setAvailableExams(
          exams.map((ex: any) => ({
            examType: ex.exam_type,
            label: String(ex.exam_name || ex.exam_type).toUpperCase(),
            subjects:
              Array.isArray(ex.subjects) && ex.subjects.length > 0
                ? ex.subjects
                : ['Physics', 'Chemistry', 'Mathematics'],
            availableDates: Array.isArray(ex.available_dates) ? ex.available_dates : [],
          }))
        );
      })
      .catch(() => {
        // Keep the fallback exam list when the backend is unreachable.
      });
    return () => {
      cancelled = true;
    };
  }, [mode]);
  const [includeChild, setIncludeChild] = useState(true);
  const [childAge, setChildAge] = useState(17);
  const [childLevel, setChildLevel] = useState<'beginner' | 'intermediate' | 'advanced'>('intermediate');
  const [childPassword, setChildPassword] = useState('');
  // GAP-030: the child password is always parent-entered (registration form or
  // the onboarding wizard step 2) — a reusable hardcoded credential is never
  // used or pre-filled.
  const [statusMsg, setStatusMsg] = useState<string | null>(
    logoutState.loggedOut || logoutNoticeRole ? 'Logged out successfully.' : null
  );
  useEffect(() => {
    try {
      sessionStorage.removeItem('eklavya_logout_notice');
    } catch {}
  }, []);
  const [errorMsg, setErrorMsg] = useState<string | null>(null);
  const [showLoginShortcut, setShowLoginShortcut] = useState(false);
  // Email format validation (student + parent login): the error appears near
  // the field after blur/submit, and submission stays disabled while invalid.
  const [emailTouched, setEmailTouched] = useState(false);
  const [phoneTouched, setPhoneTouched] = useState(false);
  const [submitting, setSubmitting] = useState(false);
  const [showForgotPasswordGap3, setShowForgotPasswordGap3] = useState(false);
  // Parent password recovery (OTP-based, /api/auth/password/*)
  const [resetCode, setResetCode] = useState('');
  const [resetNewPassword, setResetNewPassword] = useState('');
  const [resetDevCode, setResetDevCode] = useState<string | null>(null);
  const [resetMsg, setResetMsg] = useState<string | null>(null);
  const [resetErr, setResetErr] = useState<string | null>(null);
  const [resetBusy, setResetBusy] = useState(false);
  const [resetDone, setResetDone] = useState(false);

  const handleSendResetCode = async () => {
    const isStudent = mode === 'student_login';
    if (isStudent) {
      if (!username.trim()) {
        setResetErr('Enter your student username or email first.');
        return;
      }
    } else if (!isValidEmail(email)) {
      setResetErr(EMAIL_ERROR_MESSAGE);
      return;
    }
    setResetBusy(true);
    setResetErr(null);
    setResetMsg(null);
    try {
      const res = isStudent
        ? await api.post('/api/auth/password/forgot/child', { username: username.trim() })
        : await api.post('/api/auth/password/forgot', { email: normalizeEmail(email) });
      setResetMsg(res.data?.message || 'Reset code sent.');
      if (res.data?.code) setResetDevCode(res.data.code);
    } catch (err: any) {
      setResetErr(extractApiError(err, 'Failed to send reset code'));
    } finally {
      setResetBusy(false);
    }
  };

  const handleResetPassword = async () => {
    const isStudent = mode === 'student_login';
    setResetBusy(true);
    setResetErr(null);
    try {
      const res = isStudent
        ? await api.post('/api/auth/password/reset/child', {
            username: username.trim(),
            code: resetCode.trim().toUpperCase(),
            new_password: resetNewPassword,
          })
        : await api.post('/api/auth/password/reset', {
            email: normalizeEmail(email),
            code: resetCode.trim().toUpperCase(),
            new_password: resetNewPassword,
          });
      setResetMsg(res.data?.message || 'Password updated. Please log in with your new password.');
      setResetDone(true);
      setPassword('');
    } catch (err: any) {
      setResetErr(extractApiError(err, 'Failed to reset password'));
    } finally {
      setResetBusy(false);
    }
  };

  const handleAuthSubmit = async (e: React.FormEvent) => {
    e.preventDefault();
    setSubmitting(true);
    setErrorMsg(null);
    setStatusMsg(null);

    try {
      if (mode === 'student_login') {
        if (!isValidEmail(username)) {
          setEmailTouched(true);
          setSubmitting(false);
          return;
        }
        const payload: any = { email: normalizeEmail(username), password };
        if (studentDisplayName && studentDisplayName.trim()) {
          payload.name = studentDisplayName.trim();
        }
        const res = await api.post('/api/auth/login/child', payload);
        loginWithSession({
          token: res.data.token,
          refresh_token: res.data.refresh_token,
          role: 'student',
          name: res.data.name || studentDisplayName || username,
          username: res.data.username || username,
          student_id: res.data.student_id || res.data.child_id,
          child_id: res.data.child_id || res.data.student_id,
        });
        navigate('/student/dashboard');
        return;
      }

      if (mode === 'parent_login') {
        if (!isValidEmail(email)) {
          setEmailTouched(true);
          setSubmitting(false);
          return;
        }
        const res = await api.post('/api/auth/login/email', { email: normalizeEmail(email), password });
        // Only attach a child the parent actually owns — stuffing the demo
        // child here makes a new parent's dashboard load someone else's data.
        // NOTE: authenticate this follow-up call with the JUST-ISSUED token —
        // the new session is not installed in storage yet, so the interceptor
        // would otherwise attach the previous session's token (403s).
        let resolvedChildId: string | undefined;
        try {
          const childRes = await api.get(
            `/api/parent/children?parent_id=${encodeURIComponent(res.data.parent_id)}`,
            { headers: { Authorization: `Bearer ${res.data.token}` } }
          );
          if (Array.isArray(childRes.data) && childRes.data[0]?.child_id) {
            resolvedChildId = childRes.data[0].child_id;
          }
        } catch {}
        loginWithSession({
          token: res.data.token,
          refresh_token: res.data.refresh_token,
          role: 'parent',
          name: res.data.name || email.split('@')[0],
          email: res.data.email,
          parent_id: res.data.parent_id,
          child_id: resolvedChildId,
          student_id: resolvedChildId,
        });
        navigate('/parent/dashboard');
        return;
      }

      if (mode === 'parent_register') {
        // Client-side checks mirroring the backend schema, so users get a
        // clear message instead of a bare 422 from the server.
        if (name.trim().length < 2) {
          setErrorMsg('Please enter the parent full name (at least 2 characters).');
          setSubmitting(false);
          return;
        }
        if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email.trim())) {
          setErrorMsg('Please enter a valid parent email address.');
          setSubmitting(false);
          return;
        }
        if (!getPasswordStrength(password).isStrong) {
          setParentPasswordFocused(true);
          setErrorMsg(STRONG_PASSWORD_MESSAGE);
          setSubmitting(false);
          return;
        }
        if (includeChild) {
          if (childName.trim().length < 2) {
            setErrorMsg("Please enter the child's full name (at least 2 characters).");
            setSubmitting(false);
            return;
          }
          if (!isValidEmail(childEmail)) {
            setChildEmailTouched(true);
            setErrorMsg('Please enter a valid student email ID.');
            setSubmitting(false);
            return;
          }
          if (!getPasswordStrength(childPassword).isStrong || childPassword.length > 50) {
            setChildPasswordFocused(true);
            setErrorMsg('Student password: ' + STRONG_PASSWORD_MESSAGE);
            setSubmitting(false);
            return;
          }
          if (childAge < 14 || childAge > 19) {
            setErrorMsg("Child's age must be between 14 and 19 years.");
            setSubmitting(false);
            return;
          }
        }
        if (!isValidIndianMobile(phone)) {
          setPhoneTouched(true);
          setErrorMsg('Enter a valid 10-digit mobile number (starts with 6, 7, 8 or 9).');
          setSubmitting(false);
          return;
        }
        const res = await api.post('/api/auth/register/simple', {
          name,
          email_address: normalizeEmail(email),
          password,
          repeat_password: password,
          mobile_number: `+91${phone}`,
        });
        const newPid = res.data.parent_id;
        if (!newPid) {
          setErrorMsg('Registration succeeded but the server did not return an account id. Please log in.');
          setSubmitting(false);
          return;
        }
        setParentId(newPid);

        // Registration does not issue a session token — authenticate with the
        // same credentials so the child/exam/seed calls below carry a real
        // parent JWT instead of an invalid placeholder.
        let parentToken: string | undefined;
        let parentRefreshToken: string | undefined;
        try {
          const loginRes = await api.post('/api/auth/login/email', { email, password });
          parentToken = loginRes.data.token;
          parentRefreshToken = loginRes.data.refresh_token;
          loginWithSession({
            token: parentToken,
            refresh_token: parentRefreshToken,
            role: 'parent',
            name,
            email,
            parent_id: loginRes.data.parent_id || newPid,
          });
        } catch (loginErr) {
          console.warn('Post-registration auto-login failed:', loginErr);
        }

        if (includeChild) {
          let newChildId = '';
          try {
            const childRes = await api.post(`/api/onboarding/child?parent_id=${encodeURIComponent(newPid)}`, {
              name: childName.trim(),
              age: Number(childAge),
              grade: Number(childGrade),
              current_level: childLevel,
              username: normalizeEmail(childEmail),
              password: childPassword,
            });
            if (childRes.data?.child_id) {
              newChildId = childRes.data.child_id;
              setChildId(newChildId);
            }
          } catch (childErr: any) {
            const detail = extractApiError(childErr, 'Child profile creation failed');
            setErrorMsg(
              `Parent account created, but the child profile failed: ${detail} You can add the child later from the parent dashboard.`
            );
            setSubmitting(false);
            return;
          }
          if (!newChildId) {
            setErrorMsg(
              'Parent account created, but the server did not return a child id. Please add the child from the parent dashboard.'
            );
            setSubmitting(false);
            return;
          }

          try {
            // MHT_CET_PCB is a UI-only stream choice — the backend exam type
            // is MHT_CET with PCB subject weights.
            const backendExamType = examType === 'MHT_CET_PCB' ? 'MHT_CET' : examType;
            const examDate =
              backendExamType === 'MHT_CET' ? '2027-05-10T00:00:00Z' : '2027-01-24T00:00:00Z';
            await api.post(`/api/onboarding/exam/select?parent_id=${encodeURIComponent(newPid)}&child_id=${encodeURIComponent(newChildId)}`, {
              exam_type: backendExamType,
              exam_date: examDate,
              subject_preferences:
                examType === 'NEET' || examType === 'MHT_CET_PCB'
                  ? { Physics: 25, Chemistry: 25, Biology: 50 }
                  : { Physics: 35, Chemistry: 30, Mathematics: 35 },
            });
          } catch (examErr: any) {
            // GAP-022: a failed exam-selection step must be visible, not
            // silently swallowed — the account is usable and the parent can
            // finish exam selection from the dashboard.
            console.warn('Post-registration exam selection failed:', examErr);
            setErrorMsg(
              `Account created, but exam selection failed (${extractApiError(examErr, 'unknown error')}). You can complete it from the parent dashboard.`
            );
          }

          let seedWarning = '';
          try {
            await api.post('/api/hermes/admin/seed-topics');
          } catch (seedErr) {
            console.warn('Topic seeding failed:', seedErr);
            seedWarning = ' (Topic seeding failed — an admin can reseed later.)';
          }

          // GAP-022: never install a placeholder/non-JWT session. Without a
          // real login token the session stays unauthenticated and the user
          // is sent to log in with their new credentials.
          if (!parentToken) {
            setStatusMsg(
              `Parent account created and Child "${childName}" linked! Log in with your email and password to continue.${seedWarning}`
            );
            navigate('/login');
            return;
          }

          loginWithSession({
            token: parentToken,
            refresh_token: parentRefreshToken,
            role: 'parent',
            name: name,
            email: email,
            parent_id: newPid,
            child_id: newChildId,
            student_id: newChildId,
          });

          setStatusMsg(`Parent account created and Child "${childName}" linked successfully! Verify your email to finish setup.${seedWarning}`);
          startLinkedVerification({ type: 'dashboard' });
          return;
        }

        setStatusMsg(`Parent account created (${newPid})! Verify your email to continue onboarding.`);
        startLinkedVerification({ type: 'onboarding' });
        return;
      }
    } catch (err: any) {
      const msg = extractApiError(
        err,
        mode === 'parent_login' ? 'Incorrect email or password.' : 'Authentication failed'
      );
      setErrorMsg(msg);
      // Duplicate-email registration: offer a one-click jump to the login tab
      // with the email already filled in.
      setShowLoginShortcut(mode === 'parent_register' && /already exists/i.test(msg));
    } finally {
      setSubmitting(false);
    }
  };

  const handleOnboardingStep = async () => {
    if (!parentId) {
      setErrorMsg('Please register or log in as a parent first — onboarding runs on your authenticated parent account.');
      return;
    }
    setSubmitting(true);
    setErrorMsg(null);
    try {
      if (step === 1) {
        // GAP-022: a failed preferences step must block and surface the error
        // — never advance silently past a server-side failure.
        try {
          await api.post(`/api/onboarding/preferences?parent_id=${parentId}`, {
            language,
            email_notifications: true,
            sms_notifications: true,
            push_notifications: true,
            teaching_involvement: 'high',
          });
        } catch (err: any) {
          setErrorMsg(
            `Could not save preferences (${extractApiError(err, 'unknown error')}). Please try again.`
          );
          return;
        }
        setStep(2);
      } else if (step === 2) {
        // Client-side checks matching ChildProfileRequest — the server
        // rejects these with a bare 422 otherwise.
        if (childName.trim().length < 2) {
          setErrorMsg("Please enter the child's full name (at least 2 characters).");
          return;
        }
        if (!isValidEmail(childEmail)) {
          setChildEmailTouched(true);
          setErrorMsg('Please enter a valid student email ID.');
          return;
        }
        // GAP-030: the wizard child credential is parent-entered — never a
        // reusable hardcoded default.
        if (!getPasswordStrength(childPassword).isStrong) {
          setChildPasswordFocused(true);
          setErrorMsg('Student password: ' + STRONG_PASSWORD_MESSAGE);
          return;
        }
        let createdChildId = '';
        try {
          const res = await api.post(`/api/onboarding/child?parent_id=${parentId}`, {
            name: childName,
            age: 17,
            grade: childGrade,
            current_level: 'intermediate',
            username: normalizeEmail(childEmail),
            password: childPassword,
          });
          createdChildId = res.data?.child_id || '';
        } catch (err: any) {
          // GAP-030: a failed child step must block step 3 — the exam step
          // needs a real child ID.
          setErrorMsg(`Could not create the child profile (${extractApiError(err, 'unknown error')}). Please try again.`);
          return;
        }
        if (!createdChildId) {
          setErrorMsg('The server did not return a child id. Please try again.');
          return;
        }
        setChildId(createdChildId);
        setStep(3);
      } else if (step === 3) {
        const minDate = new Date(Date.now() + 30 * 86400000).toISOString().split('T')[0];
        if (!onboardingExamDate || onboardingExamDate < minDate) {
          setErrorMsg(`Exam date must be at least 30 days ahead (minimum: ${minDate}).`);
          setSubmitting(false);
          return;
        }
        const totalW = Object.values(onboardingWeights).reduce((a, b) => a + b, 0);
        if (totalW !== 100) {
          setErrorMsg(`Subject weights must sum to 100% (currently ${totalW}%). Please adjust sliders before continuing.`);
          setSubmitting(false);
          return;
        }

        const dateISO = onboardingExamDate.includes('T') ? onboardingExamDate : `${onboardingExamDate}T09:00:00Z`;
        const res = await api.post(
          `/api/onboarding/exam/select?parent_id=${encodeURIComponent(parentId)}&child_id=${encodeURIComponent(childId)}`,
          {
            exam_type: examType,
            exam_date: dateISO,
            subject_preferences: onboardingWeights,
          }
        );
        // GAP-022: seed failure is visible but non-blocking — exam selection
        // (the critical step) already succeeded.
        let seedWarning = '';
        try {
          await api.post('/api/hermes/admin/seed-topics');
        } catch (seedErr) {
          console.warn('Topic seeding failed:', seedErr);
          seedWarning = ' (Topic seeding failed — an admin can reseed later.)';
        }
        // Preserve a real registered parent's session (updating it with the
        // newly created child). GAP-022: never substitute the demo parent —
        // a mismatched session is left alone; AppShell sends it to login.
        if (session?.role === 'parent' && session?.token && session.parent_id === parentId) {
          loginWithSession({
            ...session,
            child_id: childId,
            student_id: childId,
          });
        }

        if (res.data?.diagnostic_test_id) {
          setOnboardingSuccessResponse(res.data);
          setStatusMsg(`Diagnostic test assigned and onboarding completed successfully!${seedWarning}`);
        } else {
          navigate('/parent/dashboard');
        }
      }
    } catch (err: any) {
      setErrorMsg(extractApiError(err, 'Onboarding step failed. Please try again.'));
    } finally {
      setSubmitting(false);
    }
  };

  const loginEmailValue = mode === 'student_login' ? username : email;
  const loginEmailInvalid = !isValidEmail(loginEmailValue);
  const showEmailError =
    emailTouched &&
    loginEmailInvalid &&
    (mode === 'student_login' || mode === 'parent_login' || mode === 'parent_register');
  const childEmailInvalid = !isValidEmail(childEmail);
  const showChildEmailError = childEmailTouched && childEmailInvalid;
  const registerPhoneInvalid = !isValidIndianMobile(phone);
  const showPhoneError = phoneTouched && registerPhoneInvalid;
  const registerFormInvalid =
    mode === 'parent_register' &&
    (name.trim().length < 2 ||
      loginEmailInvalid ||
      !getPasswordStrength(password).isStrong ||
      registerPhoneInvalid ||
      (includeChild &&
        (childName.trim().length < 2 ||
          childEmailInvalid ||
          !getPasswordStrength(childPassword).isStrong ||
          childPassword.length > 50 ||
          childAge < 14 ||
          childAge > 19)));

  return (
    <PublicShell>
      <AuthSplitLayout>
      <div className="p-6 sm:p-8 rounded-3xl soft-3d-card shadow-2xl space-y-6">
        <div className="flex items-center justify-between">
          <div>
            <h2 className="text-2xl font-extrabold text-white">
              {mode === 'onboarding' ? '3-Step Parent & Child Onboarding' : 'Sign In / Register'}
            </h2>
            <p className="text-xs text-slate-400 mt-1">
              Secure sign-in with role-based account protection
            </p>
          </div>
          <Link to="/" className="text-xs text-sky-400 hover:underline">
            ← Home
          </Link>
        </div>

        {/* Mode Selector Tabs (Admin has its own dedicated login page) */}
        <div className="grid grid-cols-5 gap-1 glass-well p-1.5 rounded-2xl text-xs font-semibold">
          {[
            { id: 'student_login', label: 'Student' },
            { id: 'parent_login', label: 'Parent' },
            { id: 'parent_register', label: 'Register' },
            { id: 'verification', label: 'Verify' },
            { id: 'onboarding', label: 'Onboard' },
          ].map((t) => (
            <button
              key={t.id}
              onClick={() => {
                setMode(t.id as any);
                setErrorMsg(null);
                setStatusMsg(null);
                setVerificationFromRegister(false);
                setPostVerifyAction(null);
                setShowLoginShortcut(false);
                setEmailTouched(false);
              }}
              className={`py-2.5 rounded-xl transition-all cursor-pointer ${
                mode === t.id ? 'bg-sky-500 text-slate-950 font-bold shadow-glow-purple' : 'text-slate-400 hover:text-white hover:bg-white/70'
              }`}
            >
              {t.label}
            </button>
          ))}
        </div>

        {statusMsg && (
          <div className="p-3 rounded-xl bg-emerald-500/15 border border-emerald-500/30 text-xs text-emerald-300">
            {statusMsg}
          </div>
        )}
        {errorMsg && (
          <div className="p-3 rounded-xl bg-rose-500/15 border border-rose-500/30 text-xs text-rose-300 space-y-2">
            <div>{errorMsg}</div>
            {showLoginShortcut && (
              <button
                type="button"
                onClick={() => {
                  setMode('parent_login');
                  setErrorMsg(null);
                  setShowLoginShortcut(false);
                }}
                className="px-3 py-1.5 rounded-lg bg-sky-500 hover:bg-sky-400 text-slate-950 font-bold cursor-pointer"
              >
                Go to Parent Login →
              </button>
            )}
          </div>
        )}

        {mode === 'verification' ? (
          <div className="space-y-4">
            {verificationFromRegister && (
              <div className="p-3 rounded-xl bg-sky-500/15 border border-sky-500/30 text-xs text-sky-300 flex items-start gap-2">
                <UserPlus className="w-4 h-4 shrink-0 mt-0.5" />
                <span>
                  Registration successful! We sent a verification code to{' '}
                  <span className="font-bold text-white">{verifyTarget}</span>. Enter it below to
                  continue
                  {postVerifyAction?.type === 'onboarding'
                    ? ' to onboarding'
                    : postVerifyAction?.type === 'dashboard'
                    ? ' to your parent dashboard'
                    : ''}
                  .
                </span>
              </div>
            )}
            <div className="flex gap-2">
              <button
                type="button"
                onClick={() => {
                  setVerifyType('email');
                  setVerifyTarget(email);
                  setDevCode(null);
                }}
                className={`flex-1 py-2.5 rounded-xl border text-xs font-bold transition-all cursor-pointer ${
                  verifyType === 'email' ? 'bg-[var(--color-primary)]/15 border-[var(--color-primary)] text-sky-300 shadow-sm' : 'glass-well border-[var(--color-glass-border)] text-slate-400'
                }`}
              >
                Email Code (6-Char)
              </button>
              <button
                type="button"
                onClick={() => {
                  setVerifyType('phone');
                  setVerifyTarget(phone);
                  setDevCode(null);
                }}
                className={`flex-1 py-2.5 rounded-xl border text-xs font-bold transition-all cursor-pointer ${
                  verifyType === 'phone' ? 'bg-[var(--color-primary)]/15 border-[var(--color-primary)] text-sky-300 shadow-sm' : 'glass-well border-[var(--color-glass-border)] text-slate-400'
                }`}
              >
                Phone OTP (6-Digit)
              </button>
            </div>

            <div>
              <label className="block text-xs font-semibold text-slate-300 mb-1">
                {verifyType === 'email' ? 'Parent Email Address' : 'Parent Mobile Number (+91)'}
              </label>
              <div className="flex gap-2">
                <input
                  type={verifyType === 'email' ? 'email' : 'text'}
                  value={verifyTarget}
                  onChange={(e) => setVerifyTarget(e.target.value)}
                  className="flex-1 px-4 py-2.5 rounded-xl bg-slate-950 border border-slate-800 text-sm text-white"
                />
                <button
                  type="button"
                  onClick={handleSendVerification}
                  disabled={submitting || verifyCooldown > 0}
                  className="px-4 py-2.5 rounded-xl bg-slate-800 hover:bg-slate-700 disabled:opacity-50 text-white text-xs font-bold shrink-0"
                >
                  {verifyCooldown > 0 ? `Resend (${verifyCooldown}s)` : 'Send Code'}
                </button>
              </div>
            </div>

            {devCode && (
              <div className="p-3 rounded-xl bg-indigo-950/40 border border-indigo-500/40 text-xs text-indigo-300 space-y-1">
                <div className="font-bold flex items-center gap-1.5 text-indigo-200">
                  <Cpu className="w-3.5 h-3.5" />
                  DEV ONLY — Verification Code Returned by Server:
                </div>
                <div className="font-mono text-base font-black tracking-widest text-white">
                  {devCode}
                </div>
              </div>
            )}

            <form onSubmit={handleConfirmVerification} className="space-y-4">
              <div>
                <label className="block text-xs font-semibold text-slate-300 mb-1">
                  Enter 6-Digit / Character Verification Code
                </label>
                <input
                  value={verifyCode}
                  onChange={(e) => setVerifyCode(e.target.value)}
                  placeholder={verifyType === 'email' ? 'e.g. 2LHYE4' : 'e.g. 693482'}
                  required
                  className="w-full px-4 py-3 rounded-xl glass-well text-base font-mono tracking-[0.35em] text-center font-bold text-white focus:outline-none focus:border-sky-500 focus:ring-2 focus:ring-[var(--color-focus-ring)]"
                />
              </div>

              <div className="flex gap-3">
                <button
                  type="submit"
                  disabled={submitting || !verifyCode.trim()}
                  className="flex-1 py-3 rounded-xl bg-sky-500 hover:bg-sky-400 disabled:opacity-50 text-slate-950 font-bold text-sm"
                >
                  {submitting ? 'Verifying...' : 'Confirm Verification →'}
                </button>
                <button
                  type="button"
                  onClick={handleSkipVerification}
                  className="px-4 py-3 rounded-xl bg-slate-800 hover:bg-slate-700 text-slate-300 text-xs font-bold"
                >
                  {postVerifyAction ? 'Skip for now →' : 'Skip to Login'}
                </button>
              </div>
            </form>

            <p className="text-center text-[11px] text-slate-500">
              New to eKlAVYA?{' '}
              <button
                type="button"
                onClick={() => {
                  setVerificationFromRegister(false);
                  setPostVerifyAction(null);
                  setMode('parent_register');
                }}
                className="text-sky-400 hover:underline font-semibold"
              >
                Create a parent account →
              </button>
            </p>
          </div>
        ) : mode === 'onboarding' ? (
          onboardingSuccessResponse ? (
            <div className="space-y-6 text-center py-4">
              <div className="w-16 h-16 mx-auto rounded-2xl bg-emerald-500/20 border border-emerald-500/40 flex items-center justify-center text-emerald-400">
                <CheckCircle2 className="w-9 h-9" />
              </div>
              <div>
                <h3 className="text-xl font-bold text-white mb-1">
                  Diagnostic Test Successfully Scheduled!
                </h3>
                <p className="text-sm text-slate-400">
                  Onboarding complete. Your child's baseline diagnostic evaluation has been generated.
                </p>
              </div>

              <div className="p-4 rounded-xl bg-slate-950/80 border border-slate-800 text-left space-y-3">
                <div className="flex items-center justify-between pb-3 border-b border-slate-800">
                  <span className="text-xs text-slate-400">Diagnostic Test ID</span>
                  <div className="flex items-center gap-2">
                    <span className="font-mono text-xs font-bold text-sky-400 bg-sky-950/60 px-2.5 py-1 rounded-lg border border-sky-800/60">
                      {onboardingSuccessResponse.diagnostic_test_id}
                    </span>
                    <button
                      type="button"
                      onClick={() => {
                        if (onboardingSuccessResponse.diagnostic_test_id) {
                          navigator.clipboard.writeText(onboardingSuccessResponse.diagnostic_test_id);
                        }
                      }}
                      className="text-xs text-slate-400 hover:text-white"
                      title="Copy ID"
                    >
                      <Copy className="w-3.5 h-3.5" />
                    </button>
                  </div>
                </div>

                <div className="grid grid-cols-2 gap-3 text-xs">
                  <div>
                    <span className="text-slate-400">Target Exam:</span>
                    <div className="font-bold text-white mt-0.5">
                      {onboardingSuccessResponse.exam_type || examType}
                    </div>
                  </div>
                  <div>
                    <span className="text-slate-400">Scheduled Date:</span>
                    <div className="font-bold text-white mt-0.5">
                      {new Date(onboardingSuccessResponse.scheduled_date || onboardingSuccessResponse.exam_date || onboardingExamDate).toLocaleDateString(undefined, { dateStyle: 'medium' })}
                    </div>
                  </div>
                  <div>
                    <span className="text-slate-400">Format:</span>
                    <div className="font-bold text-white mt-0.5">
                      180 min · 200 questions
                    </div>
                  </div>
                  <div>
                    <span className="text-slate-400">Status:</span>
                    <div>
                      <span className="inline-block px-2 py-0.5 rounded-full text-[10px] font-bold bg-amber-500/20 text-amber-300 border border-amber-500/30 mt-0.5">
                        SCHEDULED
                      </span>
                    </div>
                  </div>
                </div>

                <div className="mt-3 p-3 rounded-lg bg-sky-500/10 border border-sky-500/20 text-xs text-sky-300">
                  <strong>Availability Prompt:</strong> Your child can take this test from{' '}
                  <span className="font-bold underline">
                    {new Date(onboardingSuccessResponse.scheduled_date || onboardingSuccessResponse.exam_date || onboardingExamDate).toLocaleDateString(undefined, { dateStyle: 'medium' })}
                  </span>
                </div>
              </div>

              <button
                type="button"
                onClick={() => navigate('/parent/dashboard')}
                className="w-full py-3 rounded-xl bg-gradient-to-r from-sky-500 to-indigo-500 hover:from-sky-400 hover:to-indigo-400 text-white font-bold text-sm shadow-lg shadow-sky-500/20"
              >
                Proceed to Parent Dashboard →
              </button>
            </div>
          ) : (
            <div className="space-y-5">
              <div className="flex items-center justify-between text-xs font-bold text-slate-400">
                <span className={step >= 1 ? 'text-sky-400' : ''}>1. Language & Alerts</span>
                <span>→</span>
                <span className={step >= 2 ? 'text-sky-400' : ''}>2. Child Credentials</span>
                <span>→</span>
                <span className={step >= 3 ? 'text-sky-400' : ''}>3. Target Exam & Schedule</span>
              </div>

              {step === 1 && (
                <div className="space-y-4">
                  <label className="block text-xs font-semibold text-slate-300">
                    Preferred Mentor & Summary Language
                  </label>
                  <select
                    value={language}
                    onChange={(e) => setLanguage(e.target.value)}
                    className="w-full px-4 py-2.5 rounded-xl bg-slate-950 border border-slate-800 text-sm text-white"
                  >
                    <option value="en">English (Default)</option>
                    <option value="hi">हिंदी (Hindi)</option>
                    <option value="mr">मराठी (Marathi)</option>
                  </select>
                </div>
              )}

              {step === 2 && (
                <div className="space-y-4">
                  <div>
                    <label className="block text-xs font-semibold text-slate-300 mb-1">
                      Student Full Name
                    </label>
                    <input
                      value={childName}
                      onChange={(e) => setChildName(e.target.value)}
                      className="w-full px-4 py-2.5 rounded-xl bg-slate-950 border border-slate-800 text-sm text-white"
                    />
                  </div>
                  <div className="grid grid-cols-2 gap-3">
                    <div>
                      <label className="block text-xs font-semibold text-slate-300 mb-1">
                        Student Email ID
                      </label>
                      <input
                        type="email"
                        value={childEmail}
                        onChange={(e) => setChildEmail(e.target.value)}
                        onBlur={() => setChildEmailTouched(true)}
                        placeholder="e.g. student@example.com"
                        className={`w-full px-4 py-2.5 rounded-xl bg-slate-950 border text-sm text-white ${
                          showChildEmailError ? 'border-rose-500' : 'border-slate-800'
                        }`}
                      />
                      {showChildEmailError && (
                        <p className="text-[11px] text-rose-400 mt-1">{EMAIL_ERROR_MESSAGE}</p>
                      )}
                    </div>
                    <div>
                      <label className="block text-xs font-semibold text-slate-300 mb-1">
                        Class / Grade
                      </label>
                      <select
                        value={childGrade}
                        onChange={(e) => setChildGrade(Number(e.target.value))}
                        className="w-full px-4 py-2.5 rounded-xl bg-slate-950 border border-slate-800 text-sm text-white"
                      >
                        <option value={11}>Class 11</option>
                        <option value={12}>Class 12</option>
                        <option value={13}>Dropper / Repeater</option>
                      </select>
                    </div>
                  </div>
                  {/* GAP-030: the student credential is chosen here — never a
                      reusable hardcoded password. */}
                  <div>
                    <label className="block text-xs font-semibold text-slate-300 mb-1">
                      Student Password (min. 8 characters)
                    </label>
                    <input
                      type="password"
                      value={childPassword}
                      onFocus={() => setChildPasswordFocused(true)}
                      onBlur={() => setChildPasswordFocused(false)}
                      onChange={(e) => setChildPassword(e.target.value)}
                      placeholder="Choose a strong password for the student login"
                      className="w-full px-4 py-2.5 rounded-xl bg-slate-950 border border-slate-800 text-sm text-white"
                    />
                    <PasswordStrengthPopup
                      password={childPassword}
                      visible={childPasswordFocused || (childPassword.length > 0 && !getPasswordStrength(childPassword).isStrong)}
                      label="Set strong student password"
                    />
                  </div>
                </div>
              )}

              {step === 3 && (
                <div className="space-y-4">
                  <div>
                    <label className="block text-xs font-semibold text-slate-300 mb-1.5">
                      Target Entrance Exam
                    </label>
                    <div className="grid grid-cols-2 sm:grid-cols-4 gap-2">
                      {availableExams.map((ex) => (
                        <button
                          type="button"
                          key={ex.examType}
                          onClick={() => {
                            setExamType(ex.examType);
                            // MHT-CET arrives with all 4 subjects (PCM+PCB);
                            // the backend requires exactly one stream.
                            setOnboardingWeights(
                              ex.examType === 'MHT_CET'
                                ? { Physics: 35, Chemistry: 30, Mathematics: 35 }
                                : weightsForSubjects(ex.subjects)
                            );
                            // Only future dates are valid — exam/select 422s
                            // on past dates (stale config entries).
                            const todayIso = new Date().toISOString().split('T')[0];
                            const firstFuture = ex.availableDates.find((d) => d >= todayIso);
                            if (firstFuture) setOnboardingExamDate(firstFuture);
                          }}
                          className={`p-2.5 rounded-xl border text-xs font-bold transition-all ${
                            examType === ex.examType
                              ? 'bg-sky-500/20 border-sky-500 text-sky-300 ring-1 ring-sky-500'
                              : 'bg-slate-950 border-slate-800 text-slate-400 hover:border-slate-700'
                          }`}
                        >
                          {ex.label}
                        </button>
                      ))}
                    </div>
                  </div>

                  {examType === 'MHT_CET' && (
                    <div>
                      <label className="block text-xs font-semibold text-slate-300 mb-1.5">
                        MHT-CET Stream
                      </label>
                      <div className="grid grid-cols-2 gap-2">
                        <button
                          type="button"
                          onClick={() =>
                            setOnboardingWeights({ Physics: 35, Chemistry: 30, Mathematics: 35 })
                          }
                          className={`p-2.5 rounded-xl border text-xs font-bold transition-all ${
                            onboardingWeights.Mathematics !== undefined
                              ? 'bg-sky-500/20 border-sky-500 text-sky-300 ring-1 ring-sky-500'
                              : 'bg-slate-950 border-slate-800 text-slate-400 hover:border-slate-700'
                          }`}
                        >
                          PCM (Engineering)
                        </button>
                        <button
                          type="button"
                          onClick={() =>
                            setOnboardingWeights({ Physics: 25, Chemistry: 25, Biology: 50 })
                          }
                          className={`p-2.5 rounded-xl border text-xs font-bold transition-all ${
                            onboardingWeights.Biology !== undefined
                              ? 'bg-sky-500/20 border-sky-500 text-sky-300 ring-1 ring-sky-500'
                              : 'bg-slate-950 border-slate-800 text-slate-400 hover:border-slate-700'
                          }`}
                        >
                          PCB (Pharmacy / Agri)
                        </button>
                      </div>
                    </div>
                  )}

                  <div>
                    <label className="block text-xs font-semibold text-slate-300 mb-1">
                      Scheduled Diagnostic Exam Date (Min. 30 days ahead)
                    </label>
                    <input
                      type="date"
                      min={new Date(Date.now() + 30 * 86400000).toISOString().split('T')[0]}
                      value={onboardingExamDate}
                      onChange={(e) => setOnboardingExamDate(e.target.value)}
                      className="w-full px-4 py-2.5 rounded-xl bg-slate-950 border border-slate-800 text-sm text-white"
                    />
                    <div className="flex flex-wrap gap-2 mt-2">
                      {(availableExams.find((e) => e.examType === examType)?.availableDates || []).map((date) => (
                        <button
                          type="button"
                          key={date}
                          onClick={() => setOnboardingExamDate(date)}
                          className={`text-[11px] px-2.5 py-1 rounded-lg border transition-all ${
                            onboardingExamDate === date
                              ? 'bg-sky-500/20 border-sky-400 text-sky-300'
                              : 'bg-slate-900 border-slate-800 text-slate-400 hover:text-white'
                          }`}
                        >
                          {date}
                        </button>
                      ))}
                    </div>
                  </div>

                  <div>
                    <div className="flex items-center justify-between mb-1.5">
                      <label className="text-xs font-semibold text-slate-300">
                        Subject Distribution Weightages
                      </label>
                      <span
                        className={`text-xs font-bold ${
                          Object.values(onboardingWeights).reduce((a, b) => a + b, 0) === 100
                            ? 'text-emerald-400'
                            : 'text-rose-400'
                        }`}
                      >
                        Total: {Object.values(onboardingWeights).reduce((a, b) => a + b, 0)}% / 100%
                      </span>
                    </div>
                    <div className="space-y-2 bg-slate-950/60 p-3 rounded-xl border border-slate-800">
                      {Object.entries(onboardingWeights).map(([sub, val]) => (
                        <div key={sub} className="flex items-center gap-3">
                          <span className="text-xs text-slate-300 w-24 shrink-0 font-medium">
                            {sub}
                          </span>
                          <input
                            type="range"
                            min={10}
                            max={70}
                            step={5}
                            value={val}
                            onChange={(e) => {
                              const num = Number(e.target.value);
                              setOnboardingWeights((prev) => ({ ...prev, [sub]: num }));
                            }}
                            className="flex-1 accent-sky-500 cursor-pointer"
                          />
                          <span className="text-xs font-mono font-bold text-sky-400 w-10 text-right">
                            {val}%
                          </span>
                        </div>
                      ))}
                    </div>
                  </div>
                </div>
              )}

              <button
                type="button"
                onClick={handleOnboardingStep}
                disabled={submitting}
                className="w-full py-3 rounded-xl bg-sky-500 hover:bg-sky-400 text-slate-950 font-bold text-sm shadow-lg shadow-sky-500/20"
              >
                {submitting
                  ? 'Saving to Firestore...'
                  : step < 3
                  ? `Save & Continue to Step ${step + 1} →`
                  : 'Complete Onboarding & Schedule Diagnostic Test →'}
              </button>
            </div>
          )
        ) : (
          <form onSubmit={handleAuthSubmit} className="space-y-4">
            {mode === 'parent_register' && (
              <div>
                <label className="block text-xs font-semibold text-slate-300 mb-1">
                  Parent Full Name
                </label>
                <input
                  value={name}
                  onChange={(e) => setName(e.target.value)}
                  required
                  placeholder="e.g. Dr. Rajesh Sharma"
                  className="w-full px-4 py-2.5 rounded-xl bg-slate-950 border border-slate-800 text-sm text-white"
                />
              </div>
            )}

            {mode === 'student_login' ? (
              <div className="space-y-3">
                <div>
                  <div className="flex items-center justify-between mb-1">
                    <label className="block text-xs font-semibold text-slate-300">
                      Student Name
                    </label>
                    <span className="text-[10px] text-slate-500 font-medium">Optional</span>
                  </div>
                  <input
                    value={studentDisplayName}
                    onChange={(e) => setStudentDisplayName(e.target.value)}
                    placeholder="e.g. Aarav Sharma"
                    className="w-full px-4 py-2.5 rounded-xl bg-slate-950 border border-slate-800 text-sm text-white placeholder-slate-600 focus:outline-none focus:border-sky-500"
                  />
                  <p className="text-[10px] text-slate-500 mt-1">
                    Duplicate names are allowed; your email uniquely identifies your account.
                  </p>
                </div>
                <div>
                  <label className="block text-xs font-semibold text-slate-300 mb-1">
                    Student Email <span className="text-rose-400">*</span>
                  </label>
                  <input
                    type="email"
                    value={username}
                    onChange={(e) => setUsername(e.target.value)}
                    onBlur={() => setEmailTouched(true)}
                    placeholder="e.g. aarav@gmail.com"
                    required
                    className={`w-full px-4 py-2.5 rounded-xl bg-slate-950 border text-sm text-white placeholder-slate-600 focus:outline-none ${
                      showEmailError
                        ? 'border-rose-500 focus:border-rose-500'
                        : 'border-slate-800 focus:border-sky-500'
                    }`}
                  />
                  {showEmailError && (
                    <p className="text-[11px] text-rose-400 mt-1">{EMAIL_ERROR_MESSAGE}</p>
                  )}
                </div>
              </div>
            ) : (
              <div>
                <label className="block text-xs font-semibold text-slate-300 mb-1">
                  Parent Email
                </label>
                <input
                  type="email"
                  value={email}
                  onChange={(e) => setEmail(e.target.value)}
                  onBlur={() => setEmailTouched(true)}
                  placeholder="e.g. parent@example.com"
                  required
                  className={`w-full px-4 py-2.5 rounded-xl bg-slate-950 border text-sm text-white placeholder-slate-600 focus:outline-none ${
                    showEmailError
                      ? 'border-rose-500 focus:border-rose-500'
                      : 'border-slate-800 focus:border-sky-500'
                  }`}
                />
                {showEmailError && (
                  <p className="text-[11px] text-rose-400 mt-1">{EMAIL_ERROR_MESSAGE}</p>
                )}
                {mode === 'parent_register' && emailTouched && !loginEmailInvalid && (
                  <p className="text-[11px] text-emerald-400 mt-1">✓ Valid email address</p>
                )}
              </div>
            )}

            {mode === 'parent_register' && (
              <div>
                <label className="block text-xs font-semibold text-slate-300 mb-1">
                  Mobile Number
                </label>
                <div
                  className={`flex rounded-xl bg-slate-950 border overflow-hidden focus-within:border-sky-500 ${
                    showPhoneError ? 'border-rose-500' : 'border-slate-800'
                  }`}
                >
                  <span className="px-3 py-2.5 text-sm text-slate-400 bg-slate-900 border-r border-slate-800 select-none shrink-0">
                    +91
                  </span>
                  <input
                    value={phone}
                    onChange={(e) => setPhone(e.target.value.replace(/\D/g, '').slice(0, 10))}
                    onBlur={() => setPhoneTouched(true)}
                    placeholder="10-digit mobile number"
                    inputMode="numeric"
                    maxLength={10}
                    required
                    className="flex-1 px-3 py-2.5 bg-transparent text-sm text-white placeholder-slate-600 focus:outline-none"
                  />
                </div>
                {showPhoneError && (
                  <p className="text-[11px] text-rose-400 mt-1">
                    Enter a valid 10-digit mobile number (starts with 6, 7, 8 or 9).
                  </p>
                )}
                {!registerPhoneInvalid && phone.length === 10 && (
                  <p className="text-[11px] text-emerald-400 mt-1">✓ Valid mobile number</p>
                )}
              </div>
            )}

            <div>
              <div className="flex justify-between items-center mb-1">
                <label className="block text-xs font-semibold text-slate-300">Password</label>
                {(mode === 'student_login' || mode === 'parent_login') && (
                  <button
                    type="button"
                    onClick={() => setShowForgotPasswordGap3((prev) => !prev)}
                    className="text-xs text-sky-400 hover:text-sky-300 cursor-pointer"
                  >
                    Forgot password?
                  </button>
                )}
              </div>
              <div className="relative">
                <input
                  type={showPassword ? 'text' : 'password'}
                  value={password}
                  onFocus={() => {
                    if (mode === 'parent_register') setParentPasswordFocused(true);
                  }}
                  onBlur={() => setParentPasswordFocused(false)}
                  onChange={(e) => setPassword(e.target.value)}
                  required
                  className="w-full px-4 py-2.5 pr-10 rounded-xl bg-slate-950 border border-slate-800 text-sm text-white focus:outline-none focus:border-sky-500"
                />
                <button
                  type="button"
                  onClick={() => setShowPassword(!showPassword)}
                  className="absolute right-3 top-1/2 -translate-y-1/2 text-slate-400 hover:text-white"
                >
                  {showPassword ? <EyeOff className="w-4 h-4" /> : <Eye className="w-4 h-4" />}
                </button>
              </div>
              {mode === 'parent_register' && (
                <>
                  <p className="text-[10px] text-slate-400 mt-1">
                    Set a strong password (8+ chars, uppercase, lowercase, number &amp; special character).
                  </p>
                  <PasswordStrengthPopup
                    password={password}
                    visible={
                      parentPasswordFocused ||
                      (password.length > 0 && !getPasswordStrength(password).isStrong)
                    }
                    label="Set strong parent password"
                  />
                </>
              )}
            </div>

            {mode === 'parent_register' && (
              <div className="pt-2 border-t border-slate-800/80 space-y-3">
                <div className="flex items-center justify-between p-3.5 rounded-2xl bg-sky-950/30 border border-sky-500/30">
                  <div className="flex items-center gap-3">
                    <div className="w-8 h-8 rounded-xl bg-sky-500/20 border border-sky-400/40 flex items-center justify-center text-sky-400 font-bold shrink-0">
                      <UserPlus className="w-4 h-4" />
                    </div>
                    <div>
                      <div className="text-xs font-bold text-white flex items-center gap-1.5">
                        Add Child Profile
                        <span className="text-[10px] px-2 py-0.5 rounded-full bg-emerald-500/20 text-emerald-400 font-medium">
                          Recommended
                        </span>
                      </div>
                      <p className="text-[11px] text-slate-400">
                        Link your student's account now to start tracking JEE/NEET progress
                      </p>
                    </div>
                  </div>
                  <label className="relative inline-flex items-center cursor-pointer shrink-0">
                    <input
                      type="checkbox"
                      checked={includeChild}
                      onChange={(e) => setIncludeChild(e.target.checked)}
                      className="sr-only peer"
                    />
                    <div className="w-9 h-5 bg-slate-800 peer-focus:outline-none rounded-full peer peer-checked:after:translate-x-full peer-checked:after:border-white after:content-[''] after:absolute after:top-[2px] after:left-[2px] after:bg-white after:border-gray-300 after:border after:rounded-full after:h-4 after:w-4 after:transition-all peer-checked:bg-sky-500"></div>
                  </label>
                </div>

                {includeChild && (
                  <div className="p-4 rounded-2xl bg-slate-950/70 border border-slate-800 space-y-3.5">
                    <div className="flex items-center justify-between text-xs font-semibold text-slate-300 pb-1 border-b border-slate-800/50">
                      <span className="flex items-center gap-1.5 text-sky-400 font-bold">
                        <GraduationCap className="w-4 h-4" /> Student Academic Information
                      </span>
                      <span className="text-[10px] text-slate-400">Class 9–12 • JEE / NEET</span>
                    </div>

                    <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
                      <div>
                        <label className="block text-[11px] font-semibold text-slate-400 mb-1">
                          Child's Full Name *
                        </label>
                        <input
                          type="text"
                          value={childName}
                          onChange={(e) => setChildName(e.target.value)}
                          required={includeChild}
                          placeholder="e.g. Aarav Sharma"
                          className="w-full px-3.5 py-2 rounded-xl bg-slate-900 border border-slate-800 text-xs text-white"
                        />
                      </div>

                      <div>
                        <label className="block text-[11px] font-semibold text-slate-400 mb-1">
                          Target Exam *
                        </label>
                        <select
                          value={examType}
                          onChange={(e) => setExamType(e.target.value)}
                          className="w-full px-3.5 py-2 rounded-xl bg-slate-900 border border-slate-800 text-xs text-white"
                        >
                          <option value="JEE_MAIN">JEE Main & Advanced</option>
                          <option value="NEET">NEET UG</option>
                          <option value="MHT_CET">MHT-CET (PCM)</option>
                          <option value="MHT_CET_PCB">MHT-CET (PCB)</option>
                        </select>
                      </div>
                    </div>

                    <div className="grid grid-cols-3 gap-2.5">
                      <div>
                        <label className="block text-[11px] font-semibold text-slate-400 mb-1">
                          Grade / Class *
                        </label>
                        <select
                          value={childGrade}
                          onChange={(e) => setChildGrade(Number(e.target.value))}
                          className="w-full px-2.5 py-2 rounded-xl bg-slate-900 border border-slate-800 text-xs text-white"
                        >
                          <option value={9}>Class 9</option>
                          <option value={10}>Class 10</option>
                          <option value={11}>Class 11</option>
                          <option value={12}>Class 12</option>
                        </select>
                      </div>

                      <div>
                        <label className="block text-[11px] font-semibold text-slate-400 mb-1">
                          Age (Years) *
                        </label>
                        <input
                          type="number"
                          min={14}
                          max={19}
                          value={childAge}
                          onChange={(e) => setChildAge(Number(e.target.value))}
                          required={includeChild}
                          className="w-full px-2.5 py-2 rounded-xl bg-slate-900 border border-slate-800 text-xs text-white"
                        />
                      </div>

                      <div>
                        <label className="block text-[11px] font-semibold text-slate-400 mb-1">
                          Current Level
                        </label>
                        <select
                          value={childLevel}
                          onChange={(e) => setChildLevel(e.target.value as any)}
                          className="w-full px-2.5 py-2 rounded-xl bg-slate-900 border border-slate-800 text-xs text-white"
                        >
                          <option value="beginner">Beginner</option>
                          <option value="intermediate">Intermediate</option>
                          <option value="advanced">Advanced</option>
                        </select>
                      </div>
                    </div>

                    <div className="grid grid-cols-1 sm:grid-cols-2 gap-3 pt-1">
                      <div>
                        <label className="block text-[11px] font-semibold text-slate-400 mb-1">
                          Student Email ID *
                        </label>
                        <input
                          type="email"
                          value={childEmail}
                          onChange={(e) => setChildEmail(e.target.value)}
                          onBlur={() => setChildEmailTouched(true)}
                          required={includeChild}
                          placeholder="e.g. student@example.com"
                          className={`w-full px-3.5 py-2 rounded-xl bg-slate-900 border text-xs text-white focus:outline-none ${
                            showChildEmailError
                              ? 'border-rose-500 focus:border-rose-500'
                              : 'border-slate-800 focus:border-sky-500'
                          }`}
                        />
                        {showChildEmailError && (
                          <p className="text-[11px] text-rose-400 mt-1">{EMAIL_ERROR_MESSAGE}</p>
                        )}
                        {childEmailTouched && !childEmailInvalid && (
                          <p className="text-[11px] text-emerald-400 mt-1">✓ Valid student email ID</p>
                        )}
                      </div>

                      <div>
                        <label className="block text-[11px] font-semibold text-slate-400 mb-1">
                          Student Password *
                        </label>
                        <input
                          type="password"
                          value={childPassword}
                          onFocus={() => setChildPasswordFocused(true)}
                          onBlur={() => setChildPasswordFocused(false)}
                          onChange={(e) => setChildPassword(e.target.value)}
                          required={includeChild}
                          placeholder="Set strong password (min. 8 chars)"
                          className="w-full px-3.5 py-2 rounded-xl bg-slate-900 border border-slate-800 text-xs text-white focus:outline-none focus:border-sky-500"
                        />
                        <PasswordStrengthPopup
                          password={childPassword}
                          visible={
                            childPasswordFocused ||
                            (childPassword.length > 0 && !getPasswordStrength(childPassword).isStrong)
                          }
                          label="Set strong student password"
                        />
                      </div>
                    </div>
                  </div>
                )}
              </div>
            )}

            {showForgotPasswordGap3 && (
              <div
                role="alert"
                aria-live="polite"
                className="p-4 rounded-2xl border border-sky-500/40 bg-sky-950/20 text-xs text-sky-200 space-y-3"
              >
                <div className="font-bold text-sky-300">Reset your parent password</div>
                <p className="text-sky-200/80 leading-relaxed">
                  We'll send a 6-character reset code to{' '}
                  <span className="font-semibold text-white">{email || 'your registered email'}</span>.
                  (Student accounts: ask your parent to update your password from their dashboard.)
                </p>
                {resetErr && <div className="text-rose-300">{resetErr}</div>}
                {resetMsg && <div className="text-emerald-300">{resetMsg}</div>}
                {resetDevCode && !resetDone && (
                  <div className="p-2.5 rounded-lg bg-indigo-950/40 border border-indigo-500/40">
                    <span className="text-[10px] text-indigo-300 font-bold">DEV ONLY — code from server: </span>
                    <span className="font-mono text-sm font-black tracking-widest text-white">{resetDevCode}</span>
                  </div>
                )}
                {!resetDone ? (
                  <div className="space-y-2">
                    <button
                      type="button"
                      onClick={handleSendResetCode}
                      disabled={resetBusy}
                      className="px-4 py-2 rounded-xl bg-sky-500 hover:bg-sky-400 disabled:opacity-50 text-slate-950 font-bold cursor-pointer"
                    >
                      {resetBusy ? 'Sending...' : resetDevCode ? 'Resend Code' : 'Send Reset Code'}
                    </button>
                    {resetDevCode && (
                      <div className="space-y-2 pt-1">
                        <input
                          value={resetCode}
                          onChange={(e) => setResetCode(e.target.value)}
                          placeholder="Reset code (e.g. 2LHYE4)"
                          className="w-full px-3.5 py-2 rounded-xl bg-slate-950 border border-slate-800 text-sm font-mono tracking-widest text-white"
                        />
                        <input
                          type="password"
                          value={resetNewPassword}
                          onChange={(e) => setResetNewPassword(e.target.value)}
                          placeholder="New password (min. 8 characters)"
                          className="w-full px-3.5 py-2 rounded-xl bg-slate-950 border border-slate-800 text-sm text-white"
                        />
                        <button
                          type="button"
                          onClick={handleResetPassword}
                          disabled={resetBusy || !resetCode.trim() || resetNewPassword.length < 8}
                          className="w-full px-4 py-2 rounded-xl bg-emerald-500 hover:bg-emerald-400 disabled:opacity-50 text-slate-950 font-bold cursor-pointer"
                        >
                          {resetBusy ? 'Resetting...' : 'Reset Password'}
                        </button>
                      </div>
                    )}
                  </div>
                ) : (
                  <button
                    type="button"
                    onClick={() => {
                      setShowForgotPasswordGap3(false);
                      setResetDone(false);
                      setResetDevCode(null);
                      setResetCode('');
                      setResetNewPassword('');
                      setResetMsg(null);
                    }}
                    className="px-4 py-2 rounded-xl bg-slate-800 hover:bg-slate-700 text-slate-200 font-bold cursor-pointer"
                  >
                    Back to Login
                  </button>
                )}
              </div>
            )}

            <button
              type="submit"
              disabled={
                submitting ||
                ((mode === 'student_login' || mode === 'parent_login') && loginEmailInvalid) ||
                registerFormInvalid
              }
              className="w-full py-3 rounded-xl bg-sky-500 hover:bg-sky-400 disabled:opacity-50 disabled:cursor-not-allowed text-slate-950 font-bold text-sm transition-all cursor-pointer shadow-lg shadow-sky-500/20"
            >
              {submitting
                ? 'Processing...'
                : mode === 'parent_register'
                ? includeChild
                  ? 'Register Parent & Link Child →'
                  : 'Register Parent Account →'
                : 'Continue →'}
            </button>

            {mode === 'parent_register' && (
              <p className="text-center text-[11px] text-slate-500">
                Already registered?{' '}
                <button
                  type="button"
                  onClick={() => {
                    setVerifyType('email');
                    setVerifyTarget(email);
                    setVerifyCode('');
                    setDevCode(null);
                    setVerificationFromRegister(false);
                    setPostVerifyAction({ type: 'login' });
                    setMode('verification');
                  }}
                  className="text-sky-400 hover:underline font-semibold"
                >
                  Verify your email / phone →
                </button>
              </p>
            )}
          </form>
        )}

        {/* Dedicated administrator entrance — separate from family logins.
            Admin authentication lives on its own page (/superadmin/login)
            with backend-verified SuperAdmin role enforcement. */}
        <div className="pt-4 border-t border-[var(--color-glass-border)] flex items-center justify-between gap-3">
          <div className="flex items-center gap-2 text-xs text-slate-400">
            <ShieldCheck className="w-4 h-4 text-sky-400" />
            <span>Platform administrator?</span>
          </div>
          <Link
            to="/superadmin/login"
            className="flex items-center gap-1.5 px-4 py-2 rounded-xl bg-[var(--color-glass-surface-strong)] hover:bg-[var(--color-primary)]/20 border border-[var(--color-glass-border)] hover:border-[var(--color-primary-variant)] text-[var(--color-primary-variant)] text-xs font-bold transition-all"
          >
            Admin Login
            <ArrowRight className="w-3.5 h-3.5" />
          </Link>
        </div>
      </div>
      </AuthSplitLayout>
    </PublicShell>
  );
};
