import React from 'react';
import { Link } from 'react-router-dom';
import { GraduationCap } from 'lucide-react';
import { FloatingOrbs } from './FloatingOrbs';

export interface PublicShellProps {
  children: React.ReactNode;
  narrow?: boolean;
}

export const PublicShell: React.FC<PublicShellProps> = ({ children, narrow = false }) => (
  <div className="relative min-h-screen glass-page-bg text-slate-100 flex flex-col">
    <FloatingOrbs />
    <header className="sticky top-0 z-40 border-b border-[var(--color-glass-border)] bg-white/75 backdrop-blur-xl px-4 sm:px-6 h-16 flex items-center justify-between gap-3">
      <Link to="/" className="flex items-center gap-2.5 group">
        <div className="w-9 h-9 rounded-xl bg-gradient-to-br from-sky-400 via-[var(--color-primary)] to-[var(--color-primary-strong)] flex items-center justify-center shadow-glow-purple border border-white/60">
          <GraduationCap className="w-5 h-5 text-white stroke-[2.5]" />
        </div>
        <div>
          <div className="flex items-center gap-2">
            <span className="font-extrabold tracking-tight text-lg text-white">eKlAVYA</span>
            <span className="hidden min-[400px]:inline-block text-[10px] font-bold uppercase tracking-wider px-2 py-0.5 rounded-full bg-[var(--color-glass-surface-strong)] text-[var(--color-primary-strong)] border border-[var(--color-glass-border)]">
              Mentor AI
            </span>
          </div>
          <p className="text-[11px] text-slate-400 hidden sm:block">
            JEE Main • JEE Advanced • NEET-UG Cognitive Platform
          </p>
        </div>
      </Link>
      <nav className="flex items-center gap-0.5 sm:gap-1.5 text-xs font-semibold shrink-0" aria-label="Public navigation">
        <Link
          to="/login?role=student"
          className="px-2 sm:px-3 py-2 rounded-xl text-slate-300 hover:text-white hover:bg-[var(--color-pressed-overlay)] transition-colors"
        >
          Student
        </Link>
        <Link
          to="/login?role=parent"
          className="px-2 sm:px-3 py-2 rounded-xl text-slate-300 hover:text-white hover:bg-[var(--color-pressed-overlay)] transition-colors"
        >
          Parent
        </Link>
        <Link
          to="/register"
          className="hidden sm:inline-flex px-3 py-2 rounded-xl text-[var(--color-primary-strong)] hover:bg-[var(--color-pressed-overlay)] transition-colors"
        >
          Register
        </Link>
        <Link
          to="/superadmin/login"
          className="px-2 sm:px-3 py-2 rounded-xl glass-strong border-[var(--color-glass-border)] text-slate-200 hover:border-[var(--color-primary-variant)] transition-colors"
        >
          Admin
        </Link>
      </nav>
    </header>
    <main className={`relative z-10 flex-1 w-full ${narrow ? 'max-w-xl' : 'max-w-6xl'} mx-auto px-4 sm:px-6 py-6 sm:py-10`}>
      {children}
    </main>
    <footer className="relative z-10 border-t border-[var(--color-glass-border)] px-6 py-5 text-center text-[11px] text-slate-500">
      eKlAVYA Mentor AI · Socratic AI Mentorship, Adaptive CBT &amp; Bilingual Parent Insights
    </footer>
  </div>
);

export default PublicShell;
