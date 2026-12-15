import React from 'react';
import katex from 'katex';
import { GlassCard } from './GlassCard';
import { CheckCircle2, Circle } from 'lucide-react';

export interface TestQuestionCardProps {
  questionNumber: number;
  stem: string;
  options: string[];
  selectedOptionIndex: number | null;
  onSelectOption: (index: number) => void;
  className?: string;
}

const renderMathText = (content: string) => {
  // Simple LaTeX inline math parser ($...$)
  const parts = content.split(/(\$[^$]+\$)/g);
  return parts.map((part, index) => {
    if (part.startsWith('$') && part.endsWith('$') && part.length > 2) {
      const mathStr = part.slice(1, -1);
      try {
        const html = katex.renderToString(mathStr, { throwOnError: false });
        return (
          <span
            key={index}
            dangerouslySetInnerHTML={{ __html: html }}
            className="inline-block px-1"
          />
        );
      } catch {
        return <span key={index}>{part}</span>;
      }
    }
    return <span key={index}>{part}</span>;
  });
};

export const TestQuestionCard: React.FC<TestQuestionCardProps> = ({
  questionNumber,
  stem,
  options,
  selectedOptionIndex,
  onSelectOption,
  className = '',
}) => {
  const letters = ['A', 'B', 'C', 'D', 'E', 'F'];

  return (
    <GlassCard className={`flex flex-col gap-4 ${className}`}>
      <div className="flex items-center gap-3">
        <span className="px-2.5 py-1 rounded-lg bg-[var(--color-primary)]/24 border border-[var(--color-primary-variant)] text-xs font-bold text-[var(--color-primary-variant)]">
          Q{questionNumber}
        </span>
        <h2 className="text-lg font-semibold text-[var(--color-text-primary)]">
          Question {questionNumber}
        </h2>
      </div>

      <div className="text-base text-[var(--color-text-primary)] leading-relaxed">
        {renderMathText(stem)}
      </div>

      <div
        role="radiogroup"
        aria-label={`Options for Question ${questionNumber}`}
        className="flex flex-col gap-2.5 mt-2"
      >
        {options.map((opt, idx) => {
          const isSelected = selectedOptionIndex === idx;
          const letter = letters[idx] || `${idx + 1}`;

          return (
            <div
              key={idx}
              role="radio"
              tabIndex={0}
              aria-checked={isSelected}
              onClick={() => onSelectOption(idx)}
              onKeyDown={(e) => {
                if (e.key === ' ' || e.key === 'Enter') {
                  e.preventDefault();
                  onSelectOption(idx);
                }
              }}
              className={`
                flex items-center gap-3 min-h-[48px] px-4 py-3 rounded-xl border text-sm
                transition-all duration-150 cursor-pointer select-none
                focus:outline-none focus:ring-2 focus:ring-[var(--color-primary-variant)]
                ${
                  isSelected
                    ? 'bg-[var(--color-primary)]/24 border-[var(--color-primary-variant)] text-[var(--color-text-primary)]'
                    : 'glass-strong border-[var(--color-glass-border)] text-[var(--color-text-secondary)] hover:text-[var(--color-text-primary)] hover:bg-[var(--color-glass-surface-strong)]'
                }
              `}
            >
              {isSelected ? (
                <CheckCircle2 className="w-5 h-5 text-[var(--color-primary-variant)] shrink-0" aria-hidden="true" />
              ) : (
                <Circle className="w-5 h-5 text-[var(--color-text-secondary)] shrink-0" aria-hidden="true" />
              )}
              <span className="font-semibold text-[var(--color-text-primary)]">{letter}.</span>
              <div className="flex-1">{renderMathText(opt)}</div>
            </div>
          );
        })}
      </div>
    </GlassCard>
  );
};

