import React, { useEffect, useState } from 'react';
import { useParams, useNavigate, useSearchParams } from 'react-router-dom';
import { useAuth } from '../../context/AuthContext';
import { apiFetch } from '../../lib/api';
import { parentAnalyticsRepository } from '../../services/analyticsRepository';
import { AnalyticsReport } from '../../types/analytics';
import { AnalyticsReportViewer } from '../../components/analytics/AnalyticsReportViewer';
import { GlassCard } from '../../components/glass/GlassCard';
import { GlassButton } from '../../components/glass/GlassButton';
import {
  ShieldCheck,
  Calendar,
  ArrowLeft,
  ChevronRight,
  TrendingUp,
  FileText,
  AlertTriangle,
  RotateCcw,
  Sparkles,
  ClipboardList,
  User,
  Users,
} from 'lucide-react';

export const ParentResultsViewerPage: React.FC = () => {
  const { analyticsId } = useParams<{ analyticsId?: string }>();
  const [searchParams, setSearchParams] = useSearchParams();
  const navigate = useNavigate();
  const { session, user } = useAuth();

  // Active child ID from query parameter or the authenticated session —
  // never a placeholder child belonging to another family.
  const queryChildId = searchParams.get('childId');
  const [selectedChildId, setSelectedChildId] = useState<string>(
    queryChildId || session?.studentId || ''
  );

  // Real children linked to this parent, for the viewer switcher chips.
  const [childrenList, setChildrenList] = useState<any[]>([]);
  useEffect(() => {
    const parentId = session?.parent_id;
    if (!parentId || session?.role !== 'parent') return;
    let cancelled = false;
    // Attach the parent session's own token explicitly (identity-credential
    // pairing by construction).
    apiFetch(`/api/parent/children?parent_id=${encodeURIComponent(parentId)}`, {
      headers: { Authorization: `Bearer ${session?.token}` },
    })
      .then((res) => {
        if (cancelled || !Array.isArray(res) || res.length === 0) return;
        setChildrenList(res);
        const validIds = res.map((c: any) => c.child_id || c.student_id);
        // Snap to a real linked child when nothing is selected OR the current
        // selection is stale (e.g. a child id cached from another account) —
        // never keep displaying a student this parent does not own.
        setSelectedChildId((prev) => (validIds.includes(prev) ? prev : validIds[0] || ''));
      })
      .catch(() => {});
    return () => {
      cancelled = true;
    };
  }, [session?.parent_id, session?.role]);

  // Sync if query param changes
  useEffect(() => {
    if (queryChildId && queryChildId !== selectedChildId) {
      setSelectedChildId(queryChildId);
    }
  }, [queryChildId]);

  // Mode: detail if analyticsId is present in URL, otherwise history
  const isDetailMode = Boolean(analyticsId);

  // Detail View State
  const [selectedReport, setSelectedReport] = useState<AnalyticsReport | null>(null);
  const [detailLoading, setDetailLoading] = useState(false);
  const [detailError, setDetailError] = useState<string | null>(null);

  // History List State
  const [historyReports, setHistoryReports] = useState<AnalyticsReport[]>([]);
  const [historyLoading, setHistoryLoading] = useState(false);
  const [historyError, setHistoryError] = useState<string | null>(null);

  // Load individual report for detail view (Strictly read-only via parent repository)
  useEffect(() => {
    if (!analyticsId) {
      setSelectedReport(null);
      setDetailError(null);
      return;
    }

    let isMounted = true;
    setDetailLoading(true);
    setDetailError(null);

    const fetchReport = async () => {
      try {
        const report = await parentAnalyticsRepository.getReport(analyticsId);
        if (!isMounted) return;

        // Try enriching insights if null
        if (!report.ai_insights) {
          try {
            const extraInsights = await parentAnalyticsRepository.getInsights(analyticsId);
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
            const weakTopics = await parentAnalyticsRepository.getWeakTopics(analyticsId);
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
        console.warn('Failed to fetch parent analytics report:', err);
        setDetailError(err?.message || 'Unable to load the requested student analytics report.');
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

  // Load history list when in history mode for the selected child
  useEffect(() => {
    if (isDetailMode) return;
    if (!selectedChildId) {
      setHistoryLoading(false);
      return;
    }

    let isMounted = true;
    setHistoryLoading(true);
    setHistoryError(null);

    const fetchHistory = async () => {
      try {
        const reports = await parentAnalyticsRepository.getStudentHistory(selectedChildId, 10, 0);
        if (!isMounted) return;
        setHistoryReports(reports || []);
      } catch (err: any) {
        if (!isMounted) return;
        console.warn('Failed to fetch child analytics history:', err);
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
  }, [isDetailMode, selectedChildId]);

  const handleChildSelect = (childId: string) => {
    setSelectedChildId(childId);
    setSearchParams({ childId });
  };

  // -------------------------------------------------------------------------
  // DETAIL VIEW (PARENT READ-ONLY)
  // -------------------------------------------------------------------------
  if (isDetailMode) {
    if (detailLoading) {
      return (
        <div className="max-w-5xl mx-auto py-10 px-4 space-y-6" data-testid="parent-detail-loading">
          <div className="flex items-center gap-3">
            <GlassButton
              kind="secondary"
              label="Back to Child Reports"
              icon={<ArrowLeft className="h-4 w-4" />}
              onClick={() => navigate(`/parent/results?childId=${encodeURIComponent(selectedChildId)}`)}
            />
          </div>
          <GlassCard className="p-12 text-center space-y-4">
            <div className="animate-spin rounded-full h-10 w-10 border-b-2 border-[var(--color-primary-variant)] mx-auto" />
            <p className="text-sm font-semibold text-[var(--color-text-primary)]">Loading Student Report...</p>
            <p className="text-xs text-[var(--color-text-primary)]/50">Retrieving diagnostic analytics in Parent Read-Only mode</p>
          </GlassCard>
        </div>
      );
    }

    if (detailError) {
      return (
        <div className="max-w-4xl mx-auto py-10 px-4 space-y-6" data-testid="parent-detail-error">
          <div className="flex items-center gap-3">
            <GlassButton
              kind="secondary"
              label="Back to Child Reports"
              icon={<ArrowLeft className="h-4 w-4" />}
              onClick={() => navigate(`/parent/results?childId=${encodeURIComponent(selectedChildId)}`)}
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
                label="Back to Reports"
                onClick={() => navigate(`/parent/results?childId=${encodeURIComponent(selectedChildId)}`)}
              />
              <GlassButton
                kind="secondary"
                label="Parent Dashboard"
                onClick={() => navigate('/parent/dashboard')}
              />
            </div>
          </GlassCard>
        </div>
      );
    }

    if (selectedReport) {
      return (
        <div className="py-6 px-4 sm:px-6 lg:px-8 space-y-6" data-testid="parent-detail-container">
          <div className="flex flex-wrap items-center justify-between gap-4 p-4 rounded-2xl bg-sky-500/10 border border-sky-500/20">
            <div className="flex items-center gap-2">
              <Sparkles className="w-5 h-5 text-sky-400" />
              <span className="text-xs text-sky-200">
                Ready to take action on these diagnostic insights?
              </span>
            </div>
            <button
              onClick={() =>
                navigate(
                  `/parent/schedule/generate/${encodeURIComponent(selectedChildId)}?analyticsId=${encodeURIComponent(
                    selectedReport.analytics_id
                  )}`
                )
              }
              className="px-4 py-2 rounded-xl bg-sky-500 hover:bg-sky-400 text-slate-950 font-extrabold text-xs cursor-pointer transition-all flex items-center gap-2 shadow-lg shadow-sky-500/20"
            >
              <Calendar className="w-4 h-4" />
              <span>Generate Personalized Study Plan →</span>
            </button>
          </div>

          <AnalyticsReportViewer
            report={selectedReport}
            isParentView={true}
            onBack={() => navigate(`/parent/results?childId=${encodeURIComponent(selectedChildId)}`)}
          />
        </div>
      );
    }
  }

  // -------------------------------------------------------------------------
  // HISTORY LIST VIEW
  // -------------------------------------------------------------------------
  return (
    <div className="max-w-6xl mx-auto py-8 px-4 sm:px-6 space-y-8" data-testid="parent-results-history">
      {/* Page Header */}
      <div className="flex flex-wrap items-center justify-between gap-4 border-b border-[var(--color-glass-border)] pb-5">
        <div className="flex items-center gap-3">
          <div className="flex h-11 w-11 items-center justify-center rounded-xl bg-[var(--color-primary-variant)]/20 border border-[var(--color-primary-variant)]/40 text-[var(--color-primary-variant)]">
            <ShieldCheck className="h-6 w-6" aria-hidden="true" />
          </div>
          <div>
            <div className="flex items-center gap-2">
              <h1 className="text-2xl font-black text-[var(--color-text-primary)] tracking-tight">Child Test Results</h1>
              <span className="px-2.5 py-0.5 rounded-full text-[11px] font-bold bg-[var(--color-primary-variant)]/15 border border-[var(--color-primary-variant)]/30 text-[var(--color-primary-variant)]">
                Read-Only
              </span>
            </div>
            <p className="text-xs text-[var(--color-text-primary)]/60">
              Verified evaluation reports, strengths & weaknesses, and recommended intervention areas
            </p>
          </div>
        </div>

        <GlassButton
          kind="secondary"
          label="Back to Dashboard"
          icon={<ArrowLeft className="h-4 w-4" />}
          onClick={() => navigate('/parent/dashboard')}
        />
      </div>

      {/* Child Switcher Chips */}
      <div className="flex items-center gap-2 p-3 rounded-xl bg-[var(--color-glass-surface)] border border-[var(--color-glass-border)] text-xs text-[var(--color-text-primary)]/80">
        <Users className="h-4 w-4 text-[var(--color-primary-variant)] shrink-0" aria-hidden="true" />
        <span className="text-[var(--color-text-primary)]/60 font-medium">Viewing Student:</span>
        <div className="flex items-center gap-2 flex-wrap">
          {childrenList.length > 0 ? (
            childrenList.map((c: any) => {
              const cid = c.child_id || c.student_id;
              return (
                <button
                  key={cid}
                  type="button"
                  onClick={() => handleChildSelect(cid)}
                  className={`px-3 py-1 rounded-lg text-xs font-semibold transition-all cursor-pointer ${
                    selectedChildId === cid
                      ? 'bg-[var(--color-primary)] text-white'
                      : 'bg-[var(--color-glass-surface)] text-[var(--color-text-primary)]/70 hover:text-white border border-[var(--color-glass-border)]'
                  }`}
                >
                  {c.name || cid}
                </button>
              );
            })
          ) : selectedChildId ? (
            <span className="px-3 py-1 rounded-lg text-xs font-semibold bg-[var(--color-primary)] text-white">
              Linked Student
            </span>
          ) : (
            <span className="text-xs text-[var(--color-text-primary)]/50">No child linked to this account</span>
          )}
          {selectedChildId && (
            <span className="font-mono text-[11px] text-[var(--color-text-primary)]/40">
              ID: {selectedChildId}
            </span>
          )}
        </div>
      </div>

      {/* History List Content */}
      {historyLoading ? (
        <GlassCard className="p-12 text-center space-y-3">
          <div className="animate-spin rounded-full h-9 w-9 border-b-2 border-[var(--color-primary-variant)] mx-auto" />
          <p className="text-sm font-semibold text-[var(--color-text-primary)]">Loading Student Reports...</p>
        </GlassCard>
      ) : historyError ? (
        <GlassCard className="p-8 text-center space-y-3">
          <AlertTriangle className="h-8 w-8 text-[var(--color-error)] mx-auto" aria-hidden="true" />
          <p className="text-sm font-semibold text-[var(--color-text-primary)]">Failed to load reports</p>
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
          data-testid="parent-history-empty"
        >
          <div className="flex h-14 w-14 items-center justify-center rounded-2xl bg-[var(--color-glass-surface)] border border-[var(--color-glass-border)] text-[var(--color-text-primary)]/40">
            <ClipboardList className="h-7 w-7" aria-hidden="true" />
          </div>
          <div className="space-y-1">
            <h2 className="text-lg font-bold text-[var(--color-text-primary)]">No test analyses available for this student.</h2>
            <p className="text-xs text-[var(--color-text-primary)]/60 max-w-md mx-auto">
              Your child has not completed any diagnostic tests yet. Schedule a diagnostic test to generate in-depth evaluation reports.
            </p>
          </div>
          <div className="pt-2">
            <GlassButton
              kind="primary"
              label="Schedule Diagnostic Test"
              icon={<TrendingUp className="h-4 w-4" />}
              onClick={() => navigate('/parent/schedule-test')}
            />
          </div>
        </GlassCard>
      ) : (
        <div className="space-y-4" data-testid="parent-history-list">
          <div className="flex items-center justify-between text-xs text-[var(--color-text-primary)]/60 px-1">
            <span>Verified Evaluation Reports ({historyReports.length})</span>
            <span>Parent Read-Only Mode</span>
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
                  data-testid={`parent-history-item-${repId}`}
                  className="p-5 flex flex-col justify-between space-y-4 hover:border-[var(--color-glass-border)] transition-all cursor-pointer"
                  onClick={() => navigate(`/parent/results/${encodeURIComponent(repId)}?childId=${encodeURIComponent(selectedChildId)}`)}
                >
                  <div className="space-y-3">
                    <div className="flex items-center justify-between">
                      <span className="px-2.5 py-0.5 rounded-full text-xs font-semibold bg-[var(--color-primary-variant)]/20 border border-[var(--color-primary-variant)]/40 text-[var(--color-primary-variant)]">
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
                      <span>View Detailed Performance Report</span>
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
