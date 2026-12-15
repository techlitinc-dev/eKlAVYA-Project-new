import React, { useCallback, useEffect, useMemo, useState } from 'react';
import {
  BookOpen,
  PlayCircle,
  FileText,
  GraduationCap,
  PenLine,
  RotateCcw,
  Sparkles,
  CheckCircle2,
  Circle,
  Loader2,
  AlertCircle,
  RotateCcw as ResumeIcon,
} from 'lucide-react';
import {
  StudyMaterialItem,
  TopicMaterialSet,
  studyMaterialsApi,
} from '../../../services/studyMaterialsApi';
import { MaterialCard } from './MaterialCard';
import { NotesViewerModal } from './NotesViewerModal';
import { VideoPlayerModal } from './VideoPlayerModal';
import { PdfViewerModal } from './PdfViewerModal';
import { PracticeRunnerModal } from './PracticeRunnerModal';

interface StudyMaterialsPanelProps {
  examType: string;
  subject: string;
  topic: string;
  subtopics: string[];
  studentId: string;
  isParent?: boolean;
}

type Category = 'notes' | 'video' | 'ncert_textbook' | 'ncert_exemplar' | 'practice' | 'revision';

const CATEGORY_META: Record<Category, { label: string; icon: React.ReactNode; accent: string }> = {
  notes: {
    label: 'Study Notes',
    icon: <BookOpen className="w-3.5 h-3.5" />,
    accent: 'text-sky-300 bg-sky-500/15 border-sky-400/25',
  },
  video: {
    label: 'Video Lectures',
    icon: <PlayCircle className="w-3.5 h-3.5" />,
    accent: 'text-rose-300 bg-rose-500/15 border-rose-400/25',
  },
  ncert_textbook: {
    label: 'NCERT Textbook',
    icon: <FileText className="w-3.5 h-3.5" />,
    accent: 'text-emerald-300 bg-emerald-500/15 border-emerald-400/25',
  },
  ncert_exemplar: {
    label: 'NCERT Exemplar',
    icon: <GraduationCap className="w-3.5 h-3.5" />,
    accent: 'text-teal-300 bg-teal-500/15 border-teal-400/25',
  },
  practice: {
    label: 'Practice Questions',
    icon: <PenLine className="w-3.5 h-3.5" />,
    accent: 'text-amber-300 bg-amber-500/15 border-amber-400/25',
  },
  revision: {
    label: 'Revision Materials',
    icon: <RotateCcw className="w-3.5 h-3.5" />,
    accent: 'text-violet-300 bg-violet-500/15 border-violet-400/25',
  },
};

// Two NCERT categories render as one "NCERT" tab.
const TABS: { key: string; label: string; categories: Category[] }[] = [
  { key: 'notes', label: 'Notes', categories: ['notes'] },
  { key: 'video', label: 'Videos', categories: ['video'] },
  { key: 'ncert', label: 'NCERT', categories: ['ncert_textbook', 'ncert_exemplar'] },
  { key: 'practice', label: 'Practice', categories: ['practice'] },
  { key: 'revision', label: 'Revision', categories: ['revision'] },
];

export const StudyMaterialsPanel: React.FC<StudyMaterialsPanelProps> = ({
  examType,
  subject,
  topic,
  subtopics,
  studentId,
  isParent = false,
}) => {
  const [data, setData] = useState<TopicMaterialSet | null>(null);
  const [loading, setLoading] = useState<boolean>(true);
  const [error, setError] = useState<string | null>(null);
  const [activeTab, setActiveTab] = useState<string>('notes');
  const [completed, setCompleted] = useState<Set<string>>(new Set());
  const [openMaterial, setOpenMaterial] = useState<StudyMaterialItem | null>(null);
  const [viewerKind, setViewerKind] = useState<'notes' | 'video' | 'pdf' | 'practice' | null>(null);
  const [openSetId, setOpenSetId] = useState<string | null>(null);

  useEffect(() => {
    let cancelled = false;
    async function load() {
      setLoading(true);
      setError(null);
      try {
        const res = await studyMaterialsApi.resolve(examType, subject, topic, subtopics, studentId);
        if (cancelled) return;
        setData(res.data);
        setCompleted(new Set(res.data.progress.completed_material_ids));
        // open the first non-empty tab by default
        const first = TABS.find((t) =>
          t.categories.some((c) => (res.data.materials[c] || []).length > 0),
        );
        setActiveTab(first ? first.key : 'notes');
      } catch (e: any) {
        if (!cancelled) setError(e?.message || 'Failed to load study materials.');
      } finally {
        if (!cancelled) setLoading(false);
      }
    }
    load();
    return () => {
      cancelled = true;
    };
  }, [examType, subject, topic, studentId]); // eslint-disable-line react-hooks/exhaustive-deps

  const trackView = useCallback(
    (materialId: string) => {
      if (isParent) return;
      studyMaterialsApi.track(studentId, materialId, 'view').catch(() => {});
    },
    [isParent, studentId],
  );

  const handleOpen = useCallback(
    (material: StudyMaterialItem) => {
      if (material.available === false) return;
      trackView(material.material_id);
      if (material.material_type === 'practice') {
        setOpenSetId(material.material_id);
        setViewerKind('practice');
        return;
      }
      setOpenMaterial(material);
      setViewerKind(
        material.material_type === 'video'
          ? 'video'
          : material.material_type === 'notes' || material.material_type === 'revision'
            ? 'notes'
            : 'pdf',
      );
    },
    [trackView],
  );

  const handleToggleComplete = useCallback(
    (material: StudyMaterialItem) => {
      if (isParent) return;
      const isDone = completed.has(material.material_id);
      const action = isDone ? 'uncomplete' : 'complete';
      studyMaterialsApi
        .track(studentId, material.material_id, action)
        .then(() => {
          setCompleted((prev) => {
            const next = new Set(prev);
            if (isDone) next.delete(material.material_id);
            else next.add(material.material_id);
            return next;
          });
          setData((prev) =>
            prev
              ? {
                  ...prev,
                  progress: {
                    ...prev.progress,
                    completed_material_ids: Array.from(
                      isDone
                        ? new Set([...completed].filter((id) => id !== material.material_id))
                        : new Set([...completed, material.material_id]),
                    ),
                    completed_count: isDone ? prev.progress.completed_count - 1 : prev.progress.completed_count + 1,
                    percent: prev.progress.total_count
                      ? Math.round(
                          (100 *
                            (isDone ? prev.progress.completed_count - 1 : prev.progress.completed_count + 1)) /
                            prev.progress.total_count,
                        )
                      : 0,
                  },
                }
              : prev,
          );
        })
        .catch(() => {});
    },
    [completed, isParent, studentId],
  );

  const resumeMaterial = useMemo(() => {
    if (!data?.resume_material_id) return null;
    const lists: StudyMaterialItem[][] = Object.values(data.materials);
    for (const list of lists) {
      const found = list.find((m) => m.material_id === data.resume_material_id);
      if (found) return found;
    }
    return null;
  }, [data]);

  const allUnavailable = useMemo(() => {
    if (!data) return false;
    return TABS.every((t) => t.categories.every((c) => !(data.materials[c] || []).length));
  }, [data]);

  if (loading) {
    return (
      <div className="flex items-center gap-2 text-xs text-[var(--color-text-secondary)] py-3">
        <Loader2 className="w-4 h-4 animate-spin text-[var(--color-primary-variant)]" />
        <span>Loading real study materials for this topic…</span>
      </div>
    );
  }

  if (error) {
    return (
      <div className="flex items-start gap-2 text-xs text-rose-300 bg-rose-500/10 border border-rose-400/25 rounded-xl px-3 py-2.5">
        <AlertCircle className="w-4 h-4 flex-shrink-0 mt-0.5" />
        <span>{error}</span>
      </div>
    );
  }

  if (!data || allUnavailable) {
    return (
      <div className="text-xs text-[var(--color-text-secondary)] bg-[var(--color-glass-surface)] border border-[var(--color-glass-border)] rounded-xl px-3 py-3">
        Material not available yet for “{topic}”. Check back soon — our content team maps fresh
        resources to scheduled topics every week.
      </div>
    );
  }

  const activeTabMeta = TABS.find((t) => t.key === activeTab) || TABS[0];
  const activeMaterials = activeTabMeta.categories.flatMap((c) => data.materials[c] || []);
  const activeUnavailable = activeTabMeta.categories.filter((c) =>
    data.unavailable_categories.includes(c),
  );
  const totalCount = data.progress.total_count;
  const doneCount = completed.size;

  return (
    <div className="space-y-3">
      {/* Header: title + progress + resume */}
      <div className="flex flex-wrap items-center justify-between gap-2">
        <div className="flex items-center gap-2">
          <Sparkles className="w-4 h-4 text-[var(--color-primary-variant)]" />
          <span className="text-xs font-bold text-[var(--color-text-primary)]">
            Recommended Resources
          </span>
          <span className="text-[10px] text-[var(--color-text-secondary)]">
            matched to “{topic}”
          </span>
        </div>
        <div className="flex items-center gap-3">
          {totalCount > 0 && (
            <div className="flex items-center gap-1.5">
              <div className="w-24 h-1.5 rounded-full bg-[var(--color-glass-surface-strong)] overflow-hidden">
                <div
                  className="h-full rounded-full bg-[var(--color-primary)] transition-all"
                  style={{ width: `${Math.min(100, (doneCount / totalCount) * 100)}%` }}
                />
              </div>
              <span className="text-[10px] font-bold text-[var(--color-text-secondary)]">
                {doneCount}/{totalCount}
              </span>
            </div>
          )}
          {resumeMaterial && (
            <button
              onClick={() => handleOpen(resumeMaterial)}
              className="flex items-center gap-1 px-2.5 py-1 rounded-lg text-[10px] font-bold bg-[var(--color-primary)]/20 text-[var(--color-primary-variant)] border border-[var(--color-primary)]/30 hover:bg-[var(--color-primary)]/30 transition-colors cursor-pointer"
            >
              <ResumeIcon className="w-3 h-3" />
              Resume
            </button>
          )}
        </div>
      </div>

      {/* Tabs */}
      <div className="flex flex-wrap gap-1.5">
        {TABS.map((tab) => {
          const count = tab.categories.reduce(
            (acc, c) => acc + (data.materials[c] || []).length,
            0,
          );
          const unavailable = tab.categories.every((c) => data.unavailable_categories.includes(c));
          if (count === 0 && !unavailable) return null;
          const isActive = tab.key === activeTab;
          return (
            <button
              key={tab.key}
              onClick={() => setActiveTab(tab.key)}
              className={`flex items-center gap-1.5 px-3 py-1.5 rounded-xl text-[11px] font-bold border transition-all cursor-pointer ${
                isActive
                  ? 'bg-[var(--color-primary)]/25 text-white border-[var(--color-primary)]/50'
                  : 'bg-[var(--color-glass-surface)] text-[var(--color-text-secondary)] border-[var(--color-glass-border)] hover:bg-[var(--color-pressed-overlay)]'
              }`}
            >
              {tab.label}
              <span
                className={`px-1.5 rounded-full text-[9px] font-extrabold ${
                  isActive ? 'bg-[var(--color-primary)]/20 text-white' : 'bg-[var(--color-glass-surface-strong)] text-[var(--color-text-secondary)]'
                }`}
              >
                {count}
              </span>
            </button>
          );
        })}
      </div>

      {/* Material cards */}
      {activeMaterials.length > 0 && (
        <div className="grid grid-cols-1 gap-2.5">
          {activeMaterials.map((m) => (
            <MaterialCard
              key={m.material_id}
              material={m}
              categoryMeta={CATEGORY_META[m.material_type as Category] || CATEGORY_META.notes}
              completed={completed.has(m.material_id)}
              isParent={isParent}
              onOpen={() => handleOpen(m)}
              onToggleComplete={() => handleToggleComplete(m)}
            />
          ))}
        </div>
      )}

      {/* Honest "not available yet" placeholders */}
      {activeMaterials.length === 0 &&
        activeUnavailable.map((cat) => (
          <div
            key={cat}
            className="flex items-center gap-2 text-[11px] text-[var(--color-text-secondary)] bg-[var(--color-glass-surface)] border border-dashed border-[var(--color-glass-border)] rounded-xl px-3 py-3"
          >
            <AlertCircle className="w-3.5 h-3.5 text-[var(--color-warning)]" />
            {CATEGORY_META[cat].label} — Material not available yet for this topic.
          </div>
        ))}

      {/* Viewers */}
      {openMaterial && viewerKind === 'notes' && (
        <NotesViewerModal
          material={openMaterial}
          isParent={isParent}
          onClose={() => {
            setOpenMaterial(null);
            setViewerKind(null);
          }}
        />
      )}
      {openMaterial && viewerKind === 'video' && (
        <VideoPlayerModal
          material={openMaterial}
          onClose={() => {
            setOpenMaterial(null);
            setViewerKind(null);
          }}
        />
      )}
      {openMaterial && viewerKind === 'pdf' && (
        <PdfViewerModal
          material={openMaterial}
          onClose={() => {
            setOpenMaterial(null);
            setViewerKind(null);
          }}
        />
      )}
      {viewerKind === 'practice' && openSetId && (
        <PracticeRunnerModal
          setId={openSetId}
          sets={data.practice_sets}
          onClose={() => {
            setOpenSetId(null);
            setViewerKind(null);
          }}
        />
      )}
    </div>
  );
};

export default StudyMaterialsPanel;
