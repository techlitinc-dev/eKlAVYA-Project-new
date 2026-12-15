import React from 'react';
import { Bot, Sparkles, TrendingUp, Users, GraduationCap, CheckCircle2 } from 'lucide-react';
import { Soft3DIcon } from '../Soft3DIcon';

const LearningIllustration: React.FC = () => (
  <svg viewBox="0 0 420 260" className="w-full h-auto max-h-[240px]" role="img" aria-label="AI-powered learning illustration">
    <defs>
      <linearGradient id="authBookTop" x1="0" y1="0" x2="1" y2="1">
        <stop offset="0%" stopColor="#FFFFFF" />
        <stop offset="100%" stopColor="#EADFFF" />
      </linearGradient>
      <linearGradient id="authPurple" x1="0" y1="0" x2="1" y2="1">
        <stop offset="0%" stopColor="#A78BFA" />
        <stop offset="100%" stopColor="#6D45C6" />
      </linearGradient>
      <linearGradient id="authOrchid" x1="0" y1="0" x2="1" y2="1">
        <stop offset="0%" stopColor="#F0ABFC" />
        <stop offset="100%" stopColor="#C026D3" />
      </linearGradient>
      <filter id="authSoftShadow" x="-20%" y="-20%" width="140%" height="150%">
        <feDropShadow dx="0" dy="10" stdDeviation="10" floodColor="#6D45C6" floodOpacity="0.16" />
      </filter>
    </defs>

    {/* Orbit rings */}
    <ellipse cx="210" cy="138" rx="168" ry="68" fill="none" stroke="#C4B5FD" strokeWidth="1.4" strokeDasharray="5 6" opacity="0.75" />
    <ellipse cx="210" cy="138" rx="128" ry="96" fill="none" stroke="#DDD6FE" strokeWidth="1.2" opacity="0.8" transform="rotate(-18 210 138)" />

    {/* Soft glow platform */}
    <ellipse cx="210" cy="214" rx="130" ry="20" fill="#EADFFF" opacity="0.8" />

    {/* Open book */}
    <g filter="url(#authSoftShadow)">
      <path d="M210 168 C175 148 130 148 92 160 L92 202 C130 190 175 190 210 210 Z" fill="url(#authBookTop)" stroke="#C4B5FD" strokeWidth="1.5" />
      <path d="M210 168 C245 148 290 148 328 160 L328 202 C290 190 245 190 210 210 Z" fill="url(#authBookTop)" stroke="#C4B5FD" strokeWidth="1.5" />
      <path d="M210 168 L210 210" stroke="#A78BFA" strokeWidth="2" />
      <path d="M110 168 C140 160 172 161 196 171 M110 178 C140 170 172 171 196 181 M110 188 C140 180 172 181 196 191" stroke="#C4B5FD" strokeWidth="2" strokeLinecap="round" />
      <path d="M224 171 C248 161 280 160 310 168 M224 181 C248 171 280 170 310 178 M224 191 C248 181 280 180 310 188" stroke="#C4B5FD" strokeWidth="2" strokeLinecap="round" />
    </g>

    {/* Graduation cap */}
    <g filter="url(#authSoftShadow)" transform="translate(210 96)">
      <path d="M-62 0 L0 -24 L62 0 L0 24 Z" fill="url(#authPurple)" />
      <path d="M-36 12 L-36 34 C-36 46 36 46 36 34 L36 12 L0 25 Z" fill="#8B5CF6" />
      <path d="M62 0 L62 30" stroke="#6D45C6" strokeWidth="2.5" strokeLinecap="round" />
      <circle cx="62" cy="34" r="5" fill="#F0ABFC" />
    </g>

    {/* Floating formula chips */}
    <g filter="url(#authSoftShadow)">
      <rect x="36" y="66" width="84" height="34" rx="12" fill="#FFFFFF" stroke="#DDD6FE" />
      <text x="78" y="88" textAnchor="middle" fontFamily="Inter, sans-serif" fontSize="13" fontWeight="700" fill="#6D45C6">E = mc²</text>

      <rect x="300" y="58" width="80" height="34" rx="12" fill="#FFFFFF" stroke="#DDD6FE" />
      <text x="340" y="80" textAnchor="middle" fontFamily="Inter, sans-serif" fontSize="13" fontWeight="700" fill="#9333EA">πr²</text>

      <rect x="312" y="132" width="84" height="32" rx="12" fill="#FFFFFF" stroke="#DDD6FE" />
      <text x="354" y="153" textAnchor="middle" fontFamily="Inter, sans-serif" fontSize="12" fontWeight="700" fill="#6D45C6">F = ma</text>
    </g>

    {/* AI sparkles */}
    <path d="M210 26 L214 38 L226 42 L214 46 L210 58 L206 46 L194 42 L206 38 Z" fill="url(#authOrchid)" />
    <circle cx="64" cy="128" r="5" fill="#A78BFA" />
    <circle cx="366" cy="102" r="4" fill="#E879F9" />
    <path d="M142 48 L144.5 55 L151.5 57.5 L144.5 60 L142 67 L139.5 60 L132.5 57.5 L139.5 55 Z" fill="#A78BFA" />
  </svg>
);

export const AuthSplitLayout: React.FC<{ children: React.ReactNode }> = ({ children }) => (
  <div className="grid lg:grid-cols-[1.08fr_1fr] gap-8 xl:gap-12 items-center max-w-6xl mx-auto animate-page-enter">
    {/* Left: Branded Educational Showcase (desktop / laptop) */}
    <section
      aria-label="About eKlAVYA Mentor AI"
      className="hidden lg:flex relative soft-3d-card rounded-[32px] p-9 xl:p-11 flex-col justify-between overflow-hidden min-h-[660px]"
    >
      <div className="absolute -top-20 -right-20 w-64 h-64 rounded-full bg-[radial-gradient(circle,_rgba(167,139,250,0.32)_0%,_transparent_70%)] blur-2xl pointer-events-none" />
      <div className="absolute -bottom-16 -left-16 w-56 h-56 rounded-full bg-[radial-gradient(circle,_rgba(234,223,255,0.9)_0%,_transparent_70%)] blur-2xl pointer-events-none" />

      <div className="relative z-10 space-y-5">
        <span className="inline-flex items-center gap-2 px-3.5 py-1.5 rounded-full bg-white/80 border border-[var(--color-glass-border)] text-xs font-bold text-[var(--color-primary-strong)] shadow-sm">
          <Sparkles className="w-3.5 h-3.5" /> AI-Powered JEE &amp; NEET Mentorship
        </span>
        <h1 className="text-3xl xl:text-[38px] font-extrabold leading-[1.15] tracking-tight text-[var(--color-text-primary)]">
          Learn Smarter with Your <span className="text-gradient-lavender">Personal AI Mentor</span>
        </h1>
        <p className="text-sm xl:text-base text-[var(--color-text-secondary)] leading-relaxed max-w-md">
          Socratic one-to-one guidance, adaptive CBT practice, and bilingual parent insights — designed to keep every learner calm, curious, and consistent.
        </p>
      </div>

      <div className="relative z-10 my-4">
        <LearningIllustration />
        <div className="absolute top-2 -left-2 soft-3d-card rounded-2xl px-3 py-2 flex items-center gap-2 animate-float-slow">
          <Bot className="w-4 h-4 text-[var(--color-primary-strong)]" />
          <span className="text-[11px] font-bold text-[var(--color-text-primary)]">Hermes Socratic AI</span>
        </div>
        <div className="absolute bottom-6 -right-2 soft-3d-card rounded-2xl px-3 py-2 flex items-center gap-2 animate-float-delayed">
          <TrendingUp className="w-4 h-4 text-emerald-600" />
          <span className="text-[11px] font-bold text-[var(--color-text-primary)]">Adaptive Mastery Graph</span>
        </div>
      </div>

      <ul className="relative z-10 space-y-2.5 text-xs xl:text-sm text-[var(--color-text-secondary)]">
        {[
          '1-to-1 doubt solving in 11 Indian languages',
          '20+ years of JEE & NEET PYQs with step-by-step solutions',
          'Daily briefings that keep parents meaningfully involved',
        ].map((item) => (
          <li key={item} className="flex items-center gap-2.5">
            <CheckCircle2 className="w-4 h-4 text-emerald-600 shrink-0" />
            <span>{item}</span>
          </li>
        ))}
      </ul>
    </section>

    {/* Right: Frosted-Glass Auth Card + Compact Mobile Branding */}
    <div className="w-full max-w-xl mx-auto lg:max-w-none space-y-4">
      <div className="lg:hidden soft-3d-card rounded-2xl p-4 flex items-center gap-3">
        <Soft3DIcon size="md" tone="lavender">
          <GraduationCap />
        </Soft3DIcon>
        <div>
          <p className="text-sm font-extrabold text-[var(--color-text-primary)]">Learn smarter with Hermes AI</p>
          <p className="text-[11px] text-[var(--color-text-secondary)]">Socratic tutoring · Adaptive CBT · Parent insights</p>
        </div>
      </div>
      {children}
    </div>
  </div>
);

export default AuthSplitLayout;
