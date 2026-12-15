import React, { useState, useEffect } from 'react';
import { GlassDialog } from './GlassDialog';
import { GlassTextField } from './GlassTextField';

export interface ConfirmDialogProps {
  isOpen: boolean;
  title: string;
  description: string;
  confirmTextRequired?: string;
  requireCheckbox?: boolean;
  checkboxLabel?: string;
  confirmLabel?: string;
  cancelLabel?: string;
  onConfirm: () => void;
  onCancel: () => void;
  isLoading?: boolean;
  isDestructive?: boolean;
}

export const ConfirmDialog: React.FC<ConfirmDialogProps> = ({
  isOpen,
  title,
  description,
  confirmTextRequired,
  requireCheckbox = false,
  checkboxLabel = 'I understand this action cannot be undone.',
  confirmLabel = 'Confirm',
  cancelLabel = 'Cancel',
  onConfirm,
  onCancel,
  isLoading = false,
  isDestructive = true,
}) => {
  const [typedText, setTypedText] = useState('');
  const [isChecked, setIsChecked] = useState(false);

  useEffect(() => {
    if (!isOpen) {
      setTypedText('');
      setIsChecked(false);
    }
  }, [isOpen]);

  const isTextSatisfied =
    !confirmTextRequired || typedText.trim() === confirmTextRequired.trim();
  const isCheckboxSatisfied = !requireCheckbox || isChecked;
  const canConfirm = isTextSatisfied && isCheckboxSatisfied;

  return (
    <GlassDialog
      isOpen={isOpen}
      title={title}
      description={description}
      confirmLabel={confirmLabel}
      cancelLabel={cancelLabel}
      onConfirm={canConfirm ? onConfirm : undefined}
      onCancel={onCancel}
      isDestructive={isDestructive}
      isLoading={isLoading}
      preventScrimClose={true}
    >
      <div className="flex flex-col gap-4 mt-2">
        {confirmTextRequired && (
          <div>
            <p className="text-xs text-[var(--color-text-secondary)] mb-2 select-none">
              Type <span className="font-mono font-bold text-[var(--color-text-primary)]">{confirmTextRequired}</span> to confirm:
            </p>
            <GlassTextField
              label="Confirmation Text"
              value={typedText}
              onChange={(e) => setTypedText(e.target.value)}
              placeholder={confirmTextRequired}
              autoComplete="off"
            />
          </div>
        )}

        {requireCheckbox && (
          <label className="flex items-start gap-2.5 text-xs text-[var(--color-text-secondary)] cursor-pointer select-none">
            <input
              type="checkbox"
              checked={isChecked}
              onChange={(e) => setIsChecked(e.target.checked)}
              className="mt-0.5 w-4 h-4 rounded border-[var(--color-glass-border)] bg-[var(--color-glass-surface-strong)] text-[var(--color-primary)] focus:ring-2 focus:ring-[var(--color-primary-variant)] cursor-pointer"
            />
            <span>{checkboxLabel}</span>
          </label>
        )}
      </div>
    </GlassDialog>
  );
};

