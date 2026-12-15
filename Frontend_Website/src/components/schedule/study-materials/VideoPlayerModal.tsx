import React from 'react';
import { ExternalLink, AlertCircle } from 'lucide-react';
import ModalShell from './ModalShell';
import { StudyMaterialItem, youtubeEmbedUrl } from '../../../services/studyMaterialsApi';

interface VideoPlayerModalProps {
  material: StudyMaterialItem;
  onClose: () => void;
}

export const VideoPlayerModal: React.FC<VideoPlayerModalProps> = ({ material, onClose }) => {
  const embed = youtubeEmbedUrl(material.source_url);
  const unavailable = material.available === false;

  return (
    <ModalShell
      title={material.title}
      subtitle={`${material.source_name}${material.duration_min ? ` • ${material.duration_min} min` : ''}`}
      onClose={onClose}
      wide
    >
      <div className="space-y-3">
        {unavailable ? (
          <div className="flex flex-col items-center justify-center gap-3 rounded-2xl border border-dashed border-[var(--color-warning)]/40 bg-[var(--color-warning)]/5 p-10 text-center">
            <AlertCircle className="w-8 h-8 text-[var(--color-warning)]" />
            <p className="text-xs text-[var(--color-text-secondary)] max-w-sm">
              Material not available yet — this video could not be reached from our servers. It may
              still open directly on the publisher's site.
            </p>
            {material.source_url && (
              <a
                href={material.source_url}
                target="_blank"
                rel="noopener noreferrer"
                className="inline-flex items-center gap-1.5 px-4 py-2 rounded-xl text-[11px] font-extrabold bg-[var(--color-primary)] text-white hover:bg-[var(--color-primary-variant)] hover:text-[var(--color-glass-bg-gradient-start)] transition-all"
              >
                Try opening on YouTube
                <ExternalLink className="w-3.5 h-3.5" />
              </a>
            )}
          </div>
        ) : embed ? (
          <div className="relative w-full rounded-2xl overflow-hidden border border-[var(--color-glass-border)] bg-[var(--color-glass-surface-strong)] aspect-video">
            <iframe
              src={embed}
              title={material.title}
              className="absolute inset-0 w-full h-full"
              allow="accelerometer; autoplay; clipboard-write; encrypted-media; gyroscope; picture-in-picture"
              allowFullScreen
            />
          </div>
        ) : (
          <div className="flex flex-col items-center gap-3 rounded-2xl border border-[var(--color-glass-border)] bg-[var(--color-glass-surface)] p-8 text-center">
            <p className="text-xs text-[var(--color-text-secondary)]">
              This video cannot be embedded here, but you can watch it on the publisher's site.
            </p>
            <a
              href={material.source_url || '#'}
              target="_blank"
              rel="noopener noreferrer"
              className="inline-flex items-center gap-1.5 px-4 py-2 rounded-xl text-[11px] font-extrabold bg-[var(--color-primary)] text-white hover:bg-[var(--color-primary-variant)] hover:text-[var(--color-glass-bg-gradient-start)] transition-all"
            >
              Watch on {material.source_name}
              <ExternalLink className="w-3.5 h-3.5" />
            </a>
          </div>
        )}
        <p className="text-[10px] text-[var(--color-text-disabled)]">
          {material.license_note || 'Video content belongs to its publisher and is streamed via YouTube.'}
        </p>
      </div>
    </ModalShell>
  );
};

export default VideoPlayerModal;
