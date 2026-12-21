/**
 * SuperAdmin Portal TypeScript DTOs mirroring Phase 01–08 backend contracts.
 */

export type DurabilityClass = 'durable' | 'volatile';

export interface ApiError {
  code: string;
  message: string;
  details?: Record<string, any>;
  request_id?: string;
  status?: number;
}

export interface ApiErrorEnvelope {
  error: ApiError;
}

export interface PanelError {
  message: string;
  detail?: string;
  status?: number;
  code?: string;
  details?: Record<string, any>;
  request_id?: string;
}

export interface PaginatedSlice<T> {
  items: T[];
  total: number;
  limit: number;
  offset: number;
  durability?: DurabilityClass;
}

// ─── Auth, Demo & Health (Phases 02–03) ──────────────────────────────────────

export interface SuperAdminLoginRequest {
  email: string;
  password: string;
}

export interface SuperAdminLoginResponse {
  status: boolean;
  message: string;
  token: string;
  admin_id: string;
  name: string;
  email: string;
  role: 'superadmin' | string;
  demo_accounts?: {
    parent_id: string;
    child_id: string;
  };
}

export interface SuperAdminLogoutResponse {
  status: boolean;
  message: string;
}

export interface SuperAdminPingResponse {
  status: boolean;
  service: string;
  maintenance_mode: boolean;
  timestamp: string;
}

export interface DemoSessionRequest {
  role: 'student' | 'parent';
}

export interface DemoSessionResponse {
  status: boolean;
  message?: string;
  active_session: Record<string, any>;
  all_sessions?: Record<string, any>;
}

export interface PublicStatsResponse {
  status: boolean;
  timestamp?: string;
  demo_enabled?: boolean;
  kpis: {
    total_pyq_questions: number;
    total_flashcards: number;
    total_ncert_modules: number;
    total_colleges_tracked: number;
    syllabus_micro_topics: number;
  } | null;
}

// ─── Executive Overview & Telemetry (Phase 03) ────────────────────────────────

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
  storage_backend?: string;
  firestore_db: string;
  gemini_ai_engine: string;
  sse_streaming_hub: string;
  nta_cbt_engine: string;
}

export interface AuditLogEntry {
  event_id?: string;
  id?: string;
  timestamp: string;
  actor: string;
  action: string;
  detail: string;
  outcome?: string;
  target?: string;
  target_role?: string;
  reason?: string;
  before_hash?: string;
  after_hash?: string;
  request_id?: string;
  storage?: string;
}

export interface OverviewResponse {
  status: boolean;
  error?: string;
  timestamp: string;
  kpis: Kpis;
  distributions: Distributions;
  active_concept_walls: ConceptWallEntry[];
  system_health: SystemHealth;
  recent_audit_logs: AuditLogEntry[];
}

// ─── Users & Subscriptions (Phase 04) ────────────────────────────────────────

export interface UsersQueryParams {
  q?: string;
  role?: 'parent' | 'student' | 'all';
  plan?: 'free' | 'premium' | 'all';
  limit?: number;
  offset?: number;
}

export interface ParentRow {
  parent_id: string;
  name: string;
  email?: string;
  phone?: string;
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
  age?: number;
  exam_scope: string[];
  completion_pct: number;
  counts: MicroTopicCounts;
  locked_topics: string[];
  xp: number;
  streak_days: number;
  badges: string[];
  weekly_league_points: number;
}

export interface UnifiedUserItem {
  user_id: string;
  role: 'parent' | 'student';
  name: string;
  email?: string;
  username?: string;
  plan: 'free' | 'premium' | string;
  subscription_status: string;
  children?: Array<{ child_id: string; name: string; exam?: string }>;
  last_active_at?: string;
  created_at?: string;
}

export interface UsersResponse {
  status: boolean;
  items?: UnifiedUserItem[];
  total?: number;
  total_parents: number;
  total_students: number;
  limit?: number;
  offset?: number;
  parents: ParentRow[];
  students: StudentRow[];
}

export type UserAdminActionType =
  | 'grant_premium'
  | 'revoke_premium'
  | 'unlock_concept_wall'
  | 'trigger_concept_wall'
  | 'award_xp'
  | 'reset_chat_cap';

export interface UserActionRequest {
  action: UserAdminActionType | string;
  target_id: string;
  target_role?: 'parent' | 'student';
  reason?: string;
  amount?: number;
  days?: number;
  topic_id?: string;
  value?: any;
}

export interface UserActionResponse {
  status: boolean;
  message: string;
  cleared_topics?: string[];
  audit_id?: string;
  idempotent_replay?: boolean;
}

export interface SubscriptionsQueryParams {
  status?: string;
  plan?: string;
  limit?: number;
  offset?: number;
}

export interface SubscriptionListItem {
  subscription_id?: string;
  account_id: string;
  account_role?: string;
  role?: string;
  name?: string;
  email?: string;
  parent_id?: string;
  parent_name?: string;
  plan_id: string;
  plan_name?: string;
  status: string;
  amount_paid?: number;
  currency?: string;
  source?: string | null;
  started_at?: string;
  start_date?: string;
  expires_at?: string;
  end_date?: string;
  renews_at?: string | null;
}

export interface SubscriptionsListResponse {
  status: boolean;
  total: number;
  total_accounts?: number;
  status_counts?: Record<string, number>;
  limit?: number;
  offset?: number;
  items?: SubscriptionListItem[];
  subscriptions?: SubscriptionListItem[];
}

export interface SubscriptionPlanAdmin {
  plan_id: string;
  name: string;
  price?: number;
  price_inr?: number;
  discount_pct?: number;
  discount_percentage?: number;
  duration_days: number;
  is_active: boolean;
  badge?: string | null;
  active_subscribers?: number;
  mrr_inr?: number;
  mrr_contribution_inr?: number;
}

export interface PlanUpdateRequest {
  price_inr?: number;
  discount_pct?: number;
  discount_percentage?: number;
  is_active?: boolean;
  name?: string;
  badge?: string | null;
}

export interface PaymentsReportResponse {
  status: boolean;
  total_revenue_inr?: number;
  total_collected_inr?: number;
  total_pending_inr?: number;
  total_transactions?: number;
  totals?: {
    collected_inr: number;
    pending_inr: number;
    failed_inr?: number;
    refunded_inr?: number;
  };
  status_counts: Record<string, number>;
  recent_transactions: Array<Record<string, any>>;
}

// ─── Questions CMS (Phase 05) ────────────────────────────────────────────────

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

export interface QuestionsQueryParams {
  examId?: string;
  subjectId?: string;
  chapterId?: string;
  year?: number;
  type?: string;
  published?: boolean;
  search?: string;
  limit?: number;
  offset?: number;
}

export interface QuestionsResponse {
  status: boolean;
  totalCount: number;
  limit?: number;
  offset?: number;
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

export interface QuestionImportRequest {
  csv_text: string;
  mode?: 'insert' | 'upsert';
  dry_run?: boolean;
}

export interface QuestionImportResponse {
  status: boolean;
  dry_run: boolean;
  mode?: 'insert' | 'upsert';
  imported: number;
  updated?: number;
  skipped: number;
  errors: Array<{ row: number; error?: string; message?: string }>;
}

export interface QuestionCoverageRow {
  exam: string;
  examId?: string;
  subject: string;
  subjectId?: string;
  chapters?: number;
  chapters_covered?: number;
  questions?: number;
  questions_count?: number;
  with_solutions_pct?: number;
  pct_with_solutions?: number;
  duplicate_candidates?: number;
  duplicate_candidates_count?: number;
  year_range?: string | null;
}

export interface QuestionCoverageResponse {
  status: boolean;
  totalQuestions?: number;
  coverage?: QuestionCoverageRow[];
  by_exam_subject?: QuestionCoverageRow[];
  dataQuality?: {
    missingExplanation?: string[];
    missingAnswerKey?: string[];
    missingSourceRef?: string[];
    unpublished?: string[];
  };
}

export interface QuestionReportItem {
  report_id: string;
  id?: string;
  question_id: string;
  questionId?: string;
  issue_type?: string;
  reason: string;
  note?: string;
  resolution_note?: string;
  status: string;
  report_count?: number;
  occurrences?: number;
  created_at?: string;
}

export interface QuestionReportsResponse {
  status: boolean;
  total: number;
  items?: QuestionReportItem[];
  reports?: QuestionReportItem[];
}

export interface QuestionReportResolveRequest {
  resolution: 'fixed' | 'rejected';
  status?: 'resolved' | 'rejected';
  note?: string;
  corrected?: Partial<PYQQuestionUpsertRequest>;
  corrected_question?: Partial<PYQQuestionUpsertRequest>;
}

export interface PyqDocumentItem {
  document_id: string;
  filename: string;
  original_name?: string;
  exam?: string;
  examId?: string;
  exam_id?: string;
  year: number;
  shift?: string | null;
  sha256: string;
  size?: number;
  size_bytes: number;
  uploaded_at: string;
}

export interface PyqDocumentsResponse {
  status: boolean;
  documents: PyqDocumentItem[];
}

// ─── Content: Flashcards & Colleges (Phase 06) ────────────────────────────────

export interface FlashCardMasteryStats {
  mastered: number;
  needs_revision: number;
  unseen: number;
  total_tracked: number;
}

export interface FlashCard {
  cardId: string;
  subjectId?: string;
  chapterId?: string;
  chapterName?: string;
  topicName?: string;
  deck?: string;
  title: string;
  frontText: string;
  backFormulaHtml: string;
  keyTakeaways?: string[];
  is_seeded?: boolean;
  mastery_stats?: FlashCardMasteryStats;
}

export interface FlashcardsQueryParams {
  subject?: string;
  chapter?: string;
  deck?: string;
  limit?: number;
  offset?: number;
}

export interface FlashcardsResponse {
  status: boolean;
  totalCount: number;
  total?: number;
  limit?: number;
  offset?: number;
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
  college_id?: string;
  name: string;
  type?: string;
  location?: string;
  branch_count?: number;
  year_range?: string;
  branches: Branch[];
  cutoff_matrix?: Array<Record<string, any>>;
  city?: string;
  state?: string;
}

export interface CollegesQueryParams {
  type?: string;
  q?: string;
  branch?: string;
  limit?: number;
  offset?: number;
}

export interface CollegesResponse {
  status: boolean;
  totalCount: number;
  total?: number;
  limit?: number;
  offset?: number;
  colleges: College[];
}

export interface CollegeCutoffUpdateRequest {
  branch?: string;
  category?: string;
  quota?: 'AI' | 'HS' | string;
  closing_rank?: number;
  year?: number | string;
  branchCode?: string;
  cutoffs?: Record<string, number>;
  seats?: number;
}

// ─── Assessments & Monitoring Feeds (Phase 07) ────────────────────────────────

export interface CustomTestAssessmentItem {
  test_id: string;
  student_id: string;
  student_name?: string;
  exam: string;
  subjects: string[];
  question_count: number;
  status: string;
  score?: number;
  accuracy?: number;
  created_at: string;
  submitted_at?: string;
}

export interface AssignmentAssessmentItem {
  assignment_id: string;
  join_code?: string;
  joinCode?: string;
  title: string;
  creator: 'parent' | 'teacher' | string;
  creator_name?: string;
  subject: string;
  question_count: number;
  due_date?: string | null;
  submissions_count: number;
  completed_count: number;
  created_at?: string;
}

export interface CreateHomeworkAssignmentRequest {
  title: string;
  subjectId: string;
  questionIds?: string[];
  questionCount?: number;
  dueDate?: string;
  timeLimitMinutes?: number;
}

export interface CreateHomeworkAssignmentResponse {
  status: boolean;
  code: number;
  message: string;
  assignmentId: string;
  joinCode: string;
  shareUrl: string;
  title: string;
  questionCount: number;
  timeLimitMinutes: number;
  dueDate: string;
}

export interface AssessmentsQueryParams {
  limit?: number;
  offset?: number;
}

export interface AssessmentsResponse {
  status: boolean;
  generated_at?: string;
  durability?: DurabilityClass;
  limit?: number;
  offset?: number;
  custom_tests: PaginatedSlice<CustomTestAssessmentItem> | any[];
  custom_attempts?: any[];
  assignments: PaginatedSlice<AssignmentAssessmentItem> | any[];
}

export interface MonitoringPageParams {
  status?: string;
  exam_type?: string;
  test_id?: string;
  type?: string;
  provider_status?: string;
  source?: string;
  limit?: number;
  offset?: number;
}

export interface MonitoringTestsResponse {
  status: boolean;
  generated_at?: string;
  durability?: DurabilityClass;
  total: number;
  limit: number;
  offset: number;
  items?: any[];
  tests: any[];
}

export interface MonitoringSubmissionsResponse {
  status: boolean;
  generated_at?: string;
  durability?: DurabilityClass;
  total: number;
  limit: number;
  offset: number;
  items?: any[];
  submissions: any[];
}

export interface MonitoringAnalyticsResponse {
  status: boolean;
  generated_at?: string;
  durability?: DurabilityClass;
  total: number;
  limit: number;
  offset: number;
  items?: any[];
  reports: any[];
}

export interface MonitoringSchedulesResponse {
  status: boolean;
  generated_at?: string;
  durability?: DurabilityClass;
  total: number;
  limit: number;
  offset: number;
  items?: any[];
  schedules: any[];
}

export interface WorkflowStatsResponse {
  status: boolean;
  generated_at?: string;
  durability?: DurabilityClass;
  pending_analysis?: number;
  analyses_last_24h?: number;
  submissions_last_24h?: number;
  schedules_generating_now?: number;
  tests_by_status: Record<string, number>;
  submissions_24h: number;
  pipeline_lag_seconds: number | null;
}

// ─── AI Guardrails & System Config (Phase 08) ─────────────────────────────────

export interface SystemConfig {
  hermes_free_daily_turns: number;
  hermes_premium_daily_turns: number;
  mastery_threshold_pct: number;
  rate_limit_per_minute: number;
  maintenance_mode: boolean;
  concept_wall_max_locked: number;
  passes_for_mastery: number;
  gemini_model: string;
  updated_at?: string;
  updated_by?: string;
  free_daily_chat_cap: number;
  premium_daily_chat_cap: number;
  failures_for_concept_wall: number;
}

export interface SoulPromptMeta {
  length_chars: number;
  hash_sha256: string;
  updated_at: string;
  text?: string;
}

export interface AuditLogsPage {
  items: AuditLogEntry[];
  total: number;
  limit: number;
  offset: number;
}

export interface RuntimeStatusInfo {
  hermes_turns_consumed_today: number;
  rate_limiter_current_limit: number;
  maintenance_mode: boolean;
}

export interface SystemConfigResponse {
  status: boolean;
  message?: string;
  config: SystemConfig;
  soul_prompt: SoulPromptMeta | string;
  audit_logs: AuditLogsPage | AuditLogEntry[];
  runtime?: RuntimeStatusInfo;
}

export interface SystemConfigUpdateRequest {
  hermes_free_daily_turns?: number;
  hermes_premium_daily_turns?: number;
  free_daily_chat_cap?: number;
  premium_daily_chat_cap?: number;
  mastery_threshold_pct?: number;
  rate_limit_per_minute?: number;
  maintenance_mode?: boolean;
  concept_wall_max_locked?: number;
  expected_updated_at?: string;
}
