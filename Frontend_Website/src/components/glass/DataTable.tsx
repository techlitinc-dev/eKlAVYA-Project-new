import React from 'react';
import { ArrowUpDown, ArrowUp, ArrowDown } from 'lucide-react';
import { SkeletonLoader } from './SkeletonLoader';
import { EmptyState } from './EmptyState';
import { GlassButton } from './GlassButton';

export interface Column<T> {
  key: string;
  header: string;
  render?: (row: T) => React.ReactNode;
  sortable?: boolean;
  className?: string;
}

export interface DataTableProps<T> {
  columns: Column<T>[];
  rows: T[];
  loading?: boolean;
  caption?: string;
  sortKey?: string;
  sortDirection?: 'asc' | 'desc';
  onSort?: (key: string) => void;
  page?: number;
  pageSize?: number;
  totalRows?: number;
  onPageChange?: (page: number) => void;
  className?: string;
  emptyTitle?: string;
  emptyMessage?: string;
}

export function DataTable<T extends Record<string, any>>({
  columns,
  rows,
  loading = false,
  caption,
  sortKey,
  sortDirection,
  onSort,
  page,
  pageSize,
  totalRows,
  onPageChange,
  className = '',
  emptyTitle,
  emptyMessage,
}: DataTableProps<T>) {
  const totalPages =
    pageSize && totalRows !== undefined ? Math.ceil(totalRows / pageSize) : undefined;

  return (
    <div className={`w-full flex flex-col gap-3 ${className}`}>
      <div className="w-full overflow-x-auto rounded-2xl glass-panel" role="region" aria-label={caption || 'Data table'} tabIndex={0}>
        <table className="w-full text-left text-sm border-collapse">
          {caption && <caption className="sr-only">{caption}</caption>}

          <thead>
            <tr className="border-b border-[var(--color-glass-border)] bg-[var(--color-glass-surface)]">
              {columns.map((col) => {
                const isSorted = sortKey === col.key;
                const ariaSort = !col.sortable
                  ? undefined
                  : isSorted
                  ? sortDirection === 'asc'
                    ? 'ascending'
                    : 'descending'
                  : 'none';

                return (
                  <th
                    key={col.key}
                    scope="col"
                    aria-sort={ariaSort}
                    className={`px-4 py-3.5 font-semibold text-[var(--color-text-primary)] select-none ${col.className || ''}`}
                  >
                    {col.sortable && onSort ? (
                      <button
                        type="button"
                        onClick={() => onSort(col.key)}
                        className="inline-flex items-center gap-1.5 min-h-[36px] hover:text-[var(--color-primary-variant)] focus:outline-none focus:underline cursor-pointer"
                      >
                        <span>{col.header}</span>
                        {isSorted ? (
                          sortDirection === 'asc' ? (
                            <ArrowUp className="w-4 h-4 text-[var(--color-primary-variant)]" aria-hidden="true" />
                          ) : (
                            <ArrowDown className="w-4 h-4 text-[var(--color-primary-variant)]" aria-hidden="true" />
                          )
                        ) : (
                          <ArrowUpDown className="w-3.5 h-3.5 text-[var(--color-text-disabled)]" aria-hidden="true" />
                        )}
                      </button>
                    ) : (
                      <span>{col.header}</span>
                    )}
                  </th>
                );
              })}
            </tr>
          </thead>

          <tbody className="divide-y divide-[var(--color-glass-border)]">
            {loading ? (
              Array.from({ length: 4 }).map((_, rIdx) => (
                <tr key={`skel-${rIdx}`}>
                  {columns.map((col, cIdx) => (
                    <td key={`skel-cell-${cIdx}`} className="px-4 py-4">
                      <SkeletonLoader height={18} width="80%" />
                    </td>
                  ))}
                </tr>
              ))
            ) : rows.length === 0 ? (
              <tr>
                <td colSpan={columns.length} className="px-4 py-12 text-center">
                  <EmptyState
                    title={emptyTitle || "No records found"}
                    message={emptyMessage || "There is no data matching the current criteria."}
                  />
                </td>
              </tr>
            ) : (
              rows.map((row, rIdx) => (
                <tr
                  key={rIdx}
                  className="transition-colors duration-150 hover:bg-[var(--color-pressed-overlay)]"
                >
                  {columns.map((col) => (
                    <td
                      key={col.key}
                      className={`px-4 py-3.5 text-[var(--color-text-primary)] ${col.className || ''}`}
                    >
                      {col.render ? col.render(row) : (row[col.key] as React.ReactNode)}
                    </td>
                  ))}
                </tr>
              ))
            )}
          </tbody>
        </table>
      </div>

      {page !== undefined && totalPages !== undefined && onPageChange && totalPages > 1 && (
        <div className="flex items-center justify-between px-2 py-1 text-sm text-[var(--color-text-secondary)]">
          <span>
            Page {page} of {totalPages} ({totalRows} items)
          </span>

          <div className="flex items-center gap-2">
            <GlassButton
              label="Previous"
              kind="ghost"
              disabled={page <= 1}
              onClick={() => onPageChange(page - 1)}
            />
            <GlassButton
              label="Next"
              kind="ghost"
              disabled={page >= totalPages}
              onClick={() => onPageChange(page + 1)}
            />
          </div>
        </div>
      )}
    </div>
  );
}

