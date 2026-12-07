/**
 * Phase 11 — Schedule Data Models & DTO Decoders
 *
 * Modeled strictly against Backend/models/schedule_models.py and
 * flutter-docs/phase-11-personalized-schedule/text.md.
 */

export type ExamType = 'JEE_MAIN' | 'JEE_ADVANCED' | 'NEET';
export type ScheduleStatus = 'active' | 'completed' | 'abandoned';
export type DayStatus = 'completed' | 'partial' | 'skipped';
export type PriorityLevel = 'critical' | 'high' | 'medium' | 'low';
export type DayFilterType = 'all' | 'revision' | 'practice' | 'buffer';

export interface DailyTopic {
  topic: string;
  subject: string;
  priority: PriorityLevel;
  estimated_hours: number;
  subtopics: string[];
  resources: string[];
  goals: string[];
  completed?: boolean;
}

export interface ScheduleDay {
  day_number: number;
  schedule_date: string;
  subjects: string[];
  topics: DailyTopic[];
  total_hours: number;
  milestones: string[];
  completed: boolean;
  completion_percentage: number;
}

export interface Schedule {
  schedule_id: string;
  student_id: string;
  analytics_id: string;
  exam_type: ExamType;
  exam_date: string;
  generated_date: string;
  total_days: number;
  daily_study_hours: number;
  status: ScheduleStatus;
  days: ScheduleDay[];
  revision_days: number[];
  practice_test_days: number[];
  buffer_days: number[];
  priority_topics?: any[];
}

export interface ScheduleRequest {
  student_id: string;
  analytics_id: string;
  exam_type: ExamType;
  exam_date: string;
  daily_study_hours: number;
  preferences?: Record<string, any> | null;
}

export interface TopicProgressItem {
  topic: string;
  time_spent: number;
  completion_percentage: number;
  notes?: string;
}

export interface ProgressUpdatePayload {
  schedule_id: string;
  day_number: number;
  update_date: string;
  status: DayStatus;
  topics_completed: TopicProgressItem[];
  total_time_spent: number;
  completion_percentage: number;
  next_day_adjustments?: string[];
}

export interface ProgressSummary {
  schedule_id: string;
  total_days: number;
  days_completed: number;
  days_remaining: number;
  total_topics: number;
  topics_completed: number;
  topics_remaining: number;
  total_hours_studied: number;
  completion_percentage: number;
  days_behind: number;
  days_ahead: number;
  average_daily_study_time: number;
  current_study_streak: number;
  status: string;
  exam_date: string;
  days_until_exam: number;
}

export interface TodayTaskItem {
  topic: string;
  subject: string;
  estimated_hours: number;
  subtopics: string[];
  resources: string[];
  goals: string[];
  priority: string;
  difficulty?: string;
}

// ─── Decoders & Normalizers ──────────────────────────────────────────────────

export function normalizePriority(raw: any): PriorityLevel {
  const str = String(raw || '').toLowerCase();
  if (str === 'critical') return 'critical';
  if (str === 'high') return 'high';
  if (str === 'low') return 'low';
  return 'medium';
}

export function decodeDailyTopic(raw: any): DailyTopic {
  if (!raw || typeof raw !== 'object') {
    return {
      topic: 'Unknown Topic',
      subject: 'General',
      priority: 'medium',
      estimated_hours: 1.0,
      subtopics: [],
      resources: [],
      goals: [],
      completed: false,
    };
  }
  return {
    topic: raw.topic || 'Untitled Topic',
    subject: raw.subject || 'General',
    priority: normalizePriority(raw.priority),
    estimated_hours: Number(raw.estimated_hours) || 1.0,
    subtopics: Array.isArray(raw.subtopics) ? raw.subtopics.map(String) : [],
    resources: Array.isArray(raw.resources) ? raw.resources.map(String) : [],
    goals: Array.isArray(raw.goals) ? raw.goals.map(String) : (Array.isArray(raw.daily_goals) ? raw.daily_goals.map(String) : []),
    completed: Boolean(raw.completed),
  };
}

export function decodeScheduleDay(raw: any, indexFallback: number = 1): ScheduleDay {
  if (!raw || typeof raw !== 'object') {
    return {
      day_number: indexFallback,
      schedule_date: '',
      subjects: [],
      topics: [],
      total_hours: 0,
      milestones: [],
      completed: false,
      completion_percentage: 0,
    };
  }

  const topics = Array.isArray(raw.topics) ? raw.topics.map((t: any) => decodeDailyTopic(t)) : [];
  const subjects = Array.isArray(raw.subjects)
    ? raw.subjects.map(String)
    : Array.from(new Set(topics.map((t) => t.subject)));

  return {
    day_number: Number(raw.day_number) || indexFallback,
    schedule_date: String(raw.schedule_date || raw.date || ''),
    subjects,
    topics,
    total_hours: Number(raw.total_hours) || topics.reduce((acc, t) => acc + t.estimated_hours, 0),
    milestones: Array.isArray(raw.milestones) ? raw.milestones.map(String) : [],
    completed: Boolean(raw.completed),
    completion_percentage: Math.min(100, Math.max(0, Number(raw.completion_percentage) || 0)),
  };
}

export function decodeSchedule(raw: any): Schedule | null {
  if (!raw || typeof raw !== 'object' || !raw.schedule_id) {
    return null;
  }

  const days = Array.isArray(raw.days)
    ? raw.days.map((d: any, idx: number) => decodeScheduleDay(d, idx + 1))
    : [];

  return {
    schedule_id: String(raw.schedule_id),
    student_id: String(raw.student_id || ''),
    analytics_id: String(raw.analytics_id || ''),
    exam_type: (raw.exam_type as ExamType) || 'JEE_MAIN',
    exam_date: String(raw.exam_date || ''),
    generated_date: String(raw.generated_date || ''),
    total_days: Number(raw.total_days) || days.length,
    daily_study_hours: Number(raw.daily_study_hours) || 4.0,
    status: (raw.status as ScheduleStatus) || 'active',
    days,
    revision_days: Array.isArray(raw.revision_days) ? raw.revision_days.map(Number) : [],
    practice_test_days: Array.isArray(raw.practice_test_days) ? raw.practice_test_days.map(Number) : [],
    buffer_days: Array.isArray(raw.buffer_days) ? raw.buffer_days.map(Number) : [],
    priority_topics: Array.isArray(raw.priority_topics) ? raw.priority_topics : [],
  };
}

export function decodeScheduleList(raw: any): Schedule[] {
  if (!Array.isArray(raw)) return [];
  return raw.map((item) => decodeSchedule(item)).filter((s): s is Schedule => s !== null);
}

export function decodeProgressSummary(raw: any, scheduleIdFallback: string = ''): ProgressSummary {
  const d = raw && typeof raw === 'object' ? raw : {};
  return {
    schedule_id: String(d.schedule_id || scheduleIdFallback),
    total_days: Number(d.total_days) || 0,
    days_completed: Number(d.days_completed) || 0,
    days_remaining: Number(d.days_remaining) || 0,
    total_topics: Number(d.total_topics) || 0,
    topics_completed: Number(d.topics_completed) || 0,
    topics_remaining: Number(d.topics_remaining) || 0,
    total_hours_studied: Number(d.total_hours_studied) || 0,
    completion_percentage: Math.min(100, Math.max(0, Number(d.completion_percentage) || 0)),
    days_behind: Number(d.days_behind) || 0,
    days_ahead: Number(d.days_ahead) || 0,
    average_daily_study_time: Number(d.average_daily_study_time) || 0,
    current_study_streak: Number(d.current_study_streak) || 0,
    status: String(d.status || 'active'),
    exam_date: String(d.exam_date || ''),
    days_until_exam: Number(d.days_until_exam) || 0,
  };
}
