import React, { useEffect, useState, useMemo, useRef } from 'react';
import { useParams, useSearchParams, useNavigate } from 'react-router-dom';
import {
  ClipboardList,
  Play,
  Clock,
  CheckCircle2,
  BarChart3,
  KeyRound,
  Award,
  Sparkles,
  Flag,
  Lock,
  Calendar,
  AlertTriangle,
  Activity,
  Check,
  RotateCcw,
  ArrowRight,
  ArrowLeft,
  HelpCircle,
  Send,
  CloudOff,
  ChevronRight,
  FileCheck2,
  ShieldCheck,
  Smartphone,
  Timer as TimerIcon,
  UserCheck,
} from 'lucide-react';
import { useAuth } from '../../context/AuthContext';
import { useStudentIdentity } from '../../context/useStudentIdentity';
import { apiFetch } from '../../lib/api';
import { LatexRenderer } from '../../components/LatexRenderer';
import { EmptyState } from '../../components/glass/EmptyState';
import { StatusPill } from '../../components/glass/StatusPill';

export const StudentTestsAndCbt: React.FC = () => {
  const { session } = useAuth();
  const navigate = useNavigate();
  const routeParams = useParams<{ testId?: string }>();
  const [searchParams, setSearchParams] = useSearchParams();

  // GAP-029: never fall back to a demo identity — null until a real student
  // session exists; entry effects below are gated on it.
  const studentId = useStudentIdentity();
  const examType = session?.examType || 'JEE_MAIN';

  // Navigation tab state (Preserves existing Tabs 1–5)
  const [activeTab, setActiveTab] = useState<'builder' | 'cbt' | 'analysis' | 'assignment' | 'assigned'>('builder');

  // =========================================================================
  // PHASE 09: DIAGNOSTIC TEST TAKING & SUBMISSION ENGINE STATE
  // =========================================================================
  type DiagnosticMode =
    | 'idle'
    | 'instructions'
    | 'runner'
    | 'submission_confirm'
    | 'submitting'
    | 'submitted'
    | 'failed'
    | 'unavailable';

  const [diagTestId, setDiagTestId] = useState<string | null>(null);
  const [diagMode, setDiagMode] = useState<DiagnosticMode>('idle');
  const [diagLoading, setDiagLoading] = useState<boolean>(false);
  const [diagTest, setDiagTest] = useState<any>(null);
  const [diagMetadata, setDiagMetadata] = useState<any>(null);
  const [diagError, setDiagError] = useState<string | null>(null);

  // Candidate Declarations State (Phase 09 §7.1)
  const [decNonCheating, setDecNonCheating] = useState<boolean>(false);
  const [decDevice, setDecDevice] = useState<boolean>(false);
  const [decTiming, setDecTiming] = useState<boolean>(false);
  const [decGuardian, setDecGuardian] = useState<boolean>(false);
  const allDeclarationsChecked = decNonCheating && decDevice && decTiming && decGuardian;

  // Active Test Runner Session State (Phase 09 §7.2)
  const [diagCurrentSecIdx, setDiagCurrentSecIdx] = useState<number>(0);
  const [diagCurrentQIdx, setDiagCurrentQIdx] = useState<number>(0);
  const [diagAnswers, setDiagAnswers] = useState<Record<string, string>>({});
  const [diagFlagged, setDiagFlagged] = useState<Record<string, boolean>>({});
  const [diagVisited, setDiagVisited] = useState<Record<string, boolean>>({});
  const [diagSecondsLeft, setDiagSecondsLeft] = useState<number>(180 * 60);
  const [diagStartTime, setDiagStartTime] = useState<number>(Date.now());
  const [hasSavedProgress, setHasSavedProgress] = useState<boolean>(false);

  // Submission & Results State (Phase 09 §7.4 & §7.5)
  const [diagResults, setDiagResults] = useState<any>(null);
  const [showSubmitModal, setShowSubmitModal] = useState<boolean>(false);
  const [showResumeModal, setShowResumeModal] = useState<boolean>(false);

  // Flattened questions list with global test-wide index
  const allQuestions = useMemo(() => {
    if (!diagTest?.sections || !Array.isArray(diagTest.sections)) return [];
    const flattened: any[] = [];
    diagTest.sections.forEach((sec: any, sIdx: number) => {
      (sec.questions || []).forEach((q: any) => {
        flattened.push({
          ...q,
          sectionIndex: sIdx,
          sectionName: sec.section_name || sec.sectionName || `Section ${sIdx + 1}`,
          subject: sec.subject || q.subject || 'Subject',
        });
      });
    });
    return flattened;
  }, [diagTest]);

  const currentQuestion = allQuestions[diagCurrentQIdx] || null;

  // =========================================================================
  // ANSWER PERSISTENCE ENGINE (Phase 09 §7.3 + Phase 0 user scoping)
  // Keys are scoped to the authenticated student so two browser accounts can
  // never restore or submit each other's CBT payload.
  // =========================================================================
  const storageStudentId = session?.studentId || session?.child_id || 'anonymous';
  const getStorageKey = (tid: string) => `cbt_progress_${storageStudentId}_${tid}`;
  const getSubmittedKey = (tid: string) => `cbt_submitted_${storageStudentId}_${tid}`;
  const getPendingKey = (tid: string) => `cbt_pending_${storageStudentId}_${tid}`;
  const diagDeadlineRef = useRef<number>(0);

  // Save session to localStorage on every answer/flag/nav mutation
  const persistSession = (
    answersToSave: Record<string, string>,
    flaggedToSave: Record<string, boolean>,
    visitedToSave: Record<string, boolean>,
    secs: number,
    qIdx: number,
    sIdx: number
  ) => {
    if (!diagTestId || diagMode === 'submitted') return;
    try {
      const payload = {
        test_id: diagTestId,
        student_id: studentId,
        answers: answersToSave,
        flagged: flaggedToSave,
        visited: visitedToSave,
        remaining_seconds: secs,
        current_question_idx: qIdx,
        current_section_idx: sIdx,
        deadline_at: diagDeadlineRef.current ? new Date(diagDeadlineRef.current).toISOString() : null,
        updated_at: new Date().toISOString(),
      };
      localStorage.setItem(getStorageKey(diagTestId), JSON.stringify(payload));
    } catch (e) {
      console.warn('Failed to persist test progress to localStorage:', e);
    }
  };

  const queuePendingSubmission = (payload: any) => {
    if (!diagTestId) return;
    try {
      localStorage.setItem(
        getPendingKey(diagTestId),
        JSON.stringify({ ...payload, student_id: studentId, queued_at: new Date().toISOString() })
      );
    } catch (e) {
      console.warn('Failed to queue offline submission:', e);
    }
  };

  const flushPendingSubmission = async (testId: string) => {
    const raw = localStorage.getItem(getPendingKey(testId));
    if (!raw) return false;
    try {
      const payload = JSON.parse(raw);
      await apiFetch(`/api/diagnostic-test/${encodeURIComponent(testId)}/submit`, {
        method: 'POST',
        body: JSON.stringify(payload),
      });
      localStorage.removeItem(getPendingKey(testId));
      localStorage.setItem(getSubmittedKey(testId), 'true');
      return true;
    } catch (err: any) {
      if (err?.message?.includes('409') || err?.message?.includes('already submitted')) {
        localStorage.removeItem(getPendingKey(testId));
        localStorage.setItem(getSubmittedKey(testId), 'true');
        return true;
      }
      return false;
    }
  };

  useEffect(() => {
    const onOnline = () => {
      if (!diagTestId) return;
      void flushPendingSubmission(diagTestId);
    };
    window.addEventListener('online', onOnline);
    return () => window.removeEventListener('online', onOnline);
  }, [diagTestId, studentId]);

  // Timer countdown while in active runner
  useEffect(() => {
    if (diagMode !== 'runner') return;
    const timer = setInterval(() => {
      const remaining = diagDeadlineRef.current
        ? Math.max(0, Math.floor((diagDeadlineRef.current - Date.now()) / 1000))
        : Math.max(0, diagSecondsLeft - 1);
      setDiagSecondsLeft(remaining);
      if (remaining <= 0) {
        clearInterval(timer);
        handleFinalSubmit(true);
        return;
      }
      if (remaining % 5 === 0 && diagTestId) {
        persistSession(diagAnswers, diagFlagged, diagVisited, remaining, diagCurrentQIdx, diagCurrentSecIdx);
      }
    }, 1000);
    return () => clearInterval(timer);
  }, [diagMode, diagTestId, diagAnswers, diagFlagged, diagVisited, diagCurrentQIdx, diagCurrentSecIdx]);

  // =========================================================================
  // DIAGNOSTIC TEST LOADER & CAPABILITY GATE (§6)
  // =========================================================================
  const loadDiagnosticTestFlow = async (testId: string, forceResume: boolean = false) => {
    setDiagTestId(testId);
    setDiagLoading(true);
    setDiagError(null);

    // 1. Check if already submitted (§4 Step 2/3)
    const alreadySubmittedLocal = localStorage.getItem(getSubmittedKey(testId)) === 'true';
    if (alreadySubmittedLocal) {
      try {
        const results = await apiFetch(`/api/diagnostic-test/${encodeURIComponent(testId)}/results`);
        setDiagResults(results);
        setDiagMode('submitted');
        setDiagLoading(false);
        return;
      } catch {
        // Continue if results not directly reachable
      }
    }

    try {
      // 2. Fetch metadata & check capability
      const [metaRes, testRes] = await Promise.allSettled([
        apiFetch(`/api/diagnostic-test/${encodeURIComponent(testId)}/metadata`),
        apiFetch(`/api/diagnostic-test/${encodeURIComponent(testId)}`),
      ]);

      // Capability Gate Check (§6): 501, 404, or TypeError -> TestUnavailableEmptyState
      if (testRes.status === 'rejected') {
        const errMsg = testRes.reason?.message || '';
        if (
          errMsg.includes('501') ||
          errMsg.includes('404') ||
          errMsg.includes('TypeError') ||
          errMsg.includes('not available') ||
          errMsg.includes('unsupported')
        ) {
          setDiagMode('unavailable');
          setDiagError(errMsg || 'The diagnostic test service is temporarily unavailable.');
          setDiagLoading(false);
          return;
        }
        throw new Error(errMsg);
      }

      const fullTest = (testRes as PromiseFulfilledResult<any>).value;
      const metadata = metaRes.status === 'fulfilled' ? (metaRes as PromiseFulfilledResult<any>).value : null;

      setDiagTest(fullTest);
      setDiagMetadata(metadata);

      // 3. Check for saved incomplete session (§7.3)
      const savedRaw = localStorage.getItem(getStorageKey(testId));
      if (savedRaw && !forceResume) {
        try {
          const parsed = JSON.parse(savedRaw);
          const belongsToCurrentStudent = !parsed?.student_id || parsed.student_id === studentId;
          if (parsed && belongsToCurrentStudent && parsed.answers && Object.keys(parsed.answers).length > 0) {
            setHasSavedProgress(true);
            setShowResumeModal(true);
          } else if (parsed && !belongsToCurrentStudent) {
            localStorage.removeItem(getStorageKey(testId));
          }
        } catch {}
      }

      // If already started or force resuming
      if (forceResume && savedRaw) {
        resumeSavedSession(JSON.parse(savedRaw));
        return;
      }

      setDiagMode('instructions');
    } catch (err: any) {
      setDiagMode('unavailable');
      setDiagError(err?.message || 'Failed to connect to diagnostic test backend.');
    } finally {
      setDiagLoading(false);
    }
  };

  const resumeSavedSession = (saved: any) => {
    if (saved?.student_id && saved.student_id !== studentId) {
      if (diagTestId) localStorage.removeItem(getStorageKey(diagTestId));
      setDiagMode('instructions');
      return;
    }
    const savedDeadline = saved.deadline_at ? new Date(saved.deadline_at).getTime() : 0;
    const fallbackDeadline = Date.now() + Number(saved.remaining_seconds || 0) * 1000;
    const deadline = savedDeadline > Date.now() ? savedDeadline : fallbackDeadline;
    diagDeadlineRef.current = deadline;
    const remaining = Math.max(0, Math.floor((deadline - Date.now()) / 1000));
    setDiagAnswers(saved.answers || {});
    setDiagFlagged(saved.flagged || {});
    setDiagVisited(saved.visited || {});
    setDiagSecondsLeft(remaining);
    setDiagCurrentQIdx(saved.current_question_idx || 0);
    setDiagCurrentSecIdx(saved.current_section_idx || 0);
    setShowResumeModal(false);
    setDiagMode(remaining > 0 ? 'runner' : 'instructions');
  };

  const discardSavedSession = () => {
    if (diagTestId) {
      localStorage.removeItem(getStorageKey(diagTestId));
    }
    setDiagAnswers({});
    setDiagFlagged({});
    setDiagVisited({});
    setHasSavedProgress(false);
    setShowResumeModal(false);
    setDiagMode('instructions');
  };

  // Launch actual runner from instructions screen
  const handleStartExam = async () => {
    if (!diagTestId || !allDeclarationsChecked || !studentId) return;
    setDiagLoading(true);
    try {
      // POST /{testId}/start (Fire-and-forget attempt initiation per Phase 09 §7.1)
      await apiFetch(`/api/diagnostic-test/${encodeURIComponent(diagTestId)}/start`, {
        method: 'POST',
        body: JSON.stringify({ student_id: studentId }),
      }).catch((err) => console.warn('Start endpoint note:', err));

      const durationSecs = (diagTest?.duration_minutes || 180) * 60;
      const deadline = Date.now() + durationSecs * 1000;
      diagDeadlineRef.current = deadline;
      setDiagSecondsLeft(durationSecs);
      setDiagStartTime(Date.now());
      setDiagCurrentQIdx(0);
      setDiagCurrentSecIdx(0);

      // Initialize first question as visited
      const initialVisited = { '1': true };
      setDiagVisited(initialVisited);

      persistSession({}, {}, initialVisited, durationSecs, 0, 0);
      setDiagMode('runner');
    } catch (err: any) {
      setDiagError(err?.message || 'Cannot start test yet.');
    } finally {
      setDiagLoading(false);
    }
  };

  // Answer selection handler
  const handleSelectAnswer = (qNumber: number, optionKey: string) => {
    const key = String(qNumber);
    const updated = { ...diagAnswers, [key]: optionKey };
    setDiagAnswers(updated);
    persistSession(updated, diagFlagged, diagVisited, diagSecondsLeft, diagCurrentQIdx, diagCurrentSecIdx);
  };

  // Clear answer handler
  const handleClearAnswer = (qNumber: number) => {
    const key = String(qNumber);
    const updated = { ...diagAnswers };
    delete updated[key];
    setDiagAnswers(updated);
    persistSession(updated, diagFlagged, diagVisited, diagSecondsLeft, diagCurrentQIdx, diagCurrentSecIdx);
  };

  // Toggle mark for review
  const handleToggleFlag = (qNumber: number) => {
    const key = String(qNumber);
    const updated = { ...diagFlagged, [key]: !diagFlagged[key] };
    setDiagFlagged(updated);
    persistSession(diagAnswers, updated, diagVisited, diagSecondsLeft, diagCurrentQIdx, diagCurrentSecIdx);
  };

  // Navigate to specific question index
  const handleJumpToQuestion = (qIdx: number) => {
    if (qIdx < 0 || qIdx >= allQuestions.length) return;
    const targetQ = allQuestions[qIdx];
    const qNum = String(targetQ.question_number || qIdx + 1);
    const updatedVisited = { ...diagVisited, [qNum]: true };
    setDiagVisited(updatedVisited);
    setDiagCurrentQIdx(qIdx);
    setDiagCurrentSecIdx(targetQ.sectionIndex || 0);
    persistSession(diagAnswers, diagFlagged, updatedVisited, diagSecondsLeft, qIdx, targetQ.sectionIndex || 0);
  };

  // Switch section handler
  const handleSelectSection = (secIdx: number) => {
    setDiagCurrentSecIdx(secIdx);
    const firstQInSec = allQuestions.findIndex((q) => q.sectionIndex === secIdx);
    if (firstQInSec !== -1) {
      handleJumpToQuestion(firstQInSec);
    }
  };

  // =========================================================================
  // SUBMISSION PIPELINE (Phase 09 §4 & §7.4)
  // =========================================================================
  const handleFinalSubmit = async (isAutoSubmit: boolean = false) => {
    if (!diagTestId || diagMode === 'submitting' || !studentId) return;
    setShowSubmitModal(false);
    setDiagMode('submitting');
    setDiagLoading(true);

    let submissionPayload: any = null;
    try {
      const timeTakenSecs = Math.max(0, (diagTest?.duration_minutes || 180) * 60 - diagSecondsLeft);
      const payload = {
        test_id: diagTestId,
        student_id: studentId,
        answers: diagAnswers,
        time_taken: timeTakenSecs,
        submission_time: new Date().toISOString(),
      };
      submissionPayload = payload;

      const result = await apiFetch(`/api/diagnostic-test/${encodeURIComponent(diagTestId)}/submit`, {
        method: 'POST',
        body: JSON.stringify(payload),
      });

      // Write duplicate prevention flag & delete in-progress/blob and queue (§4 step 2)
      localStorage.setItem(getSubmittedKey(diagTestId), 'true');
      localStorage.removeItem(getStorageKey(diagTestId));
      localStorage.removeItem(getPendingKey(diagTestId));
      diagDeadlineRef.current = 0;
      // Phase 10 Handoff: retain submitted answers map until terminal analytics state (text.md §8)
      try {
        localStorage.setItem(`submitted_answers_${diagTestId}`, JSON.stringify(diagAnswers));
      } catch {}

      setDiagResults(result);
      setDiagMode('submitted');
    } catch (err: any) {
      const msg = err?.message || '';
      // If 409 or already submitted (§4 step 4) -> transition to submitted and fetch results
      if (msg.includes('409') || msg.includes('already submitted') || msg.includes('INVALID_STATE_TRANSITION')) {
        localStorage.setItem(getSubmittedKey(diagTestId), 'true');
        localStorage.removeItem(getStorageKey(diagTestId));
        localStorage.removeItem(getPendingKey(diagTestId));
        try {
          const res = await apiFetch(`/api/diagnostic-test/${encodeURIComponent(diagTestId)}/results`);
          setDiagResults(res);
          setDiagMode('submitted');
          return;
        } catch {}
      }

      if (!msg.includes('400') && !msg.includes('403')) {
        queuePendingSubmission(submissionPayload);
      }
      setDiagError(msg || 'Submission failed. Your answers are saved on this device.');
      setDiagMode('failed');
    } finally {
      setDiagLoading(false);
    }
  };

  // =========================================================================
  // STEP 3: ROUTING & DEEP LINKING PARSER
  // =========================================================================
  useEffect(() => {
    if (!studentId) return;
    const targetTestId = routeParams.testId || searchParams.get('testId');
    const targetTab = searchParams.get('tab');

    if (targetTestId) {
      loadDiagnosticTestFlow(targetTestId);
    } else if (targetTab === 'assigned') {
      setActiveTab('assigned');
    }
  }, [routeParams.testId, searchParams, studentId]);

  // =========================================================================
  // EXISTING FEATURES (Tabs 1–4 & Assigned Tests Queue)
  // =========================================================================
  const [assignedTests, setAssignedTests] = useState<any[]>([]);
  const [assignedLoading, setAssignedLoading] = useState<boolean>(false);
  const [startingTestId, setStartingTestId] = useState<string | null>(null);
  const [startTestError, setStartTestError] = useState<string | null>(null);
  const [startTestSuccess, setStartTestSuccess] = useState<string | null>(null);

  const fetchAssignedTests = async () => {
    if (!studentId) return;
    setAssignedLoading(true);
    setStartTestError(null);
    try {
      const res = await apiFetch(`/api/diagnostic-test/assigned?student_id=${encodeURIComponent(studentId)}`);
      let loaded = res?.tests && Array.isArray(res.tests) ? res.tests : [];
      if (loaded.length === 0) {
        try {
          const s6Res = await apiFetch(`/api/diagnostic-test/student/${encodeURIComponent(studentId)}`);
          if (Array.isArray(s6Res) && s6Res.length > 0) {
            loaded = s6Res.map((t: any) => ({
              test_id: t.test_id,
              title: `${(t.exam_type || 'JEE Main').replace('_', ' ')} Diagnostic Test`,
              exam_type: t.exam_type || 'JEE_MAIN',
              scheduled_date: t.scheduled_date || t.generation_date,
              status: t.status || 'scheduled',
              total_questions: t.total_questions || 200,
              duration_minutes: t.duration_minutes || 180,
              assigned_by: 'Dr. Rajesh Sharma (Parent)',
              can_start: Boolean(t.scheduled_date && new Date() >= new Date(t.scheduled_date) && t.status !== 'completed'),
              subject_preferences: t.subject_preferences || {},
            }));
          }
        } catch {}
      }
      setAssignedTests(loaded);
    } catch (err) {
      console.warn('Failed to fetch assigned diagnostic tests:', err);
    } finally {
      setAssignedLoading(false);
    }
  };

  useEffect(() => {
    if (!studentId) return;
    if (activeTab === 'assigned' && diagMode === 'idle') {
      fetchAssignedTests();
    }
  }, [activeTab, diagMode, studentId]);

  // Tab 1 & 2 Custom Test Builder State
  const [selectedExam, setSelectedExam] = useState<string>(examType);
  const [selectedSubjects, setSelectedSubjects] = useState<string[]>(['Physics', 'Chemistry', 'Mathematics']);
  const [difficulty, setDifficulty] = useState<string>('MEDIUM');
  const [questionCount, setQuestionCount] = useState<number>(6);
  const [durationMinutes, setDurationMinutes] = useState<number>(20);
  const [generating, setGenerating] = useState<boolean>(false);

  // Active Custom CBT Exam State
  const [activeTest, setActiveTest] = useState<any>(null);
  const [currentIdx, setCurrentIdx] = useState<number>(0);
  const [answers, setAnswers] = useState<Record<string, string>>({});
  const [markedReview, setMarkedReview] = useState<Record<string, boolean>>({});
  const [visited, setVisited] = useState<Record<string, boolean>>({});
  const [secondsLeft, setSecondsLeft] = useState<number>(1200);
  const [submitting, setSubmitting] = useState<boolean>(false);
  const [analysisData, setAnalysisData] = useState<any>(null);
  const customDeadlineRef = useRef<number>(0);
  // F052/F053: measured per-question elapsed seconds (never a constant).
  const customTimeSpentRef = useRef<Record<string, number>>({});
  const customQuestionStartRef = useRef<number>(Date.now());

  useEffect(() => {
    // Flush elapsed time on every question switch; reset the start anchor.
    const q = activeTest?.questions?.[currentIdx];
    if (!q) return;
    customQuestionStartRef.current = Date.now();
    return () => {
      const delta = Math.max(0, Math.round((Date.now() - customQuestionStartRef.current) / 1000));
      if (delta > 0) {
        customTimeSpentRef.current[q.id] = (customTimeSpentRef.current[q.id] || 0) + delta;
      }
    };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [activeTest?.testId, currentIdx]);

  const questionTimeFor = (qid: string, isCurrent: boolean) => {
    const base = customTimeSpentRef.current[qid] || 0;
    const live = isCurrent ? Math.max(0, Math.round((Date.now() - customQuestionStartRef.current) / 1000)) : 0;
    return base + live;
  };

  const getCustomStateKey = (testId: string) => `custom_cbt_${storageStudentId}_${testId}`;
  const getCustomLastKey = () => `custom_cbt_last_${storageStudentId}`;

  const persistCustomSession = (
    test: any,
    answersToSave: Record<string, string>,
    markedToSave: Record<string, boolean>,
    visitedToSave: Record<string, boolean>,
    idx: number,
    secs: number,
    deadline: number
  ) => {
    if (!test?.testId) return;
    const payload = {
      student_id: studentId,
      test,
      answers: answersToSave,
      markedReview: markedToSave,
      visited: visitedToSave,
      currentIdx: idx,
      secondsLeft: secs,
      timeSpent: customTimeSpentRef.current,
      deadlineAt: deadline ? new Date(deadline).toISOString() : null,
      updated_at: new Date().toISOString(),
    };
    try {
      localStorage.setItem(getCustomStateKey(test.testId), JSON.stringify(payload));
      localStorage.setItem(getCustomLastKey(), test.testId);
    } catch (e) {
      console.warn('Failed to persist custom CBT state:', e);
    }
  };

  const restoreLastCustomSession = () => {
    const testId = localStorage.getItem(getCustomLastKey());
    if (!testId) return;
    const raw = localStorage.getItem(getCustomStateKey(testId));
    if (!raw) return;
    try {
      const saved = JSON.parse(raw);
      if (saved?.student_id && saved.student_id !== studentId) {
        localStorage.removeItem(getCustomStateKey(testId));
        localStorage.removeItem(getCustomLastKey());
        return;
      }
      const savedDeadline = saved.deadlineAt ? new Date(saved.deadlineAt).getTime() : 0;
      const deadline = savedDeadline > Date.now() ? savedDeadline : Date.now() + Number(saved.secondsLeft || 0) * 1000;
      const remaining = Math.max(0, Math.floor((deadline - Date.now()) / 1000));
      customDeadlineRef.current = deadline;
      customTimeSpentRef.current = { ...(saved.timeSpent || {}) };
      customQuestionStartRef.current = Date.now();
      setActiveTest(saved.test);
      setAnswers(saved.answers || {});
      setMarkedReview(saved.markedReview || {});
      setVisited(saved.visited || {});
      setCurrentIdx(saved.currentIdx || 0);
      setSecondsLeft(remaining);
    } catch (e) {
      console.warn('Failed to restore custom CBT state:', e);
    }
  };

  // Classroom Homework Assignment State
  const [joinCode, setJoinCode] = useState<string>('');
  const [assignment, setAssignment] = useState<any>(null);
  const [assignmentAnswers, setAssignmentAnswers] = useState<Record<string, string>>({});
  const hwStartedAtRef = useRef<number>(0);
  const hwFirstAnsweredRef = useRef<Record<string, number>>({});
  const recordHwAnswer = (qid: string, value: string) => {
    if (!hwFirstAnsweredRef.current[qid]) hwFirstAnsweredRef.current[qid] = Date.now();
    setAssignmentAnswers((prev: any) => ({ ...prev, [qid]: value }));
  };
  const [assignmentLoading, setAssignmentLoading] = useState(false);
  const [assignmentError, setAssignmentError] = useState<string | null>(null);
  const [assignmentResult, setAssignmentResult] = useState<any>(null);
  const [hwAnswers, setHwAnswers] = useState<Record<string, string>>({});
  const [hwSubmittedResult, setHwSubmittedResult] = useState<any>(null);

  const formatClock = (secs: number) => {
    const m = Math.floor(secs / 60);
    const s = secs % 60;
    return `${String(m).padStart(2, '0')}:${String(s).padStart(2, '0')}`;
  };

  useEffect(() => {
    if (!activeTest) restoreLastCustomSession();
  }, [studentId]);

  useEffect(() => {
    if (activeTab !== 'cbt' || !activeTest || submitting) return;
    if (!customDeadlineRef.current) {
      customDeadlineRef.current = Date.now() + secondsLeft * 1000;
    }
    const timer = setInterval(() => {
      const remaining = Math.max(0, Math.floor((customDeadlineRef.current - Date.now()) / 1000));
      setSecondsLeft(remaining);
      persistCustomSession(activeTest, answers, markedReview, visited, currentIdx, remaining, customDeadlineRef.current);
      if (remaining <= 0) {
        clearInterval(timer);
        const submitButton = document.getElementById('custom-cbt-submit');
        submitButton?.click();
      }
    }, 1000);
    return () => clearInterval(timer);
  }, [activeTab, activeTest, answers, markedReview, visited, currentIdx, submitting]);

  // =========================================================================
  // VIEW: DIAGNOSTIC CAPABILITY GATE / EMPTY STATE (§6)
  // =========================================================================
  if (diagMode === 'unavailable') {
    return (
      <div className="max-w-3xl mx-auto py-12 px-4 space-y-6">
        <div className="p-8 rounded-3xl bg-slate-900 border border-slate-800 text-center space-y-5 shadow-2xl">
          <div className="w-16 h-16 rounded-2xl bg-amber-500/10 border border-amber-500/20 flex items-center justify-center mx-auto text-amber-400">
            <CloudOff className="w-8 h-8" />
          </div>
          <div>
            <span className="text-xs font-mono text-amber-400 uppercase tracking-widest font-bold">
              Capability Unavailable
            </span>
            <h2 className="text-xl font-extrabold text-white mt-1">
              Test unavailable — backend change pending
            </h2>
            <p className="text-xs text-slate-400 mt-2 max-w-lg mx-auto leading-relaxed">
              The diagnostic test service is temporarily unavailable, so live questions cannot be loaded for test <strong className="text-slate-200">{diagTestId}</strong>. Please try again later or contact support if the problem persists.
            </p>
          </div>

          {diagError && (
            <div className="p-3 rounded-xl bg-slate-950 border border-slate-800 text-xs font-mono text-slate-400 text-left max-w-lg mx-auto overflow-x-auto">
              {diagError}
            </div>
          )}

          <div className="flex items-center justify-center gap-3 pt-4 border-t border-slate-800">
            <button
              onClick={() => diagTestId && loadDiagnosticTestFlow(diagTestId)}
              className="px-5 py-2.5 rounded-xl bg-indigo-600 hover:bg-indigo-500 text-white text-xs font-bold flex items-center gap-2 cursor-pointer"
            >
              <RotateCcw className="w-4 h-4" />
              Retry Test Load
            </button>
            <button
              onClick={() => {
                setDiagMode('idle');
                setDiagTestId(null);
                setSearchParams({});
                navigate('/student/dashboard');
              }}
              className="px-5 py-2.5 rounded-xl bg-slate-800 hover:bg-slate-700 text-slate-300 text-xs font-bold cursor-pointer"
            >
              Back to Dashboard
            </button>
          </div>
        </div>
      </div>
    );
  }

  // =========================================================================
  // VIEW: DIAGNOSTIC CANDIDATE INSTRUCTIONS & DECLARATIONS (§7.1)
  // =========================================================================
  if (diagMode === 'instructions' && diagTest) {
    return (
      <div className="max-w-4xl mx-auto py-6 px-4 space-y-6">
        {/* Top Header Card */}
        <div className="p-6 rounded-3xl bg-slate-900 border border-slate-800 space-y-4">
          <div className="flex flex-wrap items-center justify-between gap-3 border-b border-slate-800 pb-4">
            <div className="flex items-center gap-2">
              <span className="text-xs font-bold text-purple-400 uppercase tracking-wider">
                {diagTest.metadata?.exam_type || 'JEE MAIN'} Diagnostic Assessment
              </span>
              <span className="text-[11px] font-mono text-purple-300 bg-purple-500/10 border border-purple-500/20 px-2.5 py-0.5 rounded-md">
                ID: {diagTestId}
              </span>
            </div>
            <button
              onClick={() => {
                setDiagMode('idle');
                setDiagTestId(null);
                setSearchParams({});
              }}
              className="text-xs text-slate-400 hover:text-white cursor-pointer"
            >
              ← Back to Queue
            </button>
          </div>

          <div>
            <h1 className="text-2xl font-black text-white">Full-Length Benchmark Examination</h1>
            <p className="text-xs text-slate-400 mt-1">
              Official timed benchmark to evaluate topic mastery, time-management, and predicted exam percentile.
            </p>
          </div>

          {/* Test Facts Grid */}
          <div className="grid grid-cols-2 sm:grid-cols-4 gap-3 pt-2">
            <div className="p-3.5 rounded-2xl bg-slate-950 border border-slate-800 flex items-center gap-3">
              <Clock className="w-5 h-5 text-sky-400 shrink-0" />
              <div>
                <div className="text-[10px] text-slate-400 uppercase font-bold">Duration</div>
                <div className="text-xs font-black text-white">{diagTest.duration_minutes || 180} Minutes</div>
              </div>
            </div>
            <div className="p-3.5 rounded-2xl bg-slate-950 border border-slate-800 flex items-center gap-3">
              <HelpCircle className="w-5 h-5 text-indigo-400 shrink-0" />
              <div>
                <div className="text-[10px] text-slate-400 uppercase font-bold">Questions</div>
                <div className="text-xs font-black text-white">{allQuestions.length} Questions</div>
              </div>
            </div>
            <div className="p-3.5 rounded-2xl bg-slate-950 border border-slate-800 flex items-center gap-3">
              <Award className="w-5 h-5 text-amber-400 shrink-0" />
              <div>
                <div className="text-[10px] text-slate-400 uppercase font-bold">Total Marks</div>
                <div className="text-xs font-black text-white">{diagTest.total_marks || 60} Marks</div>
              </div>
            </div>
            <div className="p-3.5 rounded-2xl bg-slate-950 border border-slate-800 flex items-center gap-3">
              <FileCheck2 className="w-5 h-5 text-emerald-400 shrink-0" />
              <div>
                <div className="text-[10px] text-slate-400 uppercase font-bold">Marking Scheme</div>
                <div className="text-xs font-black text-emerald-400">+4 / -1 NTA</div>
              </div>
            </div>
          </div>
        </div>

        {/* Resume Attempt Modal/Card if Saved Session Exists */}
        {hasSavedProgress && (
          <div className="p-5 rounded-2xl bg-amber-500/10 border border-amber-500/30 flex flex-wrap items-center justify-between gap-4">
            <div className="flex items-center gap-3">
              <RotateCcw className="w-5 h-5 text-amber-400 shrink-0" />
              <div>
                <h4 className="text-xs font-bold text-amber-300">Incomplete Attempt Detected</h4>
                <p className="text-[11px] text-amber-200/80">
                  You have locally saved answers on this device. Would you like to resume your attempt?
                </p>
              </div>
            </div>
            <div className="flex gap-2">
              <button
                onClick={() => {
                  const saved = localStorage.getItem(getStorageKey(diagTestId!));
                  if (saved) resumeSavedSession(JSON.parse(saved));
                }}
                className="px-4 py-2 rounded-xl bg-amber-500 hover:bg-amber-400 text-slate-950 text-xs font-extrabold cursor-pointer"
              >
                Resume Attempt
              </button>
              <button
                onClick={discardSavedSession}
                className="px-4 py-2 rounded-xl bg-slate-800 hover:bg-slate-700 text-slate-300 text-xs font-bold cursor-pointer"
              >
                Discard
              </button>
            </div>
          </div>
        )}

        {/* Section Structure Card */}
        <div className="p-6 rounded-3xl bg-slate-900 border border-slate-800 space-y-4">
          <h3 className="text-sm font-bold text-white flex items-center gap-2">
            <ClipboardList className="w-4 h-4 text-purple-400" />
            Subject Sections & Distribution ({diagTest.sections?.length || 0})
          </h3>
          <div className="grid grid-cols-1 md:grid-cols-3 gap-3">
            {(diagTest.sections || []).map((sec: any, i: number) => (
              <div key={i} className="p-4 rounded-2xl bg-slate-950 border border-slate-800 space-y-1.5">
                <div className="text-xs font-extrabold text-white">{sec.section_name}</div>
                <div className="text-[11px] text-purple-300">{sec.subject}</div>
                <div className="text-[11px] text-slate-400 pt-1 border-t border-slate-800/80">
                  {(sec.questions || []).length} Qs • {sec.total_marks} Marks
                </div>
              </div>
            ))}
          </div>
        </div>

        {/* Candidate Declarations Checklist (Phase 09 §7.1) */}
        <div className="p-6 rounded-3xl bg-slate-900 border border-slate-800 space-y-4">
          <div>
            <h3 className="text-sm font-bold text-white flex items-center gap-2">
              <ShieldCheck className="w-4 h-4 text-emerald-400" />
              Candidate Declarations Checklist
            </h3>
            <p className="text-xs text-slate-400 mt-0.5">
              Please verify and check all 4 mandatory conditions before commencing your examination:
            </p>
          </div>

          <div className="space-y-3">
            <label className="flex items-start gap-3 p-3.5 rounded-2xl bg-slate-950 border border-slate-800 cursor-pointer hover:border-slate-700 transition-all">
              <input
                type="checkbox"
                checked={decNonCheating}
                onChange={(e) => setDecNonCheating(e.target.checked)}
                className="mt-0.5 w-4 h-4 rounded text-purple-600 focus:ring-purple-500 cursor-pointer"
              />
              <div className="text-xs text-slate-300 leading-relaxed">
                <strong className="text-white">1. Academic Honesty Declaration:</strong> I declare that I will take this test independently without unauthorized assistance, AI bots, notes, or reference materials.
              </div>
            </label>

            <label className="flex items-start gap-3 p-3.5 rounded-2xl bg-slate-950 border border-slate-800 cursor-pointer hover:border-slate-700 transition-all">
              <input
                type="checkbox"
                checked={decDevice}
                onChange={(e) => setDecDevice(e.target.checked)}
                className="mt-0.5 w-4 h-4 rounded text-purple-600 focus:ring-purple-500 cursor-pointer"
              />
              <div className="text-xs text-slate-300 leading-relaxed">
                <strong className="text-white">2. Device Readiness:</strong> I confirm that my device has sufficient battery life, active display, and a stable internet connection.
              </div>
            </label>

            <label className="flex items-start gap-3 p-3.5 rounded-2xl bg-slate-950 border border-slate-800 cursor-pointer hover:border-slate-700 transition-all">
              <input
                type="checkbox"
                checked={decTiming}
                onChange={(e) => setDecTiming(e.target.checked)}
                className="mt-0.5 w-4 h-4 rounded text-purple-600 focus:ring-purple-500 cursor-pointer"
              />
              <div className="text-xs text-slate-300 leading-relaxed">
                <strong className="text-white">3. Continuous Timer & Auto-Submit:</strong> I understand that the examination clock runs continuously and all answered selections will be automatically submitted at 00:00.
              </div>
            </label>

            <label className="flex items-start gap-3 p-3.5 rounded-2xl bg-slate-950 border border-slate-800 cursor-pointer hover:border-slate-700 transition-all">
              <input
                type="checkbox"
                checked={decGuardian}
                onChange={(e) => setDecGuardian(e.target.checked)}
                className="mt-0.5 w-4 h-4 rounded text-purple-600 focus:ring-purple-500 cursor-pointer"
              />
              <div className="text-xs text-slate-300 leading-relaxed">
                <strong className="text-white">4. Guardian Consent:</strong> I confirm that my parent or guardian has scheduled and authorized this diagnostic benchmark attempt.
              </div>
            </label>
          </div>

          <div className="pt-4 border-t border-slate-800 flex items-center justify-between">
            <span className="text-xs text-slate-400">
              {allDeclarationsChecked ? (
                <span className="text-emerald-400 font-bold flex items-center gap-1.5">
                  <Check className="w-4 h-4" /> All 4 declarations accepted. Ready to begin.
                </span>
              ) : (
                <span className="text-amber-400 font-semibold">
                  * All 4 checkboxes must be marked before starting test.
                </span>
              )}
            </span>

            <button
              onClick={handleStartExam}
              disabled={!allDeclarationsChecked || diagLoading}
              className={`px-8 py-3 rounded-2xl text-xs font-extrabold flex items-center gap-2 cursor-pointer transition-all shadow-lg ${
                allDeclarationsChecked && !diagLoading
                  ? 'bg-purple-600 hover:bg-purple-500 text-white shadow-purple-600/30'
                  : 'bg-slate-800 text-slate-500 cursor-not-allowed shadow-none'
              }`}
            >
              <Play className="w-4 h-4 fill-current" />
              {diagLoading ? 'Initializing Examination...' : 'Start Diagnostic Test Now'}
            </button>
          </div>
        </div>
      </div>
    );
  }

  // =========================================================================
  // VIEW: DIAGNOSTIC TEST RUNNER ENGINE (§7.2)
  // =========================================================================
  if (diagMode === 'runner' && currentQuestion) {
    const qNum = currentQuestion.question_number || diagCurrentQIdx + 1;
    const qNumStr = String(qNum);
    const selectedAnswer = diagAnswers[qNumStr] || null;
    const isFlagged = Boolean(diagFlagged[qNumStr]);

    const totalAnswered = Object.keys(diagAnswers).length;
    const totalFlagged = Object.values(diagFlagged).filter(Boolean).length;
    const totalUnanswered = allQuestions.length - totalAnswered;

    return (
      <div className="space-y-6">
        {/* Top Control Bar with Continuous Timer & Sections */}
        <div className="flex flex-wrap items-center justify-between gap-4 p-4 rounded-2xl bg-slate-900 border border-slate-800">
          <div className="flex items-center gap-2">
            <span className="text-xs font-mono text-purple-300 bg-purple-500/10 border border-purple-500/20 px-2.5 py-1 rounded-md font-bold">
              {diagTestId}
            </span>
            <div className="flex gap-1">
              {(diagTest.sections || []).map((sec: any, sIdx: number) => (
                <button
                  key={sIdx}
                  type="button"
                  onClick={() => handleSelectSection(sIdx)}
                  className={`px-3 py-1.5 rounded-xl text-xs font-bold cursor-pointer transition-all ${
                    diagCurrentSecIdx === sIdx
                      ? 'bg-purple-600 text-white'
                      : 'bg-slate-950 border border-slate-800 text-slate-400 hover:text-white'
                  }`}
                >
                  {sec.section_name}
                </button>
              ))}
            </div>
          </div>

          <div className="flex items-center gap-3">
            {/* Live Clock Region */}
            <div
              aria-live="polite"
              className="flex items-center gap-2 px-3.5 py-1.5 rounded-xl bg-rose-950/70 border border-rose-500/40 text-rose-300 text-xs font-mono font-bold"
            >
              <Clock className="w-4 h-4 animate-pulse" />
              <span>{formatClock(diagSecondsLeft)}</span>
            </div>

            <button
              onClick={() => setShowSubmitModal(true)}
              className="px-4 py-1.5 rounded-xl bg-emerald-600 hover:bg-emerald-500 text-white text-xs font-extrabold cursor-pointer transition-all shadow-md shadow-emerald-600/20"
            >
              Submit Test
            </button>
          </div>
        </div>

        {/* Main Examination Grid */}
        <div className="grid grid-cols-1 lg:grid-cols-12 gap-6">
          {/* Left 8 Cols: Question Canvas */}
          <div className="lg:col-span-8 rounded-2xl bg-slate-900 border border-slate-800 p-6 flex flex-col justify-between min-h-[65vh]">
            <div className="space-y-4">
              <div className="flex flex-wrap items-center justify-between gap-2 border-b border-slate-800 pb-4">
                <div>
                  <span className="text-xs font-bold text-purple-400">
                    Question {qNum} of {allQuestions.length} • {currentQuestion.subject}
                  </span>
                  <h3 className="text-sm font-bold text-white mt-0.5">
                    {currentQuestion.topic || currentQuestion.sectionName} (+4 / -1 Marks)
                  </h3>
                </div>

                <button
                  type="button"
                  onClick={() => handleToggleFlag(qNum)}
                  className={`px-3.5 py-1.5 rounded-xl border text-xs font-bold flex items-center gap-1.5 cursor-pointer transition-all ${
                    isFlagged
                      ? 'bg-purple-600 text-white border-purple-400'
                      : 'bg-slate-950 text-slate-400 border-slate-800 hover:text-white'
                  }`}
                >
                  <Flag className="w-3.5 h-3.5" />
                  {isFlagged ? 'Flagged for Review' : 'Mark for Review'}
                </button>
              </div>

              {/* Statement */}
              <div className="p-4 rounded-xl bg-slate-950 border border-slate-800 text-sm text-slate-100 leading-relaxed font-sans">
                <LatexRenderer content={currentQuestion.question_text} />
              </div>

              {/* Options */}
              <div className="grid grid-cols-1 sm:grid-cols-2 gap-3 pt-2">
                {['A', 'B', 'C', 'D'].map((optKey) => {
                  const optText = currentQuestion.options?.[optKey];
                  if (!optText) return null;
                  const isSelected = selectedAnswer === optKey;

                  return (
                    <button
                      key={optKey}
                      type="button"
                      onClick={() => handleSelectAnswer(qNum, optKey)}
                      className={`text-left p-3.5 rounded-xl border text-xs flex items-center gap-2.5 cursor-pointer transition-all ${
                        isSelected
                          ? 'bg-purple-600/25 border-purple-500 text-white shadow-md'
                          : 'bg-slate-950 border-slate-800 text-slate-300 hover:border-slate-700'
                      }`}
                    >
                      <span
                        className={`w-6 h-6 rounded-lg flex items-center justify-center font-bold shrink-0 ${
                          isSelected ? 'bg-purple-600 text-white' : 'bg-slate-800 text-slate-300'
                        }`}
                      >
                        {optKey}
                      </span>
                      <div className="flex-1 overflow-x-auto">
                        <LatexRenderer content={optText} />
                      </div>
                    </button>
                  );
                })}
              </div>
            </div>

            {/* Bottom Question Controls */}
            <div className="flex flex-wrap items-center justify-between gap-3 pt-4 border-t border-slate-800 mt-6">
              <button
                type="button"
                onClick={() => handleClearAnswer(qNum)}
                disabled={!selectedAnswer}
                className="px-4 py-2 rounded-xl bg-slate-800 text-slate-300 text-xs font-semibold cursor-pointer disabled:opacity-40"
              >
                Clear Response
              </button>

              <div className="flex gap-2">
                <button
                  type="button"
                  disabled={diagCurrentQIdx === 0}
                  onClick={() => handleJumpToQuestion(diagCurrentQIdx - 1)}
                  className="px-4 py-2 rounded-xl bg-slate-800 text-white text-xs font-bold disabled:opacity-40 cursor-pointer flex items-center gap-1.5"
                >
                  <ArrowLeft className="w-3.5 h-3.5" /> Previous
                </button>

                {diagCurrentQIdx < allQuestions.length - 1 ? (
                  <button
                    type="button"
                    onClick={() => handleJumpToQuestion(diagCurrentQIdx + 1)}
                    className="px-5 py-2 rounded-xl bg-purple-600 hover:bg-purple-500 text-white text-xs font-bold cursor-pointer flex items-center gap-1.5 shadow-md shadow-purple-600/20"
                  >
                    Save & Next <ArrowRight className="w-3.5 h-3.5" />
                  </button>
                ) : (
                  <button
                    type="button"
                    onClick={() => setShowSubmitModal(true)}
                    className="px-5 py-2 rounded-xl bg-emerald-600 hover:bg-emerald-500 text-white text-xs font-extrabold cursor-pointer flex items-center gap-1.5 shadow-md shadow-emerald-600/20"
                  >
                    Review & Submit <Send className="w-3.5 h-3.5" />
                  </button>
                )}
              </div>
            </div>
          </div>

          {/* Right 4 Cols: Authentic 4-State NTA Question Palette */}
          <div className="lg:col-span-4 rounded-2xl bg-slate-900 border border-slate-800 p-5 flex flex-col justify-between space-y-4">
            <div className="space-y-4">
              <div className="flex items-center justify-between">
                <h3 className="text-sm font-bold text-white">Question Palette</h3>
                <span className="text-[11px] font-mono text-slate-400">
                  {totalAnswered}/{allQuestions.length} Answered
                </span>
              </div>

              {/* Palette Legend */}
              <div className="grid grid-cols-2 gap-2 text-[11px] text-slate-300 border-y border-slate-800/80 py-2.5">
                <div className="flex items-center gap-2">
                  <span className="w-3 h-3 rounded bg-emerald-600 inline-block" /> Answered ({totalAnswered})
                </div>
                <div className="flex items-center gap-2">
                  <span className="w-3 h-3 rounded bg-rose-600 inline-block" /> Unanswered ({totalUnanswered})
                </div>
                <div className="flex items-center gap-2">
                  <span className="w-3 h-3 rounded bg-purple-600 inline-block" /> Flagged ({totalFlagged})
                </div>
                <div className="flex items-center gap-2">
                  <span className="w-3 h-3 rounded bg-slate-800 inline-block" /> Not Visited
                </div>
              </div>

              {/* Palette Grid */}
              <div className="grid grid-cols-5 gap-2 pt-1 max-h-[42vh] overflow-y-auto pr-1">
                {allQuestions.map((q, idx) => {
                  const numStr = String(q.question_number || idx + 1);
                  const hasAnswer = Boolean(diagAnswers[numStr]);
                  const isFlag = Boolean(diagFlagged[numStr]);
                  const isVis = Boolean(diagVisited[numStr]);

                  let btnStyle = 'bg-slate-800 text-slate-400';
                  if (isFlag) btnStyle = 'bg-purple-600 text-white';
                  else if (hasAnswer) btnStyle = 'bg-emerald-600 text-white';
                  else if (isVis) btnStyle = 'bg-rose-600 text-white';

                  return (
                    <button
                      key={idx}
                      type="button"
                      onClick={() => handleJumpToQuestion(idx)}
                      className={`h-9 rounded-xl font-bold text-xs transition-all cursor-pointer ${btnStyle} ${
                        diagCurrentQIdx === idx ? 'ring-2 ring-white scale-105 shadow-md' : ''
                      }`}
                    >
                      {idx + 1}
                    </button>
                  );
                })}
              </div>
            </div>

            <button
              type="button"
              onClick={() => setShowSubmitModal(true)}
              className="w-full py-2.5 rounded-xl bg-emerald-600 hover:bg-emerald-500 text-white text-xs font-extrabold cursor-pointer transition-all shadow-lg"
            >
              Submit Final Paper
            </button>
          </div>
        </div>

        {/* SUBMISSION CONFIRMATION DIALOG MODAL (§7.4) */}
        {showSubmitModal && (
          <div className="fixed inset-0 z-50 bg-[var(--color-scrim)] backdrop-blur-sm flex items-center justify-center p-4">
            <div className="bg-slate-900 border border-slate-800 rounded-3xl p-6 max-w-md w-full space-y-5 shadow-2xl">
              <div>
                <span className="text-xs font-bold text-emerald-400 uppercase tracking-wider">Final Confirmation</span>
                <h3 className="text-lg font-black text-white mt-0.5">Submit Examination?</h3>
                <p className="text-xs text-slate-400 mt-1">
                  Review your question completion counts before final submission:
                </p>
              </div>

              <div className="grid grid-cols-3 gap-2 py-3 border-y border-slate-800 text-center">
                <div className="p-3 rounded-xl bg-emerald-500/10 border border-emerald-500/20">
                  <div className="text-lg font-black text-emerald-400">{totalAnswered}</div>
                  <div className="text-[10px] text-slate-400 uppercase">Answered</div>
                </div>
                <div className="p-3 rounded-xl bg-rose-500/10 border border-rose-500/20">
                  <div className="text-lg font-black text-rose-400">{totalUnanswered}</div>
                  <div className="text-[10px] text-slate-400 uppercase">Unanswered</div>
                </div>
                <div className="p-3 rounded-xl bg-purple-500/10 border border-purple-500/20">
                  <div className="text-lg font-black text-purple-400">{totalFlagged}</div>
                  <div className="text-[10px] text-slate-400 uppercase">Flagged</div>
                </div>
              </div>

              <div className="flex gap-3">
                <button
                  type="button"
                  onClick={() => handleFinalSubmit(false)}
                  className="flex-1 py-2.5 rounded-xl bg-emerald-600 hover:bg-emerald-500 text-white text-xs font-extrabold cursor-pointer shadow-lg shadow-emerald-600/30"
                >
                  Yes, Submit Final
                </button>
                <button
                  type="button"
                  onClick={() => setShowSubmitModal(false)}
                  className="flex-1 py-2.5 rounded-xl bg-slate-800 hover:bg-slate-700 text-slate-300 text-xs font-bold cursor-pointer"
                >
                  Review Questions
                </button>
              </div>
            </div>
          </div>
        )}
      </div>
    );
  }

  // =========================================================================
  // VIEW: SUBMITTING INDETERMINATE PROGRESS (§7.4)
  // =========================================================================
  if (diagMode === 'submitting') {
    return (
      <div className="max-w-md mx-auto py-20 px-4 text-center space-y-4">
        <div className="w-16 h-16 rounded-2xl bg-purple-500/10 border border-purple-500/20 flex items-center justify-center mx-auto text-purple-400 animate-spin">
          <Clock className="w-8 h-8" />
        </div>
        <div>
          <h2 className="text-lg font-extrabold text-white">Submitting your answers...</h2>
          <p className="text-xs text-slate-400 mt-1">
            Grading test responses and synchronizing score breakdown to backend records. Please do not close this window.
          </p>
        </div>
      </div>
    );
  }

  // =========================================================================
  // VIEW: FAILED SUBMISSION FALLBACK (§7.4)
  // =========================================================================
  if (diagMode === 'failed') {
    return (
      <div className="max-w-md mx-auto py-16 px-4 text-center space-y-5">
        <div className="w-16 h-16 rounded-2xl bg-rose-500/10 border border-rose-500/20 flex items-center justify-center mx-auto text-rose-400">
          <AlertTriangle className="w-8 h-8" />
        </div>
        <div>
          <h2 className="text-lg font-extrabold text-white">Submission Failed</h2>
          <p className="text-xs text-slate-300 mt-1">
            Submission failed — your answers are saved on this device.
          </p>
          {diagError && <p className="text-[11px] font-mono text-slate-400 mt-2">{diagError}</p>}
        </div>
        <div className="flex gap-3">
          <button
            onClick={() => handleFinalSubmit(false)}
            className="flex-1 py-2.5 rounded-xl bg-indigo-600 hover:bg-indigo-500 text-white text-xs font-bold cursor-pointer"
          >
            Retry Submission
          </button>
          <button
            onClick={() => {
              setDiagMode('runner');
            }}
            className="flex-1 py-2.5 rounded-xl bg-slate-800 text-slate-300 text-xs font-bold cursor-pointer"
          >
            Back to Runner
          </button>
        </div>
      </div>
    );
  }

  // =========================================================================
  // VIEW: DIAGNOSTIC RESULTS SCORECARD (§7.5)
  // =========================================================================
  if (diagMode === 'submitted' && diagResults) {
    const secScores = diagResults.section_scores || {};
    return (
      <div className="max-w-4xl mx-auto py-6 px-4 space-y-6">
        <div className="p-6 rounded-3xl bg-slate-900 border border-slate-800 space-y-5">
          <div className="flex flex-wrap items-center justify-between gap-3 border-b border-slate-800 pb-4">
            <div>
              <span className="text-xs font-bold text-emerald-400 uppercase tracking-wider">
                Official Benchmark Scorecard
              </span>
              <h2 className="text-2xl font-black text-white mt-0.5">Diagnostic Assessment Results</h2>
            </div>
            <span className="text-xs font-mono text-purple-300 bg-purple-500/10 border border-purple-500/20 px-3 py-1 rounded-lg">
              {diagResults.test_id || diagTestId}
            </span>
          </div>

          {/* Headline Results Card */}
          <div className="grid grid-cols-2 sm:grid-cols-4 gap-3">
            <div className="p-4 rounded-2xl bg-slate-950 border border-slate-800">
              <div className="text-[11px] text-slate-400 uppercase font-bold">Total Score</div>
              <div className="text-2xl font-black text-emerald-400 mt-1">
                {diagResults.total_score} <span className="text-xs font-normal text-slate-400">/ {diagResults.total_marks || 60}</span>
              </div>
            </div>
            <div className="p-4 rounded-2xl bg-slate-950 border border-slate-800">
              <div className="text-[11px] text-slate-400 uppercase font-bold">Percentage</div>
              <div className="text-2xl font-black text-white mt-1">
                {diagResults.percentage || 0}%
              </div>
            </div>
            <div className="p-4 rounded-2xl bg-slate-950 border border-slate-800">
              <div className="text-[11px] text-slate-400 uppercase font-bold">Correct / Incorrect</div>
              <div className="text-2xl font-black text-sky-400 mt-1">
                {diagResults.correct_count || 0} <span className="text-rose-400 text-lg">/ {diagResults.incorrect_count || 0}</span>
              </div>
            </div>
            <div className="p-4 rounded-2xl bg-slate-950 border border-slate-800">
              <div className="text-[11px] text-slate-400 uppercase font-bold">Unattempted</div>
              <div className="text-2xl font-black text-slate-400 mt-1">
                {diagResults.unattempted_count || 0} Qs
              </div>
            </div>
          </div>

          {/* Section-by-Section Breakdown Rows (§7.5) */}
          {Object.keys(secScores).length > 0 && (
            <div className="space-y-3 pt-2">
              <h3 className="text-sm font-bold text-white">Section-wise Performance Breakdown</h3>
              <div className="grid grid-cols-1 md:grid-cols-3 gap-3">
                {Object.entries(secScores).map(([k, s]: [string, any]) => (
                  <div key={k} className="p-4 rounded-2xl bg-slate-950 border border-slate-800 space-y-2">
                    <div className="text-xs font-extrabold text-white">{s.section_name || k}</div>
                    <div className="text-lg font-black text-purple-400">
                      {s.score} <span className="text-xs text-slate-400">/ {s.total_marks} Marks</span>
                    </div>
                    <div className="flex flex-wrap gap-1 text-[10px] pt-1 border-t border-slate-800/80">
                      <span className="px-2 py-0.5 rounded bg-emerald-500/10 text-emerald-300">
                        {s.correct || 0} Correct
                      </span>
                      <span className="px-2 py-0.5 rounded bg-rose-500/10 text-rose-300">
                        {s.incorrect || 0} Wrong
                      </span>
                      <span className="px-2 py-0.5 rounded bg-slate-800 text-slate-400">
                        {s.unattempted || 0} Left
                      </span>
                    </div>
                  </div>
                ))}
              </div>
            </div>
          )}

          {/* Action Navigation Buttons (§7.5) */}
          <div className="flex flex-wrap items-center justify-between gap-3 pt-4 border-t border-slate-800">
            <button
              onClick={() => {
                setDiagMode('idle');
                setDiagTestId(null);
                setSearchParams({});
                navigate('/student/dashboard');
              }}
              className="px-5 py-2.5 rounded-xl bg-slate-800 hover:bg-slate-700 text-slate-300 text-xs font-bold cursor-pointer"
            >
              Back to Student Dashboard
            </button>
            <button
              onClick={() => {
                const targetId = diagResults?.test_id || diagTestId;
                if (targetId) {
                  navigate(`/student/analytics/processing/${encodeURIComponent(targetId)}`);
                } else {
                  navigate('/student/dashboard');
                }
              }}
              className="px-6 py-2.5 rounded-xl bg-purple-600 hover:bg-purple-500 text-white text-xs font-extrabold cursor-pointer flex items-center gap-1.5 shadow-lg shadow-purple-600/30"
            >
              Continue to AI Analytics <ArrowRight className="w-4 h-4" />
            </button>
          </div>
        </div>
      </div>
    );
  }

  // =========================================================================
  // VIEW: DEFAULT TAB VIEW (Tabs 1–5 Preserved)
  // =========================================================================
  return (
    <div className="space-y-6">
      {/* Top Sub-Navigation */}
      <div className="flex flex-wrap items-center justify-between gap-4">
        <div>
          <h1 className="text-2xl font-extrabold text-white flex items-center gap-2">
            <ClipboardList className="w-6 h-6 text-indigo-400" />
            Custom Test Generator, NTA CBT Simulator & Classroom Assignments
          </h1>
          <p className="text-xs text-slate-400 mt-0.5">
            Build multi-chapter mocks, practice in an authentic NTA 4-state palette simulator, or join an assignment code
          </p>
        </div>

        <div className="flex flex-wrap gap-1.5 bg-slate-900 p-1 rounded-xl border border-slate-800">
          <button
            onClick={() => setActiveTab('builder')}
            className={`px-3.5 py-2 rounded-lg text-xs font-bold cursor-pointer ${
              activeTab === 'builder' ? 'bg-indigo-600 text-white' : 'text-slate-400 hover:text-white'
            }`}
          >
            1. Custom Test Builder
          </button>
          <button
            onClick={() => setActiveTab('cbt')}
            disabled={!activeTest}
            className={`px-3.5 py-2 rounded-lg text-xs font-bold cursor-pointer ${
              activeTab === 'cbt'
                ? 'bg-emerald-600 text-white'
                : activeTest
                ? 'text-slate-300 hover:text-white'
                : 'text-slate-600 cursor-not-allowed'
            }`}
          >
            2. Live NTA CBT Simulator
          </button>
          <button
            onClick={() => setActiveTab('analysis')}
            disabled={!analysisData}
            className={`px-3.5 py-2 rounded-lg text-xs font-bold cursor-pointer ${
              activeTab === 'analysis'
                ? 'bg-purple-600 text-white'
                : analysisData
                ? 'text-slate-300 hover:text-white'
                : 'text-slate-600 cursor-not-allowed'
            }`}
          >
            3. Diagnostic Report Card
          </button>
          <button
            onClick={() => setActiveTab('assignment')}
            className={`px-3.5 py-2 rounded-lg text-xs font-bold cursor-pointer ${
              activeTab === 'assignment' ? 'bg-amber-600 text-white' : 'text-slate-400 hover:text-white'
            }`}
          >
            4. Join Homework Code ({joinCode})
          </button>
          <button
            onClick={() => {
              setActiveTab('assigned');
              fetchAssignedTests();
            }}
            className={`px-3.5 py-2 rounded-lg text-xs font-bold cursor-pointer ${
              activeTab === 'assigned' ? 'bg-sky-600 text-white' : 'text-slate-400 hover:text-white'
            }`}
          >
            5. Diagnostic Tests
          </button>
        </div>
      </div>

      {/* TAB 1: 2-Step Custom Test Generator Wizard */}
      {activeTab === 'builder' && (
        <form
          onSubmit={(e) => {
            e.preventDefault();
            setGenerating(true);
            apiFetch(`/api/custom-test/generate`, {
              method: 'POST',
              body: JSON.stringify({
                examId: selectedExam.toLowerCase(),
                title: `${selectedExam.replace('_', ' ')} Custom Mock`,
                subjectIds: (selectedSubjects.length > 0 ? selectedSubjects : ['Physics']).map((s) =>
                  s.toLowerCase()
                ),
                chapterAllocations: [],
                durationMinutes: Number(durationMinutes),
                difficulty: difficulty.toLowerCase(),
              }),
            })
              .then((res) => {
                setActiveTest(res);
                setCurrentIdx(0);
                setAnswers({});
                setMarkedReview({});
                const initialVisited = res?.questions?.[0]?.id ? { [res.questions[0].id]: true } : {};
                setVisited(initialVisited);
                const durationSecs = (res?.durationMinutes || durationMinutes) * 60;
                customDeadlineRef.current = Date.now() + durationSecs * 1000;
                setSecondsLeft(durationSecs);
                persistCustomSession(res, {}, {}, initialVisited, 0, durationSecs, customDeadlineRef.current);
                setActiveTab('cbt');
              })
              .catch(console.error)
              .finally(() => setGenerating(false));
          }}
          className="rounded-2xl bg-slate-900 border border-slate-800 p-6 space-y-6 max-w-4xl"
        >
          <div className="flex items-center justify-between border-b border-slate-800 pb-4">
            <div>
              <span className="text-xs font-bold text-indigo-400 uppercase tracking-wider">
                2-Step Custom Mock Wizard
              </span>
              <h2 className="text-lg font-bold text-white mt-0.5">
                Configure Target Exam, Subjects & Difficulty Mix
              </h2>
            </div>
            <Sparkles className="w-6 h-6 text-indigo-400" />
          </div>

          <div className="grid grid-cols-1 md:grid-cols-2 gap-6">
            <div className="space-y-4">
              <div>
                <label className="block text-xs font-bold text-slate-300 mb-2">
                  Step 1A: Select Target Examination Pattern
                </label>
                <div className="grid grid-cols-2 sm:grid-cols-4 gap-2">
                  {['JEE_MAIN', 'JEE_ADVANCED', 'NEET', 'MHT_CET'].map((ex) => (
                    <button
                      type="button"
                      key={ex}
                      onClick={() => {
                        setSelectedExam(ex);
                        setSelectedSubjects(
                          ex === 'NEET'
                            ? ['Biology', 'Chemistry', 'Physics']
                            : ['Physics', 'Chemistry', 'Mathematics']
                        );
                      }}
                      className={`py-2.5 px-3 rounded-xl border text-xs font-bold cursor-pointer ${
                        selectedExam === ex
                          ? 'bg-indigo-600/25 border-indigo-500 text-white'
                          : 'bg-slate-950 border-slate-800 text-slate-400'
                      }`}
                    >
                      {ex === 'MHT_CET' ? 'MHT-CET' : ex.replace('_', ' ')}
                    </button>
                  ))}
                </div>
              </div>

              <div>
                <label className="block text-xs font-bold text-slate-300 mb-2">
                  Step 1B: Include Subjects (+4 / -1 NTA Marking)
                </label>
                <div className="flex flex-wrap gap-2">
                  {['Physics', 'Chemistry', 'Mathematics', 'Biology'].map((subj) => {
                    const checked = selectedSubjects.includes(subj);
                    return (
                      <button
                        type="button"
                        key={subj}
                        onClick={() =>
                          setSelectedSubjects((prev) =>
                            prev.includes(subj) ? prev.filter((s) => s !== subj) : [...prev, subj]
                          )
                        }
                        className={`px-3.5 py-2 rounded-xl border text-xs font-semibold cursor-pointer ${
                          checked
                            ? 'bg-emerald-500/20 border-emerald-500 text-emerald-200'
                            : 'bg-slate-950 border-slate-800 text-slate-400'
                        }`}
                      >
                        {checked ? '✓ ' : '+ '}
                        {subj}
                      </button>
                    );
                  })}
                </div>
              </div>
            </div>

            <div className="space-y-4">
              <div>
                <label className="block text-xs font-bold text-slate-300 mb-2">
                  Step 2A: Difficulty Distribution
                </label>
                <div className="grid grid-cols-3 gap-2">
                  {['EASY', 'MEDIUM', 'HARD'].map((diff) => (
                    <button
                      type="button"
                      key={diff}
                      onClick={() => setDifficulty(diff)}
                      className={`py-2 px-3 rounded-xl border text-xs font-bold cursor-pointer ${
                        difficulty === diff
                          ? 'bg-amber-500/20 border-amber-500 text-amber-300'
                          : 'bg-slate-950 border-slate-800 text-slate-400'
                      }`}
                    >
                      {diff}
                    </button>
                  ))}
                </div>
              </div>

              <div className="grid grid-cols-2 gap-3">
                <div>
                  <label className="block text-xs font-bold text-slate-300 mb-1">
                    Number of Questions
                  </label>
                  <input
                    type="number"
                    min={3}
                    max={30}
                    value={questionCount}
                    onChange={(e) => setQuestionCount(Number(e.target.value))}
                    className="w-full bg-slate-950 border border-slate-800 rounded-xl px-3 py-2 text-xs text-white"
                  />
                </div>
                <div>
                  <label className="block text-xs font-bold text-slate-300 mb-1">
                    Duration (Minutes)
                  </label>
                  <input
                    type="number"
                    min={5}
                    max={180}
                    value={durationMinutes}
                    onChange={(e) => setDurationMinutes(Number(e.target.value))}
                    className="w-full bg-slate-950 border border-slate-800 rounded-xl px-3 py-2 text-xs text-white"
                  />
                </div>
              </div>
            </div>
          </div>

          <div className="pt-4 border-t border-slate-800 flex justify-end">
            <button
              type="submit"
              disabled={generating}
              className="px-6 py-3 rounded-xl bg-indigo-600 hover:bg-indigo-500 text-white text-xs font-extrabold flex items-center gap-2 cursor-pointer"
            >
              <Play className="w-4 h-4 fill-white" />
              {generating ? 'Assembling Authentic NTA Paper...' : 'Launch Fullscreen NTA CBT Exam'}
            </button>
          </div>
        </form>
      )}

      {/* TAB 2: Live Custom NTA CBT Exam Interface */}
      {activeTab === 'cbt' && activeTest && activeTest.questions?.[currentIdx] && (
        <div className="grid grid-cols-1 lg:grid-cols-12 gap-6">
          <div className="lg:col-span-8 rounded-2xl bg-slate-900 border border-slate-800 p-6 flex flex-col justify-between min-h-[68vh]">
            <div className="space-y-4">
              <div className="flex flex-wrap items-center justify-between gap-2 border-b border-slate-800 pb-4">
                <div>
                  <span className="text-xs font-bold text-indigo-400">
                    Question {currentIdx + 1} of {activeTest.questions.length} • {activeTest.questions[currentIdx].subject}
                  </span>
                  <h3 className="text-sm font-bold text-white mt-0.5">
                    {activeTest.questions[currentIdx].chapter} ({activeTest.questions[currentIdx].type} • +4 / -1 Marks)
                  </h3>
                </div>
                <div className="flex items-center gap-2 px-3 py-1.5 rounded-xl bg-rose-950/60 border border-rose-500/40 text-rose-300 text-xs font-mono font-bold">
                  <Clock className="w-4 h-4" /> {formatClock(secondsLeft)}
                </div>
              </div>

              <div className="p-4 rounded-xl bg-slate-950 border border-slate-800 text-sm text-slate-100 leading-relaxed">
                <LatexRenderer content={activeTest.questions[currentIdx].statementHtml} />
              </div>

              {activeTest.questions[currentIdx].type === 'MCQ' && activeTest.questions[currentIdx].options ? (
                <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
                  {activeTest.questions[currentIdx].options.map((opt: any) => {
                    const qId = activeTest.questions[currentIdx].id;
                    const selected = answers[qId] === opt.key;
                    return (
                      <button
                        key={opt.key}
                        type="button"
                        onClick={() => setAnswers((prev) => ({ ...prev, [qId]: opt.key }))}
                        className={`text-left p-3.5 rounded-xl border text-xs flex items-center gap-2.5 cursor-pointer ${
                          selected
                            ? 'bg-emerald-600/25 border-emerald-500 text-white'
                            : 'bg-slate-950 border-slate-800 text-slate-300 hover:border-slate-700'
                        }`}
                      >
                        <span className="w-6 h-6 rounded-lg bg-slate-800 flex items-center justify-center font-bold">
                          {opt.key}
                        </span>
                        <LatexRenderer content={opt.html} />
                      </button>
                    );
                  })}
                </div>
              ) : (
                <div className="space-y-2">
                  <label className="text-xs font-semibold text-amber-300">
                    Numerical Value Answer (NAT):
                  </label>
                  <input
                    type="text"
                    value={answers[activeTest.questions[currentIdx].id] || ''}
                    onChange={(e) =>
                      setAnswers((prev) => ({
                        ...prev,
                        [activeTest.questions[currentIdx].id]: e.target.value,
                      }))
                    }
                    placeholder="Enter numeric value..."
                    className="w-64 bg-slate-950 border border-slate-700 rounded-xl px-3.5 py-2 text-sm text-white"
                  />
                </div>
              )}
            </div>

            <div className="flex flex-wrap items-center justify-between gap-3 pt-4 border-t border-slate-800 mt-6">
              <div className="flex gap-2">
                <button
                  type="button"
                  onClick={() => {
                    const qId = activeTest.questions[currentIdx].id;
                    setMarkedReview((prev) => ({ ...prev, [qId]: !prev[qId] }));
                  }}
                  className="px-3.5 py-2 rounded-xl bg-purple-600/20 border border-purple-500/40 text-purple-300 text-xs font-bold flex items-center gap-1.5 cursor-pointer"
                >
                  <Flag className="w-3.5 h-3.5" />
                  {markedReview[activeTest.questions[currentIdx].id] ? 'Unmark Review' : 'Mark for Review'}
                </button>
                <button
                  type="button"
                  onClick={() => {
                    const qId = activeTest.questions[currentIdx].id;
                    setAnswers((prev) => {
                      const next = { ...prev };
                      delete next[qId];
                      return next;
                    });
                  }}
                  className="px-3.5 py-2 rounded-xl bg-slate-800 text-slate-300 text-xs font-semibold cursor-pointer"
                >
                  Clear Response
                </button>
              </div>

              <div className="flex gap-2">
                <button
                  type="button"
                  disabled={currentIdx === 0}
                  onClick={() => setCurrentIdx((i) => i - 1)}
                  className="px-4 py-2 rounded-xl bg-slate-800 text-white text-xs font-bold disabled:opacity-40 cursor-pointer"
                >
                  ← Previous
                </button>
                {currentIdx < activeTest.questions.length - 1 ? (
                  <button
                    type="button"
                    onClick={() => setCurrentIdx((i) => i + 1)}
                    className="px-4 py-2 rounded-xl bg-indigo-600 hover:bg-indigo-500 text-white text-xs font-bold cursor-pointer"
                  >
                    Save & Next →
                  </button>
                ) : (
                  <button
                    id="custom-cbt-submit"
                    type="button"
                    disabled={submitting}
                    onClick={() => {
                      setSubmitting(true);
                      const payloadResponses = (activeTest.questions || []).map((q: any, idx: number) => {
                        const ans = answers[q.id] || '';
                        const measured = questionTimeFor(q.id, idx === currentIdx);
                        return q.type === 'MCQ'
                          ? {
                              questionId: q.id,
                              selectedOption: ans || undefined,
                              status: ans ? 'answered' : 'unattempted',
                              timeTaken: measured,
                            }
                          : {
                              questionId: q.id,
                              numericalValue: ans ? Number(ans) : undefined,
                              status: ans ? 'answered' : 'unattempted',
                              timeTaken: measured,
                            };
                      });
                      apiFetch(`/api/custom-test/submit`, {
                        method: 'POST',
                        body: JSON.stringify({
                          testId: activeTest.testId,
                          timeTakenSeconds: (activeTest.durationMinutes || 20) * 60 - secondsLeft,
                          responses: payloadResponses,
                        }),
                      })
                        .then(() => apiFetch(`/api/custom-test/analysis/${encodeURIComponent(activeTest.testId)}`))
                        .then((res) => {
                          localStorage.removeItem(getCustomStateKey(activeTest.testId));
                          localStorage.removeItem(getCustomLastKey());
                          customDeadlineRef.current = 0;
                          setAnalysisData(res?.data ?? res);
                          setActiveTest(null);
                          setActiveTab('analysis');
                        })
                        .catch(console.error)
                        .finally(() => setSubmitting(false));
                    }}
                    className="px-5 py-2 rounded-xl bg-emerald-600 hover:bg-emerald-500 text-white text-xs font-extrabold cursor-pointer"
                  >
                    {submitting ? 'Grading...' : 'Submit Final Paper'}
                  </button>
                )}
              </div>
            </div>
          </div>

          <div className="lg:col-span-4 rounded-2xl bg-slate-900 border border-slate-800 p-5 flex flex-col justify-between">
            <div className="space-y-4">
              <h3 className="text-sm font-bold text-white">NTA Question Palette</h3>
              <div className="grid grid-cols-2 gap-2 text-[11px] text-slate-300">
                <div className="flex items-center gap-2">
                  <span className="w-3.5 h-3.5 rounded bg-emerald-600 inline-block" /> Answered
                </div>
                <div className="flex items-center gap-2">
                  <span className="w-3.5 h-3.5 rounded bg-rose-600 inline-block" /> Visited
                </div>
                <div className="flex items-center gap-2">
                  <span className="w-3.5 h-3.5 rounded bg-purple-600 inline-block" /> Review
                </div>
                <div className="flex items-center gap-2">
                  <span className="w-3.5 h-3.5 rounded bg-slate-800 inline-block" /> Not Visited
                </div>
              </div>

              <div className="grid grid-cols-5 gap-2 pt-2">
                {activeTest.questions.map((q: any, i: number) => {
                  const hasAns = Boolean(answers[q.id]);
                  const isRev = Boolean(markedReview[q.id]);
                  const isVis = Boolean(visited[q.id]);

                  let badgeStyle = 'bg-slate-800 text-slate-400';
                  if (isRev) badgeStyle = 'bg-purple-600 text-white';
                  else if (hasAns) badgeStyle = 'bg-emerald-600 text-white';
                  else if (isVis) badgeStyle = 'bg-rose-600 text-white';

                  return (
                    <button
                      key={q.id}
                      type="button"
                      onClick={() => {
                        setCurrentIdx(i);
                        setVisited((prev) => ({ ...prev, [q.id]: true }));
                      }}
                      className={`h-10 rounded-xl font-bold text-xs transition-all cursor-pointer ${badgeStyle} ${
                        currentIdx === i ? 'ring-2 ring-white' : ''
                      }`}
                    >
                      {i + 1}
                    </button>
                  );
                })}
              </div>
            </div>
          </div>
        </div>
      )}

      {/* TAB 3: Post-Test Diagnostic Report Card */}
      {activeTab === 'analysis' && analysisData && (
        <div className="rounded-2xl bg-slate-900 border border-slate-800 p-6 space-y-6">
          <div className="flex flex-wrap items-center justify-between gap-4 border-b border-slate-800 pb-4">
            <div>
              <span className="text-xs font-bold text-emerald-400">
                {analysisData.testTitle || 'Custom Test Analysis'} • Topper Comparison
              </span>
              <h2 className="text-xl font-extrabold text-white">
                Score: {analysisData.studentScore ?? analysisData.totalScore} / {analysisData.totalMarks ?? analysisData.maxScore} • Accuracy:{' '}
                {(analysisData.accuracy ?? 0).toFixed ? analysisData.accuracy.toFixed(1) : analysisData.accuracy}%
              </h2>
            </div>
            <div className="px-4 py-2 rounded-xl bg-indigo-500/20 border border-indigo-500/30 text-indigo-300 text-xs font-bold">
              Percentile: {analysisData.percentile ?? analysisData.estimatedPercentile ?? '—'}%ile
            </div>
          </div>

          <div className="grid grid-cols-1 sm:grid-cols-3 gap-3 text-xs">
            <div className="p-3.5 rounded-xl bg-slate-950 border border-slate-800">
              <div className="text-slate-400 font-semibold">Topper Score</div>
              <div className="text-lg font-black text-amber-300">{analysisData.topperScore ?? '—'}</div>
            </div>
            <div className="p-3.5 rounded-xl bg-slate-950 border border-slate-800">
              <div className="text-slate-400 font-semibold">Class Average</div>
              <div className="text-lg font-black text-sky-300">{analysisData.averageScore ?? '—'}</div>
            </div>
            <div className="p-3.5 rounded-xl bg-slate-950 border border-slate-800">
              <div className="text-slate-400 font-semibold">Weak Topics</div>
              <div className="text-sm font-bold text-rose-300">
                {(analysisData.weakTopics || []).length > 0 ? analysisData.weakTopics.slice(0, 3).join(', ') : 'None'}
              </div>
            </div>
          </div>
        </div>
      )}

      {/* TAB 4: Homework Joiner */}
      {activeTab === 'assignment' && (
        <div className="rounded-2xl bg-slate-900 border border-slate-800 p-6 space-y-5">
          <div className="flex items-center gap-2 text-xs font-bold text-amber-400">
            <KeyRound className="w-4 h-4" /> Join Homework Assignment
          </div>

          <form
            onSubmit={(e) => {
              e.preventDefault();
              setAssignmentLoading(true);
              setAssignmentError(null);
              setAssignmentResult(null);
              apiFetch(`/api/assignment/student/id/${encodeURIComponent(joinCode.trim().toUpperCase())}`)
                .then((res) => {
                  const data = res?.data || res;
                  setAssignment(data);
                  setAssignmentAnswers({});
                  hwStartedAtRef.current = Date.now();
                  hwFirstAnsweredRef.current = {};
                })
                .catch((err: any) => setAssignmentError(err?.message || 'Invalid or expired join code.'))
                .finally(() => setAssignmentLoading(false));
            }}
            className="flex flex-wrap items-center gap-3"
          >
            <input
              type="text"
              maxLength={6}
              value={joinCode}
              onChange={(e) => setJoinCode(e.target.value.toUpperCase())}
              placeholder="6-char join code (e.g. BBE65D)"
              className="w-56 bg-slate-950 border border-slate-800 rounded-xl px-4 py-2.5 text-xs font-mono uppercase text-white tracking-widest"
            />
            <button
              type="submit"
              disabled={assignmentLoading || joinCode.trim().length !== 6}
              className="px-4 py-2.5 rounded-xl bg-amber-600 hover:bg-amber-500 text-white text-xs font-bold cursor-pointer disabled:opacity-50"
            >
              {assignmentLoading ? 'Fetching…' : 'Fetch Assignment'}
            </button>
          </form>

          {assignmentError && (
            <div className="p-3 rounded-xl bg-rose-500/10 border border-rose-500/30 text-rose-300 text-xs">{assignmentError}</div>
          )}

          {assignment && (
            <div className="space-y-4">
              <div className="flex flex-wrap items-center justify-between gap-2 text-xs">
                <div>
                  <span className="font-bold text-white">{assignment.title}</span>
                  <span className="text-slate-400 ml-2">
                    • {assignment.totalQuestions} questions • {assignment.timeLimitMinutes} min • due {assignment.dueDate}
                  </span>
                </div>
                <span className="px-2 py-0.5 rounded bg-amber-500/15 text-amber-300 font-bold">{assignment.joinCode}</span>
              </div>

              {assignmentResult ? (
                <div className="p-4 rounded-xl bg-emerald-950/40 border border-emerald-500/40 text-xs space-y-1.5">
                  <div className="font-bold text-emerald-300 text-sm">
                    Score: {assignmentResult.score} / {assignmentResult.totalMarks} • {assignmentResult.correct} correct
                  </div>
                  <div className="text-slate-300">
                    Class rank: #{assignmentResult.rank} of {assignmentResult.totalStudents} • Time:{' '}
                    {assignmentResult.timeTakenSeconds}s
                  </div>
                </div>
              ) : (
                <>
                  {(assignment.questions || []).map((q: any, i: number) => (
                    <div key={q.id} className="p-4 rounded-xl bg-slate-950 border border-slate-800 space-y-3">
                      <div className="flex items-center justify-between text-[11px]">
                        <span className="font-bold text-indigo-400">Q{i + 1}. {q.exam} {q.year}</span>
                        <span className="px-2 py-0.5 rounded bg-slate-800 text-slate-300">{q.type}</span>
                      </div>
                      <div className="text-xs text-slate-100">
                        <LatexRenderer content={q.statementHtml} />
                      </div>
                      {q.type === 'MCQ' && q.options ? (
                        <div className="grid grid-cols-1 sm:grid-cols-2 gap-2">
                          {q.options.map((opt: any) => (
                            <button
                              key={opt.key}
                              type="button"
                              onClick={() => recordHwAnswer(q.id, opt.key)}
                              className={`text-left p-2.5 rounded-lg border text-xs flex items-center gap-2 cursor-pointer ${
                                assignmentAnswers[q.id] === opt.key
                                  ? 'bg-amber-600/20 border-amber-500 text-white'
                                  : 'bg-slate-900 border-slate-800 text-slate-300 hover:border-slate-700'
                              }`}
                            >
                              <span className="font-bold">{opt.key}.</span>
                              <LatexRenderer content={opt.html} />
                            </button>
                          ))}
                        </div>
                      ) : (
                        <input
                          type="text"
                          placeholder="Numerical answer..."
                          value={assignmentAnswers[q.id] || ''}
                          onChange={(e) => recordHwAnswer(q.id, e.target.value)}
                          className="w-full sm:w-64 bg-slate-900 border border-slate-800 rounded-lg px-3 py-2 text-xs text-white"
                        />
                      )}
                    </div>
                  ))}

                  <button
                    type="button"
                    onClick={() => {
                      setAssignmentLoading(true);
                      const submittedAt = Date.now();
                      const responses = (assignment.questions || []).map((q: any) => {
                        const ans = (assignmentAnswers[q.id] || '').trim();
                        const firstAt = hwFirstAnsweredRef.current[q.id];
                        const measured =
                          ans && firstAt
                            ? Math.min(900, Math.max(5, Math.round((submittedAt - firstAt) / 1000)))
                            : 0;
                        return q.type === 'MCQ'
                          ? { questionId: q.id, selectedOption: ans || undefined, status: ans ? 'answered' : 'unattempted', timeTaken: measured }
                          : { questionId: q.id, numericalValue: ans ? Number(ans) : undefined, status: ans ? 'answered' : 'unattempted', timeTaken: measured };
                      });
                      const totalElapsed = Math.max(
                        1,
                        Math.round((submittedAt - (hwStartedAtRef.current || submittedAt)) / 1000)
                      );
                      apiFetch(`/api/assignment/student/id/${encodeURIComponent(assignment.joinCode)}/submit`, {
                        method: 'POST',
                        body: JSON.stringify({ timeTakenSeconds: totalElapsed, responses }),
                      })
                        .then((res) => {
                          setAssignmentResult(res?.data || res);
                          setAssignment(null);
                        })
                        .catch((err: any) => setAssignmentError(err?.message || 'Submission failed'))
                        .finally(() => setAssignmentLoading(false));
                    }}
                    disabled={assignmentLoading}
                    className="px-5 py-2.5 rounded-xl bg-emerald-600 hover:bg-emerald-500 text-white text-xs font-bold cursor-pointer disabled:opacity-50"
                  >
                    {assignmentLoading ? 'Submitting…' : 'Submit Assignment'}
                  </button>
                </>
              )}
            </div>
          )}
        </div>
      )}

      {/* TAB 5: Assigned Diagnostic Tests Queue (Phase 08 & 09 Entrypoint) */}
      {activeTab === 'assigned' && (
        <div className="space-y-6">
          <div className="p-6 rounded-3xl bg-slate-900 border border-slate-800 space-y-4">
            <div className="flex flex-wrap items-center justify-between gap-3">
              <div>
                <h3 className="text-lg font-extrabold text-white flex items-center gap-2">
                  <Activity className="w-5 h-5 text-purple-400" />
                  Assigned Diagnostic Assessments
                </h3>
                <p className="text-xs text-slate-400 mt-0.5">
                  Full-length benchmark examinations scheduled for you by your parent or mentor.
                </p>
              </div>
              <button
                type="button"
                onClick={fetchAssignedTests}
                className="px-3 py-1.5 rounded-lg bg-slate-950 border border-slate-800 text-xs font-bold text-slate-300 hover:text-white cursor-pointer"
              >
                Refresh Queue
              </button>
            </div>

            {startTestError && (
              <div className="p-3.5 rounded-xl bg-rose-500/10 border border-rose-500/30 text-rose-300 text-xs font-medium flex items-center gap-2">
                <AlertTriangle className="w-4 h-4 shrink-0 text-rose-400" />
                <span>{startTestError}</span>
              </div>
            )}
            {startTestSuccess && (
              <div className="p-3.5 rounded-xl bg-emerald-500/10 border border-emerald-500/30 text-emerald-300 text-xs font-bold flex items-center gap-2">
                <CheckCircle2 className="w-4 h-4 shrink-0 text-emerald-400" />
                <span>{startTestSuccess}</span>
              </div>
            )}

            {assignedLoading ? (
              <div className="p-12 text-center text-xs text-slate-400 space-y-3 animate-pulse">
                <Clock className="w-6 h-6 text-purple-400 mx-auto animate-spin" />
                <div>Checking backend for assigned diagnostic tests...</div>
              </div>
            ) : assignedTests.length > 0 ? (
              <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
                {assignedTests.map((t: any) => {
                  const schedDate = t.scheduled_date ? new Date(t.scheduled_date) : null;
                  const formattedDate = schedDate
                    ? schedDate.toLocaleDateString('en-IN', {
                        day: 'numeric',
                        month: 'long',
                        year: 'numeric',
                      })
                    : 'Upcoming';

                  const isCompleted = (t.status || '').toLowerCase() === 'completed';
                  const isInProgress = (t.status || '').toLowerCase() === 'in_progress';
                  const canStart = Boolean(t.can_start || isInProgress || isCompleted);

                  return (
                    <div
                      key={t.test_id}
                      className="p-5 rounded-2xl bg-slate-950 border border-slate-800 flex flex-col justify-between space-y-4 hover:border-purple-500/30 transition-all shadow-xl"
                    >
                      <div className="space-y-3">
                        <div className="flex items-center justify-between">
                          <span className="text-[11px] font-mono text-purple-300 bg-purple-500/10 border border-purple-500/20 px-2.5 py-0.5 rounded-md">
                            {t.test_id}
                          </span>
                          <StatusPill
                            status={isCompleted ? 'COMPLETED' : isInProgress ? 'IN_PROGRESS' : 'SCHEDULED'}
                            label={t.status ? t.status.toUpperCase() : 'SCHEDULED'}
                          />
                        </div>

                        <div>
                          <h4 className="text-base font-extrabold text-white">
                            {t.title || `${(t.exam_type || 'JEE Main').replace('_', ' ')} Diagnostic Test`}
                          </h4>
                          <span className="text-[11px] text-slate-400">
                            Assigned by: <strong className="text-slate-300">{t.assigned_by || 'Parent'}</strong>
                          </span>
                        </div>

                        <div className="grid grid-cols-2 gap-2 text-xs py-2 border-y border-slate-800/80">
                          <div className="flex items-center gap-1.5 text-slate-300">
                            <Calendar className="w-3.5 h-3.5 text-purple-400" />
                            <span>{formattedDate}</span>
                          </div>
                          <div className="flex items-center gap-1.5 text-slate-300">
                            <Clock className="w-3.5 h-3.5 text-sky-400" />
                            <span>{t.duration_minutes || 180} Mins · {t.total_questions || 200} Qs</span>
                          </div>
                        </div>

                        {t.subject_preferences && Object.keys(t.subject_preferences).length > 0 && (
                          <div className="space-y-1">
                            <span className="text-[10px] font-bold text-slate-400 uppercase tracking-wider">
                              Subject Distribution:
                            </span>
                            <div className="flex flex-wrap gap-1.5">
                              {Object.entries(t.subject_preferences).map(([subj, w]) => (
                                <span
                                  key={subj}
                                  className="text-[10px] font-bold px-2 py-0.5 rounded-md bg-slate-900 border border-slate-800 text-slate-300"
                                >
                                  {subj}: <span className="text-purple-300">{String(w)}%</span>
                                </span>
                              ))}
                            </div>
                          </div>
                        )}
                      </div>

                      <div>
                        {isCompleted ? (
                          <button
                            type="button"
                            onClick={() => loadDiagnosticTestFlow(t.test_id)}
                            className="w-full py-2.5 rounded-xl bg-emerald-600 hover:bg-emerald-500 text-white text-xs font-bold flex items-center justify-center gap-2 cursor-pointer transition-all"
                          >
                            <BarChart3 className="w-4 h-4" />
                            View Diagnostic Scorecard
                          </button>
                        ) : isInProgress ? (
                          <button
                            type="button"
                            onClick={() => loadDiagnosticTestFlow(t.test_id)}
                            className="w-full py-2.5 rounded-xl bg-sky-600 hover:bg-sky-500 text-white text-xs font-extrabold flex items-center justify-center gap-2 cursor-pointer transition-all"
                          >
                            <Play className="w-4 h-4 fill-white" />
                            Continue Test
                          </button>
                        ) : canStart ? (
                          <button
                            type="button"
                            onClick={() => loadDiagnosticTestFlow(t.test_id)}
                            className="w-full py-2.5 rounded-xl bg-purple-600 hover:bg-purple-500 text-white text-xs font-extrabold flex items-center justify-center gap-2 cursor-pointer transition-all shadow-md shadow-purple-600/30"
                          >
                            <Play className="w-4 h-4 fill-white" />
                            Start Test Now
                          </button>
                        ) : (
                          <button
                            type="button"
                            disabled
                            className="w-full py-2.5 rounded-xl bg-slate-900 border border-slate-800 text-slate-500 text-xs font-bold flex items-center justify-center gap-2 cursor-not-allowed"
                            title={`Locked until ${formattedDate}`}
                          >
                            <Lock className="w-4 h-4 text-slate-600" />
                            Locked Until {formattedDate}
                          </button>
                        )}
                      </div>
                    </div>
                  );
                })}
              </div>
            ) : (
              <EmptyState
                title="No Assigned Diagnostic Tests"
                message="Your parent has not assigned any pending diagnostic tests. Tests scheduled from the Parent Portal appear here."
              />
            )}
          </div>
        </div>
      )}
    </div>
  );
};
