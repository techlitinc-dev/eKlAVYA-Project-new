/**
 * Phase 10 — AI Analytics Foundation Types & Decoders
 *
 * Implements strict TypeScript DTOs matching Backend/models/analytics_models.py
 * and flutter-docs/phase-10-ai-analysis-results/text.md §1 & §2.
 */

// ---------------------------------------------------------------------------
// Primitive enums & unions
// ---------------------------------------------------------------------------

export type AnalyticsStatus = 'pending' | 'completed' | 'failed' | 'cached';

export type PriorityLevel = 'HIGH' | 'MEDIUM' | 'LOW';

export type PerformanceLevel = 'strong' | 'moderate' | 'weak';

export interface QuestionAnswer {
  question_number: number;
  answer: string;
  time_taken?: number;
}

// ---------------------------------------------------------------------------
// 1. Analytics Request & Response (POST /api/analytics/generate)
// ---------------------------------------------------------------------------

export interface AnalyticsRequest {
  test_id: string;
  student_id: string;
  answers: Record<string, string> | Record<number, string> | QuestionAnswer[];
  include_ai_insights?: boolean;
  use_cache?: boolean;
}

export interface AnalyticsResponse {
  analytics_id: string;
  status: AnalyticsStatus;
  message?: string;
  report?: AnalyticsReport | null;
  error?: string | null;
  progress?: Record<string, any> | null;
}

// ---------------------------------------------------------------------------
// 2. Report Component Models (GET /api/analytics/{analytics_id})
// ---------------------------------------------------------------------------

export interface AnalyticsOverview {
  test_id: string;
  student_id: string;
  exam_type: string;
  total_score: number;
  max_score: number;
  percentage: number;
  percentile?: number | null;
  accuracy: number;
  time_taken?: number | null;
  total_questions: number;
  attempted: number;
  correct: number;
  incorrect: number;
  unattempted: number;
}

export interface SubjectAnalysis {
  subject: string;
  score: number;
  max_score: number;
  percentage: number;
  accuracy: number;
  total_questions: number;
  attempted: number;
  correct: number;
  incorrect: number;
  strengths: string[];
  weaknesses: string[];
  ai_insights?: string | null;
  top_topics: string[];
  weak_topics: string[];
}

export interface TopicAnalysis {
  topic: string;
  subject: string;
  accuracy: number;
  total_questions: number;
  correct: number;
  incorrect: number;
  priority: PriorityLevel;
  estimated_hours: number;
  recommendation: string;
  performance_level?: PerformanceLevel | null;
  gap_from_benchmark?: number | null;
}

export interface InsightItem {
  topic?: string;
  subject?: string;
  accuracy?: number;
  reason?: string;
  recommendation?: string;
  priority?: string;
  estimated_study_hours?: number;
  [key: string]: any;
}

export interface AnalyticsInsights {
  strengths: (InsightItem | Record<string, any>)[];
  weaknesses: (InsightItem | Record<string, any>)[];
  learning_patterns: string[];
  overall_assessment: string;
  study_strategy: string;
}

export interface PriorityTopic {
  topic: string;
  subject: string;
  priority: PriorityLevel;
  reason: string;
  estimated_hours: number;
  current_accuracy: number;
  target_accuracy: number;
  action_items: string[];
}

export interface VisualizationData {
  accuracy_by_subject?: Record<string, any> | null;
  time_spent_by_subject?: Record<string, any> | null;
  score_comparison?: Record<string, any> | null;
}

export interface AnalyticsReport {
  analytics_id?: string | null;
  overview: AnalyticsOverview;
  subject_analysis: SubjectAnalysis[];
  topic_analysis: TopicAnalysis[];
  ai_insights?: AnalyticsInsights | null;
  priority_topics: PriorityTopic[];
  visualization_data?: VisualizationData | null;
  metadata?: Record<string, any> | null;
  generated_at?: string | null;
}

// ---------------------------------------------------------------------------
// Safe parsing / helper decoders
// Defensive: handles stringified numbers, missing arrays, nullable insights
// ---------------------------------------------------------------------------

function toNum(val: any, fallback = 0): number {
  if (val === null || val === undefined) return fallback;
  const n = Number(val);
  return Number.isFinite(n) ? n : fallback;
}

function toNullableNum(val: any): number | null {
  if (val === null || val === undefined || val === '') return null;
  const n = Number(val);
  return Number.isFinite(n) ? n : null;
}

function toStringList(val: any): string[] {
  if (!Array.isArray(val)) return [];
  return val.map((item) => String(item ?? '').trim()).filter((s) => s.length > 0);
}

function normalizePriority(val: any): PriorityLevel {
  const norm = String(val || '').trim().toUpperCase();
  if (norm === 'HIGH') return 'HIGH';
  if (norm === 'LOW') return 'LOW';
  return 'MEDIUM';
}

function normalizePerformance(val: any): PerformanceLevel | null {
  if (!val) return null;
  const norm = String(val).trim().toLowerCase();
  if (norm === 'strong' || norm === 'moderate' || norm === 'weak') {
    return norm as PerformanceLevel;
  }
  return null;
}

export function decodeAnalyticsOverview(raw: any): AnalyticsOverview {
  if (!raw || typeof raw !== 'object') {
    throw new Error('Invalid overview payload: must be a non-null object');
  }
  return {
    test_id: String(raw.test_id || ''),
    student_id: String(raw.student_id || ''),
    exam_type: String(raw.exam_type || 'JEE_MAIN').toUpperCase(),
    total_score: Math.round(toNum(raw.total_score, 0)),
    max_score: Math.max(1, Math.round(toNum(raw.max_score, 60))),
    percentage: toNum(raw.percentage, 0),
    percentile: toNullableNum(raw.percentile),
    accuracy: toNum(raw.accuracy, 0),
    time_taken: toNullableNum(raw.time_taken),
    total_questions: Math.max(0, Math.round(toNum(raw.total_questions, 0))),
    attempted: Math.round(toNum(raw.attempted, 0)),
    correct: Math.round(toNum(raw.correct, 0)),
    incorrect: Math.round(toNum(raw.incorrect, 0)),
    unattempted: Math.round(toNum(raw.unattempted, 0)),
  };
}

export function decodeSubjectAnalysis(raw: any): SubjectAnalysis {
  if (!raw || typeof raw !== 'object') {
    throw new Error('Invalid subject_analysis item');
  }
  return {
    subject: String(raw.subject || 'General'),
    score: Math.round(toNum(raw.score, 0)),
    max_score: Math.max(1, Math.round(toNum(raw.max_score, 20))),
    percentage: toNum(raw.percentage, 0),
    accuracy: toNum(raw.accuracy, 0),
    total_questions: Math.max(0, Math.round(toNum(raw.total_questions, 0))),
    attempted: Math.round(toNum(raw.attempted, 0)),
    correct: Math.round(toNum(raw.correct, 0)),
    incorrect: Math.round(toNum(raw.incorrect, 0)),
    strengths: toStringList(raw.strengths),
    weaknesses: toStringList(raw.weaknesses),
    ai_insights: raw.ai_insights ? String(raw.ai_insights) : null,
    top_topics: toStringList(raw.top_topics).slice(0, 3),
    weak_topics: toStringList(raw.weak_topics).slice(0, 3),
  };
}

export function decodeTopicAnalysis(raw: any): TopicAnalysis {
  if (!raw || typeof raw !== 'object') {
    throw new Error('Invalid topic_analysis item');
  }
  return {
    topic: String(raw.topic || 'General Topic'),
    subject: String(raw.subject || 'General'),
    accuracy: toNum(raw.accuracy, 0),
    total_questions: Math.max(0, Math.round(toNum(raw.total_questions, 0))),
    correct: Math.round(toNum(raw.correct, 0)),
    incorrect: Math.round(toNum(raw.incorrect, 0)),
    priority: normalizePriority(raw.priority),
    estimated_hours: Math.max(0, toNum(raw.estimated_hours, 0)),
    recommendation: String(raw.recommendation || ''),
    performance_level: normalizePerformance(raw.performance_level),
    gap_from_benchmark: toNullableNum(raw.gap_from_benchmark),
  };
}

export function decodeAnalyticsInsights(raw: any): AnalyticsInsights | null {
  if (!raw || typeof raw !== 'object') {
    return null;
  }
  return {
    strengths: Array.isArray(raw.strengths) ? raw.strengths.filter((s: any) => s && typeof s === 'object') : [],
    weaknesses: Array.isArray(raw.weaknesses) ? raw.weaknesses.filter((w: any) => w && typeof w === 'object') : [],
    learning_patterns: toStringList(raw.learning_patterns),
    overall_assessment: String(raw.overall_assessment || ''),
    study_strategy: String(raw.study_strategy || ''),
  };
}

export function decodePriorityTopic(raw: any): PriorityTopic {
  if (!raw || typeof raw !== 'object') {
    throw new Error('Invalid priority_topic item');
  }
  return {
    topic: String(raw.topic || ''),
    subject: String(raw.subject || ''),
    priority: normalizePriority(raw.priority),
    reason: String(raw.reason || ''),
    estimated_hours: Math.max(0, toNum(raw.estimated_hours, 0)),
    current_accuracy: toNum(raw.current_accuracy, 0),
    target_accuracy: toNum(raw.target_accuracy, 70),
    action_items: toStringList(raw.action_items),
  };
}

export function decodeAnalyticsReport(raw: any): AnalyticsReport {
  if (!raw || typeof raw !== 'object') {
    throw new Error('Invalid analytics report payload');
  }
  // Check if overview exists
  if (!raw.overview || typeof raw.overview !== 'object') {
    throw new Error('Analytics report is missing required overview object');
  }

  const overview = decodeAnalyticsOverview(raw.overview);
  const subjectAnalysis = Array.isArray(raw.subject_analysis)
    ? raw.subject_analysis.map(decodeSubjectAnalysis)
    : [];
  const topicAnalysis = Array.isArray(raw.topic_analysis)
    ? raw.topic_analysis.map(decodeTopicAnalysis)
    : [];
  const priorityTopics = Array.isArray(raw.priority_topics)
    ? raw.priority_topics.map(decodePriorityTopic).slice(0, 10)
    : [];
  const aiInsights = decodeAnalyticsInsights(raw.ai_insights);

  return {
    analytics_id: raw.analytics_id ? String(raw.analytics_id) : null,
    overview,
    subject_analysis: subjectAnalysis,
    topic_analysis: topicAnalysis,
    ai_insights: aiInsights,
    priority_topics: priorityTopics,
    visualization_data: raw.visualization_data && typeof raw.visualization_data === 'object' ? raw.visualization_data : null,
    metadata: raw.metadata && typeof raw.metadata === 'object' ? raw.metadata : null,
    generated_at: raw.generated_at ? String(raw.generated_at) : null,
  };
}

export function decodeAnalyticsResponse(raw: any): AnalyticsResponse {
  if (!raw || typeof raw !== 'object') {
    throw new Error('Invalid analytics response: expected object');
  }
  if (!raw.analytics_id) {
    throw new Error('AnalyticsResponse is missing analytics_id');
  }
  const statusNorm = String(raw.status || 'pending').toLowerCase() as AnalyticsStatus;

  return {
    analytics_id: String(raw.analytics_id),
    status: statusNorm,
    message: raw.message ? String(raw.message) : undefined,
    report: raw.report ? decodeAnalyticsReport(raw.report) : null,
    error: raw.error ? String(raw.error) : null,
    progress: raw.progress && typeof raw.progress === 'object' ? raw.progress : null,
  };
}

export function decodeStudentAnalyticsHistory(raw: any): AnalyticsReport[] {
  if (!Array.isArray(raw)) {
    return [];
  }
  return raw.map((item) => decodeAnalyticsReport(item));
}

export function decodeWeakTopicsList(raw: any): PriorityTopic[] {
  if (!Array.isArray(raw)) {
    return [];
  }
  return raw.map(decodePriorityTopic);
}
