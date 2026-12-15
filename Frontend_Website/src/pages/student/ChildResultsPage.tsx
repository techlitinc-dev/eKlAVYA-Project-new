import React, { useEffect, useState } from 'react';
import { useParams, useNavigate, useSearchParams } from 'react-router-dom';
import { useAuth } from '../../context/AuthContext';
import { useStudentIdentity } from '../../context/useStudentIdentity';
import { childAnalyticsRepository } from '../../services/analyticsRepository';
import { AnalyticsReport } from '../../types/analytics';
import { AnalyticsReportViewer } from '../../components/analytics/AnalyticsReportViewer';
import { GlassCard } from '../../components/glass/GlassCard';
import { GlassButton } from '../../components/glass/GlassButton';
import { FEATURE_NAMES } from '../../lib/featureNames';
import {
  Award,
  Calendar,
  ArrowLeft,
  ChevronRight,
  TrendingUp,
  FileText,
  AlertTriangle,
  RotateCcw,
  Sparkles,
  ClipboardList,
  CheckCircle2,
  Clock,
} from 'lucide-react';

export const ChildResultsPage: React.FC = () => {
  const { analyticsId } = useParams<{ analyticsId?: string }>();
  const [searchParams] = useSearchParams();
  const navigate = useNavigate();
  const { session, user } = useAuth();

  // GAP-029: never fall back to a demo identity — null until a real student
  // session exists; the history view below is gated on it. (Detail view
  // fetches by analytics ID with token auth and needs no studentId.)
  const studentId = useStudentIdentity();

  // Mode: detail if analyticsId is present in URL, otherwise history
  const isDetailMode = Boolean(analyticsId);

  // Detail View State
  const [selectedReport, setSelectedReport] = useState<AnalyticsReport | null>(null);
  const [detailLoading, setDetailLoading] = useState(false);
  const [detailError, setDetailError] = useState<string | null>(null);
  const [isCached, setIsCached] = useState(false);

  // History List State
  const [historyReports, setHistoryReports] = useState<AnalyticsReport[]>([]);
  const [historyLoading, setHistoryLoading] = useState(false);
  const [historyError, setHistoryError] = useState<string | null>(null);

  // Load individual report for detail view
  useEffect(() => {
    if (!analyticsId) {
      setSelectedReport(null);
      setDetailError(null);
      return;
    }

    let isMounted = true;
    setDetailLoading(true);
    setDetailError(null);
    setIsCached(false);

    const fetchReport = async () => {
      try {
        const report = await childAnalyticsRepository.getReport(analyticsId);
        if (!isMounted) return;

        // Try enriching insights if null
        if (!report.ai_insights) {
          try {
            const extraInsights = await childAnalyticsRepository.getInsights(analyticsId);
            if (extraInsights && isMounted) {
              report.ai_insights = extraInsights;
            }
          } catch {
            // 404 is normal when insights aren't available
          }
        }

        // Try enriching priority topics if empty
        if (!report.priority_topics || report.priority_topics.length === 0) {
          try {
            const weakTopics = await childAnalyticsRepository.getWeakTopics(analyticsId);
            if (weakTopics && weakTopics.length > 0 && isMounted) {
              report.priority_topics = weakTopics;
            }
          } catch {
            // Optional fallback
          }
        }

        setSelectedReport(report);
      } catch (err: any) {
        if (!isMounted) return;
        console.warn('Failed to fetch analytics report:', err);
        setDetailError(err?.message || 'Unable to load the requested analytics report.');
      } finally {
        if (isMounted) {
          setDetailLoading(false);
        }
      }
    };

    fetchReport();

    return () => {
      isMounted = false;
    };
  }, [analyticsId]);

  // Load history list when in history mode
  useEffect(() => {
    if (isDetailMode || !studentId) return;

    let isMounted = true;
    setHistoryLoading(true);
    setHistoryError(null);

    const fetchHistory = async () => {
      try {
        const reports = await childAnalyticsRepository.getStudentHistory(studentId, 10, 0);
        if (!isMounted) return;
        setHistoryReports(reports || []);
      } catch (err: any) {
        if (!isMounted) return;
        console.warn('Failed to fetch student analytics history:', err);
        setHistoryError(err?.message || 'Failed to load test history. Please try again.');
      } finally {
        if (isMounted) {
          setHistoryLoading(false);
        }
      }
    };

    fetchHistory();

    return () => {
      isMounted = false;
    };
  }, [isDetailMode, studentId]);

  // -------------------------------------------------------------------------
  // DETAIL VIEW
  // -------------------------------------------------------------------------
  if (isDetailMode) {
    if (detailLoading) {
      return (
        <div className="max-w-5xl mx-auto py-10 px-4 space-y-6" data-testid="detail-loading">
          <div className="flex items-center gap-3">
            <GlassButton
              kind="secondary"
              label="Back to History"
              icon={<ArrowLeft className="h-4 w-4" />}
              onClick={() => navigate('/student/results')}
            />
          </div>
          <GlassCard className="p-12 text-center space-y-4">
            <div className="animate-spin rounded-full h-10 w-10 border-b-2 border-[var(--color-primary)] mx-auto" />
            <p className="text-sm font-semibold text-[var(--color-text-primary)]">Loading Evaluation Report...</p>
            <p className="text-xs text-[var(--color-text-primary)]/50">Fetching diagnostic evaluation metrics from evaluation engine</p>
          </GlassCard>
        </div>
      );
    }

    if (detailError) {
      return (
        <div className="max-w-4xl mx-auto py-10 px-4 space-y-6" data-testid="detail-error">
          <div className="flex items-center gap-3">
            <GlassButton
              kind="secondary"
              label="Back to History"
              icon={<ArrowLeft className="h-4 w-4" />}
              onClick={() => navigate('/student/results')}
            />
          </div>
          <GlassCard className="p-8 sm:p-12 text-center flex flex-col items-center justify-center gap-4">
            <div className="flex h-12 w-12 items-center justify-center rounded-2xl bg-[var(--color-error)]/15 text-[var(--color-error)] border border-[var(--color-error)]/30">
              <AlertTriangle className="h-6 w-6" aria-hidden="true" />
            </div>
            <div>
              <h2 className="text-lg font-bold text-[var(--color-text-primary)]">Analysis Report Not Found</h2>
              <p className="text-xs text-[var(--color-text-primary)]/60 mt-1 max-w-md mx-auto">
                {detailError}
              </p>
            </div>
            <div className="flex items-center gap-3 mt-2">
              <GlassButton
                kind="primary"
                label="Retry Loading"
                icon={<RotateCcw className="h-4 w-4" />}
                onClick={() => window.location.reload()}
              />
              <GlassButton
                kind="secondary"
                label="Go to Dashboard"
                onClick={() => navigate('/student/dashboard')}
              />
            </div>
          </GlassCard>
        </div>
      );
    }

    if (selectedReport) {
      return (
        <div className="py-6 px-4 sm:px-6 lg:px-8 space-y-6">
          {isCached && (
            <div className="max-w-7xl mx-auto p-3 rounded-xl bg-[var(--color-primary-variant)]/10 border border-[var(--color-primary-variant)]/30 text-xs text-[var(--color-primary-variant)] flex items-center gap-2">
              <Sparkles className="h-4 w-4 shrink-0" aria-hidden="true" />
              <span>Offline Notice: You are viewing a locally cached diagnostic evaluation report.</span>
            </div>
          )}

          <AnalyticsReportViewer
            report={selectedReport}
            isParentView={false}
            onBack={() => navigate('/student/results')}
            onRetake={() => navigate('/student/tests')}
          />
        </div>
      );
    }
  }

  // -------------------------------------------------------------------------
  // HISTORY LIST VIEW
  // -------------------------------------------------------------------------
  return (
    <div className="max-w-6xl mx-auto py-8 px-4 sm:px-6 space-y-8" data-testid="student-results-history">
      {/* Page Header */}
      <div className="flex flex-wrap items-center justify-between gap-4 border-b border-[var(--color-glass-border)] pb-5">
        <div className="flex items-center gap-3">
          <div className="flex h-11 w-11 items-center justify-center rounded-xl bg-[var(--color-primary)]/20 border border-[var(--color-primary)]/40 text-[var(--color-primary-variant)]">
            <Award className="h-6 w-6" aria-hidden="true" />
          </div>
          <div>
            <h1 className="text-2xl font-black text-[var(--color-text-primary)] tracking-tight">{FEATURE_NAMES.studentTestResults}</h1>
            <p className="text-xs text-[var(--color-text-primary)]/60">
              Review diagnostic evaluation reports, weak-topic focus areas, and AI insights
            </p>
          </div>
        </div>

        <GlassButton
          kind="secondary"
          label="Back to Dashboard"
          icon={<ArrowLeft className="h-4 w-4" />}
          onClick={() => navigate('/student/dashboard')}
        />
      </div>

      {/* History List Content */}
      {historyLoading ? (
        <GlassCard className="p-12 text-center space-y-3">
          <div className="animate-spin rounded-full h-9 w-9 border-b-2 border-[var(--color-primary)] mx-auto" />
          <p className="text-sm font-semibold text-[var(--color-text-primary)]">Loading Assessment History...</p>
        </GlassCard>
      ) : historyError ? (
        <GlassCard className="p-8 text-center space-y-3">
          <AlertTriangle className="h-8 w-8 text-[var(--color-error)] mx-auto" aria-hidden="true" />
          <p className="text-sm font-semibold text-[var(--color-text-primary)]">Failed to load test history</p>
          <p className="text-xs text-[var(--color-text-primary)]/60">{historyError}</p>
          <GlassButton
            kind="primary"
            label="Try Again"
            onClick={() => window.location.reload()}
            className="mt-2"
          />
        </GlassCard>
      ) : historyReports.length === 0 ? (
        <GlassCard
          className="p-10 sm:p-14 text-center flex flex-col items-center justify-center gap-4"
          data-testid="history-empty"
        >
          <div className="flex h-14 w-14 items-center justify-center rounded-2xl bg-[var(--color-glass-surface)] border border-[var(--color-glass-border)] text-[var(--color-text-primary)]/40">
            <ClipboardList className="h-7 w-7" aria-hidden="true" />
          </div>
          <div className="space-y-1">
            <h2 className="text-lg font-bold text-[var(--color-text-primary)]">No analyses yet — complete a test.</h2>
            <p className="text-xs text-[var(--color-text-primary)]/60 max-w-md mx-auto">
              You haven't completed any diagnostic tests yet. Schedule or launch a diagnostic test from the CBT portal to unlock comprehensive AI analytics.
            </p>
          </div>
          <div className="pt-2">
            <GlassButton
              kind="primary"
              label="Go to Diagnostic Tests"
              icon={<TrendingUp className="h-4 w-4" />}
              onClick={() => navigate('/student/tests')}
            />
          </div>
        </GlassCard>
      ) : (
        <div className="space-y-4" data-testid="history-list">
          <div className="flex items-center justify-between text-xs text-[var(--color-text-primary)]/60 px-1">
            <span>Completed Assessments ({historyReports.length})</span>
            <span>Showing latest 10</span>
          </div>

          <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
            {historyReports.map((report, idx) => {
              const overview = report.overview;
              const repId = report.analytics_id || `report-${idx}`;
              const exam = overview?.exam_type || 'DIAGNOSTIC TEST';
              const pct = Math.round(overview?.percentage ?? 0);
              const score = overview?.total_score ?? 0;
              const maxScore = overview?.max_score ?? 0;
              const accuracy = Math.round(overview?.accuracy ?? 0);

              const formattedDate = report.generated_at
                ? (() => {
                    try {
                      return new Date(report.generated_at).toLocaleDateString(undefined, {
                        year: 'numeric',
                        month: 'short',
                        day: 'numeric',
                      });
                    } catch {
                      return 'Recent';
                    }
                  })()
                : 'Recent';

              return (
                <GlassCard
                  key={repId}
                  data-testid={`history-item-${repId}`}
                  className="p-5 flex flex-col justify-between space-y-4 hover:border-[var(--color-glass-border)] transition-all cursor-pointer"
                  onClick={() => navigate(`/student/results/${encodeURIComponent(repId)}`)}
                >
                  <div className="space-y-3">
                    <div className="flex items-center justify-between">
                      <span className="px-2.5 py-0.5 rounded-full text-xs font-semibold bg-[var(--color-primary)]/20 border border-[var(--color-primary-variant)]/40 text-[var(--color-primary-variant)]">
                        {exam}
                      </span>
                      <span className="flex items-center gap-1.5 text-xs text-[var(--color-text-primary)]/60">
                        <Calendar className="h-3.5 w-3.5" aria-hidden="true" />
                        <span>{formattedDate}</span>
                      </span>
                    </div>

                    <div className="flex items-baseline justify-between pt-1">
                      <div>
                        <span className="text-2xl font-black text-[var(--color-text-primary)]">{score}</span>
                        <span className="text-xs text-[var(--color-text-primary)]/50 ml-1">/ {maxScore} Marks</span>
                      </div>
                      <div className="flex items-center gap-2">
                        <span className="px-2.5 py-1 rounded-lg text-xs font-bold bg-[var(--color-success)]/15 text-[var(--color-success)] border border-[var(--color-success)]/30">
                          {pct}% Score
                        </span>
                        <span className="px-2.5 py-1 rounded-lg text-xs font-bold bg-[var(--color-secondary)]/15 text-[var(--color-secondary)] border border-[var(--color-secondary)]/30">
                          {accuracy}% Accuracy
                        </span>
                      </div>
                    </div>
                  </div>

                  <div className="flex items-center justify-between pt-3 border-t border-[var(--color-glass-border)] text-xs">
                    <span className="text-[var(--color-primary-variant)] font-medium flex items-center gap-1">
                      <FileText className="h-3.5 w-3.5" aria-hidden="true" />
                      <span>View Full Diagnostic Report</span>
                    </span>
                    <ChevronRight className="h-4 w-4 text-[var(--color-text-primary)]/40 group-hover:text-[var(--color-text-primary)]" aria-hidden="true" />
                  </div>
                </GlassCard>
              );
            })}
          </div>
        </div>
      )}
    </div>
  );
};
