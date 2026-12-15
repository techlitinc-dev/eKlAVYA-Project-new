import React, { useState } from 'react';
import { Filter, RotateCcw } from 'lucide-react';
import { GlassButton } from './GlassButton';
import { GlassBottomSheet } from './GlassBottomSheet';

export interface FilterOption {
  label: string;
  value: string;
}

export interface FilterGroup {
  id: string;
  label: string;
  options: FilterOption[];
  selectedValue?: string;
}

export interface FilterBarProps {
  filters: FilterGroup[];
  onFilterChange: (filterId: string, value: string) => void;
  onReset: () => void;
  className?: string;
}

export const FilterBar: React.FC<FilterBarProps> = ({
  filters,
  onFilterChange,
  onReset,
  className = '',
}) => {
  const [mobileSheetOpen, setMobileSheetOpen] = useState(false);

  const activeCount = filters.filter(
    (f) => f.selectedValue && f.selectedValue !== 'all' && f.selectedValue !== ''
  ).length;

  const renderFilterSelects = () => (
    <div className="flex flex-wrap items-center gap-3 w-full">
      {filters.map((group) => (
        <div key={group.id} className="flex flex-col sm:flex-row sm:items-center gap-1.5">
          <label htmlFor={`filter-${group.id}`} className="text-xs font-medium text-[var(--color-text-secondary)]">
            {group.label}:
          </label>
          <select
            id={`filter-${group.id}`}
            value={group.selectedValue || ''}
            onChange={(e) => onFilterChange(group.id, e.target.value)}
            className="min-h-[40px] px-3 py-1.5 rounded-xl glass-strong border border-[var(--color-glass-border)] text-sm text-[var(--color-text-primary)] bg-[var(--color-glass-bg-gradient-mid)] focus:outline-none focus:ring-2 focus:ring-[var(--color-primary-variant)] cursor-pointer"
          >
            {group.options.map((opt) => (
              <option key={opt.value} value={opt.value} className="bg-[var(--color-glass-bg-gradient-mid)] text-[var(--color-text-primary)]">
                {opt.label}
              </option>
            ))}
          </select>
        </div>
      ))}

      {activeCount > 0 && (
        <GlassButton
          label="Reset Filters"
          kind="ghost"
          icon={<RotateCcw className="w-3.5 h-3.5" aria-hidden="true" />}
          onClick={onReset}
          className="text-xs h-9 min-h-[36px]"
        />
      )}
    </div>
  );

  return (
    <div
      role="search"
      aria-label="Filter records"
      className={`p-3 rounded-2xl glass border border-[var(--color-glass-border)] ${className}`}
    >
      {/* Live announcement of active filters */}
      <span className="sr-only" aria-live="polite">
        {activeCount === 0
          ? 'No active filters'
          : `${activeCount} filter${activeCount > 1 ? 's' : ''} applied`}
      </span>

      {/* Desktop view */}
      <div className="hidden sm:flex items-center justify-between gap-4">
        {renderFilterSelects()}
      </div>

      {/* Mobile trigger */}
      <div className="flex sm:hidden items-center justify-between">
        <GlassButton
          label={activeCount > 0 ? `Filters (${activeCount})` : 'Filters'}
          kind="secondary"
          icon={<Filter className="w-4 h-4" aria-hidden="true" />}
          onClick={() => setMobileSheetOpen(true)}
          className="w-full justify-between"
        />
      </div>

      {/* Mobile responsive bottom sheet */}
      <GlassBottomSheet
        isOpen={mobileSheetOpen}
        onClose={() => setMobileSheetOpen(false)}
        title="Filter Records"
      >
        <div className="flex flex-col gap-4 py-2">
          {renderFilterSelects()}
          <GlassButton
            label="Apply Filters"
            kind="primary"
            onClick={() => setMobileSheetOpen(false)}
            fullWidth
          />
        </div>
      </GlassBottomSheet>
    </div>
  );
};

