import React, { useEffect, useState } from 'react';
import { useLocation, useNavigate } from 'react-router-dom';
import {
  Users,
  Cpu,
  Volume2,
  ClipboardCheck,
  Brain,
  FlameKindling,
  MoonStar,
  CreditCard,
  CheckCircle2,
  Award,
  Flame,
  TrendingUp,
  Plus,
  KeyRound,
  ShieldAlert,
  AlertTriangle,
  UserCheck,
  Target,
  Bell,
  Calendar,
  Clock,
  Activity,
  Check,
  RefreshCw,
  UserPlus,
  UserMinus,
  Eye,
  EyeOff,
  X,
  GraduationCap,
  Mail,
  Copy,
  ExternalLink,
  HelpCircle,
  FileText,
  ChevronRight,
  Sliders,
  CheckSquare,
  Square,
} from 'lucide-react';
import { useAuth } from '../context/AuthContext';
import { FEATURE_NAMES } from '../lib/featureNames';

// FR-J10-1 attention-flag rendering config: each flag from
// /api/hermes/parent/overview attention_flags becomes a high-priority card.
const ATTENTION_FLAG_CONTENT: Record<string, any> = {
  concept_wall_active: {
    title: 'Concept Wall Active',
    message:
      'Hermes detected a foundational gap. A micro-topic is locked until your child completes a Socratic remediation session.',
    actionLabel: 'View Mentor Progress →',
    actionHref: '/parent/results',
    cardClass: 'bg-amber-500/10 border-amber-500/40 text-amber-200',
    iconClass: 'bg-amber-500/20 text-amber-400',
    icon: Brain,
  },
  streak_at_risk: {
    title: 'Streak At Risk',
    message: 'Your child has not completed the Daily Dose sprint yet today. The consistency streak will reset tonight.',
    actionLabel: 'Send Reminder',
    actionHref: '/parent/dashboard',
    cardClass: 'bg-rose-500/10 border-rose-500/40 text-rose-200',
    iconClass: 'bg-rose-500/20 text-rose-400',
    icon: FlameKindling,
  },
  inactive_48h: {
    title: 'Inactive for 48+ Hours',
    message:
      'No study activity in the last two days. A gentle check-in or schedule adjustment usually re-engages students quickly.',
    actionLabel: 'Review Schedule',
    actionHref: '/parent/schedule-test',
    cardClass: 'bg-rose-600/10 border-rose-600/50 text-rose-200',
    iconClass: 'bg-rose-600/20 text-rose-400',
    icon: MoonStar,
  },
  __default__: {
    title: 'Attention Needed',
    message: 'An attention flag was raised for your child. Review their recent activity for details.',
    actionLabel: 'Review',
    actionHref: '/parent/dashboard',
    cardClass: 'bg-amber-500/10 border-amber-500/40 text-amber-200',
    iconClass: 'bg-amber-500/20 text-amber-400',
    icon: AlertTriangle,
  },
};
import { apiFetch } from '../lib/api';
import { SubscriptionPlansPanel } from '../components/subscription/SubscriptionPlansPanel';
import { LogoutButton } from '../components/LogoutButton';
import { StatusPill, EmptyState, ErrorState, GlassBottomSheet } from '../components/glass';
import { Soft3DIcon } from '../components/Soft3DIcon';

export const ParentPortal: React.FC = () => {
  const { session, logout, loginWithSession, switchActiveRole } = useAuth();
  const location = useLocation();
  const navigate = useNavigate();
  // Identity comes only from the authenticated session — no demo fallback.
  // A parent session without an id simply renders the empty state instead of
  // querying another account (which the backend now correctly 403s).
  const isParentSession = session?.role === 'parent';
  const parentId =
    (isParentSession ? session?.parent_id || session?.userId : undefined) || '';

  // Multi-Child Management State (Section 1, 5, 6, 7)
  const [childrenList, setChildrenList] = useState<any[]>([]);
  const [activeChildId, setActiveChildId] = useState<string>(session?.studentId || '');
  // Child-scoped fetches wait until the children list has validated the
  // selected child id — prevents a stale session child pointer from firing
  // requests for another family's student on first mount.
  const [childrenLoaded, setChildrenLoaded] = useState(false);
  const childId = activeChildId;
  const activeChild = childrenList.find((c) => (c.child_id || c.student_id) === activeChildId) || childrenList[0] || null;

  // Add Child Modal State (Section 1 & 2 & 4)
  const [showAddChildModal, setShowAddChildModal] = useState(false);
  const [addChildTab, setAddChildTab] = useState<'create' | 'link'>('create');

  // Option A: Create New Student State
  const [newStudentName, setNewStudentName] = useState('');
  const [newStudentGrade, setNewStudentGrade] = useState<number>(11);
  const [newStudentExam, setNewStudentExam] = useState('JEE');
  const [newStudentEmail, setNewStudentEmail] = useState('');
  const [newStudentPassword, setNewStudentPassword] = useState('');
  const [newStudentAge, setNewStudentAge] = useState<number>(16);
  const [newStudentLevel, setNewStudentLevel] = useState<'beginner' | 'intermediate' | 'advanced'>('intermediate');
  const [showNewPassword, setShowNewPassword] = useState(false);
  const [createSubmitting, setCreateSubmitting] = useState(false);
  const [createError, setCreateError] = useState<string | null>(null);
  const [createSuccess, setCreateSuccess] = useState<string | null>(null);

  // Option B: Link Existing Student State
  const [linkEmail, setLinkEmail] = useState('');
  const [linkOtp, setLinkOtp] = useState('');
  const [linkStep, setLinkStep] = useState<'request' | 'verify'>('request');
  const [linkCooldown, setLinkCooldown] = useState(0);
  const [linkSubmitting, setLinkSubmitting] = useState(false);
  const [linkError, setLinkError] = useState<string | null>(null);
  const [linkSuccess, setLinkSuccess] = useState<string | null>(null);

  // Unlink Dialog State (Section 7)
  const [showUnlinkDialog, setShowUnlinkDialog] = useState(false);
  const [childToUnlink, setChildToUnlink] = useState<any | null>(null);
  const [unlinkSubmitting, setUnlinkSubmitting] = useState(false);
  const [unlinkError, setUnlinkError] = useState<string | null>(null);
  const [unlinkSuccess, setUnlinkSuccess] = useState<string | null>(null);

  useEffect(() => {
    if (linkCooldown > 0) {
      const timer = setTimeout(() => setLinkCooldown((c) => c - 1), 1000);
      return () => clearTimeout(timer);
    }
  }, [linkCooldown]);

  const getTabFromPath = (path: string) => {
    if (path.includes('/reports')) return 'reports';
    if (path.includes('/goals')) return 'goals';
    if (path.includes('/assignments')) return 'assignments';
    if (path.includes('/billing')) return 'billing';
    if (path.includes('/child-profile') || path.includes('/settings')) return 'child_profile';
    if (path.includes('/diagnostic') || path.includes('/schedule-test')) return 'diagnostic_tests';
    return 'overview';
  };

  const [activeTab, setActiveTab] = useState<'overview' | 'reports' | 'goals' | 'assignments' | 'billing' | 'child_profile' | 'diagnostic_tests'>(
    getTabFromPath(location.pathname)
  );

  useEffect(() => {
    setActiveTab(getTabFromPath(location.pathname));
  }, [location.pathname]);

  // Diagnostic Tests State (Phase 08)
  const [diagnosticTests, setDiagnosticTests] = useState<any[]>([]);
  const [diagLoading, setDiagLoading] = useState(false);
  const [diagError, setDiagError] = useState<string | null>(null);
  const [diagFilterStatus, setDiagFilterStatus] = useState<string>('all');
  const [diagFilterExam, setDiagFilterExam] = useState<string>('all');
  const [selectedTestForDetail, setSelectedTestForDetail] = useState<any | null>(null);
  const [editingTestDate, setEditingTestDate] = useState(false);
  const [newTestDate, setNewTestDate] = useState('');
  const [savingTestDate, setSavingTestDate] = useState(false);
  const [testDateError, setTestDateError] = useState<string | null>(null);

  // Schedule Test Modal State (Step 3 & Step 4)
  const [showScheduleModal, setShowScheduleModal] = useState(false);
  const [scheduleStudentId, setScheduleStudentId] = useState<string>(activeChildId);
  const [availableExams, setAvailableExams] = useState<any[]>([]);
  const [examsLoading, setExamsLoading] = useState(false);
  const [scheduleExamType, setScheduleExamType] = useState<string>('JEE_MAIN');
  const [scheduleExamDate, setScheduleExamDate] = useState<string>(() => {
    const d = new Date(Date.now() + 35 * 86400000);
    return d.toISOString().split('T')[0];
  });
  const [scheduleWeights, setScheduleWeights] = useState<Record<string, number>>({
    Physics: 35,
    Chemistry: 30,
    Mathematics: 35,
  });
  const [scheduleSubmitting, setScheduleSubmitting] = useState(false);
  const [scheduleError, setScheduleError] = useState<string | null>(null);
  const [scheduleSuccessResponse, setScheduleSuccessResponse] = useState<any | null>(null);
  const [copiedTestId, setCopiedTestId] = useState(false);

  // Edit Preferences Modal State (Step 7)
  const [showEditPrefsModal, setShowEditPrefsModal] = useState(false);
  const [editPrefsWeights, setEditPrefsWeights] = useState<Record<string, number>>({
    Physics: 35,
    Chemistry: 30,
    Mathematics: 35,
  });
  const [editPrefsDate, setEditPrefsDate] = useState<string>('');
  const [editPrefsLoading, setEditPrefsLoading] = useState(false);
  const [editPrefsSubmitting, setEditPrefsSubmitting] = useState(false);
  const [editPrefsError, setEditPrefsError] = useState<string | null>(null);
  const [editPrefsSuccess, setEditPrefsSuccess] = useState<string | null>(null);

  // Overview & Weekly Report State
  const [parentOverview, setParentOverview] = useState<any>(null);
  const [weeklyReport, setWeeklyReport] = useState<any>(null);
  const [childDashboard, setChildDashboard] = useState<any>(null);
  const [parentWeekly, setParentWeekly] = useState<any>(null);
  const [summaryData, setSummaryData] = useState<any>(null);
  const [generatingSummary, setGeneratingSummary] = useState(false);
  // Plan gating: hermes daily summary + weekly report are Premium-only, so
  // the portal checks the subscription before calling them (avoids 403 spam).
  const [planId, setPlanId] = useState<string>('free');
  const [planLoadError, setPlanLoadError] = useState<string | null>(null);
  const [summaryError, setSummaryError] = useState<string | null>(null);
  const [isSpeaking, setIsSpeaking] = useState(false);
  const [voiceError, setVoiceError] = useState<string | null>(null);
  const isPremium = planId !== 'free';

  // Goals State (Phase 05 §3.10)
  const [goalsList, setGoalsList] = useState<any[]>([]);
  const [goalType, setGoalType] = useState<string>('target_score');
  const [goalTarget, setGoalTarget] = useState<number>(85);
  const [goalDeadline, setGoalDeadline] = useState<string>('2026-12-31');
  const [creatingGoal, setCreatingGoal] = useState<boolean>(false);
  const [goalStatusMsg, setGoalStatusMsg] = useState<string>('');

  // Notification Settings State (Phase 05 §3.11)
  const [notificationSettings, setNotificationSettings] = useState<any>({
    parent_id: parentId,
    missed_days_alert: true,
    daily_summary: false,
    test_completion: true,
    schedule_milestones: true,
    weekly_report: true,
    low_performance_alert: true,
    achievement_notifications: true,
    email_notifications: true,
    push_notifications: false,
  });
  const [notifUpdating, setNotifUpdating] = useState<boolean>(false);
  const [notifMsg, setNotifMsg] = useState<string>('');

  // Assignment viewing state — parents view assignments shared with their
  // linked children via join code (creation is SuperAdmin-only).
  const [lookupCode, setLookupCode] = useState<string>('');
  const [hwAssignment, setHwAssignment] = useState<any>(null);
  const [hwLookupError, setHwLookupError] = useState<string>('');

  const loadChildren = async (isRetryAfterResync = false) => {
    // Attach the parent session's OWN token explicitly — the request identity
    // and credential can never diverge, regardless of shared-token state.
    const authHeader = session?.token ? { headers: { Authorization: `Bearer ${session.token}` } } : undefined;
    try {
      const sub = await apiFetch(`/api/payment/subscription/${encodeURIComponent(parentId)}`, authHeader).catch((subErr: any) => {
        setPlanId('free');
        setPlanLoadError(subErr?.message || 'Could not verify subscription status.');
        return null;
      });
      if (sub) {
        setPlanId(sub.is_active && sub.plan_id ? sub.plan_id : 'free');
        setPlanLoadError(null);
      }
      const res = await apiFetch(`/api/parent/children?parent_id=${encodeURIComponent(parentId)}`, authHeader);
      if (Array.isArray(res) && res.length > 0) {
        setChildrenList(res);
        const validIds = res.map((c: any) => c.child_id || c.student_id);
        const correctedId = validIds.includes(activeChildId) ? activeChildId : validIds[0];
        if (correctedId !== activeChildId) {
          setActiveChildId(correctedId);
        }
        // Heal the STORED session when its embedded child pointer is stale
        // (pre-fix sessions carried child_demo_aarav). Every other view reads
        // the child id from the session, so the correction must persist.
        if (
          session &&
          session.role === 'parent' &&
          session.parent_id === parentId &&
          correctedId &&
          (session.child_id || session.studentId) !== correctedId &&
          !validIds.includes(session.child_id || session.studentId || '')
        ) {
          loginWithSession({
            ...session,
            child_id: correctedId,
            student_id: correctedId,
          });
        }
      } else {
        // Honest empty state — never substitute the demo child for a real
        // parent account (its data belongs to another owner -> 403s).
        setChildrenList([]);
        setActiveChildId(null);
      }
    } catch (err: any) {
      // Self-heal identity desync: a 403 here means the attached token does
      // not belong to this parent session (e.g. another account's login
      // overwrote the shared token pointer in this browser). Re-activating
      // the parent role re-syncs the token from the stored parent session;
      // retry exactly once.
      const msg = String(err?.message || '');
      if (!isRetryAfterResync && msg.includes('403')) {
        switchActiveRole('parent');
        return loadChildren(true);
      }
      setChildrenList([]);
    } finally {
      setChildrenLoaded(true);
    }
  };

  useEffect(() => {
    if (!isParentSession || !parentId) return;
    loadChildren();
  }, [parentId, isParentSession]);

  const loadParentData = async (targetChildId: string) => {
    if (!targetChildId) return;
    // Clear the previous child's data immediately so switching children never
    // shows the prior student's metrics while the new fetch is in flight.
    setChildDashboard(null);
    setParentOverview(null);
    try {
      const [ovRes, wkRes, sumRes, hwRes, pDashRes, pWkRes, goalsRes, notifRes] = await Promise.all([
        apiFetch(`/api/hermes/parent/overview?child_id=${encodeURIComponent(targetChildId)}`).catch(() => null),
        isPremium
          ? apiFetch(`/api/hermes/parent/weekly?child_id=${encodeURIComponent(targetChildId)}`).catch(() => null)
          : Promise.resolve(null),
        isPremium
          ? apiFetch(`/api/hermes/summary/${encodeURIComponent(targetChildId)}?audience=parent`).catch(() => null)
          : Promise.resolve(null),
        lookupCode
          ? apiFetch(`/api/assignment/student/id/${encodeURIComponent(lookupCode.trim().toUpperCase())}`).catch(() => null)
          : Promise.resolve(null),
        apiFetch(`/api/parent/dashboard/${encodeURIComponent(targetChildId)}`).catch(() => null),
        apiFetch(`/api/parent/reports/weekly/${encodeURIComponent(targetChildId)}`).catch(() => null),
        apiFetch(`/api/parent/goals/${encodeURIComponent(targetChildId)}`).catch(() => []),
        apiFetch(`/api/parent/notifications/settings?parent_id=${encodeURIComponent(parentId)}`).catch(() => null),
      ]);
      setParentOverview(ovRes);
      setWeeklyReport(wkRes);
      setSummaryData(sumRes);
      setChildDashboard(pDashRes);
      setParentWeekly(pWkRes);
      if (Array.isArray(goalsRes)) setGoalsList(goalsRes);
      if (notifRes) setNotificationSettings(notifRes);
      if (hwRes) setHwAssignment(hwRes);
    } catch (e) {
      console.error(e);
    }
  };

  useEffect(() => {
    if (childrenLoaded && activeChildId) {
      loadParentData(activeChildId);
    }
  }, [activeChildId, childrenLoaded, isPremium]);

  const handleCreateStudent = async (e: React.FormEvent) => {
    e.preventDefault();
    setCreateSubmitting(true);
    setCreateError(null);
    setCreateSuccess(null);
    try {
      const res = await apiFetch(`/api/parent/children/create?parent_id=${encodeURIComponent(parentId)}`, {
        method: 'POST',
        body: JSON.stringify({
          name: newStudentName.trim(),
          grade: Number(newStudentGrade),
          target_exam: newStudentExam,
          email: newStudentEmail.trim().toLowerCase(),
          password: newStudentPassword,
          age: Number(newStudentAge),
          current_level: newStudentLevel,
        }),
      });
      setCreateSuccess(`Student account "${res.name}" created and linked successfully!`);
      await loadChildren();
      if (res.child_id) {
        setActiveChildId(res.child_id);
      }
      setTimeout(() => {
        setShowAddChildModal(false);
        setNewStudentName('');
        setNewStudentEmail('');
        setNewStudentPassword('');
        setCreateSuccess(null);
      }, 1000);
    } catch (err: any) {
      setCreateError(err?.message || 'Failed to create student account');
    } finally {
      setCreateSubmitting(false);
    }
  };

  const handleRequestLinkOtp = async (e: React.FormEvent) => {
    e.preventDefault();
    setLinkSubmitting(true);
    setLinkError(null);
    setLinkSuccess(null);
    try {
      const res = await apiFetch(`/api/parent/children/link/request-otp?parent_id=${encodeURIComponent(parentId)}`, {
        method: 'POST',
        body: JSON.stringify({
          student_email: linkEmail.trim().toLowerCase(),
        }),
      });
      setLinkSuccess(res.message || 'OTP sent to student registered email!');
      setLinkStep('verify');
      setLinkCooldown(60);
    } catch (err: any) {
      setLinkError(err?.message || 'Failed to send linking OTP');
    } finally {
      setLinkSubmitting(false);
    }
  };

  const handleVerifyLinkOtp = async (e: React.FormEvent) => {
    e.preventDefault();
    setLinkSubmitting(true);
    setLinkError(null);
    setLinkSuccess(null);
    try {
      const res = await apiFetch(`/api/parent/children/link/verify-otp?parent_id=${encodeURIComponent(parentId)}`, {
        method: 'POST',
        body: JSON.stringify({
          student_email: linkEmail.trim().toLowerCase(),
          otp: linkOtp.trim(),
        }),
      });
      setLinkSuccess(res.message || 'Student linked successfully!');
      await loadChildren();
      if (res.child_id) {
        setActiveChildId(res.child_id);
      }
      setTimeout(() => {
        setShowAddChildModal(false);
        setLinkEmail('');
        setLinkOtp('');
        setLinkStep('request');
        setLinkSuccess(null);
      }, 1000);
    } catch (err: any) {
      setLinkError(err?.message || 'Failed to verify OTP');
    } finally {
      setLinkSubmitting(false);
    }
  };

  const handleConfirmUnlink = async () => {
    if (!childToUnlink) return;
    setUnlinkSubmitting(true);
    setUnlinkError(null);
    setUnlinkSuccess(null);
    try {
      const res = await apiFetch(`/api/parent/children/${encodeURIComponent(childToUnlink.child_id || childToUnlink.student_id)}/unlink?parent_id=${encodeURIComponent(parentId)}`, {
        method: 'POST',
      });
      setUnlinkSuccess(res.message || 'Student unlinked successfully!');
      await loadChildren();
      setTimeout(() => {
        setShowUnlinkDialog(false);
        setChildToUnlink(null);
        setUnlinkSuccess(null);
      }, 1000);
    } catch (err: any) {
      setUnlinkError(err?.message || 'Failed to unlink student');
    } finally {
      setUnlinkSubmitting(false);
    }
  };

  const handleCreateGoal = async (e: React.FormEvent) => {
    e.preventDefault();
    setCreatingGoal(true);
    setGoalStatusMsg('');
    try {
      const res = await apiFetch(`/api/parent/goals/${encodeURIComponent(childId)}`, {
        method: 'POST',
        body: JSON.stringify({
          child_id: childId,
          goal_type: goalType,
          target_value: Number(goalTarget),
          deadline: goalDeadline || null,
        }),
      });
      setGoalStatusMsg(`Goal created successfully (${res.goal_id})!`);
      const updated = await apiFetch(`/api/parent/goals/${encodeURIComponent(childId)}`);
      if (Array.isArray(updated)) setGoalsList(updated);
    } catch (err: any) {
      setGoalStatusMsg(err?.message || 'Failed to create goal');
    } finally {
      setCreatingGoal(false);
    }
  };

  const handleUpdateGoalStatus = async (goalId: string, currentStatus: string) => {
    const newStatus = currentStatus === 'completed' ? 'active' : 'completed';
    try {
      await apiFetch(`/api/parent/goals/${encodeURIComponent(childId)}/${encodeURIComponent(goalId)}`, {
        method: 'PUT',
        body: JSON.stringify({ status: newStatus }),
      });
      const updated = await apiFetch(`/api/parent/goals/${encodeURIComponent(childId)}`);
      if (Array.isArray(updated)) setGoalsList(updated);
    } catch (err: any) {
      console.error(err);
    }
  };

  const handleToggleNotification = async (key: string) => {
    // GAP-051: push is not a supported channel — say so instead of attempting
    // a save the backend must reject.
    if (key === 'push_notifications') {
      setNotifMsg('Push notifications are not available on this platform yet — use email notifications.');
      return;
    }
    const updated = {
      ...notificationSettings,
      parent_id: parentId,
      [key]: !notificationSettings[key],
    };
    setNotificationSettings(updated);
    setNotifUpdating(true);
    setNotifMsg('Saving notification preferences...');
    try {
      const res = await apiFetch('/api/parent/notifications/settings', {
        method: 'PUT',
        body: JSON.stringify(updated),
      });
      setNotificationSettings(res);
      setNotifMsg('Preferences saved to server.');
      setTimeout(() => setNotifMsg(''), 3000);
    } catch {
      setNotificationSettings(notificationSettings);
      setNotifMsg('Failed to update preferences on server.');
    } finally {
      setNotifUpdating(false);
    }
  };

  const handleGenerateDailySummary = async () => {
    if (!isPremium) return;
    if (!childId) {
      setSummaryError('Link or select a student before generating a briefing.');
      return;
    }
    setGeneratingSummary(true);
    setSummaryError(null);
    try {
      const res = await apiFetch(`/api/hermes/summary/generate/${encodeURIComponent(childId)}`, {
        method: 'POST',
      });
      setSummaryData(res);
    } catch (err: any) {
      setSummaryError(err?.message || 'Failed to generate the briefing. Please try again.');
    } finally {
      setGeneratingSummary(false);
    }
  };

  const VOICE_LANG_MAP: Record<string, string> = { en: 'en-IN', hi: 'hi-IN', mr: 'mr-IN' };

  const handleStopSpeaking = () => {
    if ('speechSynthesis' in window) window.speechSynthesis.cancel();
    setIsSpeaking(false);
  };

  const handleSpeakSummary = (text: string) => {
    setVoiceError(null);
    if (!('speechSynthesis' in window) || typeof SpeechSynthesisUtterance === 'undefined') {
      setVoiceError('Voice readout is not supported in this browser. Please use Chrome or Edge.');
      return;
    }
    if (isSpeaking) {
      handleStopSpeaking();
      return;
    }
    window.speechSynthesis.cancel();
    const utterance = new SpeechSynthesisUtterance(text);
    const langCode = VOICE_LANG_MAP[summaryData?.language] || 'en-IN';
    utterance.lang = langCode;
    utterance.rate = 0.98;
    const voice = window.speechSynthesis
      .getVoices()
      .find((v) => v.lang === langCode || v.lang.startsWith(langCode.split('-')[0]));
    if (voice) utterance.voice = voice;
    utterance.onend = () => setIsSpeaking(false);
    utterance.onerror = () => {
      setIsSpeaking(false);
      setVoiceError('Voice playback could not complete. Please try again.');
    };
    setIsSpeaking(true);
    window.speechSynthesis.speak(utterance);
  };

  useEffect(() => {
    return () => {
      if ('speechSynthesis' in window) window.speechSynthesis.cancel();
    };
  }, []);

  const handleLookupAssignment = async (e: React.FormEvent) => {
    e.preventDefault();
    setHwLookupError('');
    setHwAssignment(null);
    const code = lookupCode.trim().toUpperCase();
    if (!code) {
      setHwLookupError('Enter the 6-character assignment join code.');
      return;
    }
    try {
      const res = await apiFetch(`/api/assignment/student/id/${encodeURIComponent(code)}`);
      setHwAssignment(res);
    } catch (err: any) {
      setHwLookupError(err?.message || 'Assignment not found for this join code.');
    }
  };

  // Diagnostic Tests Handlers (Phase 08)
  const minAllowedDate = new Date(Date.now() + 30 * 86400000).toISOString().split('T')[0];
  const isDateValid = scheduleExamDate >= minAllowedDate;
  const daysUntilExam = scheduleExamDate
    ? Math.max(0, Math.ceil((new Date(scheduleExamDate).getTime() - new Date().setHours(0, 0, 0, 0)) / 86400000))
    : 0;

  const currentTotalWeight = Object.values(scheduleWeights).reduce((a, b) => a + (Number(b) || 0), 0);
  const remainingWeight = 100 - currentTotalWeight;
  const isWeightsValid = remainingWeight === 0;

  const loadDiagnosticTests = async (targetId = activeChildId) => {
    if (!targetId) return;
    setDiagLoading(true);
    setDiagError(null);
    try {
      const res = await apiFetch(`/api/diagnostic-test/student/${encodeURIComponent(targetId)}`);
      if (Array.isArray(res)) {
        setDiagnosticTests(res);
      } else if (res?.tests && Array.isArray(res.tests)) {
        setDiagnosticTests(res.tests);
      } else {
        setDiagnosticTests([]);
      }
    } catch (err: any) {
      console.warn('Error loading student diagnostic tests:', err);
      setDiagError('Failed to load diagnostic tests from backend. Please click Retry.');
    } finally {
      setDiagLoading(false);
    }
  };

  const loadAvailableExams = async () => {
    if (availableExams.length > 0) return;
    setExamsLoading(true);
    try {
      const res = await apiFetch('/api/onboarding/exams/available');
      if (res?.exams && Array.isArray(res.exams)) {
        setAvailableExams(res.exams);
      }
    } catch (err) {
      console.warn('Error loading available exams:', err);
    } finally {
      setExamsLoading(false);
    }
  };

  useEffect(() => {
    if (activeTab === 'diagnostic_tests') {
      loadDiagnosticTests(activeChildId);
      loadAvailableExams();
    }
  }, [activeTab, activeChildId]);

  const normalizeExamType = (raw?: string | null): 'JEE_MAIN' | 'JEE_ADVANCED' | 'NEET' | 'MHT_CET' => {
    const val = String(raw || '').trim().toUpperCase().replace(/[\s-]+/g, '_');
    if (val === 'JEE_ADVANCED' || val === 'NEET' || val === 'MHT_CET' || val === 'JEE_MAIN') {
      return val;
    }
    if (val.includes('ADVANCED')) return 'JEE_ADVANCED';
    if (val.includes('NEET')) return 'NEET';
    if (val.includes('MHT')) return 'MHT_CET';
    return 'JEE_MAIN';
  };

  const handleOpenScheduleModal = () => {
    const normalizedType = normalizeExamType(activeChild?.target_exam);
    setScheduleStudentId(activeChildId);
    setScheduleExamType(normalizedType);
    const d = new Date(Date.now() + 35 * 86400000);
    setScheduleExamDate(d.toISOString().split('T')[0]);
    if (normalizedType === 'NEET') {
      setScheduleWeights({ Physics: 25, Chemistry: 25, Biology: 50 });
    } else {
      setScheduleWeights({ Physics: 35, Chemistry: 30, Mathematics: 35 });
    }
    setScheduleError(null);
    setScheduleSuccessResponse(null);
    setShowScheduleModal(true);
    loadAvailableExams();
  };

  const handleExamTypeSelect = (type: string) => {
    const normalizedType = normalizeExamType(type);
    setScheduleExamType(normalizedType);
    if (normalizedType === 'NEET') {
      setScheduleWeights({
        Physics: scheduleWeights.Physics || 25,
        Chemistry: scheduleWeights.Chemistry || 25,
        Biology: 50,
      });
    } else {
      setScheduleWeights({
        Physics: scheduleWeights.Physics || 35,
        Chemistry: scheduleWeights.Chemistry || 30,
        Mathematics: 35,
      });
    }
  };

  const handleScheduleSubmit = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!scheduleStudentId) {
      setScheduleError('Please select a child profile first.');
      return;
    }
    if (!isDateValid) {
      setScheduleError(`Exam date must be at least 30 days in the future (minimum: ${minAllowedDate}).`);
      return;
    }
    if (!isWeightsValid) {
      setScheduleError(`Subject weightages must sum to exactly 100%. Current total: ${currentTotalWeight}%.`);
      return;
    }

    const normalizedType = normalizeExamType(scheduleExamType);
    const useBio = normalizedType === 'NEET' || (normalizedType === 'MHT_CET' && scheduleWeights.Biology !== undefined);
    const canonicalSubjects = useBio
      ? ['Physics', 'Chemistry', 'Biology']
      : ['Physics', 'Chemistry', 'Mathematics'];
    const sanitizedWeights: Record<string, number> = {};
    for (const subj of canonicalSubjects) {
      sanitizedWeights[subj] = Math.round(Number(scheduleWeights[subj] ?? 0));
    }
    const sanitizedSum = Object.values(sanitizedWeights).reduce((a, b) => a + b, 0);
    if (sanitizedSum !== 100) {
      setScheduleError(`Subject weightages for ${normalizedType.replace('_', ' ')} must sum to 100%. Current total: ${sanitizedSum}%.`);
      return;
    }

    setScheduleSubmitting(true);
    setScheduleError(null);
    try {
      const res = await apiFetch(
        `/api/onboarding/exam/select?parent_id=${encodeURIComponent(parentId)}&child_id=${encodeURIComponent(scheduleStudentId)}`,
        {
          method: 'POST',
          body: JSON.stringify({
            exam_type: normalizedType,
            exam_date: scheduleExamDate + 'T09:00:00Z',
            subject_preferences: sanitizedWeights,
          }),
        }
      );
      setScheduleSuccessResponse(res);
      loadDiagnosticTests(scheduleStudentId);
    } catch (err: any) {
      const msg = err?.message || 'Failed to schedule diagnostic test. Please check inputs and try again.';
      setScheduleError(msg);
    } finally {
      setScheduleSubmitting(false);
    }
  };

  const handleOpenEditPrefs = async (targetChildId = activeChildId) => {
    setShowEditPrefsModal(true);
    setEditPrefsLoading(true);
    setEditPrefsError(null);
    setEditPrefsSuccess(null);
    try {
      const res = await apiFetch(`/api/onboarding/exam/preferences?child_id=${encodeURIComponent(targetChildId)}`);
      if (res?.subject_preferences) {
        setEditPrefsWeights(res.subject_preferences);
      }
      if (res?.exam_date) {
        setEditPrefsDate(res.exam_date.split('T')[0]);
      }
    } catch (err: any) {
      setEditPrefsError('No existing exam preferences found on server for this student.');
    } finally {
      setEditPrefsLoading(false);
    }
  };

  const handleSaveEditPrefs = async (e: React.FormEvent) => {
    e.preventDefault();
    const sum = Object.values(editPrefsWeights).reduce((a, b) => a + (Number(b) || 0), 0);
    if (sum !== 100) {
      setEditPrefsError(`Subject weightages must sum to exactly 100%. Current total: ${sum}%.`);
      return;
    }
    if (editPrefsDate && editPrefsDate < minAllowedDate) {
      setEditPrefsError(`Exam date must be at least 30 days in the future (minimum: ${minAllowedDate}).`);
      return;
    }

    setEditPrefsSubmitting(true);
    setEditPrefsError(null);
    try {
      const payload: any = { ...editPrefsWeights };
      if (editPrefsDate) {
        payload.exam_date = editPrefsDate + 'T09:00:00Z';
      }
      await apiFetch(
        `/api/onboarding/exam/preferences?child_id=${encodeURIComponent(activeChildId)}&parent_id=${encodeURIComponent(parentId)}`,
        {
          method: 'PUT',
          body: JSON.stringify(payload),
        }
      );
      setEditPrefsSuccess('Subject preferences updated successfully on server!');
      loadDiagnosticTests(activeChildId);
      setTimeout(() => setShowEditPrefsModal(false), 1200);
    } catch (err: any) {
      setEditPrefsError(err?.message || 'Failed to update preferences on server.');
    } finally {
      setEditPrefsSubmitting(false);
    }
  };

  if (!isParentSession) {
    return (
      <div className="max-w-lg mx-auto py-16">
        <div className="p-8 rounded-3xl bg-slate-900 border border-slate-800 text-center space-y-4">
          <Users className="w-10 h-10 text-emerald-400 mx-auto" />
          <h2 className="text-xl font-bold text-white">Parent Portal requires a parent login</h2>
          <p className="text-sm text-slate-400">
            You're currently signed in{session?.role === 'student' ? ' as a student' : ''}. Sign in
            with a parent account to view child progress, AI briefings, and billing.
          </p>
          <button
            onClick={() => navigate('/login')}
            className="px-5 py-2.5 rounded-xl bg-emerald-500 hover:bg-emerald-400 text-slate-950 text-sm font-bold cursor-pointer"
          >
            Go to Parent Login →
          </button>
        </div>
      </div>
    );
  }

  return (
    <div className="space-y-6">
      {/* Header & Sub-Nav */}
      <div className="flex flex-wrap items-center justify-between gap-4">
        <div>
          <h1 className="text-2xl font-extrabold text-white flex items-center gap-2">
            <Users className="w-6 h-6 text-emerald-400" />
            Parent Command Portal
          </h1>
          <p className="text-xs text-slate-400 mt-0.5">
            Real-time child mastery monitoring, Hermes daily briefings, goal tracking, and notification settings
          </p>
        </div>

        <div className="flex flex-wrap gap-1.5 glass-panel p-1.5 rounded-2xl">
          <button
            onClick={() => setActiveTab('overview')}
            className={`px-3 py-2 rounded-lg text-xs font-bold cursor-pointer ${
              activeTab === 'overview' ? 'bg-emerald-600 text-white' : 'text-slate-400 hover:text-white'
            }`}
          >
            Progress Overview
          </button>
          <button
            onClick={() => setActiveTab('reports')}
            className={`px-3 py-2 rounded-lg text-xs font-bold cursor-pointer ${
              activeTab === 'reports' ? 'bg-indigo-600 text-white' : 'text-slate-400 hover:text-white'
            }`}
          >
            {FEATURE_NAMES.parentWeeklyReports}
          </button>
          <button
            onClick={() => setActiveTab('diagnostic_tests')}
            className={`px-3 py-2 rounded-lg text-xs font-bold cursor-pointer ${
              activeTab === 'diagnostic_tests' ? 'bg-purple-600 text-white' : 'text-slate-400 hover:text-white'
            }`}
          >
            Diagnostic Tests
          </button>
          <button
            onClick={() => navigate(`/parent/results?childId=${encodeURIComponent(activeChildId)}`)}
            className="px-3 py-2 rounded-lg text-xs font-bold text-slate-400 hover:text-white cursor-pointer flex items-center gap-1.5"
          >
            <Award className="w-3.5 h-3.5 text-purple-400" />
            <span>{FEATURE_NAMES.parentChildResults}</span>
          </button>
          <button
            onClick={() => setActiveTab('goals')}
            className={`px-3 py-2 rounded-lg text-xs font-bold cursor-pointer ${
              activeTab === 'goals' ? 'bg-rose-600 text-white' : 'text-slate-400 hover:text-white'
            }`}
          >
            Academic Goals
          </button>
          <button
            onClick={() => setActiveTab('assignments')}
            className={`px-3 py-2 rounded-lg text-xs font-bold cursor-pointer ${
              activeTab === 'assignments' ? 'bg-amber-600 text-white' : 'text-slate-400 hover:text-white'
            }`}
          >
            Homework & Codes
          </button>
          <button
            onClick={() => setActiveTab('billing')}
            className={`px-3 py-2 rounded-lg text-xs font-bold cursor-pointer ${
              activeTab === 'billing' ? 'bg-purple-600 text-white' : 'text-slate-400 hover:text-white'
            }`}
          >
            Subscription & Plans
          </button>
          <button
            onClick={() => setActiveTab('child_profile')}
            className={`px-3 py-2 rounded-lg text-xs font-bold cursor-pointer ${
              activeTab === 'child_profile' ? 'bg-sky-600 text-white' : 'text-slate-400 hover:text-white'
            }`}
          >
            Profile & Settings
          </button>
        </div>
      </div>

      {/* Children Switcher & Add Child Bar (Section 1, 5, 6, 7) */}
      <div className="flex flex-wrap items-center justify-between gap-3 p-4 rounded-2xl soft-3d-card">
        <div className="flex items-center gap-2 flex-wrap">
          <span className="text-xs font-bold text-slate-400 flex items-center gap-1.5 mr-1">
            <UserCheck className="w-4 h-4 text-sky-400" /> Linked Children:
          </span>
          {childrenList.length > 0 ? (
            childrenList.map((c: any) => {
              const cId = c.child_id || c.student_id;
              const isSelected = cId === activeChildId;
              return (
                <button
                  key={cId}
                  onClick={() => setActiveChildId(cId)}
                  className={`px-3 py-1.5 rounded-xl text-xs font-bold flex items-center gap-2 transition-all cursor-pointer ${
                    isSelected
                      ? 'bg-sky-500 text-slate-950 shadow-md shadow-sky-500/25 ring-2 ring-sky-400/40'
                      : 'bg-slate-950 border border-slate-800 text-slate-300 hover:border-slate-700 hover:text-white'
                  }`}
                >
                  <span>{c.name || 'Student'}</span>
                  <span
                    className={`text-[10px] px-1.5 py-0.5 rounded-md ${
                      isSelected
                        ? 'bg-slate-950/25 text-slate-950 font-extrabold'
                        : 'bg-slate-800/80 text-slate-400'
                    }`}
                  >
                    Class {c.grade || 11} • {c.target_exam || 'JEE'}
                  </span>
                </button>
              );
            })
          ) : (
            <span className="text-xs text-amber-300">No children linked yet. Click 'Add Child' to link.</span>
          )}
        </div>

        <div className="flex items-center gap-2">
          {activeChild && childrenList.length > 0 && (
            <button
              onClick={() => {
                setChildToUnlink(activeChild);
                setUnlinkError(null);
                setUnlinkSuccess(null);
                setShowUnlinkDialog(true);
              }}
              className="px-3 py-1.5 rounded-xl bg-rose-500/10 border border-rose-500/30 hover:bg-rose-500/20 text-rose-300 text-xs font-semibold flex items-center gap-1.5 cursor-pointer transition-all"
              title="Unlink this student from your parent account"
            >
              <UserMinus className="w-3.5 h-3.5" />
              Unlink Student
            </button>
          )}

          <button
            onClick={() => {
              setShowAddChildModal(true);
              setCreateError(null);
              setCreateSuccess(null);
              setLinkError(null);
              setLinkSuccess(null);
            }}
            className="px-3.5 py-1.5 rounded-xl bg-gradient-to-r from-sky-500 to-indigo-500 hover:from-sky-400 hover:to-indigo-400 text-slate-950 font-bold text-xs flex items-center gap-1.5 shadow-md shadow-sky-500/20 cursor-pointer transition-all"
          >
            <UserPlus className="w-3.5 h-3.5" />
            + Add Child
          </button>
        </div>
      </div>

      {/* Add Child Modal (Option A & Option B) */}
      {showAddChildModal && (
        <div className="fixed inset-0 z-50 flex items-center justify-center p-4 bg-[var(--color-scrim)] backdrop-blur-md animate-fadeIn">
          <div className="relative w-full max-w-lg p-6 rounded-3xl soft-3d-card shadow-2xl space-y-5 animate-scaleUp">
            <div className="flex items-center justify-between pb-3 border-b border-slate-800">
              <div className="flex items-center gap-2.5">
                <div className="p-2 rounded-xl bg-sky-500/20 text-sky-400 font-bold">
                  <UserPlus className="w-5 h-5" />
                </div>
                <div>
                  <h3 className="text-lg font-extrabold text-white">Add Child to Parent Portal</h3>
                  <p className="text-xs text-slate-400">Manage multiple students under your parent account</p>
                </div>
              </div>
              <button
                onClick={() => setShowAddChildModal(false)}
                className="p-1.5 rounded-lg text-slate-400 hover:text-white hover:bg-slate-800 cursor-pointer"
              >
                <X className="w-5 h-5" />
              </button>
            </div>

            {/* Modal Tabs: Option A vs Option B */}
            <div className="grid grid-cols-2 gap-2 bg-slate-950 p-1.5 rounded-2xl border border-slate-800 text-xs font-bold">
              <button
                type="button"
                onClick={() => setAddChildTab('create')}
                className={`py-2 rounded-xl transition-all cursor-pointer ${
                  addChildTab === 'create'
                    ? 'bg-sky-500 text-slate-950 shadow-md'
                    : 'text-slate-400 hover:text-white'
                }`}
              >
                Option A: Create New Student
              </button>
              <button
                type="button"
                onClick={() => setAddChildTab('link')}
                className={`py-2 rounded-xl transition-all cursor-pointer ${
                  addChildTab === 'link'
                    ? 'bg-sky-500 text-slate-950 shadow-md'
                    : 'text-slate-400 hover:text-white'
                }`}
              >
                Option B: Link Existing Student
              </button>
            </div>

            {/* TAB A: Create New Student Form */}
            {addChildTab === 'create' && (
              <form onSubmit={handleCreateStudent} className="space-y-3.5">
                {createError && (
                  <div className="p-3 rounded-xl bg-rose-950/40 border border-rose-500/40 text-xs text-rose-300">
                    {createError}
                  </div>
                )}
                {createSuccess && (
                  <div className="p-3 rounded-xl bg-emerald-950/40 border border-emerald-500/40 text-xs text-emerald-300">
                    {createSuccess}
                  </div>
                )}

                <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
                  <div>
                    <label className="block text-xs font-semibold text-slate-300 mb-1">
                      Full Name *
                    </label>
                    <input
                      type="text"
                      required
                      value={newStudentName}
                      onChange={(e) => setNewStudentName(e.target.value)}
                      placeholder="e.g. Ananya Sharma"
                      className="w-full px-3.5 py-2.5 rounded-xl bg-slate-950 border border-slate-800 text-xs text-white"
                    />
                  </div>

                  <div>
                    <label className="block text-xs font-semibold text-slate-300 mb-1">
                      Student Email *
                    </label>
                    <input
                      type="email"
                      required
                      value={newStudentEmail}
                      onChange={(e) => setNewStudentEmail(e.target.value)}
                      placeholder="e.g. ananya@student.local"
                      className="w-full px-3.5 py-2.5 rounded-xl bg-slate-950 border border-slate-800 text-xs text-white"
                    />
                  </div>
                </div>

                <div className="grid grid-cols-3 gap-2.5">
                  <div>
                    <label className="block text-xs font-semibold text-slate-300 mb-1">
                      Class/Grade *
                    </label>
                    <select
                      value={newStudentGrade}
                      onChange={(e) => setNewStudentGrade(Number(e.target.value))}
                      className="w-full px-2.5 py-2.5 rounded-xl bg-slate-950 border border-slate-800 text-xs text-white"
                    >
                      <option value={9}>Class 9</option>
                      <option value={10}>Class 10</option>
                      <option value={11}>Class 11</option>
                      <option value={12}>Class 12</option>
                    </select>
                  </div>

                  <div>
                    <label className="block text-xs font-semibold text-slate-300 mb-1">
                      Exam Target *
                    </label>
                    <select
                      value={newStudentExam}
                      onChange={(e) => setNewStudentExam(e.target.value)}
                      className="w-full px-2.5 py-2.5 rounded-xl bg-slate-950 border border-slate-800 text-xs text-white"
                    >
                      <option value="JEE">JEE Main &amp; Adv</option>
                      <option value="NEET">NEET UG</option>
                      <option value="CET">MHT-CET / State</option>
                      <option value="Foundation">Foundation (9-10)</option>
                    </select>
                  </div>

                  <div>
                    <label className="block text-xs font-semibold text-slate-300 mb-1">
                      Age (14–19)
                    </label>
                    <input
                      type="number"
                      min={14}
                      max={19}
                      value={newStudentAge}
                      onChange={(e) => setNewStudentAge(Number(e.target.value))}
                      className="w-full px-2.5 py-2.5 rounded-xl bg-slate-950 border border-slate-800 text-xs text-white"
                    />
                  </div>
                </div>

                <div>
                  <div className="flex justify-between items-center mb-1">
                    <label className="block text-xs font-semibold text-slate-300">
                      Student Password * (Min. 8 chars, letter + number)
                    </label>
                    <button
                      type="button"
                      onClick={() => setShowNewPassword((p) => !p)}
                      className="text-slate-400 hover:text-white text-xs flex items-center gap-1 cursor-pointer"
                    >
                      {showNewPassword ? <EyeOff className="w-3.5 h-3.5" /> : <Eye className="w-3.5 h-3.5" />}
                      {showNewPassword ? 'Hide' : 'Show'}
                    </button>
                  </div>
                  <input
                    type={showNewPassword ? 'text' : 'password'}
                    required
                    value={newStudentPassword}
                    onChange={(e) => setNewStudentPassword(e.target.value)}
                    placeholder="Enter student password"
                    className="w-full px-3.5 py-2.5 rounded-xl bg-slate-950 border border-slate-800 text-xs text-white"
                  />
                  <p className="text-[11px] text-slate-400 mt-1">
                    Passwords are securely hashed using bcrypt. Student will use this email and password to log in.
                  </p>
                </div>

                <div className="pt-2 flex justify-end gap-2">
                  <button
                    type="button"
                    onClick={() => setShowAddChildModal(false)}
                    className="px-4 py-2.5 rounded-xl bg-slate-800 text-slate-300 hover:text-white text-xs font-bold cursor-pointer"
                  >
                    Cancel
                  </button>
                  <button
                    type="submit"
                    disabled={createSubmitting}
                    className="px-5 py-2.5 rounded-xl bg-sky-500 hover:bg-sky-400 text-slate-950 text-xs font-bold cursor-pointer transition-all shadow-md"
                  >
                    {createSubmitting ? 'Creating Student...' : 'Create Student & Link →'}
                  </button>
                </div>
              </form>
            )}

            {/* TAB B: Link Existing Student via Email OTP */}
            {addChildTab === 'link' && (
              <div className="space-y-4">
                {linkError && (
                  <div className="p-3 rounded-xl bg-rose-950/40 border border-rose-500/40 text-xs text-rose-300">
                    {linkError}
                  </div>
                )}
                {linkSuccess && (
                  <div className="p-3 rounded-xl bg-emerald-950/40 border border-emerald-500/40 text-xs text-emerald-300">
                    {linkSuccess}
                  </div>
                )}

                {linkStep === 'request' ? (
                  <form onSubmit={handleRequestLinkOtp} className="space-y-4">
                    <div>
                      <label className="block text-xs font-semibold text-slate-300 mb-1">
                        Student Registered Email *
                      </label>
                      <input
                        type="email"
                        required
                        value={linkEmail}
                        onChange={(e) => setLinkEmail(e.target.value)}
                        placeholder="e.g. student@eklavya.ai"
                        className="w-full px-3.5 py-2.5 rounded-xl bg-slate-950 border border-slate-800 text-xs text-white"
                      />
                      <p className="text-[11px] text-slate-400 mt-1.5 leading-relaxed">
                        The backend will verify if this student account exists and is not already linked to another parent.
                        A 6-digit OTP will be sent to the student's email.
                      </p>
                    </div>

                    <div className="pt-2 flex justify-end gap-2">
                      <button
                        type="button"
                        onClick={() => setShowAddChildModal(false)}
                        className="px-4 py-2.5 rounded-xl bg-slate-800 text-slate-300 hover:text-white text-xs font-bold cursor-pointer"
                      >
                        Cancel
                      </button>
                      <button
                        type="submit"
                        disabled={linkSubmitting}
                        className="px-5 py-2.5 rounded-xl bg-sky-500 hover:bg-sky-400 text-slate-950 text-xs font-bold cursor-pointer transition-all shadow-md flex items-center gap-1.5"
                      >
                        <Mail className="w-3.5 h-3.5" />
                        {linkSubmitting ? 'Sending OTP...' : 'Send OTP →'}
                      </button>
                    </div>
                  </form>
                ) : (
                  <form onSubmit={handleVerifyLinkOtp} className="space-y-4">
                    <div className="p-3 rounded-xl bg-sky-950/30 border border-sky-500/30 text-xs text-sky-200">
                      OTP sent to: <strong>{linkEmail}</strong>
                    </div>

                    <div>
                      <label className="block text-xs font-semibold text-slate-300 mb-1">
                        Enter 6-Digit Verification OTP *
                      </label>
                      <input
                        type="text"
                        maxLength={6}
                        required
                        value={linkOtp}
                        onChange={(e) => setLinkOtp(e.target.value.replace(/\D/g, ''))}
                        placeholder="e.g. 123456"
                        className="w-full px-3.5 py-2.5 rounded-xl bg-slate-950 border border-slate-800 text-center font-mono tracking-widest text-lg text-white"
                      />
                      <div className="flex justify-between items-center mt-2">
                        <span className="text-[11px] text-slate-400">Valid for 10 minutes</span>
                        <button
                          type="button"
                          disabled={linkCooldown > 0 || linkSubmitting}
                          onClick={handleRequestLinkOtp}
                          className="text-[11px] text-sky-400 hover:text-sky-300 disabled:opacity-50 cursor-pointer"
                        >
                          {linkCooldown > 0 ? `Resend OTP in ${linkCooldown}s` : 'Resend OTP'}
                        </button>
                      </div>
                    </div>

                    <div className="pt-2 flex justify-end gap-2">
                      <button
                        type="button"
                        onClick={() => setLinkStep('request')}
                        className="px-4 py-2.5 rounded-xl bg-slate-800 text-slate-300 hover:text-white text-xs font-bold cursor-pointer"
                      >
                        ← Back
                      </button>
                      <button
                        type="submit"
                        disabled={linkSubmitting || linkOtp.length !== 6}
                        className="px-5 py-2.5 rounded-xl bg-emerald-500 hover:bg-emerald-400 text-slate-950 text-xs font-bold cursor-pointer transition-all shadow-md"
                      >
                        {linkSubmitting ? 'Verifying...' : 'Verify OTP & Link Student'}
                      </button>
                    </div>
                  </form>
                )}
              </div>
            )}
          </div>
        </div>
      )}

      {/* Unlink Child Confirmation Dialog (Section 7) */}
      {showUnlinkDialog && childToUnlink && (
        <div className="fixed inset-0 z-50 flex items-center justify-center p-4 bg-[var(--color-scrim)] backdrop-blur-md">
          <div className="relative w-full max-w-md p-6 rounded-3xl bg-slate-900 border border-slate-800 shadow-2xl space-y-4">
            <div className="flex items-center gap-3">
              <div className="p-3 rounded-2xl bg-rose-500/20 text-rose-400">
                <AlertTriangle className="w-6 h-6" />
              </div>
              <div>
                <h3 className="text-base font-extrabold text-white">Unlink Student Account</h3>
                <p className="text-xs text-slate-400">{childToUnlink.name} ({childToUnlink.child_id || childToUnlink.student_id})</p>
              </div>
            </div>

            <p className="text-xs text-slate-300 leading-relaxed p-3.5 rounded-2xl bg-slate-950 border border-slate-800">
              Are you sure you want to unlink this student from your account? The student's account and academic data will not be deleted.
            </p>

            <ul className="text-[11px] text-slate-400 space-y-1 list-disc pl-5">
              <li>Student account and email remain active.</li>
              <li>Student can still log into the Student Portal.</li>
              <li>Test history, scores, and syllabus progress are preserved.</li>
            </ul>

            {unlinkError && (
              <div className="p-2.5 rounded-xl bg-rose-950/40 border border-rose-500/40 text-xs text-rose-300">
                {unlinkError}
              </div>
            )}
            {unlinkSuccess && (
              <div className="p-2.5 rounded-xl bg-emerald-950/40 border border-emerald-500/40 text-xs text-emerald-300">
                {unlinkSuccess}
              </div>
            )}

            <div className="pt-2 flex justify-end gap-2">
              <button
                type="button"
                onClick={() => {
                  setShowUnlinkDialog(false);
                  setChildToUnlink(null);
                }}
                className="px-4 py-2.5 rounded-xl bg-slate-800 text-slate-300 hover:text-white text-xs font-bold cursor-pointer"
              >
                Cancel
              </button>
              <button
                type="button"
                disabled={unlinkSubmitting}
                onClick={handleConfirmUnlink}
                className="px-5 py-2.5 rounded-xl bg-rose-600 hover:bg-rose-500 text-white text-xs font-bold cursor-pointer transition-all shadow-md"
              >
                {unlinkSubmitting ? 'Unlinking...' : 'Confirm Unlink'}
              </button>
            </div>
          </div>
        </div>
      )}

      {/* TAB 1: Child Progress Overview */}
      {activeTab === 'overview' && (
        <div className="space-y-6">
          <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 gap-4">
            <div className="rounded-3xl soft-3d-card p-5 hover:-translate-y-0.5 transition-all">
              <div className="flex items-center gap-2.5 text-xs text-slate-400 font-semibold">
                <Soft3DIcon size="sm" tone="mint"><Users /></Soft3DIcon> Linked Student
              </div>
              <div className="text-xl font-black text-white mt-2.5">
                {childDashboard?.child_name || activeChild?.name || '—'}
              </div>
              <div className="text-xs text-emerald-400 mt-0.5">
                Target: {activeChild?.target_exam || childDashboard?.target_exam || '—'}
              </div>
            </div>

            <div className="rounded-3xl soft-3d-card p-5 hover:-translate-y-0.5 transition-all">
              <div className="flex items-center gap-2.5 text-xs text-slate-400 font-semibold">
                <Soft3DIcon size="sm" tone="amber"><Flame /></Soft3DIcon> Consistency Streak
              </div>
              <div className="text-xl font-black text-white mt-2.5">
                {childDashboard?.current_streak ?? parentOverview?.streak_days ?? 0} Days Active
              </div>
              <div className="text-xs text-slate-400 mt-0.5">
                Today: {childDashboard?.hours_studied_today ?? 0} hrs | Week: {childDashboard?.hours_studied_week ?? 0} hrs
              </div>
            </div>

            <div className="rounded-3xl soft-3d-card p-5 hover:-translate-y-0.5 transition-all">
              <div className="flex items-center gap-2.5 text-xs text-slate-400 font-semibold">
                <Soft3DIcon size="sm" tone="lavender"><CheckCircle2 /></Soft3DIcon> Syllabus Mastered
              </div>
              <div className="text-xl font-black text-white mt-2.5">
                {parentOverview?.counts?.MASTERED ?? 0} /{' '}
                {Object.values(parentOverview?.counts || {}).reduce((a: number, b: any) => a + (Number(b) || 0), 0) || 126} Nodes
              </div>
              <div className="text-xs text-slate-400 mt-0.5">
                Overall Progress:{' '}
                {Number(childDashboard?.overall_progress ?? parentOverview?.completion_pct ?? 0).toFixed(1)}%
              </div>
            </div>

            <div className="rounded-3xl soft-3d-card p-5 hover:-translate-y-0.5 transition-all">
              <div className="flex items-center gap-2.5 text-xs text-slate-400 font-semibold">
                <Soft3DIcon size="sm" tone="rose"><Activity /></Soft3DIcon> Exam Countdown &amp; Status
              </div>
              <div className="text-xl font-black text-white mt-1">
                {childDashboard?.days_until_exam ?? '—'} Days Left
              </div>
              <div className="mt-1">
                <span
                  className={`inline-flex items-center px-2 py-0.5 rounded-full text-[10px] font-extrabold uppercase ${
                    childDashboard?.schedule_status === 'on_track'
                      ? 'bg-emerald-500/20 text-emerald-300'
                      : childDashboard?.schedule_status === 'ahead'
                      ? 'bg-sky-500/20 text-sky-300'
                      : 'bg-amber-500/20 text-amber-300'
                  }`}
                >
                  Status: {childDashboard?.schedule_status || 'on_track'}
                </span>
              </div>
            </div>
          </div>

          {/* Phase 05 Real Backend Dashboard Cards */}
          <div className="grid grid-cols-1 md:grid-cols-3 gap-4">
            {/* Weak Areas Card (Gap #6) */}
            <div className="p-5 rounded-2xl bg-slate-900 border border-slate-800 space-y-3">
              <div className="flex items-center justify-between text-xs font-bold text-white">
                <span className="flex items-center gap-1.5 text-amber-400">
                  <AlertTriangle className="w-4 h-4" /> Weak Areas
                </span>
                <span className="text-[10px] text-slate-400 font-mono">Accuracy</span>
              </div>
              {childDashboard?.weak_areas && childDashboard.weak_areas.length > 0 ? (
                <div className="space-y-2">
                  {childDashboard.weak_areas.map((w: any, idx: number) => (
                    <div key={idx} className="p-2.5 rounded-xl bg-slate-950 border border-slate-800 text-xs flex justify-between">
                      <span className="text-white font-medium">{w.subject} - {w.topic}</span>
                      <span className="text-rose-400 font-bold">{w.accuracy}</span>
                    </div>
                  ))}
                </div>
              ) : (
                <div className="p-3.5 rounded-xl bg-slate-950 border border-slate-800 text-xs text-slate-400 leading-relaxed">
                  No weak areas reported yet. They will appear here once your child completes a diagnostic test.
                </div>
              )}
            </div>

            {/* Upcoming Tasks Card */}
            <div className="p-5 rounded-2xl bg-slate-900 border border-slate-800 space-y-3">
              <div className="flex items-center justify-between text-xs font-bold text-white">
                <span className="flex items-center gap-1.5 text-sky-400">
                  <Calendar className="w-4 h-4" /> Upcoming Tasks
                </span>
                <span className="text-[10px] text-slate-400">Daily Schedule</span>
              </div>
              {childDashboard?.upcoming_tasks && childDashboard.upcoming_tasks.length > 0 ? (
                <div className="space-y-2">
                  {childDashboard.upcoming_tasks.map((t: any, idx: number) => (
                    <div key={idx} className="p-2.5 rounded-xl bg-slate-950 border border-slate-800 text-xs flex justify-between">
                      <span className="text-white font-medium">{t.topic}</span>
                      <span className="text-sky-300 font-mono">{t.duration}</span>
                    </div>
                  ))}
                </div>
              ) : (
                <div className="p-3.5 rounded-xl bg-slate-950 border border-slate-800 text-xs text-slate-400 leading-relaxed">
                  No upcoming tasks scheduled for today. Child study plan updates at midnight IST.
                </div>
              )}
            </div>

            {/* Recent Test Score Card */}
            <div className="p-5 rounded-2xl bg-slate-900 border border-slate-800 space-y-3">
              <div className="flex items-center justify-between text-xs font-bold text-white">
                <span className="flex items-center gap-1.5 text-emerald-400">
                  <Award className="w-4 h-4" /> Recent Test Score
                </span>
                <span className="text-[10px] text-slate-400">CBT &amp; Mocks</span>
              </div>
              <div className="p-3.5 rounded-xl bg-slate-950 border border-slate-800 text-center space-y-1">
                {childDashboard?.recent_test_score != null ? (
                  <div className="text-2xl font-black text-emerald-400">
                    {childDashboard.recent_test_score}%
                  </div>
                ) : (
                  <div className="text-xs text-slate-400 py-1">
                    No tests taken yet. Scores will appear here after the first diagnostic test.
                  </div>
                )}
                <div className="text-[11px] text-slate-400">Last Active: {childDashboard?.last_active ? new Date(childDashboard.last_active).toLocaleDateString() : 'Today'}</div>
              </div>
            </div>
          </div>

          {/* FR-J10-1: Attention Flags — high-priority action cards from /api/hermes/parent/overview */}
          {(parentOverview?.attention_flags || []).length > 0 && (
            <div className="space-y-3">
              {(parentOverview.attention_flags || []).map((flag: string) => {
                const conf =
                  ATTENTION_FLAG_CONTENT[flag] || ATTENTION_FLAG_CONTENT.__default__;
                const lockedName =
                  flag === 'concept_wall_active'
                    ? (parentOverview?.locked_topics || [])[0]
                    : undefined;
                return (
                  <div
                    key={flag}
                    className={`rounded-2xl border p-4 flex flex-col sm:flex-row sm:items-center justify-between gap-4 ${conf.cardClass}`}
                  >
                    <div className="flex items-start gap-3">
                      <div className={`p-2 rounded-xl mt-0.5 ${conf.iconClass}`}>
                        <conf.icon className="w-5 h-5" />
                      </div>
                      <div>
                        <h3 className="text-sm font-bold">
                          {conf.title}
                          {lockedName ? `: ${lockedName}` : ''}
                        </h3>
                        <p className="text-xs mt-0.5 opacity-90">{conf.message}</p>
                      </div>
                    </div>
                    <button
                      type="button"
                      onClick={() => (window.location.href = conf.actionHref)}
                      className={`px-4 py-2 rounded-xl text-xs font-semibold whitespace-nowrap transition-colors ${conf.buttonClass}`}
                    >
                      {conf.actionLabel}
                    </button>
                  </div>
                );
              })}
            </div>
          )}

          <div className="rounded-2xl bg-slate-900 border border-slate-800 p-6 space-y-4">
            <h2 className="text-base font-bold text-white">Weekly Subject-Wise Mastery Breakdown</h2>
            {(parentWeekly?.subject_breakdown || []).length > 0 ? (
            <div className="grid grid-cols-1 md:grid-cols-3 gap-4">
              {parentWeekly.subject_breakdown.map((s: any, i: number) => (
                <div key={i} className="p-4 rounded-xl bg-slate-950 border border-slate-800 space-y-2">
                  <div className="flex items-center justify-between text-xs">
                    <span className="font-bold text-white">{s.subject}</span>
                    <span className="text-emerald-400 font-bold">{s.accuracy ?? s.mastery_pct ?? 0}% Accuracy</span>
                  </div>
                  <div className="w-full h-2 rounded-full bg-slate-800 overflow-hidden">
                    <div
                      className="h-full bg-gradient-to-r from-indigo-500 to-emerald-400"
                      style={{ width: `${Math.min(100, s.accuracy ?? s.mastery_pct ?? 0)}%` }}
                    />
                  </div>
                  <div className="text-[11px] text-slate-400">{s.hours != null ? `${s.hours} hrs studied • ` : ''}{s.status || s.notes || ''}</div>
                </div>
              ))}
            </div>
            ) : (
              <div className="p-6 text-center text-xs text-slate-500">
                No subject-level breakdown reported this week — it appears once Aarav attempts topic quizzes and practice sets.
              </div>
            )}
          </div>
        </div>
      )}

      {/* TAB 2: Hermes Daily AI Briefings & Voice Readout */}
      {activeTab === 'reports' && (
        <div className="rounded-2xl bg-slate-900 border border-slate-800 p-6 space-y-5">
          {planLoadError && (
            <div role="alert" className="p-3 rounded-xl bg-rose-500/10 border border-rose-500/30 flex flex-wrap items-center justify-between gap-3 text-xs text-rose-300">
              <span>Could not verify your subscription status ({planLoadError}). Premium features remain locked until verified.</span>
              <button
                onClick={() => loadChildren()}
                className="px-3 py-1.5 rounded-lg bg-slate-800 hover:bg-slate-700 text-white font-bold cursor-pointer"
              >
                Retry
              </button>
            </div>
          )}
          {!isPremium && !planLoadError && (
            <div className="p-4 rounded-xl bg-amber-500/10 border border-amber-500/30 flex flex-wrap items-center justify-between gap-3">
              <div className="text-xs text-amber-200 leading-relaxed">
                <span className="font-bold text-amber-300">Premium feature:</span> Hermes Daily
                Briefings, Voice Readout, and AI Weekly Insights require the Premium plan — your account is on the
                Free plan. Basic weekly metrics below remain available.
              </div>
              <button
                onClick={() => setActiveTab('billing')}
                className="px-4 py-2 rounded-xl bg-amber-500 hover:bg-amber-400 text-slate-950 text-xs font-bold cursor-pointer"
              >
                View Plans →
              </button>
            </div>
          )}
          <div className="flex flex-wrap items-center justify-between gap-3 border-b border-slate-800 pb-4">
            <div>
              <h2 className="text-lg font-bold text-white flex items-center gap-2">
                <Cpu className="w-5 h-5 text-indigo-400" />
                {FEATURE_NAMES.parentWeeklyReports}
              </h2>
              <p className="text-xs text-slate-400">
                Plain-language synthesis of your child’s Socratic sessions, Concept Walls, and mock scores
              </p>
            </div>

            <div className="flex gap-2">
              <button
                onClick={handleGenerateDailySummary}
                disabled={generatingSummary || !isPremium}
                className="px-4 py-2 rounded-xl bg-indigo-600 hover:bg-indigo-500 disabled:opacity-50 text-white text-xs font-bold cursor-pointer"
              >
                {generatingSummary ? 'Synthesizing Briefing...' : 'Generate Fresh Briefing Now'}
              </button>
              <button
                onClick={() =>
                  isSpeaking
                    ? handleStopSpeaking()
                    : handleSpeakSummary(summaryData?.text || summaryData?.summary_text || '')
                }
                disabled={!isPremium || (!isSpeaking && !(summaryData?.text || summaryData?.summary_text))}
                className="px-4 py-2 rounded-xl bg-emerald-600/20 border border-emerald-500/40 text-emerald-300 disabled:opacity-50 text-xs font-bold flex items-center gap-1.5 cursor-pointer"
              >
                {isSpeaking ? (
                  <>
                    <Square className="w-4 h-4" /> Stop Voice
                  </>
                ) : (
                  <>
                    <Volume2 className="w-4 h-4" /> Listen (Voice Briefing)
                  </>
                )}
              </button>
            </div>
          </div>

          <div className="p-5 rounded-xl bg-slate-950 border border-slate-800 space-y-3">
            <div className="text-xs font-bold text-indigo-400 uppercase tracking-wider">
              Today's Executive Summary for Parent
            </div>
            {summaryError && (
              <div role="alert" className="p-3 rounded-lg bg-rose-500/10 border border-rose-500/30 text-xs text-rose-300">
                {summaryError}
              </div>
            )}
            {voiceError && (
              <div role="alert" className="p-3 rounded-lg bg-amber-500/10 border border-amber-500/30 text-xs text-amber-300">
                {voiceError}
              </div>
            )}
            <p className="text-sm text-slate-200 leading-relaxed">
              {isPremium
                ? summaryData?.text ||
                  summaryData?.summary_text ||
                  'No briefing generated yet today — click "Generate Fresh Briefing Now" to synthesize one.'
                : "Daily AI briefings are available on the Premium plan. Upgrade from the Billing tab to unlock plain-language summaries of your child's progress."}
            </p>
            {isPremium && summaryData?.recommended_parent_action && (
              <div className="pt-2 border-t border-slate-800 text-xs text-emerald-400 font-semibold">
                Recommended Parent Action: {summaryData.recommended_parent_action}
              </div>
            )}
          </div>

          {/* Phase 05 Weekly Report Metrics */}
          <div className="space-y-4 pt-4 border-t border-slate-800">
            <div className="flex items-center justify-between">
              <h3 className="text-sm font-bold text-white flex items-center gap-2">
                <Calendar className="w-4 h-4 text-sky-400" />
                Weekly Progress Report ({parentWeekly?.week_start || 'Current Week'} – {parentWeekly?.week_end || 'End'})
              </h3>
              <span className="text-xs text-slate-400">Weekly learning summary</span>
            </div>

            <div className="grid grid-cols-2 sm:grid-cols-4 gap-3">
              <div className="p-3.5 rounded-xl bg-slate-950 border border-slate-800 text-center">
                <div className="text-xs text-slate-400">Total Hours</div>
                <div className="text-lg font-black text-white mt-0.5">{parentWeekly?.total_hours_studied ?? 0}h</div>
                <div className="text-[10px] text-slate-400">Prev: {parentWeekly?.previous_week_hours ?? 0}h</div>
              </div>

              <div className="p-3.5 rounded-xl bg-slate-950 border border-slate-800 text-center">
                <div className="text-xs text-slate-400">Topics Done</div>
                <div className="text-lg font-black text-emerald-400 mt-0.5">{parentWeekly?.topics_completed ?? 0}</div>
                <div className="text-[10px] text-slate-400">Micro-Topics</div>
              </div>

              <div className="p-3.5 rounded-xl bg-slate-950 border border-slate-800 text-center">
                <div className="text-xs text-slate-400">Tests Taken</div>
                <div className="text-lg font-black text-indigo-400 mt-0.5">{parentWeekly?.tests_taken ?? 0}</div>
                <div className="text-[10px] text-slate-400">Avg: {parentWeekly?.average_test_score != null ? `${parentWeekly.average_test_score}%` : 'N/A'}</div>
              </div>

              <div className="p-3.5 rounded-xl bg-slate-950 border border-slate-800 text-center">
                <div className="text-xs text-slate-400">Attendance</div>
                <div className="text-lg font-black text-purple-400 mt-0.5">{parentWeekly?.attendance_rate ?? 0}%</div>
                <div className="text-[10px] text-slate-400">Daily Regularity</div>
              </div>
            </div>

            {/* Achievements & Areas of Concern */}
            <div className="grid grid-cols-1 sm:grid-cols-2 gap-3 pt-2">
              <div className="p-3.5 rounded-xl bg-slate-950 border border-slate-800 space-y-2">
                <div className="text-xs font-bold text-emerald-400 flex items-center gap-1.5">
                  <Award className="w-3.5 h-3.5" /> Weekly Achievements
                </div>
                {parentWeekly?.achievements && parentWeekly.achievements.length > 0 ? (
                  <ul className="text-xs text-slate-300 space-y-1">
                    {parentWeekly.achievements.map((a: string, i: number) => (
                      <li key={i} className="flex items-center gap-1.5">
                        <Check className="w-3 h-3 text-emerald-400" /> {a}
                      </li>
                    ))}
                  </ul>
                ) : (
                  <div className="text-xs text-slate-400">No achievements recorded this week yet.</div>
                )}
              </div>

              <div className="p-3.5 rounded-xl bg-slate-950 border border-slate-800 space-y-2">
                <div className="text-xs font-bold text-amber-400 flex items-center gap-1.5">
                  <AlertTriangle className="w-3.5 h-3.5" /> Areas of Concern (Backend Service Alerts)
                </div>
                {parentWeekly?.areas_of_concern && parentWeekly.areas_of_concern.length > 0 ? (
                  <ul className="text-xs text-slate-300 space-y-1">
                    {parentWeekly.areas_of_concern.map((c: string, i: number) => (
                      <li key={i} className="flex items-center gap-1.5 text-amber-200">
                        <span className="w-1.5 h-1.5 rounded-full bg-amber-400 shrink-0" /> {c}
                      </li>
                    ))}
                  </ul>
                ) : (
                  <div className="text-xs text-slate-400">No concern flags active. Student is progressing smoothly!</div>
                )}
              </div>
            </div>
          </div>

          {/* Premium Hermes 7-day AI weekly insights (Option B: basic metrics above stay Free) */}
          <div className="space-y-4 pt-4 border-t border-slate-800">
            <div className="flex items-center justify-between">
              <h3 className="text-sm font-bold text-white flex items-center gap-2">
                <Cpu className="w-4 h-4 text-indigo-400" />
                AI Weekly Insights (Hermes 7-Day Activity)
              </h3>
              <span className="text-[10px] font-bold px-2 py-0.5 rounded-full bg-indigo-500/15 text-indigo-300 border border-indigo-500/30">
                PREMIUM
              </span>
            </div>
            {!isPremium ? (
              <div className="p-4 rounded-xl bg-slate-950 border border-slate-800 text-xs text-slate-400">
                Upgrade to Premium to unlock your child's 7-day Hermes mentor turns, quiz attempts, syllabus mastery %, streak, XP, and day-by-day activity breakdown.
              </div>
            ) : weeklyReport ? (
              <>
                <div className="grid grid-cols-2 sm:grid-cols-5 gap-3">
                  <div className="p-3 rounded-xl bg-slate-950 border border-slate-800 text-center">
                    <div className="text-[11px] text-slate-400">Active Days</div>
                    <div className="text-base font-black text-white mt-0.5">{weeklyReport.active_days ?? 0}/7</div>
                  </div>
                  <div className="p-3 rounded-xl bg-slate-950 border border-slate-800 text-center">
                    <div className="text-[11px] text-slate-400">Mentor Turns</div>
                    <div className="text-base font-black text-sky-400 mt-0.5">{weeklyReport.chat_turns ?? 0}</div>
                  </div>
                  <div className="p-3 rounded-xl bg-slate-950 border border-slate-800 text-center">
                    <div className="text-[11px] text-slate-400">Quiz Attempts</div>
                    <div className="text-base font-black text-indigo-400 mt-0.5">{weeklyReport.quiz_attempts ?? 0}</div>
                  </div>
                  <div className="p-3 rounded-xl bg-slate-950 border border-slate-800 text-center">
                    <div className="text-[11px] text-slate-400">Syllabus Mastery</div>
                    <div className="text-base font-black text-emerald-400 mt-0.5">{weeklyReport.completion_pct ?? 0}%</div>
                  </div>
                  <div className="p-3 rounded-xl bg-slate-950 border border-slate-800 text-center">
                    <div className="text-[11px] text-slate-400">Streak / XP</div>
                    <div className="text-base font-black text-amber-400 mt-0.5">
                      {weeklyReport.streak_days ?? 0}d · {weeklyReport.xp ?? 0}
                    </div>
                  </div>
                </div>
                {Array.isArray(weeklyReport.days) && weeklyReport.days.length > 0 && (
                  <div className="grid grid-cols-4 sm:grid-cols-7 gap-1.5">
                    {[...weeklyReport.days].reverse().map((d: any) => (
                      <div key={d.date} className="p-2 rounded-lg bg-slate-950 border border-slate-800 text-center">
                        <div className="text-[10px] text-slate-400">{String(d.date).slice(5)}</div>
                        <div className={`text-[11px] font-bold mt-1 ${d.chat_turns || d.quiz_attempts ? 'text-emerald-400' : 'text-slate-500'}`}>
                          {d.chat_turns || d.quiz_attempts ? `${d.chat_turns}C · ${d.quiz_attempts}Q` : 'Rest'}
                        </div>
                      </div>
                    ))}
                  </div>
                )}
              </>
            ) : (
              <div className="text-xs text-slate-400">Loading AI weekly insights…</div>
            )}
          </div>
        </div>
      )}

      {/* TAB 3: Academic Goals & Milestones (Phase 05 §3.10) */}
      {activeTab === 'goals' && (
        <div className="grid grid-cols-1 lg:grid-cols-12 gap-6">
          {/* New Goal Creator Form */}
          <form
            onSubmit={handleCreateGoal}
            className="lg:col-span-5 rounded-2xl bg-slate-900 border border-slate-800 p-6 space-y-4"
          >
            <h2 className="text-base font-bold text-white flex items-center gap-2">
              <Target className="w-5 h-5 text-rose-400" />
              Set Academic Goal
            </h2>

            {goalStatusMsg && (
              <div className="p-3 rounded-xl bg-emerald-500/15 border border-emerald-500/30 text-xs text-emerald-300">
                {goalStatusMsg}
              </div>
            )}

            <div>
              <label className="block text-xs text-slate-400 mb-1">Goal Type</label>
              <select
                value={goalType}
                onChange={(e) => setGoalType(e.target.value)}
                className="w-full bg-slate-950 border border-slate-800 rounded-xl px-3.5 py-2 text-xs text-white"
              >
                <option value="target_score">Target Mock Score (%)</option>
                <option value="daily_hours">Daily Study Hours (hrs)</option>
                <option value="topic_completion">Topics Completed (Count)</option>
                <option value="test_count">Tests Completed (Count)</option>
              </select>
            </div>

            <div>
              <label className="block text-xs text-slate-400 mb-1">Target Value</label>
              <input
                type="number"
                min="1"
                step="0.5"
                value={goalTarget}
                onChange={(e) => setGoalTarget(Number(e.target.value))}
                required
                className="w-full bg-slate-950 border border-slate-800 rounded-xl px-3.5 py-2 text-xs text-white"
              />
            </div>

            <div>
              <label className="block text-xs text-slate-400 mb-1">Target Deadline</label>
              <input
                type="date"
                value={goalDeadline}
                onChange={(e) => setGoalDeadline(e.target.value)}
                className="w-full bg-slate-950 border border-slate-800 rounded-xl px-3.5 py-2 text-xs text-white"
              />
            </div>

            <button
              type="submit"
              disabled={creatingGoal}
              className="w-full py-2.5 rounded-xl bg-rose-600 hover:bg-rose-500 disabled:opacity-50 text-white text-xs font-extrabold cursor-pointer transition-all"
            >
              {creatingGoal ? 'Saving Goal to Server...' : 'Create Academic Goal →'}
            </button>
          </form>

          {/* Goal List Cards */}
          <div className="lg:col-span-7 rounded-2xl bg-slate-900 border border-slate-800 p-6 space-y-4">
            <div className="flex items-center justify-between">
              <h2 className="text-base font-bold text-white flex items-center gap-2">
                <Target className="w-5 h-5 text-rose-400" />
                Active Student Goals ({goalsList.length})
              </h2>
              <span className="text-xs text-slate-400">Tracked against your child's target exam</span>
            </div>

            {goalsList.length > 0 ? (
              <div className="space-y-3">
                {goalsList.map((g: any) => (
                  <div
                    key={g.goal_id}
                    className="p-4 rounded-xl bg-slate-950 border border-slate-800 space-y-2.5"
                  >
                    <div className="flex items-center justify-between">
                      <span className="text-xs font-bold text-white uppercase tracking-wider">
                        {g.goal_type?.replace('_', ' ')}
                      </span>
                      <span
                        className={`px-2 py-0.5 rounded-full text-[10px] font-bold ${
                          g.status === 'completed'
                            ? 'bg-emerald-500/20 text-emerald-300'
                            : 'bg-amber-500/20 text-amber-300'
                        }`}
                      >
                        {g.status}
                      </span>
                    </div>

                    <div className="flex items-baseline justify-between">
                      <div className="text-lg font-black text-white">
                        {g.current_value ?? 0} / {g.target_value}
                      </div>
                      <div className="text-xs text-slate-400">
                        Deadline: {g.deadline || 'Open-ended'}
                      </div>
                    </div>

                    <div className="w-full h-1.5 rounded-full bg-slate-800 overflow-hidden">
                      <div
                        className="h-full bg-gradient-to-r from-rose-500 to-amber-400"
                        style={{
                          width: `${Math.min(
                            100,
                            Math.round(((g.current_value ?? 0) / (g.target_value || 1)) * 100)
                          )}%`,
                        }}
                      />
                    </div>

                    <div className="pt-1 flex justify-end">
                      <button
                        type="button"
                        onClick={() => handleUpdateGoalStatus(g.goal_id, g.status)}
                        className="text-xs text-sky-400 hover:text-sky-300 font-semibold cursor-pointer underline"
                      >
                        {g.status === 'completed' ? 'Reopen Goal' : 'Mark as Completed (PUT)'}
                      </button>
                    </div>
                  </div>
                ))}
              </div>
            ) : (
              <div className="p-8 rounded-xl bg-slate-950 border border-slate-800 text-center space-y-2">
                <Target className="w-8 h-8 text-slate-500 mx-auto" />
                <div className="text-xs font-bold text-slate-300">No Goals Created Yet</div>
                <div className="text-xs text-slate-400">
                  Set target scores, daily hours, or topic completion goals for Aarav above.
                </div>
              </div>
            )}
          </div>
        </div>
      )}

      {/* TAB 3: Assignment Viewer & 6-Char Join Code Lookup */}
      {activeTab === 'assignments' && (
        <div className="rounded-2xl bg-slate-900 border border-slate-800 p-6 space-y-4 max-w-3xl">
          <form onSubmit={handleLookupAssignment} className="flex flex-wrap items-center justify-between gap-3">
            <h2 className="text-base font-bold text-white flex items-center gap-2">
              <ClipboardCheck className="w-5 h-5 text-emerald-400" />
              View Child&apos;s Assignment
            </h2>
            <div className="flex gap-2">
              <input
                type="text"
                value={lookupCode}
                onChange={(e) => setLookupCode(e.target.value)}
                placeholder="JOIN CODE"
                maxLength={6}
                className="w-32 bg-slate-950 border border-slate-800 rounded-lg px-3 py-1.5 text-xs font-mono font-bold text-white uppercase"
              />
              <button
                type="submit"
                className="px-3 py-1.5 rounded-lg bg-slate-800 hover:bg-slate-700 text-xs font-bold text-white cursor-pointer"
              >
                View Assignment
              </button>
            </div>
          </form>

          <p className="text-xs text-slate-400">
            Enter the 6-character join code for an assignment shared with your child to see the
            details and your child&apos;s submission status. Assignments are created by the platform administrator.
          </p>

          {hwLookupError && (
            <div className="p-3 rounded-xl bg-rose-500/10 border border-rose-500/30 text-xs font-bold text-rose-300">
              {hwLookupError}
            </div>
          )}

          {hwAssignment?.data && (
            <div className="space-y-3">
              <div className="p-4 rounded-xl bg-slate-950 border border-slate-800 text-xs space-y-1">
                <div className="font-bold text-white text-sm">{hwAssignment.data.title}</div>
                <div className="text-slate-400">
                  Subject: <span className="text-slate-200 font-bold">{hwAssignment.data.subjectId}</span>
                  {' · '}Questions:{' '}
                  <span className="text-slate-200 font-bold">{hwAssignment.data.totalQuestions}</span>
                  {' · '}Time limit:{' '}
                  <span className="text-slate-200 font-bold">{hwAssignment.data.timeLimitMinutes} min</span>
                  {hwAssignment.data.dueDate ? (
                    <>
                      {' · '}Due:{' '}
                      <span className="text-slate-200 font-bold">
                        {new Date(hwAssignment.data.dueDate).toLocaleDateString()}
                      </span>
                    </>
                  ) : null}
                </div>
              </div>

              <div className="space-y-2">
                <div className="text-xs font-bold text-emerald-300">Your Child&apos;s Submission Status</div>
                {(hwAssignment.data.viewerSubmissions || []).length === 0 && (
                  <div className="p-4 rounded-xl bg-slate-950 border border-slate-800 text-xs text-slate-500 text-center">
                    No submission from your linked children yet for this assignment.
                  </div>
                )}
                {(hwAssignment.data.viewerSubmissions || []).map((sub: any) => {
                  const childName =
                    childrenList.find((c) => (c.child_id || c.student_id) === sub.studentId)?.name ||
                    sub.studentId;
                  const accuracy =
                    (sub.correct ?? 0) + (sub.incorrect ?? 0) > 0
                      ? Math.round(((sub.correct ?? 0) / ((sub.correct ?? 0) + (sub.incorrect ?? 0))) * 100)
                      : null;
                  return (
                    <div
                      key={sub.submissionId}
                      className="p-3 rounded-xl bg-slate-950 border border-slate-800 flex items-center justify-between text-xs"
                    >
                      <div className="flex items-center gap-2.5">
                        <Award className="w-4 h-4 text-amber-400" />
                        <span className="font-bold text-white">{childName}</span>
                      </div>
                      <div className="text-indigo-400 font-bold">
                        {sub.score} / {sub.totalMarks}
                        {accuracy != null ? ` (${accuracy}%)` : ''}
                        <span className="text-slate-500 font-normal">
                          {' '}
                          · {sub.correct} correct, {sub.incorrect} incorrect
                        </span>
                      </div>
                    </div>
                  );
                })}
              </div>
            </div>
          )}
        </div>
      )}

      {/* TAB 4: Subscription Plans & Razorpay Verification (shared panel) */}
      {activeTab === 'billing' && (
        <SubscriptionPlansPanel
          role="parent"
          accountId={parentId}
          childName={activeChild?.name}
          onPlanChange={loadChildren}
        />
      )}

      {/* TAB 5: Child Profile & Settings (Phase 06 & Gap #2) */}
      {activeTab === 'child_profile' && (
        <div className="space-y-6">
          <div className="grid grid-cols-1 md:grid-cols-2 gap-6">
            {/* Child Profile Details Card */}
            <div className="rounded-3xl border border-slate-800 bg-slate-900/60 p-6 space-y-4">
              <div className="flex items-center gap-3">
                <div className="p-3 rounded-2xl bg-sky-500/15 border border-sky-500/30 text-sky-400">
                  <UserCheck className="w-6 h-6" />
                </div>
                <div>
                  <h3 className="text-lg font-extrabold text-white">Linked Child Profile</h3>
                  <p className="text-xs text-slate-400">Student credentials &amp; academic enrollment</p>
                </div>
              </div>

              <div className="space-y-2.5 text-xs text-slate-300">
                <div className="flex justify-between py-2 border-b border-slate-800">
                  <span className="text-slate-400">Student Name:</span>
                  <span className="font-bold text-white">{activeChild?.name || 'Aarav Sharma'}</span>
                </div>
                <div className="flex justify-between py-2 border-b border-slate-800">
                  <span className="text-slate-400">Username / Email:</span>
                  <span className="font-mono text-sky-300">{activeChild?.username || activeChild?.email || 'aarav_jee2026'}</span>
                </div>
                <div className="flex justify-between py-2 border-b border-slate-800">
                  <span className="text-slate-400">Student ID:</span>
                  <span className="font-mono text-slate-300">{activeChild?.child_id || activeChild?.student_id || childId}</span>
                </div>
                <div className="flex justify-between py-2 border-b border-slate-800">
                  <span className="text-slate-400">Enrolled Grade:</span>
                  <span className="font-bold text-emerald-400">
                    {activeChild?.grade ? `Class ${activeChild.grade}` : 'Class 12'}
                  </span>
                </div>
                <div className="flex justify-between py-2 border-b border-slate-800">
                  <span className="text-slate-400">Target Entrance Exam:</span>
                  <span className="font-bold text-indigo-400">{activeChild?.target_exam || 'JEE Main & Advanced'}</span>
                </div>
                {activeChild && (
                  <div className="flex justify-between items-center py-2">
                    <span className="text-slate-400">Account Association:</span>
                    <button
                      type="button"
                      onClick={() => {
                        setChildToUnlink(activeChild);
                        setUnlinkError(null);
                        setUnlinkSuccess(null);
                        setShowUnlinkDialog(true);
                      }}
                      className="px-3 py-1 rounded-lg bg-rose-500/15 border border-rose-500/30 hover:bg-rose-500/25 text-rose-300 text-xs font-semibold flex items-center gap-1.5 cursor-pointer transition-all"
                    >
                      <UserMinus className="w-3.5 h-3.5" />
                      Unlink Student
                    </button>
                  </div>
                )}
              </div>

              {/* Password Reset Disabled Row — Gap #2 */}
              <div className="pt-2 border-t border-slate-800 space-y-2">
                <div className="flex items-center justify-between">
                  <div>
                    <span className="text-xs font-bold text-white block">Reset Student Password</span>
                    <span className="text-[11px] text-slate-400">Update child authentication credentials</span>
                  </div>
                  <button
                    disabled
                    aria-disabled="true"
                    title="This control is not available yet — credential reset requires a backend update that is not implemented."
                    className="px-3 py-1.5 rounded-xl bg-slate-800/60 border border-slate-700/50 text-slate-500 text-xs font-bold cursor-not-allowed opacity-60 flex items-center gap-1.5"
                  >
                    <KeyRound className="w-3.5 h-3.5" />
                    Reset Password
                  </button>
                </div>

                <div className="p-3 rounded-xl bg-amber-950/20 border border-amber-500/30 text-[11px] text-amber-200/90 flex items-start gap-2">
                  <AlertTriangle className="w-4 h-4 text-amber-400 shrink-0 mt-0.5" />
                  <span>
                    <strong>Temporarily unavailable:</strong> Changing your child&apos;s username or password requires a backend update that has not been released yet. This control is disabled until it ships.
                  </span>
                </div>
              </div>
            </div>

            {/* Parent Role Isolation & Settings Card */}
            <div className="rounded-3xl border border-slate-800 bg-slate-900/60 p-6 space-y-4">
              <div className="flex items-center gap-3">
                <div className="p-3 rounded-2xl bg-indigo-500/15 border border-indigo-500/30 text-indigo-400">
                  <ShieldAlert className="w-6 h-6" />
                </div>
                <div>
                  <h3 className="text-lg font-extrabold text-white">Parent Session Isolation</h3>
                  <p className="text-xs text-slate-400">Signed-in parent and student sessions are fully independent</p>
                </div>
              </div>

              <div className="p-3.5 rounded-2xl bg-slate-950 border border-slate-800 text-xs space-y-2">
                <div className="flex justify-between">
                  <span className="text-slate-400">Parent Principal:</span>
                  <span className="font-mono text-indigo-300">
                    {session?.parent_id || session?.userId || '—'}
                  </span>
                </div>
                <div className="flex justify-between">
                  <span className="text-slate-400">Parent Email:</span>
                  <span className="text-slate-200">{session?.email || '—'}</span>
                </div>
                <div className="flex justify-between">
                  <span className="text-slate-400">Session Security:</span>
                  <span className="text-emerald-400 font-bold">Independent Token Store</span>
                </div>
              </div>

              <p className="text-xs text-slate-300 leading-relaxed">
                Parent and student sessions coexist independently in role-isolated storage. Logging out of the parent session leaves the student session fully active.
              </p>

              <div className="pt-2">
                <LogoutButton
                  role="parent"
                  className="w-full py-2.5 rounded-xl bg-rose-500/15 hover:bg-rose-500/25 border border-rose-500/30 text-rose-300 text-xs font-bold cursor-pointer transition-all flex items-center justify-center gap-2"
                />
              </div>
            </div>
          </div>

          {/* Notification Preferences Card (Phase 05 §3.11) */}
          <div className="rounded-3xl border border-slate-800 bg-slate-900/60 p-6 space-y-4">
            <div className="flex items-center justify-between">
              <div className="flex items-center gap-3">
                <div className="p-3 rounded-2xl bg-amber-500/15 border border-amber-500/30 text-amber-400">
                  <Bell className="w-6 h-6" />
                </div>
                <div>
                  <h3 className="text-lg font-extrabold text-white">Parent Notification Preferences</h3>
                  <p className="text-xs text-slate-400">Choose which alerts and reports you receive</p>
                </div>
              </div>
              {notifMsg && (
                <span className="text-xs font-bold text-emerald-400">{notifMsg}</span>
              )}
            </div>

            <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 gap-3 pt-2">
              {[
                { key: 'missed_days_alert', label: 'Missed Days Alert', desc: 'Alert when study streak is interrupted' },
                { key: 'daily_summary', label: 'Daily AI Summary', desc: 'Hermes evening briefing delivery' },
                { key: 'test_completion', label: 'Test Completion', desc: 'Instant notify on mock submission' },
                { key: 'schedule_milestones', label: 'Schedule Milestones', desc: 'Chapter & unit completion alerts' },
                { key: 'weekly_report', label: 'Weekly Progress Report', desc: 'Monday morning executive briefing' },
                { key: 'low_performance_alert', label: 'Low Performance Alert', desc: 'Trigger on topic accuracy below 60%' },
                { key: 'achievement_notifications', label: 'Achievement Badges', desc: 'Celebrate consistency & mastery streaks' },
                { key: 'email_notifications', label: 'Email Channel', desc: 'Deliver updates to parent email' },
                // GAP-051: push is out of scope — rendered unavailable, clicks
                // surface an honest note instead of toggling.
                { key: 'push_notifications', label: 'Push Notifications', desc: 'Not available on this platform yet', unavailable: true },
              ].map((item) => (
                <div
                  key={item.key}
                  onClick={() => handleToggleNotification(item.key)}
                  className={`p-3.5 rounded-2xl bg-slate-950 border border-slate-800 flex items-center justify-between transition-all ${
                    (item as any).unavailable
                      ? 'opacity-50 cursor-not-allowed'
                      : 'cursor-pointer hover:border-slate-700'
                  }`}
                >
                  <div className="space-y-0.5 pr-2">
                    <div className="text-xs font-bold text-white">{item.label}</div>
                    <div className="text-[10px] text-slate-400">{item.desc}</div>
                  </div>
                  <div
                    className={`w-9 h-5 flex items-center rounded-full p-0.5 transition-colors shrink-0 ${
                      notificationSettings[item.key] ? 'bg-emerald-500' : 'bg-slate-700'
                    }`}
                  >
                    <div
                      className={`bg-white w-4 h-4 rounded-full shadow-md transform transition-transform ${
                        notificationSettings[item.key] ? 'translate-x-4' : 'translate-x-0'
                      }`}
                    />
                  </div>
                </div>
              ))}
            </div>
          </div>
        </div>
      )}

      {/* TAB 6: Diagnostic Tests & Assessment Scheduling (Phase 08) */}
      {activeTab === 'diagnostic_tests' && (
        <div className="space-y-6">
          {/* Header Banner & Primary CTA */}
          <div className="p-6 rounded-3xl bg-slate-900/80 border border-slate-800 shadow-xl flex flex-wrap items-center justify-between gap-4">
            <div>
              <div className="flex items-center gap-2">
                <span className="p-2 rounded-xl bg-purple-500/20 text-purple-400 border border-purple-500/30">
                  <Activity className="w-5 h-5" />
                </span>
                <h2 className="text-xl font-extrabold text-white">Diagnostic Tests &amp; Assessment Scheduling</h2>
              </div>
              <p className="text-xs text-slate-400 mt-1 max-w-2xl">
                Schedule comprehensive baseline diagnostic tests, adjust subject weightages, and monitor real-time test
                lifecycle progression for your enrolled students.
              </p>
            </div>

            <div className="flex items-center gap-3">
              <button
                type="button"
                onClick={() => handleOpenEditPrefs(activeChildId)}
                className="px-4 py-2.5 rounded-xl bg-slate-800 hover:bg-slate-700 text-slate-200 text-xs font-bold flex items-center gap-2 border border-slate-700 cursor-pointer transition-all"
              >
                <Sliders className="w-4 h-4 text-sky-400" />
                Adjust Focus Preferences
              </button>
              <button
                type="button"
                onClick={handleOpenScheduleModal}
                className="px-4 py-2.5 rounded-xl bg-gradient-to-r from-purple-600 to-indigo-600 hover:from-purple-500 hover:to-indigo-500 text-white text-xs font-extrabold flex items-center gap-2 shadow-lg shadow-purple-500/25 cursor-pointer transition-all"
              >
                <Plus className="w-4 h-4" />
                Schedule New Test
              </button>
            </div>
          </div>

          {/* Stats Bar */}
          <div className="grid grid-cols-2 sm:grid-cols-4 gap-4">
            <div className="p-4 rounded-2xl bg-slate-900/70 border border-slate-800">
              <span className="text-[11px] font-bold text-slate-400 uppercase tracking-wider">Total Tests</span>
              <div className="text-2xl font-black text-white mt-1">{diagnosticTests.length}</div>
            </div>
            <div className="p-4 rounded-2xl bg-slate-900/70 border border-slate-800">
              <span className="text-[11px] font-bold text-purple-400 uppercase tracking-wider">Scheduled</span>
              <div className="text-2xl font-black text-purple-300 mt-1">
                {diagnosticTests.filter((t) => (t.status || '').toLowerCase() === 'scheduled').length}
              </div>
            </div>
            <div className="p-4 rounded-2xl bg-slate-900/70 border border-slate-800">
              <span className="text-[11px] font-bold text-sky-400 uppercase tracking-wider">In Progress</span>
              <div className="text-2xl font-black text-sky-300 mt-1">
                {diagnosticTests.filter((t) => (t.status || '').toLowerCase() === 'in_progress').length}
              </div>
            </div>
            <div className="p-4 rounded-2xl bg-slate-900/70 border border-slate-800">
              <span className="text-[11px] font-bold text-emerald-400 uppercase tracking-wider">Completed</span>
              <div className="text-2xl font-black text-emerald-300 mt-1">
                {diagnosticTests.filter((t) => (t.status || '').toLowerCase() === 'completed').length}
              </div>
            </div>
          </div>

          {/* Filter Bar */}
          <div className="flex flex-wrap items-center justify-between gap-3 p-4 rounded-2xl bg-slate-900/60 border border-slate-800">
            <div className="flex flex-wrap items-center gap-2">
              <span className="text-xs font-bold text-slate-400 mr-1">Status:</span>
              {['all', 'scheduled', 'in_progress', 'completed'].map((st) => (
                <button
                  key={st}
                  type="button"
                  onClick={() => setDiagFilterStatus(st)}
                  className={`px-3 py-1.5 rounded-lg text-xs font-bold transition-all cursor-pointer ${
                    diagFilterStatus === st
                      ? 'bg-purple-600 text-white'
                      : 'bg-slate-950 text-slate-400 hover:text-white border border-slate-800'
                  }`}
                >
                  {st === 'all' ? 'All Statuses' : st.replace('_', ' ').toUpperCase()}
                </button>
              ))}
            </div>

            <div className="flex items-center gap-2">
              <span className="text-xs font-bold text-slate-400">Exam:</span>
              <select
                value={diagFilterExam}
                onChange={(e) => setDiagFilterExam(e.target.value)}
                className="bg-slate-950 border border-slate-800 rounded-lg px-3 py-1.5 text-xs text-white"
              >
                <option value="all">All Exams</option>
                <option value="JEE_MAIN">JEE Main</option>
                <option value="JEE_ADVANCED">JEE Advanced</option>
                <option value="NEET">NEET</option>
                <option value="MHT_CET">MHT-CET</option>
              </select>
              <button
                type="button"
                onClick={() => loadDiagnosticTests(activeChildId)}
                className="p-1.5 rounded-lg bg-slate-950 border border-slate-800 text-slate-400 hover:text-white cursor-pointer"
                title="Refresh tests"
              >
                <RefreshCw className={`w-4 h-4 ${diagLoading ? 'animate-spin' : ''}`} />
              </button>
            </div>
          </div>

          {/* Content Area */}
          {diagLoading ? (
            <div className="p-12 text-center text-xs text-slate-400 space-y-3">
              <div className="w-8 h-8 border-2 border-purple-500 border-t-transparent rounded-full animate-spin mx-auto" />
              <div>Loading scheduled diagnostic tests...</div>
            </div>
          ) : diagError ? (
            <ErrorState
              title="Unable to Load Diagnostic Tests"
              message={diagError}
              retryLabel="Retry Diagnostic Tests"
              onRetry={() => loadDiagnosticTests(activeChildId)}
            />
          ) : diagnosticTests.length === 0 ? (
            <EmptyState
              title="No Diagnostic Tests Scheduled Yet"
              message={`You have not scheduled any diagnostic tests for ${activeChild?.name || 'this student'}. Schedule a test to establish their baseline mastery levels.`}
              actionLabel="Schedule Diagnostic Test Now"
              onAction={handleOpenScheduleModal}
            />
          ) : (
            <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
              {diagnosticTests
                .filter((t) => {
                  if (diagFilterStatus !== 'all' && (t.status || '').toLowerCase() !== diagFilterStatus) return false;
                  if (diagFilterExam !== 'all' && t.exam_type !== diagFilterExam) return false;
                  return true;
                })
                .map((test) => {
                  const statusNormalized = (test.status || 'scheduled').toUpperCase();
                  const pillType =
                    statusNormalized === 'IN_PROGRESS'
                      ? 'IN_PROGRESS'
                      : statusNormalized === 'COMPLETED'
                      ? 'COMPLETED'
                      : 'SCHEDULED';
                  const dateStr = test.scheduled_date || test.generation_date;
                  const formattedDate = dateStr
                    ? new Date(dateStr).toLocaleDateString('en-IN', {
                        day: 'numeric',
                        month: 'short',
                        year: 'numeric',
                      })
                    : 'Upcoming';

                  return (
                    <div
                      key={test.test_id}
                      className="p-5 rounded-3xl bg-slate-900 border border-slate-800 hover:border-slate-700 transition-all flex flex-col justify-between space-y-4 shadow-xl"
                    >
                      <div className="space-y-3">
                        <div className="flex items-center justify-between">
                          <span className="font-mono text-[10px] text-slate-400 bg-slate-950 px-2 py-0.5 rounded-md border border-slate-800">
                            {test.test_id}
                          </span>
                          <StatusPill status={pillType} label={test.status || 'Scheduled'} />
                        </div>

                        <div>
                          <h3 className="text-base font-extrabold text-white flex items-center gap-2">
                            {test.title || `${(test.exam_type || 'JEE Main').replace('_', ' ')} Diagnostic Test`}
                          </h3>
                          <p className="text-xs text-slate-400 mt-0.5">
                            Assigned to: <span className="text-white font-medium">{activeChild?.name || 'Aarav Sharma'}</span>
                          </p>
                        </div>

                        <div className="grid grid-cols-2 gap-2 text-xs py-2 border-y border-slate-800/80">
                          <div className="flex items-center gap-1.5 text-slate-300">
                            <Calendar className="w-3.5 h-3.5 text-purple-400" />
                            <span>{formattedDate}</span>
                          </div>
                          <div className="flex items-center gap-1.5 text-slate-300">
                            <Clock className="w-3.5 h-3.5 text-sky-400" />
                            <span>{test.duration_minutes || 180} Mins · {test.total_questions || 200} Qs</span>
                          </div>
                        </div>

                        {/* Subject Weights Chips */}
                        {test.subject_preferences && Object.keys(test.subject_preferences).length > 0 && (
                          <div className="space-y-1">
                            <span className="text-[10px] font-bold text-slate-400 uppercase tracking-wider">
                              Subject Focus:
                            </span>
                            <div className="flex flex-wrap gap-1.5">
                              {Object.entries(test.subject_preferences).map(([subj, w]) => (
                                <span
                                  key={subj}
                                  className="text-[10px] font-bold px-2 py-0.5 rounded-md bg-slate-950 border border-slate-800 text-slate-300"
                                >
                                  {subj}: <span className="text-purple-300">{String(w)}%</span>
                                </span>
                              ))}
                            </div>
                          </div>
                        )}

                        {/* Completed score badge if present */}
                        {test.score != null && (
                          <div className="p-2.5 rounded-xl bg-emerald-500/10 border border-emerald-500/20 text-xs flex items-center justify-between">
                            <span className="text-slate-400 font-medium">Final Test Score:</span>
                            <span className="text-emerald-300 font-black">
                              {test.score} marks ({test.percentage || 0}%)
                            </span>
                          </div>
                        )}
                      </div>

                      <div className="flex items-center gap-2 pt-1 border-t border-slate-800/60">
                        {statusNormalized === 'COMPLETED' ? (
                          <button
                            type="button"
                            onClick={() => navigate(`/parent/results?childId=${encodeURIComponent(activeChildId)}`)}
                            className="flex-1 py-2 rounded-xl bg-purple-600 hover:bg-purple-500 text-white text-xs font-bold transition-all cursor-pointer flex items-center justify-center gap-1.5"
                          >
                            <Award className="w-3.5 h-3.5" />
                            AI Analytics Report
                          </button>
                        ) : (
                          <button
                            type="button"
                            onClick={() => handleOpenEditPrefs(activeChildId)}
                            className="flex-1 py-2 rounded-xl bg-slate-950 hover:bg-slate-800 text-slate-300 hover:text-white text-xs font-bold border border-slate-800 transition-all cursor-pointer flex items-center justify-center gap-1.5"
                          >
                            <Sliders className="w-3.5 h-3.5 text-sky-400" />
                            Edit Preferences
                          </button>
                        )}
                        <button
                          type="button"
                          onClick={() => setSelectedTestForDetail(test)}
                          className="flex-1 py-2 rounded-xl bg-purple-600/20 hover:bg-purple-600/30 text-purple-300 hover:text-white text-xs font-bold border border-purple-500/30 transition-all cursor-pointer flex items-center justify-center gap-1.5"
                        >
                          <FileText className="w-3.5 h-3.5" />
                          View Details
                        </button>
                      </div>
                    </div>
                  );
                })}
            </div>
          )}
        </div>
      )}

      {/* SCHEDULE TEST MODAL (Step 3 & Step 4) */}
      {showScheduleModal && (
        <div className="fixed inset-0 z-50 flex items-center justify-center p-4 bg-[var(--color-scrim)] backdrop-blur-md overflow-y-auto">
          <div className="w-full max-w-2xl bg-slate-900 border border-slate-800 rounded-3xl p-6 sm:p-8 shadow-2xl space-y-6 my-8 max-h-[90vh] overflow-y-auto">
            {scheduleSuccessResponse ? (
              /* STEP 4: SCHEDULING CONFIRMATION SCREEN */
              <div className="space-y-6 text-center">
                <div className="w-16 h-16 rounded-full bg-emerald-500/20 border border-emerald-500/40 text-emerald-400 flex items-center justify-center mx-auto">
                  <CheckCircle2 className="w-8 h-8" />
                </div>

                <div>
                  <h2 className="text-2xl font-extrabold text-white">Diagnostic Test Scheduled Successfully!</h2>
                  <p className="text-xs text-slate-400 mt-1">
                    The diagnostic test has been saved to your child's account.
                  </p>
                </div>

                {/* Assignment Details Card */}
                <div className="p-5 rounded-2xl bg-slate-950 border border-slate-800 text-left space-y-4">
                  <div className="grid grid-cols-2 gap-4 text-xs">
                    <div>
                      <span className="text-slate-400">Assigned Student:</span>
                      <div className="font-bold text-white text-sm mt-0.5">
                        {childrenList.find((c) => (c.child_id || c.student_id) === scheduleStudentId)?.name ||
                          activeChild?.name ||
                          'Aarav Sharma'}
                      </div>
                    </div>
                    <div>
                      <span className="text-slate-400">Target Entrance Exam:</span>
                      <div className="font-bold text-purple-400 text-sm mt-0.5">
                        {(scheduleSuccessResponse.exam_type || scheduleExamType).replace('_', ' ')}
                      </div>
                    </div>
                    <div>
                      <span className="text-slate-400">Scheduled Test Date:</span>
                      <div className="font-bold text-white text-sm mt-0.5">
                        {new Date(scheduleSuccessResponse.exam_date || scheduleExamDate).toLocaleDateString('en-IN', {
                          weekday: 'short',
                          year: 'numeric',
                          month: 'long',
                          day: 'numeric',
                        })}
                      </div>
                    </div>
                    <div>
                      <span className="text-slate-400">Exam Countdown:</span>
                      <div className="font-bold text-emerald-400 text-sm mt-0.5">
                        {scheduleSuccessResponse.days_until_exam ?? daysUntilExam} Days Left
                      </div>
                    </div>
                  </div>

                  <div className="pt-3 border-t border-slate-800 flex items-center justify-between text-xs">
                    <div>
                      <span className="text-slate-400">Test Specifications:</span>
                      <div className="font-bold text-slate-200">180 minutes · 200 questions</div>
                    </div>
                    <div className="text-right">
                      <span className="text-slate-400">Diagnostic Test ID:</span>
                      <div className="flex items-center gap-1 font-mono text-xs text-purple-300">
                        <span>{scheduleSuccessResponse.diagnostic_test_id}</span>
                        <button
                          type="button"
                          onClick={() => {
                            navigator.clipboard.writeText(scheduleSuccessResponse.diagnostic_test_id);
                            setCopiedTestId(true);
                            setTimeout(() => setCopiedTestId(false), 2000);
                          }}
                          className="p-1 hover:text-white"
                          title="Copy test ID"
                        >
                          <Copy className="w-3.5 h-3.5" />
                        </button>
                      </div>
                    </div>
                  </div>

                  {/* Subject Weights Chips */}
                  <div className="pt-3 border-t border-slate-800 space-y-1.5">
                    <span className="text-[10px] font-bold text-slate-400 uppercase tracking-wider">
                      Subject Distribution Weightage:
                    </span>
                    <div className="flex flex-wrap gap-2">
                      {Object.entries(scheduleSuccessResponse.subject_preferences || scheduleWeights).map(
                        ([subj, w]) => (
                          <span
                            key={subj}
                            className="px-2.5 py-1 rounded-lg bg-slate-900 border border-slate-800 text-xs font-bold text-slate-200"
                          >
                            {subj}: <span className="text-purple-400">{String(w)}%</span>
                          </span>
                        )
                      )}
                    </div>
                  </div>
                </div>

                {/* Mandatory Required Prompt Callout Banner (Phase 08 Text.md §9.1) */}
                <div className="p-4 rounded-2xl bg-purple-500/15 border border-purple-500/30 text-left flex items-start gap-3">
                  <Clock className="w-5 h-5 text-purple-400 shrink-0 mt-0.5" />
                  <div className="space-y-1">
                    <div className="text-sm font-extrabold text-white">
                      Your child can take this test from{' '}
                      {new Date(scheduleSuccessResponse.exam_date || scheduleExamDate).toLocaleDateString('en-IN', {
                        month: 'short',
                        day: 'numeric',
                        year: 'numeric',
                      })}
                      .
                    </div>
                    <div className="text-xs text-slate-300">
                      180 minutes · 200 questions. Your child can start this assessment directly from their Student Portal
                      dashboard once the scheduled date arrives.
                    </div>
                  </div>
                </div>

                {/* Buttons */}
                <div className="flex items-center gap-3 pt-2">
                  <button
                    type="button"
                    onClick={() => {
                      setShowScheduleModal(false);
                      setScheduleSuccessResponse(null);
                      setActiveTab('diagnostic_tests');
                      loadDiagnosticTests(scheduleStudentId);
                    }}
                    className="flex-1 py-3 rounded-xl bg-purple-600 hover:bg-purple-500 text-white text-xs font-extrabold cursor-pointer transition-all"
                  >
                    View Scheduled Tests →
                  </button>
                  <button
                    type="button"
                    onClick={() => {
                      setShowScheduleModal(false);
                      setScheduleSuccessResponse(null);
                    }}
                    className="py-3 px-6 rounded-xl bg-slate-800 hover:bg-slate-700 text-slate-300 text-xs font-bold cursor-pointer transition-all"
                  >
                    Done
                  </button>
                </div>
              </div>
            ) : (
              /* STEP 3: SCHEDULE TEST FORM */
              <form onSubmit={handleScheduleSubmit} className="space-y-5">
                <div className="flex items-center justify-between pb-3 border-b border-slate-800">
                  <div>
                    <h2 className="text-lg font-extrabold text-white flex items-center gap-2">
                      <Calendar className="w-5 h-5 text-purple-400" />
                      Schedule Diagnostic Assessment
                    </h2>
                    <p className="text-xs text-slate-400 mt-0.5">
                      Configure entrance target, future test date (≥ 30 days), and subject focus
                    </p>
                  </div>
                  <button
                    type="button"
                    onClick={() => setShowScheduleModal(false)}
                    className="p-1.5 rounded-lg text-slate-400 hover:text-white hover:bg-slate-800 cursor-pointer"
                  >
                    <X className="w-5 h-5" />
                  </button>
                </div>

                {scheduleError && (
                  <div className="p-3.5 rounded-xl bg-rose-500/10 border border-rose-500/30 text-rose-300 text-xs font-medium flex items-center gap-2">
                    <AlertTriangle className="w-4 h-4 shrink-0 text-rose-400" />
                    <span>{scheduleError}</span>
                  </div>
                )}

                {/* 3.1: Select Student */}
                <div className="space-y-2">
                  <label className="block text-xs font-bold text-slate-300">
                    1. Select Student (Child Profile)
                  </label>
                  {childrenList.length > 1 ? (
                    <div className="grid grid-cols-2 gap-2">
                      {childrenList.map((c) => {
                        const id = c.child_id || c.student_id;
                        const isSel = id === scheduleStudentId;
                        return (
                          <button
                            type="button"
                            key={id}
                            onClick={() => setScheduleStudentId(id)}
                            className={`p-3 rounded-xl border text-left cursor-pointer transition-all ${
                              isSel
                                ? 'bg-purple-600/20 border-purple-500 text-white'
                                : 'bg-slate-950 border-slate-800 text-slate-400 hover:border-slate-700'
                            }`}
                          >
                            <div className="font-bold text-xs text-white">{c.name}</div>
                            <div className="text-[10px] text-slate-400 mt-0.5">
                              Class {c.grade || 11} • {c.target_exam || 'JEE'}
                            </div>
                          </button>
                        );
                      })}
                    </div>
                  ) : (
                    <div className="p-3 rounded-xl bg-slate-950 border border-slate-800 flex items-center justify-between text-xs">
                      <div className="flex items-center gap-2">
                        <UserCheck className="w-4 h-4 text-purple-400" />
                        <span className="font-bold text-white">{activeChild?.name || 'Aarav Sharma'}</span>
                      </div>
                      <span className="text-slate-400">Class {activeChild?.grade || 12} • {activeChild?.target_exam || 'JEE Main'}</span>
                    </div>
                  )}
                </div>

                {/* 3.2: Select Exam (Dynamic S1 Catalog) */}
                <div className="space-y-2">
                  <label className="block text-xs font-bold text-slate-300">
                    2. Select Target Entrance Exam
                  </label>
                  <div className="grid grid-cols-2 sm:grid-cols-4 gap-2">
                    {[
                      { type: 'JEE_MAIN', name: 'JEE Main', subjects: ['Physics', 'Chemistry', 'Mathematics'] },
                      { type: 'JEE_ADVANCED', name: 'JEE Advanced', subjects: ['Physics', 'Chemistry', 'Mathematics'] },
                      { type: 'NEET', name: 'NEET', subjects: ['Physics', 'Chemistry', 'Biology'] },
                      { type: 'MHT_CET', name: 'MHT-CET', subjects: ['Physics', 'Chemistry', 'Mathematics', 'Biology'] },
                    ].map((ex) => {
                      const isSel = scheduleExamType === ex.type;
                      return (
                        <button
                          type="button"
                          key={ex.type}
                          onClick={() => handleExamTypeSelect(ex.type)}
                          className={`p-3 rounded-xl border text-left cursor-pointer transition-all ${
                            isSel
                              ? 'bg-purple-600/20 border-purple-500 shadow-md shadow-purple-500/10'
                              : 'bg-slate-950 border-slate-800 hover:border-slate-700'
                          }`}
                        >
                          <div className={`font-bold text-xs ${isSel ? 'text-purple-300' : 'text-white'}`}>
                            {ex.name}
                          </div>
                          <div className="text-[10px] text-slate-400 mt-1 truncate">
                            {ex.subjects.join(', ')}
                          </div>
                        </button>
                      );
                    })}
                  </div>

                  {/* MHT-CET stream selection (PCM = Engineering, PCB = Pharmacy/Agri) */}
                  {scheduleExamType === 'MHT_CET' && (
                    <div className="flex items-center gap-2 pt-1">
                      <span className="text-[10px] text-slate-400 font-semibold">MHT-CET Stream:</span>
                      <button
                        type="button"
                        onClick={() =>
                          setScheduleWeights({ Physics: 35, Chemistry: 30, Mathematics: 35 })
                        }
                        className={`text-[10px] font-bold px-2.5 py-1 rounded-lg border transition-all cursor-pointer ${
                          scheduleWeights.Mathematics !== undefined
                            ? 'bg-purple-600 text-white border-purple-500'
                            : 'bg-slate-950 text-slate-400 border-slate-800 hover:text-white'
                        }`}
                      >
                        PCM (Engineering)
                      </button>
                      <button
                        type="button"
                        onClick={() =>
                          setScheduleWeights({ Physics: 25, Chemistry: 25, Biology: 50 })
                        }
                        className={`text-[10px] font-bold px-2.5 py-1 rounded-lg border transition-all cursor-pointer ${
                          scheduleWeights.Biology !== undefined
                            ? 'bg-purple-600 text-white border-purple-500'
                            : 'bg-slate-950 text-slate-400 border-slate-800 hover:text-white'
                        }`}
                      >
                        PCB (Pharmacy / Agri)
                      </button>
                    </div>
                  )}
                </div>

                {/* 3.3: Select Date (≥ 30 Days Rule) */}
                <div className="space-y-2">
                  <div className="flex items-center justify-between">
                    <label className="block text-xs font-bold text-slate-300">
                      3. Select Scheduled Test Date (Minimum 30 Days Ahead)
                    </label>
                    <span className={`text-[11px] font-bold ${isDateValid ? 'text-emerald-400' : 'text-rose-400'}`}>
                      {daysUntilExam} Days Until Test {isDateValid ? '✓' : '(Must be ≥ 30)'}
                    </span>
                  </div>

                  <div className="flex items-center gap-3">
                    <input
                      type="date"
                      min={minAllowedDate}
                      value={scheduleExamDate}
                      onChange={(e) => setScheduleExamDate(e.target.value)}
                      className={`flex-1 bg-slate-950 border rounded-xl px-3.5 py-2.5 text-xs text-white ${
                        isDateValid ? 'border-slate-800' : 'border-rose-500/60 text-rose-300'
                      }`}
                      required
                    />
                  </div>

                  {/* Quick Official Date Chips */}
                  <div className="flex flex-wrap items-center gap-1.5 pt-1">
                    <span className="text-[10px] text-slate-400">Quick official dates:</span>
                    {[
                      { label: 'JEE Session 1 (Apr 2027)', date: '2027-04-15' },
                      { label: 'JEE Advanced (May 2027)', date: '2027-05-25' },
                      { label: 'NEET 2027 (May 2027)', date: '2027-05-05' },
                      { label: 'MHT-CET PCM (May 2027)', date: '2027-05-10' },
                      { label: 'MHT-CET PCB (May 2027)', date: '2027-05-15' },
                    ].map((chip) => (
                      <button
                        type="button"
                        key={chip.date}
                        onClick={() => setScheduleExamDate(chip.date)}
                        className={`text-[10px] font-bold px-2 py-1 rounded-lg border transition-all cursor-pointer ${
                          scheduleExamDate === chip.date
                            ? 'bg-purple-600 text-white border-purple-500'
                            : 'bg-slate-950 text-slate-400 border-slate-800 hover:text-white'
                        }`}
                      >
                        {chip.label}
                      </button>
                    ))}
                  </div>
                </div>

                {/* 3.4: Subject Weightage Sliders & Live Sum Indicator */}
                <div className="space-y-3 p-4 rounded-2xl bg-slate-950 border border-slate-800">
                  <div className="flex items-center justify-between">
                    <div>
                      <span className="text-xs font-bold text-white">4. Subject Focus Weightages</span>
                      <p className="text-[10px] text-slate-400">Weights must sum to exactly 100%</p>
                    </div>

                    {/* Live Remaining Indicator (Phase 08 §7.3) */}
                    <div
                      className={`px-2.5 py-1 rounded-lg text-xs font-extrabold flex items-center gap-1.5 ${
                        remainingWeight === 0
                          ? 'bg-emerald-500/20 text-emerald-300 border border-emerald-500/30'
                          : remainingWeight > 0
                          ? 'bg-amber-500/20 text-amber-300 border border-amber-500/30'
                          : 'bg-rose-500/20 text-rose-300 border border-rose-500/30'
                      }`}
                    >
                      {remainingWeight === 0 ? (
                        <>
                          <Check className="w-3.5 h-3.5" /> Total: 100% (Balanced)
                        </>
                      ) : remainingWeight > 0 ? (
                        `Remaining: ${remainingWeight}% left`
                      ) : (
                        `Over limit: ${Math.abs(remainingWeight)}% excess`
                      )}
                    </div>
                  </div>

                  <div className="space-y-3 pt-1">
                    {Object.entries(scheduleWeights).map(([subj, weight]) => (
                      <div key={subj} className="space-y-1">
                        <div className="flex justify-between text-xs font-bold">
                          <span className="text-slate-300">{subj}</span>
                          <span className="text-purple-400">{weight}%</span>
                        </div>
                        <input
                          type="range"
                          min={0}
                          max={100}
                          step={5}
                          value={weight}
                          onChange={(e) => {
                            const val = Number(e.target.value);
                            setScheduleWeights({ ...scheduleWeights, [subj]: val });
                          }}
                          className="w-full accent-purple-500 cursor-pointer"
                        />
                      </div>
                    ))}
                  </div>
                </div>

                {/* Submit Button */}
                <div className="pt-2">
                  <button
                    type="submit"
                    disabled={!isDateValid || !isWeightsValid || scheduleSubmitting}
                    className="w-full py-3.5 rounded-xl bg-gradient-to-r from-purple-600 to-indigo-600 hover:from-purple-500 hover:to-indigo-500 disabled:opacity-50 text-white text-xs font-extrabold cursor-pointer transition-all shadow-lg shadow-purple-600/30 flex items-center justify-center gap-2"
                  >
                    {scheduleSubmitting ? (
                      <>
                        <div className="w-4 h-4 border-2 border-white border-t-transparent rounded-full animate-spin" />
                        Scheduling Diagnostic Test on Server...
                      </>
                    ) : (
                      'Schedule Diagnostic Test →'
                    )}
                  </button>
                </div>
              </form>
            )}
          </div>
        </div>
      )}

      {/* EDIT TEST PREFERENCES MODAL (Step 7) */}
      {showEditPrefsModal && (
        <div className="fixed inset-0 z-50 flex items-center justify-center p-4 bg-[var(--color-scrim)] backdrop-blur-md">
          <div className="w-full max-w-lg bg-slate-900 border border-slate-800 rounded-3xl p-6 shadow-2xl space-y-5">
            <div className="flex items-center justify-between pb-3 border-b border-slate-800">
              <div className="flex items-center gap-2">
                <Sliders className="w-5 h-5 text-sky-400" />
                <h3 className="text-base font-extrabold text-white">Adjust Subject Focus Preferences</h3>
              </div>
              <button
                type="button"
                onClick={() => setShowEditPrefsModal(false)}
                className="p-1 rounded-lg text-slate-400 hover:text-white hover:bg-slate-800 cursor-pointer"
              >
                <X className="w-5 h-5" />
              </button>
            </div>

            {editPrefsLoading ? (
              <div className="p-8 text-center text-xs text-slate-400 animate-pulse">
                Loading existing subject preferences...
              </div>
            ) : (
              <form onSubmit={handleSaveEditPrefs} className="space-y-4">
                {editPrefsError && (
                  <div className="p-3 rounded-xl bg-rose-500/10 border border-rose-500/30 text-rose-300 text-xs">
                    {editPrefsError}
                  </div>
                )}
                {editPrefsSuccess && (
                  <div className="p-3 rounded-xl bg-emerald-500/10 border border-emerald-500/30 text-emerald-300 text-xs font-bold">
                    {editPrefsSuccess}
                  </div>
                )}

                <div className="p-3 rounded-xl bg-slate-950 border border-slate-800 text-xs text-slate-300">
                  Adjust focus weight distribution for <span className="text-white font-bold">{activeChild?.name}</span>.
                  Study plans and diagnostic assessments will re-weight according to these percentages.
                </div>

                {/* Sliders */}
                <div className="space-y-3 p-4 rounded-2xl bg-slate-950 border border-slate-800">
                  {Object.entries(editPrefsWeights).map(([subj, weight]) => (
                    <div key={subj} className="space-y-1">
                      <div className="flex justify-between text-xs font-bold">
                        <span className="text-slate-300">{subj}</span>
                        <span className="text-sky-400">{weight}%</span>
                      </div>
                      <input
                        type="range"
                        min={0}
                        max={100}
                        step={5}
                        value={weight}
                        onChange={(e) => {
                          const val = Number(e.target.value);
                          setEditPrefsWeights({ ...editPrefsWeights, [subj]: val });
                        }}
                        className="w-full accent-sky-500 cursor-pointer"
                      />
                    </div>
                  ))}
                </div>

                <div className="flex items-center justify-between text-xs font-bold px-1">
                  <span className="text-slate-400">Total Distribution:</span>
                  <span
                    className={
                      Object.values(editPrefsWeights).reduce((a, b) => a + (Number(b) || 0), 0) === 100
                        ? 'text-emerald-400'
                        : 'text-rose-400'
                    }
                  >
                    {Object.values(editPrefsWeights).reduce((a, b) => a + (Number(b) || 0), 0)}% (Must equal 100%)
                  </span>
                </div>

                <button
                  type="submit"
                  disabled={
                    editPrefsSubmitting ||
                    Object.values(editPrefsWeights).reduce((a, b) => a + (Number(b) || 0), 0) !== 100
                  }
                  className="w-full py-3 rounded-xl bg-sky-600 hover:bg-sky-500 disabled:opacity-50 text-white text-xs font-extrabold cursor-pointer transition-all"
                >
                  {editPrefsSubmitting ? 'Saving to Server...' : 'Save Updated Preferences →'}
                </button>
              </form>
            )}
          </div>
        </div>
      )}

      {/* TEST DETAIL BOTTOM SHEET / MODAL */}
      {selectedTestForDetail && (
        <div className="fixed inset-0 z-50 flex items-center justify-center p-4 bg-[var(--color-scrim)] backdrop-blur-md">
          <div className="w-full max-w-lg bg-slate-900 border border-slate-800 rounded-3xl p-6 shadow-2xl space-y-5">
            <div className="flex items-center justify-between pb-3 border-b border-slate-800">
              <div className="flex items-center gap-2">
                <FileText className="w-5 h-5 text-purple-400" />
                <h3 className="text-base font-extrabold text-white">Diagnostic Test Specifications</h3>
              </div>
              <button
                type="button"
                onClick={() => setSelectedTestForDetail(null)}
                className="p-1 rounded-lg text-slate-400 hover:text-white hover:bg-slate-800 cursor-pointer"
              >
                <X className="w-5 h-5" />
              </button>
            </div>

            <div className="space-y-3 text-xs">
              <div className="flex justify-between py-2 border-b border-slate-800">
                <span className="text-slate-400">Test ID:</span>
                <span className="font-mono text-purple-300 font-bold">{selectedTestForDetail.test_id}</span>
              </div>
              <div className="flex justify-between py-2 border-b border-slate-800">
                <span className="text-slate-400">Status:</span>
                <span className="font-bold text-white uppercase">{selectedTestForDetail.status}</span>
              </div>
              <div className="flex justify-between py-2 border-b border-slate-800">
                <span className="text-slate-400">Target Exam:</span>
                <span className="font-bold text-white">{selectedTestForDetail.exam_type}</span>
              </div>
              <div className="py-2 border-b border-slate-800 space-y-2">
                <div className="flex justify-between items-center">
                  <span className="text-slate-400">Scheduled Date:</span>
                  <div className="flex items-center gap-2">
                    <span className="font-bold text-white">
                      {new Date(selectedTestForDetail.scheduled_date || selectedTestForDetail.generation_date).toLocaleDateString(
                        'en-IN',
                        { day: 'numeric', month: 'long', year: 'numeric' }
                      )}
                    </span>
                    {['scheduled', 'pending'].includes((selectedTestForDetail.status || '').toLowerCase()) && !editingTestDate && (
                      <button
                        type="button"
                        onClick={() => {
                          const base = selectedTestForDetail.scheduled_date || selectedTestForDetail.generation_date || '';
                          setNewTestDate(base ? String(base).slice(0, 10) : new Date().toISOString().slice(0, 10));
                          setTestDateError(null);
                          setEditingTestDate(true);
                        }}
                        className="px-2 py-0.5 rounded-lg bg-purple-500/20 hover:bg-purple-500/30 text-purple-200 text-[11px] font-semibold cursor-pointer"
                      >
                        Edit Date
                      </button>
                    )}
                  </div>
                </div>
                {editingTestDate && (
                  <div className="flex flex-wrap items-center gap-2 pt-1">
                    <input
                      type="date"
                      value={newTestDate}
                      min={new Date().toISOString().slice(0, 10)}
                      onChange={(e) => setNewTestDate(e.target.value)}
                      className="px-2.5 py-1.5 rounded-lg bg-slate-950 border border-slate-700 text-white text-xs"
                    />
                    <button
                      type="button"
                      disabled={savingTestDate || !newTestDate}
                      onClick={async () => {
                        setSavingTestDate(true);
                        setTestDateError(null);
                        try {
                          const updated = await apiFetch(
                            `/api/diagnostic-test/${encodeURIComponent(selectedTestForDetail.test_id)}/schedule`,
                            {
                              method: 'PATCH',
                              body: JSON.stringify({ scheduled_date: newTestDate }),
                            }
                          );
                          const updatedDate = updated?.scheduled_date || `${newTestDate}T09:00:00Z`;
                          setSelectedTestForDetail((prev: any) =>
                            prev ? { ...prev, scheduled_date: updatedDate } : prev
                          );
                          setDiagnosticTests((prev) =>
                            prev.map((t) =>
                              t.test_id === selectedTestForDetail.test_id
                                ? { ...t, scheduled_date: updatedDate }
                                : t
                            )
                          );
                          setEditingTestDate(false);
                        } catch (err: any) {
                          setTestDateError(err?.message || 'Failed to update scheduled date.');
                        } finally {
                          setSavingTestDate(false);
                        }
                      }}
                      className="px-3 py-1.5 rounded-lg bg-purple-600 hover:bg-purple-500 disabled:opacity-50 text-white text-xs font-bold cursor-pointer"
                    >
                      {savingTestDate ? 'Saving…' : 'Save Date'}
                    </button>
                    <button
                      type="button"
                      onClick={() => {
                        setEditingTestDate(false);
                        setTestDateError(null);
                      }}
                      className="px-2.5 py-1.5 rounded-lg bg-slate-800 hover:bg-slate-700 text-slate-300 text-xs cursor-pointer"
                    >
                      Cancel
                    </button>
                    {testDateError && (
                      <div className="w-full text-[11px] text-rose-400">{testDateError}</div>
                    )}
                  </div>
                )}
              </div>
              <div className="flex justify-between py-2 border-b border-slate-800">
                <span className="text-slate-400">Duration &amp; Size:</span>
                <span className="font-bold text-white">180 Minutes · 200 Questions</span>
              </div>
            </div>

            {/* How Student Takes It Explainer */}
            <div className="p-4 rounded-2xl bg-purple-500/10 border border-purple-500/20 text-xs space-y-1.5">
              <div className="font-bold text-purple-300 flex items-center gap-1.5">
                <Clock className="w-4 h-4" /> How your child starts this test:
              </div>
              <p className="text-slate-300 text-[11px] leading-relaxed">
                {activeChild?.name || 'Your child'} can log in to the Student Portal on or after the scheduled date.
                The test is strictly locked before that date. Once unlocked, the student clicks "Start Diagnostic Test" in
                their Tests &amp; CBT dashboard to begin the 3-hour examination.
              </p>
            </div>

            <button
              type="button"
              onClick={() => {
                setSelectedTestForDetail(null);
                setEditingTestDate(false);
                setTestDateError(null);
              }}
              className="w-full py-2.5 rounded-xl bg-slate-800 hover:bg-slate-700 text-white text-xs font-bold cursor-pointer"
            >
              Close Details
            </button>
          </div>
        </div>
      )}
    </div>
  );
};
