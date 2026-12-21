/**
 * Shared formatting helpers for the SuperAdmin Governance Portal.
 */

/**
 * Formats an ISO timestamp as a concise human-readable relative string.
 */
export function formatRelativeTime(isoTimestamp: string, nowMs: number = Date.now()): string {
  const ts = Date.parse(isoTimestamp);
  if (!Number.isFinite(ts)) {
    return isoTimestamp || '—';
  }
  const diffSec = Math.max(0, Math.floor((nowMs - ts) / 1000));
  if (diffSec < 5) return 'just now';
  if (diffSec < 60) return `${diffSec}s ago`;
  const diffMin = Math.floor(diffSec / 60);
  if (diffMin < 60) return `${diffMin}m ago`;
  const diffHours = Math.floor(diffMin / 60);
  if (diffHours < 24) return `${diffHours}h ago`;
  const diffDays = Math.floor(diffHours / 24);
  if (diffDays < 30) return `${diffDays}d ago`;
  const diffMonths = Math.floor(diffDays / 30);
  return `${diffMonths}mo ago`;
}

/**
 * Returns a normalized ISO timestamp string suitable for HTML `title` tooltips.
 */
export function formatAbsoluteIso(isoTimestamp: string): string {
  const d = new Date(isoTimestamp);
  return Number.isNaN(d.getTime()) ? String(isoTimestamp || '') : d.toISOString();
}

import type { PanelError } from './types';

/**
 * Generates a fresh UUID v4 idempotency key per action attempt.
 */
export function generateIdempotencyKey(): string {
  if (typeof globalThis.crypto?.randomUUID === 'function') {
    return globalThis.crypto.randomUUID();
  }
  // Safe fallback for environments missing crypto.randomUUID
  return `idem-${Date.now().toString(36)}-${Math.random().toString(36).slice(2, 12)}`;
}

/**
 * Formats an API / PanelError including its error code and HTTP status when available.
 */
export function formatApiErrorBanner(err: PanelError): string {
  const tags = [err.code, err.status ? `HTTP ${err.status}` : null]
    .filter(Boolean)
    .join(' · ');
  const detail = err.detail || err.message || 'Request failed.';
  return tags ? `[${tags}] ${detail}` : detail;
}

/**
 * Formats a rupee amount consistently in INR with two decimal places.
 */
export function formatInr(amount: number): string {
  const safe = Number.isFinite(amount) ? amount : 0;
  return `₹${safe.toLocaleString('en-IN', {
    minimumFractionDigits: 2,
    maximumFractionDigits: 2,
  })}`;
}
