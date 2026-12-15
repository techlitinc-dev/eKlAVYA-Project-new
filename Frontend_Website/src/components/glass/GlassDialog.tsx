import React, { useEffect, useRef } from 'react';
import { GlassButton } from './GlassButton';

export interface GlassDialogProps {
  isOpen: boolean;
  title: string;
  description?: string;
  children?: React.ReactNode;
  confirmLabel?: string;
  cancelLabel?: string;
  onConfirm?: () => void;
  onCancel?: () => void;
  isDestructive?: boolean;
  isLoading?: boolean;
  preventScrimClose?: boolean;
}

export const GlassDialog: React.FC<GlassDialogProps> = ({
  isOpen,
  title,
  description,
  children,
  confirmLabel = 'Confirm',
  cancelLabel = 'Cancel',
  onConfirm,
  onCancel,
  isDestructive = false,
  isLoading = false,
  preventScrimClose = true,
}) => {
  const dialogRef = useRef<HTMLDivElement>(null);
  const previouslyFocusedElement = useRef<HTMLElement | null>(null);

  useEffect(() => {
    if (isOpen) {
      previouslyFocusedElement.current = document.activeElement as HTMLElement;
      // Focus confirm button or first focusable element
      const focusable = dialogRef.current?.querySelectorAll<HTMLElement>(
        'button, [href], input, select, textarea, [tabindex]:not([tabindex="-1"])'
      );
      if (focusable && focusable.length > 0) {
        focusable[0].focus();
      }

      const handleKeyDown = (e: KeyboardEvent) => {
        if (e.key === 'Escape' && !preventScrimClose && onCancel) {
          onCancel();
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
  }, [isOpen, preventScrimClose, onCancel]);

  if (!isOpen) return null;

  return (
    <div
      role="presentation"
      className="fixed inset-0 z-50 flex items-center justify-center p-4 bg-[var(--color-scrim)] backdrop-blur-md animate-fadeIn"
      onClick={(e) => {
        if (e.target === e.currentTarget && !preventScrimClose && onCancel) {
          onCancel();
        }
      }}
    >
      <div
        ref={dialogRef}
        role="dialog"
        aria-modal="true"
        aria-labelledby="dialog-title"
        aria-describedby={description ? 'dialog-description' : undefined}
        className="w-full max-w-lg p-6 rounded-3xl glass-strong border-[var(--color-glass-border)] bg-[var(--color-glass-fallback-solid)]/90 shadow-2xl animate-scaleUp"
      >
        <h2 id="dialog-title" className="text-xl font-semibold text-[var(--color-text-primary)]">
          {title}
        </h2>

        {description && (
          <p id="dialog-description" className="mt-2 text-sm text-[var(--color-text-secondary)]">
            {description}
          </p>
        )}

        {children && <div className="mt-4">{children}</div>}

        <div className="mt-6 flex justify-end gap-3">
          {onCancel && (
            <GlassButton
              label={cancelLabel}
              kind="ghost"
              onClick={onCancel}
              disabled={isLoading}
            />
          )}
          {onConfirm && (
            <GlassButton
              label={confirmLabel}
              kind={isDestructive ? 'danger' : 'primary'}
              onClick={onConfirm}
              loading={isLoading}
            />
          )}
        </div>
      </div>
    </div>
  );
};

