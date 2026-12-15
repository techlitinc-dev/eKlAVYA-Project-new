import React, { useState } from 'react';
import { Download, ExternalLink, AlertCircle } from 'lucide-react';
import ModalShell from './ModalShell';
import { StudyMaterialItem } from '../../../services/studyMaterialsApi';

interface PdfViewerModalProps {
  material: StudyMaterialItem;
  onClose: () => void;
}

export const PdfViewerModal: React.FC<PdfViewerModalProps> = ({ material, onClose }) => {
  const [loadFailed, setLoadFailed] = useState<boolean>(false);
  const unavailable = material.available === false || loadFailed;
  const url = material.source_url || '';

  return (
    <ModalShell
      title={material.title}
      subtitle={`${material.source_name}${material.ncert_class ? ` • Official NCERT Class ${material.ncert_class} document` : ''}`}
      onClose={onClose}
      wide
    >
      <div className="space-y-3">
        {!unavailable ? (
          <div className="relative w-full rounded-2xl overflow-hidden border border-[var(--color-glass-border)] bg-white aspect-[3/4] max-h-[62vh]">
            <iframe
              src={url}
              title={material.title}
              className="absolute inset-0 w-full h-full"
              onError={() => setLoadFailed(true)}
            />
          </div>
        ) : (
          <div className="flex flex-col items-center justify-center gap-3 rounded-2xl border border-dashed border-[var(--color-warning)]/40 bg-[var(--color-warning)]/5 p-10 text-center">
            <AlertCircle className="w-8 h-8 text-[var(--color-warning)]" />
            <p className="text-xs text-[var(--color-text-secondary)] max-w-sm">
              Material not available yet — the document could not be opened from our network. It
              may still be reachable on the official site.
            </p>
          </div>
        )}

        <div className="flex flex-wrap items-center justify-between gap-2">
          <p className="text-[10px] text-[var(--color-text-disabled)]">
            {material.license_note || 'Document belongs to its publisher.'}
          </p>
          <div className="flex items-center gap-2">
            <a
              href={url}
              target="_blank"
              rel="noopener noreferrer"
              className="inline-flex items-center gap-1.5 px-3 py-1.5 rounded-xl text-[10px] font-extrabold bg-[var(--color-glass-surface-strong)] text-white hover:bg-[var(--color-glass-surface-strong)] transition-all"
            >
              Open in new tab
              <ExternalLink className="w-3 h-3" />
            </a>
            <a
              href={url}
              target="_blank"
              rel="noopener noreferrer"
              className="inline-flex items-center gap-1.5 px-3 py-1.5 rounded-xl text-[10px] font-extrabold bg-[var(--color-primary)] text-white hover:bg-[var(--color-primary-variant)] hover:text-[var(--color-glass-bg-gradient-start)] transition-all"
            >
              Download
              <Download className="w-3 h-3" />
            </a>
          </div>
        </div>
      </div>
    </ModalShell>
  );
};

export default PdfViewerModal;
