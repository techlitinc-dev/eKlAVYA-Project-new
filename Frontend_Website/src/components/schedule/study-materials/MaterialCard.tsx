import React from 'react';
import {
  Clock,
  ExternalLink,
  AlertCircle,
  CheckCircle2,
  Circle,
  Download,
} from 'lucide-react';
import { StudyMaterialItem } from '../../../services/studyMaterialsApi';

interface MaterialCardProps {
  material: StudyMaterialItem;
  categoryMeta: { label: string; icon: React.ReactNode; accent: string };
  completed: boolean;
  isParent: boolean;
  onOpen: () => void;
  onToggleComplete: () => void;
}

const ACTION_LABEL: Record<string, string> = {
  notes: 'Read',
  revision: 'Read',
  video: 'Watch',
  practice: 'Practice',
  ncert_textbook: 'View PDF',
  ncert_exemplar: 'Open',
};

const DIFFICULTY_BADGE: Record<string, string> = {
  easy: 'bg-emerald-500/15 text-emerald-300 border-emerald-400/25',
  medium: 'bg-amber-500/15 text-amber-300 border-amber-400/25',
  hard: 'bg-rose-500/15 text-rose-300 border-rose-400/25',
};

export const MaterialCard: React.FC<MaterialCardProps> = ({
  material,
  categoryMeta,
  completed,
  isParent,
  onOpen,
  onToggleComplete,
}) => {
  const unavailable = material.available === false;
  const action = ACTION_LABEL[material.material_type] || 'Open';

  return (
    <div
      className={`rounded-2xl border bg-[var(--color-glass-surface)] p-3.5 transition-all ${
        unavailable
          ? 'border-[var(--color-glass-border)] opacity-70'
          : 'border-[var(--color-glass-border)] hover:border-[var(--color-primary)]/40 hover:bg-[var(--color-glass-surface-strong)]'
      }`}
    >
      <div className="flex items-start gap-3">
        {/* completion toggle */}
        {!isParent && (
          <button
            onClick={onToggleComplete}
            title={completed ? 'Mark as not completed' : 'Mark as completed'}
            className="mt-0.5 flex-shrink-0 cursor-pointer text-[var(--color-success)] hover:opacity-80"
          >
            {completed ? (
              <CheckCircle2 className="w-5 h-5" />
            ) : (
              <Circle className="w-5 h-5 text-white/25 hover:text-[var(--color-success)]" />
            )}
          </button>
        )}

        <div className="flex-1 min-w-0">
          <div className="flex flex-wrap items-center gap-1.5 mb-1">
            <span
              className={`inline-flex items-center gap-1 px-2 py-0.5 rounded-full text-[9px] font-extrabold uppercase tracking-wide border ${categoryMeta.accent}`}
            >
              {categoryMeta.icon}
              {categoryMeta.label}
            </span>
            {material.difficulty && (
              <span
                className={`px-1.5 py-0.5 rounded-full text-[9px] font-bold border ${DIFFICULTY_BADGE[material.difficulty]}`}
              >
                {material.difficulty}
              </span>
            )}
            {material.duration_min != null && (
              <span className="inline-flex items-center gap-1 px-1.5 py-0.5 rounded-full text-[9px] font-bold bg-[var(--color-glass-surface-strong)] text-[var(--color-text-secondary)]">
                <Clock className="w-3 h-3" />
                {material.duration_min >= 60
                  ? `${Math.floor(material.duration_min / 60)}h ${material.duration_min % 60}m`
                  : `${material.duration_min}m`}
              </span>
            )}
            {completed && (
              <span className="px-1.5 py-0.5 rounded-full text-[9px] font-extrabold bg-emerald-500/15 text-emerald-300 border border-emerald-400/25">
                COMPLETED
              </span>
            )}
          </div>

          <h4 className="text-xs font-bold text-white leading-snug">{material.title}</h4>
          {material.description && (
            <p className="text-[11px] text-[var(--color-text-secondary)] mt-1 leading-relaxed line-clamp-2">
              {material.description}
            </p>
          )}
          <div className="flex flex-wrap items-center gap-x-3 gap-y-1 mt-1.5">
            <span className="text-[10px] text-[var(--color-text-disabled)]">
              Source: {material.source_name}
            </span>
            {material.ncert_class != null && (
              <span className="text-[10px] text-[var(--color-text-disabled)]">
                NCERT Class {material.ncert_class} • Chapter {material.ncert_chapter_no}
              </span>
            )}
            {material.question_count != null && material.question_count > 0 && (
              <span className="text-[10px] text-[var(--color-text-disabled)]">
                {material.question_count} questions
              </span>
            )}
          </div>
        </div>

        {/* actions */}
        <div className="flex flex-col items-end gap-1.5 flex-shrink-0">
          {unavailable ? (
            <span className="inline-flex items-center gap-1 px-2.5 py-1.5 rounded-xl text-[10px] font-bold bg-[var(--color-glass-surface)] text-[var(--color-warning)] border border-[var(--color-warning)]/30">
              <AlertCircle className="w-3.5 h-3.5" />
              Material not available yet
            </span>
          ) : (
            <button
              onClick={onOpen}
              className="inline-flex items-center gap-1.5 px-3.5 py-1.5 rounded-xl text-[11px] font-extrabold bg-[var(--color-primary)] text-white hover:bg-[var(--color-primary-variant)] hover:text-[var(--color-glass-bg-gradient-start)] transition-all cursor-pointer shadow-lg shadow-[var(--color-primary)]/20"
            >
              {action}
              {material.source_url && material.material_type !== 'practice' && (
                <ExternalLink className="w-3 h-3" />
              )}
            </button>
          )}
          {material.source_url && (
            <a
              href={material.source_url}
              target="_blank"
              rel="noopener noreferrer"
              onClick={(e) => unavailable && e.preventDefault()}
              className={`inline-flex items-center gap-1 text-[10px] font-bold ${
                unavailable
                  ? 'text-[var(--color-text-disabled)] cursor-not-allowed'
                  : 'text-[var(--color-primary-variant)] hover:underline'
              }`}
            >
              {material.material_type === 'video' ? 'Open on YouTube' : 'Official source'}
              <ExternalLink className="w-3 h-3" />
            </a>
          )}
          {material.material_type === 'ncert_textbook' && !unavailable && (
            <a
              href={material.source_url || '#'}
              target="_blank"
              rel="noopener noreferrer"
              download
              className="inline-flex items-center gap-1 text-[10px] font-bold text-[var(--color-text-secondary)] hover:text-white"
            >
              <Download className="w-3 h-3" />
              Download
            </a>
          )}
        </div>
      </div>
    </div>
  );
};

export default MaterialCard;
