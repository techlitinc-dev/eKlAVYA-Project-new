import React from 'react';
import { ShieldAlert } from 'lucide-react';

export interface SuperadminSecurityNoticeProps {
  className?: string;
}

/**
 * Governance banner rendered on every superadmin screen.
 * Authentication status: passwords ARE verified by the backend and JWT role
 * checks ARE enforced on /api/superadmin/* (401 unauthenticated, 403 for
 * non-admin roles). The remaining caveat is demo data, not auth.
 */
export const SuperadminSecurityNotice: React.FC<SuperadminSecurityNoticeProps> = ({
  className = '',
}) => {
  return (
    <div
      role="alert"
      aria-live="assertive"
      className={`w-full rounded-2xl border border-amber-500/50 bg-amber-950/30 backdrop-blur-md p-4 text-amber-200 mb-6 shadow-lg shadow-amber-950/20 ${className}`}
    >
      <div className="flex items-start gap-3.5">
        <div className="p-2 rounded-xl bg-amber-500/20 border border-amber-500/40 text-amber-400 shrink-0 mt-0.5">
          <ShieldAlert className="w-5 h-5" aria-hidden="true" />
        </div>
        <div className="flex-1 text-xs md:text-sm leading-relaxed text-amber-100">
          <strong className="font-bold text-amber-300 block mb-1 uppercase tracking-wide">
            Restricted Governance Surface — Demo Data Environment
          </strong>
          <p className="text-amber-200/90">
            Access is restricted: administrator passwords are verified by the backend and every
            /api/superadmin/* endpoint enforces a SuperAdmin JWT (unauthenticated requests
            receive 401; student and parent tokens receive 403). The panel currently operates
            on seeded demo data — treat changes as non-production.
          </p>
        </div>
      </div>
    </div>
  );
};
