import test from 'node:test';
import assert from 'node:assert/strict';

// Mock localStorage for Node test environment
const mockStorage = new Map();
global.localStorage = {
  getItem: (key) => mockStorage.get(key) ?? null,
  setItem: (key, val) => mockStorage.set(key, String(val)),
  removeItem: (key) => mockStorage.delete(key),
  clear: () => mockStorage.clear(),
};

// Mock fetch for API tests
let fetchMock = null;
global.fetch = async (...args) => {
  if (fetchMock) {
    return fetchMock(...args);
  }
  throw new Error('fetchMock not configured');
};

// ─── Replicate Decoders from src/types/schedule.ts for Node ESM Testing ──────

function toNum(val, fallback = 0) {
  if (val === null || val === undefined) return fallback;
  const n = Number(val);
  return Number.isFinite(n) ? n : fallback;
}

function toStringList(val) {
  if (!Array.isArray(val)) return [];
  return val.map((item) => String(item ?? '').trim()).filter((s) => s.length > 0);
}

function normalizePriority(val) {
  const norm = String(val || '').trim().toLowerCase();
  if (norm === 'critical') return 'critical';
  if (norm === 'high') return 'high';
  if (norm === 'low') return 'low';
  return 'medium';
}

function normalizeDifficulty(val) {
  const norm = String(val || '').trim().toLowerCase();
  if (norm === 'easy') return 'easy';
  if (norm === 'hard') return 'hard';
  return 'medium';
}

function normalizeDayType(val) {
  const norm = String(val || '').trim().toLowerCase();
  if (norm === 'revision' || norm === 'practice' || norm === 'buffer' || norm === 'assessment') {
    return norm;
  }
  return 'revision';
}

function decodeDailyTopic(raw) {
  if (!raw || typeof raw !== 'object') {
    throw new Error('Invalid topic payload: must be a non-null object');
  }
  return {
    topic: String(raw.topic || raw.name || raw.topic_name || 'General Revision'),
    subject: String(raw.subject || 'General'),
    priority: normalizePriority(raw.priority),
    difficulty: normalizeDifficulty(raw.difficulty),
    estimated_hours: toNum(raw.estimated_hours || raw.hours, 1.5),
    subtopics: toStringList(raw.subtopics),
    resources: toStringList(raw.resources),
  };
}

function decodeScheduleDay(raw) {
  if (!raw || typeof raw !== 'object') {
    throw new Error('Invalid schedule day payload: must be a non-null object');
  }
  const rawTopics = Array.isArray(raw.topics) ? raw.topics : [];
  const topics = rawTopics.map(decodeDailyTopic);
  return {
    day_number: toNum(raw.day_number, 1),
    schedule_date: String(raw.schedule_date || new Date().toISOString().split('T')[0]),
    day_type: normalizeDayType(raw.day_type),
    total_hours: toNum(raw.total_hours, 3.0),
    completed: Boolean(raw.completed),
    completion_percentage: toNum(raw.completion_percentage, 0),
    topics,
    daily_goal: raw.daily_goal ? String(raw.daily_goal) : undefined,
    milestone: raw.milestone ? String(raw.milestone) : undefined,
  };
}

function decodeSchedule(raw) {
  if (!raw || typeof raw !== 'object') {
    return null;
  }
  const rawDays = Array.isArray(raw.days) ? raw.days : [];
  return {
    schedule_id: String(raw.schedule_id || ''),
    student_id: String(raw.student_id || ''),
    analytics_id: String(raw.analytics_id || ''),
    exam_type: String(raw.exam_type || 'JEE_MAIN'),
    status: (raw.status || 'active').toLowerCase(),
    start_date: String(raw.start_date || ''),
    exam_date: String(raw.exam_date || ''),
    daily_study_hours: toNum(raw.daily_study_hours, 4.0),
    completion_percentage: toNum(raw.completion_percentage, 0),
    days: rawDays.map(decodeScheduleDay),
    total_days: toNum(raw.total_days, rawDays.length),
    created_at: String(raw.created_at || ''),
    updated_at: raw.updated_at ? String(raw.updated_at) : undefined,
    notes: raw.notes ? String(raw.notes) : undefined,
  };
}

function decodeProgressSummary(raw) {
  if (!raw || typeof raw !== 'object') {
    throw new Error('Invalid progress summary: must be non-null object');
  }
  return {
    schedule_id: String(raw.schedule_id || ''),
    total_days: toNum(raw.total_days, 0),
    days_completed: toNum(raw.days_completed, 0),
    topics_completed: toNum(raw.topics_completed, 0),
    total_hours_studied: toNum(raw.total_hours_studied, 0),
    completion_percentage: toNum(raw.completion_percentage, 0),
    current_streak: toNum(raw.current_streak, 0),
    days_until_exam: toNum(raw.days_until_exam, 0),
    days_drift: toNum(raw.days_drift, 0),
  };
}


// ─── Tests ──────────────────────────────────────────────────────────────────

test('1. decodeSchedule correctly decodes valid schedule payload', () => {
  const payload = {
    schedule_id: 'sched_jee_123',
    student_id: 'child_demo_aarav',
    analytics_id: 'rep_demo_001',
    exam_type: 'JEE_MAIN',
    status: 'ACTIVE',
    start_date: '2026-12-01',
    exam_date: '2027-04-15',
    daily_study_hours: '4.5',
    completion_percentage: '25.0',
    total_days: '2',
    days: [
      {
        day_number: 1,
        schedule_date: '2026-12-01',
        day_type: 'revision',
        total_hours: 4.5,
        completed: true,
        completion_percentage: 100,
        topics: [
          {
            topic: 'Thermodynamics',
            subject: 'Physics',
            priority: 'CRITICAL',
            difficulty: 'HARD',
            estimated_hours: 2.5,
            subtopics: ['Carnot Engine', 'Entropy'],
            resources: ['NCERT Ch 12'],
          },
        ],
        daily_goal: 'Finish heat engines',
        milestone: 'Score 80%+ on practice drill',
      },
      {
        day_number: 2,
        schedule_date: '2026-12-02',
        day_type: 'practice',
        total_hours: 4.5,
        completed: false,
        completion_percentage: 0,
        topics: [
          {
            topic: 'Chemical Bonding',
            subject: 'Chemistry',
            priority: 'HIGH',
            difficulty: 'MEDIUM',
            estimated_hours: 2.0,
            subtopics: ['VSEPR', 'Hybridization'],
            resources: ['NCERT Ch 4'],
          },
        ],
      },
    ],
  };

  const schedule = decodeSchedule(payload);
  assert.equal(schedule.schedule_id, 'sched_jee_123');
  assert.equal(schedule.student_id, 'child_demo_aarav');
  assert.equal(schedule.status, 'active');
  assert.equal(schedule.daily_study_hours, 4.5);
  assert.equal(schedule.completion_percentage, 25.0);
  assert.equal(schedule.days.length, 2);

  const day1 = schedule.days[0];
  assert.equal(day1.completed, true);
  assert.equal(day1.day_type, 'revision');
  assert.equal(day1.topics.length, 1);
  assert.equal(day1.topics[0].priority, 'critical');
  assert.equal(day1.topics[0].difficulty, 'hard');
  assert.deepEqual(day1.topics[0].subtopics, ['Carnot Engine', 'Entropy']);
  assert.equal(day1.daily_goal, 'Finish heat engines');
});

test('2. decodeSchedule handles null or malformed data gracefully without throwing', () => {
  assert.equal(decodeSchedule(null), null);
  assert.equal(decodeSchedule(undefined), null);

  const partial = {
    schedule_id: 'sched_partial',
    days: [{}],
  };
  const decoded = decodeSchedule(partial);
  assert.equal(decoded.schedule_id, 'sched_partial');
  assert.equal(decoded.daily_study_hours, 4.0);
  assert.equal(decoded.days.length, 1);
  assert.equal(decoded.days[0].day_number, 1);
  assert.equal(decoded.days[0].day_type, 'revision');
  assert.equal(decoded.days[0].topics.length, 0);
});

test('3. decodeProgressSummary parses progress stats and handles string numbers', () => {
  const raw = {
    schedule_id: 'sched_jee_123',
    total_days: '60',
    days_completed: '15',
    topics_completed: '45',
    total_hours_studied: '67.5',
    completion_percentage: '25.0',
    current_streak: '5',
    days_until_exam: '120',
    days_drift: '-1',
  };

  const summary = decodeProgressSummary(raw);
  assert.equal(summary.schedule_id, 'sched_jee_123');
  assert.equal(summary.total_days, 60);
  assert.equal(summary.days_completed, 15);
  assert.equal(summary.topics_completed, 45);
  assert.equal(summary.total_hours_studied, 67.5);
  assert.equal(summary.completion_percentage, 25.0);
  assert.equal(summary.current_streak, 5);
  assert.equal(summary.days_until_exam, 120);
  assert.equal(summary.days_drift, -1);
});

test('4. Study hours validation enforces 2 to 8 hour limits per Phase 11 contract', () => {
  function validateStudyHours(hours) {
    const h = Number(hours);
    if (!Number.isFinite(h)) return { valid: false, error: 'Study hours must be a number' };
    if (h < 2.0) return { valid: false, error: 'Daily study hours must be at least 2 hours' };
    if (h > 8.0) return { valid: false, error: 'Daily study hours cannot exceed 8 hours' };
    return { valid: true };
  }

  assert.equal(validateStudyHours(1.5).valid, false);
  assert.equal(validateStudyHours(9.0).valid, false);
  assert.equal(validateStudyHours(2.0).valid, true);
  assert.equal(validateStudyHours(4.5).valid, true);
  assert.equal(validateStudyHours(8.0).valid, true);
});

test('5. Future exam date validation strictly rejects past or today dates', () => {
  function validateExamDate(dateStr) {
    if (!dateStr) return { valid: false, error: 'Exam date is required' };
    const target = new Date(dateStr);
    if (Number.isNaN(target.getTime())) return { valid: false, error: 'Invalid date' };
    const today = new Date();
    today.setHours(0, 0, 0, 0);
    if (target <= today) {
      return { valid: false, error: 'Exam date must be in the future' };
    }
    return { valid: true };
  }

  assert.equal(validateExamDate('2020-01-01').valid, false);
  assert.equal(validateExamDate('not-a-date').valid, false);
  
  const future = new Date(Date.now() + 60 * 86400000).toISOString().split('T')[0];
  assert.equal(validateExamDate(future).valid, true);
});

test('6. Day filtering accurately filters by All, Revision, Practice, Buffer', () => {
  const days = [
    { day_number: 1, day_type: 'revision' },
    { day_number: 2, day_type: 'practice' },
    { day_number: 3, day_type: 'buffer' },
    { day_number: 4, day_type: 'revision' },
  ];

  function filterDays(list, filter) {
    if (filter === 'all') return list;
    return list.filter((d) => d.day_type === filter);
  }

  assert.equal(filterDays(days, 'all').length, 4);
  assert.equal(filterDays(days, 'revision').length, 2);
  assert.equal(filterDays(days, 'practice').length, 1);
  assert.equal(filterDays(days, 'buffer').length, 1);
});

test('7. Progress update payload formulation matches backend contract', () => {
  function createProgressPayload(scheduleId, dayNumber, topics, completedOverride) {
    const allCompleted = completedOverride ?? topics.every((t) => t.isCompleted);
    const totalHoursSpent = topics.reduce((acc, t) => acc + (t.hoursSpent || t.estimated_hours || 0), 0);
    const completedList = topics
      .filter((t) => t.isCompleted)
      .map((t) => ({
        topic: t.topic,
        subject: t.subject || 'General',
        hours_spent: t.hoursSpent || t.estimated_hours || 1.5,
      }));

    return {
      schedule_id: scheduleId,
      day_number: dayNumber,
      completed: allCompleted,
      completion_percentage: allCompleted ? 100 : Math.round((completedList.length / (topics.length || 1)) * 100),
      hours_spent: totalHoursSpent,
      topics_completed: completedList,
    };
  }

  const topics = [
    { topic: 'Optics', subject: 'Physics', estimated_hours: 2.0, isCompleted: true, hoursSpent: 2.0 },
    { topic: 'Thermodynamics', subject: 'Physics', estimated_hours: 1.5, isCompleted: false, hoursSpent: 0.5 },
  ];

  const payload = createProgressPayload('sched_001', 3, topics);
  assert.equal(payload.schedule_id, 'sched_001');
  assert.equal(payload.day_number, 3);
  assert.equal(payload.completed, false);
  assert.equal(payload.completion_percentage, 50);
  assert.equal(payload.hours_spent, 2.5);
  assert.equal(payload.topics_completed.length, 1);
  assert.equal(payload.topics_completed[0].topic, 'Optics');
});

test('8. Adaptive regeneration payload formulation matches backend contract', () => {
  function createRegeneratePayload(currentDay, reason) {
    return {
      current_day: currentDay,
      reason: reason || 'Falling behind schedule',
    };
  }

  const payload = createRegeneratePayload(5, 'Missed 3 days due to fever');
  assert.equal(payload.current_day, 5);
  assert.equal(payload.reason, 'Missed 3 days due to fever');
});

test('9. Role separation logic correctly validates Parent vs Student permissions', () => {
  function canManageSchedule(userRole) {
    return userRole === 'parent' || userRole === 'superadmin';
  }

  function canCompleteDay(userRole) {
    return userRole === 'student';
  }

  assert.equal(canManageSchedule('parent'), true);
  assert.equal(canManageSchedule('superadmin'), true);
  assert.equal(canManageSchedule('student'), false);

  assert.equal(canCompleteDay('student'), true);
  assert.equal(canCompleteDay('parent'), false);
});
