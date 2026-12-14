/**
 * Study Materials API client
 *
 * Powers the Recommended Resources section of the Student Study Schedule
 * page. All content is resolved dynamically by the backend against the
 * scheduled topic — never hardcoded here.
 */

import { apiFetch } from '../lib/api';

export interface PracticeOption {
  key: string;
  html: string;
}

export interface PracticeQuestion {
  question_id: string;
  question_html: string;
  question_type: 'MCQ' | 'NUMERICAL';
  options: PracticeOption[];
  difficulty: 'easy' | 'medium' | 'hard';
  source_exam: string;
  source_year?: number | null;
}

export interface PracticeSet {
  set_id: string;
  title: string;
  description: string;
  question_count: number;
  original_questions: PracticeQuestion[];
  pyq_questions: PracticeQuestion[];
}

export interface StudyMaterialItem {
  material_id: string;
  material_type: 'notes' | 'video' | 'ncert_textbook' | 'ncert_exemplar' | 'practice' | 'revision';
  title: string;
  description: string;
  subject: string;
  chapter: string;
  topic: string;
  source_name: string;
  source_url?: string | null;
  content_format?: 'markdown' | null;
  content?: string | null;
  duration_min?: number | null;
  difficulty?: 'easy' | 'medium' | 'hard' | null;
  ncert_class?: number | null;
  ncert_chapter_no?: number | null;
  ncert_chapter_title?: string | null;
  question_count?: number | null;
  license_note?: string | null;
  available?: boolean;
  verified?: boolean;
}

export interface TopicMaterialSet {
  exam_type: string;
  subject: string;
  topic: string;
  matched_topics: string[];
  materials: Record<string, StudyMaterialItem[]>;
  practice_sets: PracticeSet[];
  unavailable_categories: string[];
  progress: {
    completed_material_ids: string[];
    completed_count: number;
    total_count: number;
    percent: number;
  };
  resume_material_id?: string | null;
}

export interface GradedResult {
  question_id: string;
  question_html: string;
  given_answer: string | number;
  correct_option?: string | null;
  numerical_answer?: string | null;
  is_correct: boolean;
  solution_html: string;
}

export interface PracticeGrade {
  set_id: string;
  total: number;
  correct: number;
  score_percent: number;
  results: GradedResult[];
}

export const studyMaterialsApi = {
  resolve: (
    examType: string,
    subject: string,
    topic: string,
    subtopics: string[],
    studentId: string,
  ): Promise<{ success: boolean; data: TopicMaterialSet }> => {
    const params = new URLSearchParams({
      exam_type: examType,
      subject,
      topic,
      student_id: studentId,
    });
    subtopics.forEach((s) => params.append('subtopics', s));
    return apiFetch(`/api/study-materials/resolve?${params.toString()}`);
  },

  track: (
    studentId: string,
    materialId: string,
    action: 'view' | 'complete' | 'uncomplete',
    timeSpentMin = 0,
  ): Promise<{ success: boolean; data: any }> =>
    apiFetch('/api/study-materials/progress', {
      method: 'POST',
      body: JSON.stringify({
        student_id: studentId,
        material_id: materialId,
        action,
        time_spent_min: timeSpentMin,
      }),
    }),

  submitPractice: (setId: string, answers: Record<string, string>): Promise<{ success: boolean; data: PracticeGrade }> =>
    apiFetch(`/api/study-materials/practice/${encodeURIComponent(setId)}/submit`, {
      method: 'POST',
      body: JSON.stringify({ answers }),
    }),
};

/** Extract a YouTube embed id from a watch URL, if present. */
export function youtubeEmbedUrl(sourceUrl?: string | null): string | null {
  if (!sourceUrl) return null;
  const m = sourceUrl.match(/(?:youtube\.com\/watch\?v=|youtu\.be\/)([\w-]{6,20})/);
  return m ? `https://www.youtube-nocookie.com/embed/${m[1]}` : null;
}
