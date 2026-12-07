import React from 'react';
import { AlertTriangle } from 'lucide-react';
import { StatusPill } from '../../components/glass/StatusPill';

export interface ProposedEndpoint {
  method: string;
  path: string;
  auth: string;
  description: string;
  responseShape: string;
}

export interface BlockingNoticeProps {
  gapCitation: string;
  explanation: string;
  proposedEndpoints?: ProposedEndpoint[];
  className?: string;
}

/**
 * Standard blocked-feature panel rendered on unbacked endpoints.
 * Displays an amber StatusPill, gap citation, explanation, and PROPOSED endpoints.
 * Fetches nothing and fabricates zero data.
 */
export const BlockingNotice: React.FC<BlockingNoticeProps> = ({
  gapCitation,
  explanation,
  proposedEndpoints = [],
  className = '',
}) => {
  return (
    <div
      role="region"
      aria-label="Backend change required notice"
      className={`rounded-2xl border border-amber-500/40 bg-amber-950/20 backdrop-blur-md p-6 text-slate-200 mb-8 shadow-lg shadow-amber-950/10 ${className}`}
    >
      <div className="flex flex-wrap items-center justify-between gap-3 mb-4">
        <div className="flex items-center gap-3">
          <div className="p-2 rounded-xl bg-amber-500/10 border border-amber-500/30 text-amber-400">
            <AlertTriangle className="w-5 h-5 shrink-0" aria-hidden="true" />
          </div>
          <div>
            <h3 className="text-base font-bold text-amber-200">
              Workflow Monitoring Surface Blocked
            </h3>
            <p className="text-xs text-amber-300/80 font-mono mt-0.5">
              Citation: {gapCitation}
            </p>
          </div>
        </div>
        <StatusPill status="PENDING" label="BACKEND CHANGE REQUIRED" />
      </div>

      <p className="text-sm text-slate-300 leading-relaxed mb-4">
        {explanation}
      </p>

      {proposedEndpoints.length > 0 && (
        <div className="mt-4 pt-4 border-t border-amber-500/20">
          <h4 className="text-xs font-semibold uppercase tracking-wider text-amber-400 mb-3">
            Proposed Endpoint Contracts (Awaiting Backend Implementation)
          </h4>
          <div className="overflow-x-auto rounded-xl border border-slate-800 bg-slate-950/60">
            <table className="w-full text-left text-xs text-slate-300 divide-y divide-slate-800">
              <thead className="bg-slate-900/80 text-slate-400 font-semibold uppercase tracking-wider">
                <tr>
                  <th scope="col" className="px-4 py-2.5">Method & Path</th>
                  <th scope="col" className="px-4 py-2.5">Auth Required</th>
                  <th scope="col" className="px-4 py-2.5">Description</th>
                  <th scope="col" className="px-4 py-2.5">Proposed Response</th>
                </tr>
              </thead>
              <tbody className="divide-y divide-slate-800/60 font-mono">
                {proposedEndpoints.map((ep, idx) => (
                  <tr key={idx} className="hover:bg-slate-900/40">
                    <td className="px-4 py-2.5 text-sky-400 font-bold whitespace-nowrap">
                      <span className="text-amber-400 font-semibold mr-1.5">{ep.method}</span>
                      {ep.path}
                    </td>
                    <td className="px-4 py-2.5 text-slate-300 whitespace-nowrap">{ep.auth}</td>
                    <td className="px-4 py-2.5 font-sans text-slate-300 min-w-[200px]">{ep.description}</td>
                    <td className="px-4 py-2.5 text-slate-400 max-w-xs truncate" title={ep.responseShape}>
                      {ep.responseShape}
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        </div>
      )}
    </div>
  );
};
