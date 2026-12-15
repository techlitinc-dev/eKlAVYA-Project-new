import React, { useState } from 'react';
import { CheckCircle2, Circle } from 'lucide-react';
import ModalShell from './ModalShell';
import { LatexRenderer } from '../../LatexRenderer';
import { StudyMaterialItem, studyMaterialsApi } from '../../../services/studyMaterialsApi';

interface NotesViewerModalProps {
  material: StudyMaterialItem;
  isParent?: boolean;
  studentId?: string;
  onClose: () => void;
}

export const NotesViewerModal: React.FC<NotesViewerModalProps> = ({
  material,
  isParent = false,
  studentId,
  onClose,
}) => {
  const [completed, setCompleted] = useState<boolean>(false);
  const [marking, setMarking] = useState<boolean>(false);

  const markComplete = async () => {
    if (!studentId || isParent || marking) return;
    setMarking(true);
    try {
      await studyMaterialsApi.track(studentId, material.material_id, 'complete');
      setCompleted(true);
    } catch {
      // silent: completion is best-effort in the viewer
    } finally {
      setMarking(false);
    }
  };

  return (
    <ModalShell
      title={material.title}
      subtitle={`${material.source_name} • ${material.subject}`}
      onClose={onClose}
      wide
    >
      <div className="space-y-4">
        {material.content ? (
          <div className="rounded-2xl bg-[var(--color-glass-surface)] border border-[var(--color-glass-border)] p-5">
            <LatexRenderer
              content={material.content}
              className="text-[13px] leading-7 text-[var(--color-text-primary)] space-y-3 [&_h3]:text-[var(--color-primary-variant)] [&_h4]:text-sky-300"
            />
          </div>
        ) : (
          <p className="text-xs text-[var(--color-text-secondary)]">
            No inline content available for this material.
          </p>
        )}

        {material.license_note && (
          <p className="text-[10px] text-[var(--color-text-disabled)]">{material.license_note}</p>
        )}

        {!isParent && studentId && (
          <div className="flex items-center justify-end gap-2 pt-1">
            <button
              onClick={markComplete}
              disabled={marking || completed}
              className={`flex items-center gap-1.5 px-4 py-2 rounded-xl text-[11px] font-extrabold transition-all cursor-pointer ${
                completed
                  ? 'bg-emerald-500/20 text-emerald-300 border border-emerald-400/30'
                  : 'bg-[var(--color-primary)] text-white hover:bg-[var(--color-primary-variant)] hover:text-[var(--color-glass-bg-gradient-start)]'
              }`}
            >
              {completed ? (
                <CheckCircle2 className="w-4 h-4" />
              ) : (
                <Circle className="w-4 h-4" />
              )}
              {completed ? 'Completed' : 'Mark as completed'}
            </button>
          </div>
        )}
      </div>
    </ModalShell>
  );
};

export default NotesViewerModal;
