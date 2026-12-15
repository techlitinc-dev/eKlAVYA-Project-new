import React, { useId } from 'react';

export interface GlassTextFieldProps extends React.InputHTMLAttributes<HTMLInputElement> {
  label: string;
  error?: string;
  helperText?: string;
  counterText?: string;
  prefixIcon?: React.ReactNode;
  suffixIcon?: React.ReactNode;
  containerClassName?: string;
}

export const GlassTextField: React.FC<GlassTextFieldProps> = ({
  label,
  error,
  helperText,
  counterText,
  prefixIcon,
  suffixIcon,
  id: customId,
  className = '',
  containerClassName = '',
  disabled = false,
  ...props
}) => {
  const generatedId = useId();
  const inputId = customId || generatedId;
  const errorId = `${inputId}-error`;
  const helperId = `${inputId}-helper`;

  return (
    <div className={`flex flex-col gap-1.5 w-full ${containerClassName}`}>
      <label
        htmlFor={inputId}
        className="text-sm font-medium text-[var(--color-text-primary)] select-none"
      >
        {label}
      </label>

      <div
        className={`
          flex items-center min-h-[44px] px-3.5 rounded-xl glass-well transition-all duration-150
          ${error ? 'border-[var(--color-error)]/60' : 'border-[var(--color-glass-border)] focus-within:border-[var(--color-primary)] focus-within:ring-2 focus-within:ring-[var(--color-focus-ring)]'}
          ${disabled ? 'opacity-40 cursor-not-allowed' : ''}
        `}
      >
        {prefixIcon && (
          <span className="w-5 h-5 mr-2.5 text-[var(--color-text-secondary)] flex items-center justify-center shrink-0">
            {prefixIcon}
          </span>
        )}

        <input
          id={inputId}
          disabled={disabled}
          aria-invalid={Boolean(error)}
          aria-describedby={error ? errorId : helperText ? helperId : undefined}
          className={`
            w-full bg-transparent text-[var(--color-text-primary)] placeholder-[var(--color-text-disabled)] text-base sm:text-sm
            outline-none border-none py-2 disabled:cursor-not-allowed
            ${className}
          `}
          {...props}
        />

        {suffixIcon && (
          <span className="w-5 h-5 ml-2.5 text-[var(--color-text-secondary)] flex items-center justify-center shrink-0">
            {suffixIcon}
          </span>
        )}
      </div>

      <div className="flex justify-between items-center text-xs">
        {error ? (
          <p id={errorId} role="alert" className="text-[var(--color-error)] font-medium">
            {error}
          </p>
        ) : helperText ? (
          <p id={helperId} className="text-[var(--color-text-secondary)]">
            {helperText}
          </p>
        ) : (
          <span />
        )}

        {counterText && (
          <span className="text-[var(--color-text-secondary)] ml-auto shrink-0 select-none">
            {counterText}
          </span>
        )}
      </div>
    </div>
  );
};

