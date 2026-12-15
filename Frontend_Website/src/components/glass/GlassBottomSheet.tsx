import React, { useEffect, useRef } from 'react';
import { X } from 'lucide-react';

export interface GlassBottomSheetProps {
  isOpen: boolean;
  onClose: () => void;
  title?: string;
  children: React.ReactNode;
  showDragHandle?: boolean;
}

export const GlassBottomSheet: React.FC<GlassBottomSheetProps> = ({
  isOpen,
  onClose,
  title,
  children,
  showDragHandle = true,
}) => {
  const sheetRef = useRef<HTMLDivElement>(null);
  const previouslyFocusedElement = useRef<HTMLElement | null>(null);

  useEffect(() => {
    if (isOpen) {
      previouslyFocusedElement.current = document.activeElement as HTMLElement;
      sheetRef.current?.focus();

      const handleKeyDown = (e: KeyboardEvent) => {
        if (e.key === 'Escape') {
          onClose();
        }
      };

      window.addEventListener('keydown', handleKeyDown);
      return () => {
        window.removeEventListener('keydown', handleKeyDown);
        if (previouslyFocusedElement.current) {
          previouslyFocusedElement.current.focus();
        }
      };
    }
  }, [isOpen, onClose]);

  if (!isOpen) return null;

  return (
    <div
      role="presentation"
      className="fixed inset-0 z-50 flex items-end justify-center bg-[var(--color-scrim)] backdrop-blur-md animate-fadeIn"
      onClick={(e) => {
        if (e.target === e.currentTarget) onClose();
      }}
    >
      <div
        ref={sheetRef}
        role="dialog"
        aria-modal="true"
        aria-labelledby={title ? 'sheet-title' : undefined}
        tabIndex={-1}
        className="w-full max-w-2xl max-h-[85vh] overflow-y-auto rounded-t-3xl p-6 glass-strong border-t border-x border-[var(--color-glass-border)] bg-[var(--color-glass-fallback-solid)]/92 shadow-2xl flex flex-col focus:outline-none"
      >
        {showDragHandle && (
          <div className="flex justify-center -mt-2 mb-4">
            <div className="w-10 h-1 rounded-full bg-white/45" />
          </div>
        )}

        <div className="flex items-center justify-between mb-4">
          {title ? (
            <h2 id="sheet-title" className="text-xl font-semibold text-[var(--color-text-primary)]">
              {title}
            </h2>
          ) : (
            <span />
          )}

          <button
            type="button"
            aria-label="Close sheet"
            onClick={onClose}
            className="min-w-[44px] min-h-[44px] flex items-center justify-center rounded-xl text-[var(--color-text-secondary)] hover:text-[var(--color-text-primary)] hover:bg-[var(--color-pressed-overlay)] focus:outline-none focus:ring-2 focus:ring-[var(--color-primary-variant)] cursor-pointer"
          >
            <X className="w-5 h-5" aria-hidden="true" />
          </button>
        </div>

        <div className="flex-1 overflow-y-auto">{children}</div>
      </div>
    </div>
  );
};

