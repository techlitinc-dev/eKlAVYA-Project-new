/**
 * SuperAdmin TypeScript interfaces transcribed verbatim from Backend/routers/superadmin_router.py
 * and flutter-docs/phase-12-superadmin-functionality/text.md §2.
 */

export interface Kpis {
  total_parents: number;
  total_students: number;
  active_premium_subscriptions: number;
  total_revenue_inr: number;
  total_pyq_questions: number;
  total_flashcards: number;
  total_ncert_modules: number;
  total_colleges_tracked: number;
  syllabus_micro_topics: number;
  custom_tests_generated: number;
  homework_assignments: number;
  active_concept_walls: number;
}

export interface Distributions {
  pyq_by_subject: Record<string, number>;
  pyq_by_exam: Record<string, number>;
}

export interface ConceptWallEntry {
  child_id: string;
  student_name: string;
  micro_topic_id: string;
  topic_name: string;
}

export interface SystemHealth {
  fastapi_backend: string;
  firestore_db: string;
  gemini_ai_engine: string;
  sse_streaming_hub: string;
  nta_cbt_engine: string;
}

export interface AuditLogEntry {
  id?: string;
  timestamp: string;
  actor: string;
  action: string;
  detail: string;
}

export interface OverviewResponse {
  status: boolean;
  timestamp: string;
  kpis: Kpis;
  distributions: Distributions;
  active_concept_walls: ConceptWallEntry[];
  system_health: SystemHealth;
  recent_audit_logs: AuditLogEntry[];
}

export interface ParentRow {
  parent_id: string;
  name: string;
  email: string;
  phone: string;
  language: string;
  plan_id: string;
  plan_name: string;
  subscription_status: string;
  created_at: string;
}

export interface MicroTopicCounts {
  UNTOUCHED: number;
  LEARNING: number;
  MASTERED: number;
}

export interface StudentRow {
  child_id: string;
  parent_id: string;
  name: string;
  username: string;
  grade: number;
  age: number;
  exam_scope: string[];
  completion_pct: number;
  counts: MicroTopicCounts;
  locked_topics: string[];
  xp: number;
  streak_days: number;
  badges: string[];
  weekly_league_points: number;
}

export interface UsersResponse {
  status: boolean;
  total_parents: number;
  total_students: number;
  parents: ParentRow[];
  students: StudentRow[];
}

export interface UserActionRequest {
  action: string;
  target_id: string;
  value?: any;
}

export interface UserActionResponse {
  status: boolean;
  message: string;
  cleared_topics?: string[];
}

export interface PyqQuestionOption {
  id: string;
  text: string;
}

export interface PyqQuestion {
  published?: boolean;
  contentType?: string;
  sourceRef?: string;
  id: string;
  examId: string;
  exam: string;
  subjectId: string;
  subject: string;
  chapterId: string;
  chapter: string;
  topicId: string;
  topic: string;
  year: number;
  shift: string;
  type: string;
  difficulty: string;
  revisionZone: string;
  ncertPages: string;
  statementHtml: string;
  options?: PyqQuestionOption[] | string;
  correctOption?: string | null;
  numericalAnswer?: number | null;
  numericalTolerance?: number;
  correctMarks: number;
  negativeMarks: number;
  solutionHtml: string;
  commonMistakeType?: string;
  hasVideoSolution?: boolean;
  videoContentId?: string;
}

export interface QuestionsResponse {
  status: boolean;
  totalCount: number;
  questions: PyqQuestion[];
}

export interface PYQQuestionUpsertRequest {
  contentType?: string;
  sourceRef?: string;
  published?: boolean;
  id?: string;
  examId?: string;
  exam?: string;
  subjectId?: string;
  subject?: string;
  chapterId?: string;
  chapter?: string;
  topicId?: string;
  topic?: string;
  year?: number;
  shift?: string;
  type?: string;
  difficulty?: string;
  revisionZone?: string;
  ncertPages?: string;
  statementHtml: string;
  options?: PyqQuestionOption[];
  correctOption?: string;
  numericalAnswer?: number;
  numericalTolerance?: number;
  correctMarks?: number;
  negativeMarks?: number;
  solutionHtml: string;
  commonMistakeType?: string;
  hasVideoSolution?: boolean;
  videoContentId?: string;
}

export interface FlashCard {
  cardId: string;
  subjectId?: string;
  chapterId?: string;
  chapterName?: string;
  topicName?: string;
  title: string;
  frontText: string;
  backFormulaHtml: string;
  keyTakeaways?: string[];
}

export interface FlashcardsResponse {
  status: boolean;
  totalCount: number;
  cards: FlashCard[];
}

export interface FlashCardCreateRequest {
  cardId?: string;
  subjectId?: string;
  chapterId?: string;
  chapterName?: string;
  topicName?: string;
  title: string;
  frontText: string;
  backFormulaHtml: string;
  keyTakeaways?: string[];
}

export interface Branch {
  branchCode: string;
  branchName: string;
  seats?: number;
  cutoffs: Record<string, Record<string, number>>;
}

export interface College {
  id: string;
  name: string;
  branches: Branch[];
  city?: string;
  state?: string;
}

export interface CollegesResponse {
  status: boolean;
  totalCount: number;
  colleges: College[];
}

export interface CollegeCutoffUpdateRequest {
  branchCode: string;
  year?: string;
  cutoffs: Record<string, number>;
  seats?: number;
}

export interface AssessmentsResponse {
  status: boolean;
  custom_tests: any[];
  custom_attempts: any[];
  assignments: any[];
}

export interface SystemConfig {
  free_daily_chat_cap: number;
  premium_daily_chat_cap: number;
  mastery_threshold_pct: number;
  passes_for_mastery: number;
  failures_for_concept_wall: number;
  rate_limit_per_minute: number;
  maintenance_mode: boolean;
  gemini_model: string;
}

export interface SystemConfigResponse {
  status: boolean;
  config: SystemConfig;
  soul_prompt: string;
  audit_logs: AuditLogEntry[];
}

export interface SystemConfigUpdateRequest {
  free_daily_chat_cap?: number;
  premium_daily_chat_cap?: number;
  mastery_threshold_pct?: number;
  rate_limit_per_minute?: number;
  maintenance_mode?: boolean;
}

export interface SuperAdminLoginRequest {
  email: string;
  password?: string;
}

export interface SuperAdminLoginResponse {
  status: boolean;
  message: string;
  token: string;
  admin_id: string;
  name: string;
  email: string;
  role: string;
  demo_accounts?: {
    parent_id: string;
    child_id: string;
  };
}

export interface PanelError {
  message: string;
  detail?: string;
  status?: number;
}
