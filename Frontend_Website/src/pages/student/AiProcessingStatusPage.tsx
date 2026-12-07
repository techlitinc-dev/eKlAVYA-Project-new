/**
 * Phase 10.2 — AI Analytics Processing Status Page
 *
 * Screen displaying live AI analysis status following text.md §6.1:
 * - Animated indeterminate progress
 * - Headline "Analyzing your performance", subtitle "This usually takes under a minute."
 * - StatusPill("PENDING")
 * - Elapsed-time clock
 * - Cancel button -> child dashboard
 * - FAILED_RETRYABLE state with genuine error copy & Retry button
 * - Terminal COMPLETED transition to results screen
 * - Accessibility: aria-live="polite" region announcing state transitions
 */

import React, { useEffect } from 'react';
import { useParams, useNavigate } from 'react-router-dom';
import {
  Clock,
  RotateCw,
  ArrowLeft,
  AlertTriangle,
  CheckCircle2,
  Sparkles,
  XCircle,
} from 'lucide-react';
import { useAiProcessingController } from '../../hooks/useAiProcessingController';
import { GlassCard } from '../../components/glass/GlassCard';
import { GlassButton } from '../../components/glass/GlassButton';
import { GlassProgress } from '../../components/glass/GlassProgress';
import { StatusPill } from '../../components/glass/StatusPill';

export const AiProcessingStatusPage: React.FC = () => {
  const { testId } = useParams<{ testId: string }>();
  const navigate = useNavigate();

  const { state, retry, cancel } = useAiProcessingController({
    testId,
    onComplete: (report) => {
      const id = report.analytics_id || state.analyticsId;
      if (id) {
        navigate(`/student/results/${encodeURIComponent(id)}`);
      }
    },
  });

  useEffect(() => {
    if (state.status === 'COMPLETED') {
      const id = state.report?.analytics_id || state.analyticsId;
      if (id) {
        navigate(`/student/results/${encodeURIComponent(id)}`);
      }
    }
  }, [state.status, state.analyticsId, state.report, navigate]);

  const handleCancel = () => {
    cancel();
    navigate('/student/dashboard');
  };

  const formatElapsed = (seconds: number): string => {
    const mins = Math.floor(seconds / 60);
    const secs = seconds % 60;
    return `${mins}:${secs < 10 ? '0' : ''}${secs}`;
  };

  // Determine accessibility announcement text for state transitions
  const getAccessibilityAnnouncement = (): string => {
    switch (state.status) {
      case 'TRIGGERING':
        return 'Initiating performance analysis.';
      case 'POLLING':
        return `Analysis in progress. Attempt ${state.pollAttempt}.`;
      case 'COMPLETED':
        return 'Performance analysis completed successfully.';
      case 'FAILED_RETRYABLE':
        return `Analysis interrupted: ${state.errorMessage || 'Please check your connection and retry.'}`;
      case 'FAILED':
        return `Analysis error: ${state.errorMessage || 'Unrecoverable error.'}`;
      default:
        return 'Analysis idle.';
    }
  };

  return (
    <div className="min-h-[80vh] flex items-center justify-center p-4">
      {/* Screen-reader live region announcing actual state transitions (text.md §6.1) */}
      <div aria-live="polite" aria-atomic="true" className="sr-only">
        {getAccessibilityAnnouncement()}
      </div>

      <GlassCard className="max-w-lg w-full p-8 text-center space-y-6 shadow-2xl relative overflow-hidden">
        {/* Top Status Pill */}
        <div className="flex justify-center">
          {state.status === 'COMPLETED' ? (
            <StatusPill status="COMPLETED" label="Completed" />
          ) : state.status === 'FAILED' ? (
            <StatusPill status="FAILED" label="Failed" />
          ) : state.status === 'FAILED_RETRYABLE' ? (
            <StatusPill status="FAILED" label="Action Required" />
          ) : (
            <StatusPill status="PENDING" label="Processing" />
          )}
        </div>

        {/* Processing State View */}
        {(state.status === 'TRIGGERING' || state.status === 'POLLING') && (
          <div className="space-y-6">
            <div className="space-y-2">
              <h1 className="text-2xl font-black text-white flex items-center justify-center gap-2">
                <Sparkles className="w-6 h-6 text-purple-400 animate-pulse" />
                Analyzing your performance
              </h1>
              <p className="text-xs text-slate-400">
                This usually takes under a minute. Generating diagnostic insights and topic weightages.
              </p>
            </div>

            {/* Indeterminate Glass Progress Bar (No fabricated percentages) */}
            <div className="py-2">
              <GlassProgress value={null} label="AI Diagnostic Pipeline" />
            </div>

            {/* Live Clock & Polling Attempt */}
            <div className="flex items-center justify-center gap-4 text-xs font-mono text-slate-400 pt-2 border-t border-slate-800/80">
              <div className="flex items-center gap-1.5">
                <Clock className="w-3.5 h-3.5 text-purple-400" />
                <span>Elapsed: {formatElapsed(state.elapsedSeconds)}</span>
              </div>
              {state.pollAttempt > 0 && (
                <div className="text-[11px] text-slate-500">
                  Sync check #{state.pollAttempt}
                </div>
              )}
            </div>

            {/* Cancel Action Button */}
            <div className="pt-4">
              <button
                type="button"
                onClick={handleCancel}
                className="text-xs text-slate-400 hover:text-white underline cursor-pointer transition-colors"
              >
                Cancel and return to Dashboard
              </button>
            </div>
          </div>
        )}

        {/* Failed Retryable State (Gap #4, 500, or Timeout) */}
        {state.status === 'FAILED_RETRYABLE' && (
          <div className="space-y-6 py-2">
            <div className="w-16 h-16 rounded-2xl bg-amber-500/10 border border-amber-500/20 flex items-center justify-center mx-auto text-amber-400">
              <AlertTriangle className="w-8 h-8" />
            </div>

            <div className="space-y-2">
              <h2 className="text-xl font-extrabold text-white">Analysis Delayed or Interrupted</h2>
              <p className="text-xs text-slate-400 max-w-sm mx-auto leading-relaxed">
                {state.errorMessage ||
                  'The AI analysis pipeline encountered a temporary backend issue. Your answers remain safely recorded.'}
              </p>
            </div>

            <div className="flex flex-col sm:flex-row items-center gap-3 pt-2">
              <GlassButton
                label="Retry Analysis"
                kind="primary"
                icon={<RotateCw className="w-4 h-4" />}
                onClick={retry}
                fullWidth
              />
              <GlassButton
                label="Return to Dashboard"
                kind="secondary"
                icon={<ArrowLeft className="w-4 h-4" />}
                onClick={handleCancel}
                fullWidth
              />
            </div>
          </div>
        )}

        {/* Terminal Failed State (400, 403, Missing Answers) */}
        {state.status === 'FAILED' && (
          <div className="space-y-6 py-2">
            <div className="w-16 h-16 rounded-2xl bg-rose-500/10 border border-rose-500/20 flex items-center justify-center mx-auto text-rose-400">
              <XCircle className="w-8 h-8" />
            </div>

            <div className="space-y-2">
              <h2 className="text-xl font-extrabold text-white">Analysis Could Not Be Started</h2>
              <p className="text-xs text-slate-400 max-w-sm mx-auto leading-relaxed">
                {state.errorMessage || 'Invalid test session or missing examination parameters.'}
              </p>
            </div>

            <div className="pt-2">
              <GlassButton
                label="Back to Dashboard"
                kind="secondary"
                icon={<ArrowLeft className="w-4 h-4" />}
                onClick={handleCancel}
                fullWidth
              />
            </div>
          </div>
        )}

        {/* Completed State */}
        {state.status === 'COMPLETED' && (
          <div className="space-y-6 py-2">
            <div className="w-16 h-16 rounded-2xl bg-emerald-500/10 border border-emerald-500/20 flex items-center justify-center mx-auto text-emerald-400">
              <CheckCircle2 className="w-8 h-8" />
            </div>

            <div className="space-y-2">
              <h2 className="text-xl font-extrabold text-white">Analysis Complete!</h2>
              <p className="text-xs text-slate-400 max-w-sm mx-auto leading-relaxed">
                Your performance scorecard and topic-level weak areas have been computed.
              </p>
            </div>

            <div className="pt-2">
              <GlassButton
                label="View Full Results"
                kind="primary"
                onClick={() => {
                  const id = state.report?.analytics_id || state.analyticsId;
                  if (id) {
                    navigate(`/student/results/${encodeURIComponent(id)}`);
                  } else {
                    navigate('/student/dashboard');
                  }
                }}
                fullWidth
              />
            </div>
          </div>
        )}

        {/* Idle Fallback */}
        {state.status === 'IDLE' && (
          <div className="space-y-3 py-6">
            <p className="text-xs text-slate-400">Initializing diagnostic session...</p>
          </div>
        )}
      </GlassCard>
    </div>
  );
};
