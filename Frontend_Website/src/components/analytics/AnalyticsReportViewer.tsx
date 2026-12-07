import React from 'react';
import { AnalyticsReport } from '../../types/analytics';
import { OverviewCard } from './OverviewCard';
import { SubjectAnalysisList } from './SubjectAnalysisCard';
import { TopicAnalysisTable } from './TopicAnalysisTable';
import { PriorityTopicsList } from './PriorityTopicsList';
import { AiInsightsCard } from './AiInsightsCard';
import { GlassButton } from '../glass/GlassButton';
import {
  ArrowLeft,
  RotateCcw,
  ShieldCheck,
  FileText,
} from 'lucide-react';

export interface AnalyticsReportViewerProps {
  report: AnalyticsReport;
  onRetake?: () => void;
  onBack?: () => void;
  isParentView?: boolean;
  className?: string;
}

export const AnalyticsReportViewer: React.FC<AnalyticsReportViewerProps> = ({
  report,
  onRetake,
  onBack,
  isParentView = false,
  className = '',
}) => {
  if (!report || !report.overview) {
    return (
      <div className="p-8 text-center text-[#F5F6FA]/70" data-testid="report-viewer-empty">
        <FileText className="h-10 w-10 text-[#F5F6FA]/40 mx-auto mb-2" aria-hidden="true" />
        <p className="text-base font-semibold text-[#F5F6FA]">No Analytics Report Data Available</p>
        <p className="text-xs text-[#F5F6FA]/50 mt-1">
          The requested diagnostic report could not be found or has not been generated yet.
        </p>
      </div>
    );
  }

  const examType = report.overview.exam_type || 'DIAGNOSTIC TEST';
  const generatedAt = report.generated_at;

  return (
    <div
      data-testid="analytics-report-viewer"
      className={`space-y-8 max-w-7xl mx-auto ${className}`}
      role="main"
      aria-label={`Analytics Report for ${examType}`}
    >
      {/* Top Action Bar */}
      <div className="flex flex-wrap items-center justify-between gap-4 border-b border-white/10 pb-4">
        <div className="flex items-center gap-3">
          {onBack && (
            <GlassButton
              kind="secondary"
              label="Back"
              icon={<ArrowLeft className="h-4 w-4" aria-hidden="true" />}
              onClick={onBack}
              className="px-3 py-1.5 text-xs"
              aria-label="Go back"
            />
          )}

          <div>
            <h1 className="text-2xl font-extrabold text-[#F5F6FA] tracking-tight">
              Diagnostic Test Analysis
            </h1>
            <p className="text-xs text-[#F5F6FA]/60">
              Exam: <strong className="text-[#A29BFE]">{examType}</strong>
              {report.analytics_id && (
                <span className="ml-2 font-mono text-[11px] text-[#F5F6FA]/40">
                  ID: {report.analytics_id}
                </span>
              )}
            </p>
          </div>
        </div>

        <div className="flex items-center gap-3">
          {isParentView ? (
            <span className="inline-flex items-center gap-1.5 px-3 py-1.5 rounded-xl text-xs font-semibold bg-[#A29BFE]/15 border border-[#A29BFE]/40 text-[#A29BFE]">
              <ShieldCheck className="h-4 w-4 text-[#A29BFE]" aria-hidden="true" />
              <span>Parent Portal View</span>
            </span>
          ) : (
            onRetake && (
              <GlassButton
                kind="primary"
                label="Practice Similar Test"
                icon={<RotateCcw className="h-4 w-4" aria-hidden="true" />}
                onClick={onRetake}
                className="px-4 py-2 text-xs font-semibold"
              />
            )
          )}
        </div>
      </div>

      {/* 1. Overview Section */}
      <section aria-labelledby="section-overview">
        <OverviewCard overview={report.overview} generatedAt={generatedAt} />
      </section>

      {/* 2. Priority Topics for Revision (Ranked HIGH > MEDIUM > LOW) */}
      <section aria-labelledby="section-priority-topics">
        <PriorityTopicsList priorityTopics={report.priority_topics} />
      </section>

      {/* 3. Subject Breakdown */}
      <section aria-labelledby="section-subject-analysis">
        <SubjectAnalysisList subjects={report.subject_analysis} />
      </section>

      {/* 4. Granular Topic-Level Analysis */}
      <section aria-labelledby="section-topic-analysis">
        <TopicAnalysisTable topics={report.topic_analysis} />
      </section>

      {/* 5. Qualitative AI Diagnostic Insights */}
      <section aria-labelledby="section-ai-insights">
        <AiInsightsCard insights={report.ai_insights} />
      </section>
    </div>
  );
};
