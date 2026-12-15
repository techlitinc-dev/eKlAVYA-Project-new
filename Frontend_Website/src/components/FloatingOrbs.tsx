import React from 'react';

/**
 * Decorative ambient lavender orbs + subtle abstract lattice.
 * Purely presentational (aria-hidden, pointer-events-none) and GPU-animated.
 */
export const FloatingOrbs: React.FC = () => (
  <div className="fixed inset-0 z-0 pointer-events-none overflow-hidden" aria-hidden="true">
    <div className="absolute inset-0 bg-abstract-grid" />
    <div className="absolute -top-24 -left-20 w-[420px] h-[420px] rounded-full bg-[radial-gradient(circle,_rgba(167,139,250,0.28)_0%,_rgba(167,139,250,0)_70%)] blur-3xl animate-float-slow" />
    <div className="absolute top-[12%] -right-28 w-[460px] h-[460px] rounded-full bg-[radial-gradient(circle,_rgba(234,223,255,0.9)_0%,_rgba(217,70,239,0.08)_55%,_transparent_72%)] blur-3xl animate-float-delayed" />
    <div className="absolute -bottom-32 left-[30%] w-[480px] h-[380px] rounded-full bg-[radial-gradient(circle,_rgba(196,181,253,0.32)_0%,_transparent_70%)] blur-3xl" />
    <div className="absolute top-[22%] right-[14%] w-16 h-16 rounded-2xl border border-white/70 bg-white/30 backdrop-blur-md rotate-12 animate-float-delayed hidden lg:block" />
    <div className="absolute bottom-[24%] left-[8%] w-10 h-10 rounded-full border border-[var(--color-primary)]/25 bg-[var(--color-soft-pink)]/40 animate-float-slow hidden lg:block" />
  </div>
);

export default FloatingOrbs;
