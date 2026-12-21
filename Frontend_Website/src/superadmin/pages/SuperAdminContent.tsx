import React, { useCallback, useEffect, useMemo, useState } from 'react';
import {
  Building2,
  Edit3,
  Eye,
  Layers,
  Plus,
  RefreshCw,
  Search,
  ShieldAlert,
  Trash2,
} from 'lucide-react';
import {
  createFlashcard,
  deleteFlashcard,
  getColleges,
  getFlashcards,
  toPanelError,
  updateCollegeCutoffs,
} from '../api';
import { formatApiErrorBanner } from '../format';
import { logLocalAudit } from '../localAudit';
import type {
  College,
  CollegeCutoffUpdateRequest,
  CollegesQueryParams,
  CollegesResponse,
  FlashCard,
  FlashCardCreateRequest,
  FlashcardsQueryParams,
  FlashcardsResponse,
  PanelError,
} from '../types';
import { DataTable, type Column } from '../../components/glass/DataTable';
import { GlassBottomSheet } from '../../components/glass/GlassBottomSheet';
import { GlassCard } from '../../components/glass/GlassCard';
import { GlassDialog } from '../../components/glass/GlassDialog';
import { StatusPill } from '../../components/glass/StatusPill';
import { SkeletonLoader } from '../../components/glass/SkeletonLoader';
import { ErrorState } from '../../components/glass/ErrorState';
import { LatexRenderer } from '../../components/LatexRenderer';

export type ContentTab = 'flashcards' | 'cutoffs';

export const CUTOFF_CATEGORIES = ['OPEN', 'OBC', 'SC', 'ST', 'EWS'] as const;

export function parseKeyTakeaways(raw: string): string[] {
  return raw
    .split(/[\n,]/)
    .map((s) => s.trim())
    .filter(Boolean);
}

export function validateBranchCutoffRow(input: {
  cutoffs: Record<string, string>;
  seats?: string;
}): { ok: true; cutoffs: Record<string, number>; seats?: number } | { ok: false; message: string } {
  const cutoffsOut: Record<string, number> = {};
  for (const [cat, rawVal] of Object.entries(input.cutoffs)) {
    const trimmed = String(rawVal ?? '').trim();
    if (!trimmed) continue;
    const num = Number(trimmed);
    if (!Number.isInteger(num) || num < 1 || num > 1_000_000) {
      return {
        ok: false,
        message: `${cat} closing rank must be an integer between 1 and 1,000,000.`,
      };
    }
    cutoffsOut[cat] = num;
  }
  if (Object.keys(cutoffsOut).length === 0) {
    return { ok: false, message: 'Enter at least one category closing rank before saving.' };
  }
  let parsedSeats: number | undefined;
  if (input.seats !== undefined && String(input.seats).trim() !== '') {
    const sNum = Number(input.seats);
    if (!Number.isInteger(sNum) || sNum < 1 || sNum > 5000) {
      return { ok: false, message: 'Seats must be an integer between 1 and 5,000.' };
    }
    parsedSeats = sNum;
  }
  return { ok: true, cutoffs: cutoffsOut, seats: parsedSeats };
}

export function isSeededCardDeleteConflict(err: unknown): boolean {
  const panel = toPanelError(err);
  return (
    panel.status === 409 &&
    (String(panel.code || '').includes('SEEDED') ||
      String(panel.message || '').toLowerCase().includes('seeded'))
  );
}

export interface SuperAdminContentProps {
  initialTab?: ContentTab;
  initialFlashcards?: FlashcardsResponse | null;
  initialColleges?: CollegesResponse | null;
  initialError?: PanelError | null;
  flashcardsFetcher?: (params?: FlashcardsQueryParams) => Promise<FlashcardsResponse>;
  flashcardCreator?: (
    req: FlashCardCreateRequest
  ) => Promise<{ status: boolean; message: string; card: FlashCard }>;
  flashcardDeleter?: typeof deleteFlashcard;
  collegesFetcher?: (params?: CollegesQueryParams) => Promise<CollegesResponse>;
  cutoffUpdater?: (
    collegeId: string,
    data: CollegeCutoffUpdateRequest
  ) => Promise<{ status: boolean; message: string; college: College }>;
}

export const SuperAdminContent: React.FC<SuperAdminContentProps> = ({
  initialTab = 'flashcards',
  initialFlashcards = null,
  initialColleges = null,
  initialError = null,
  flashcardsFetcher = getFlashcards,
  flashcardCreator = createFlashcard,
  flashcardDeleter = deleteFlashcard,
  collegesFetcher = getColleges,
  cutoffUpdater = updateCollegeCutoffs,
}) => {
  const [activeTab, setActiveTab] = useState<ContentTab>(initialTab);

  // Flashcards state
  const [flashcards, setFlashcards] = useState<FlashCard[]>(initialFlashcards?.cards || []);
  const [fcTotal, setFcTotal] = useState<number>(initialFlashcards?.totalCount || 0);
  const [fcLoading, setFcLoading] = useState<boolean>(!initialFlashcards && !initialError);
  const [fcError, setFcError] = useState<PanelError | null>(initialError);
  const [fcSubject, setFcSubject] = useState('');
  const [fcChapter, setFcChapter] = useState('');
  const [fcDeck, setFcDeck] = useState('');
  const [fcPage, setFcPage] = useState(1);

  // Colleges state
  const [colleges, setColleges] = useState<College[]>(initialColleges?.colleges || []);
  const [colTotal, setColTotal] = useState<number>(initialColleges?.totalCount || 0);
  const [colLoading, setColLoading] = useState<boolean>(!initialColleges && !initialError);
  const [colError, setColError] = useState<PanelError | null>(initialError);
  const [colQuery, setColQuery] = useState('');
  const [colAppliedQuery, setColAppliedQuery] = useState('');
  const [colType, setColType] = useState('');
  const [colPage, setColPage] = useState(1);
  const [limit] = useState(20);

  // Create Flashcard Drawer
  const [createOpen, setCreateOpen] = useState(false);
  const [newCard, setNewCard] = useState<FlashCardCreateRequest>({
    subjectId: 'physics',
    chapterName: 'Electrostatics',
    topicName: "Gauss's Law",
    title: 'Gauss Law Flux Formula',
    frontText: 'State Gauss Law for closed surfaces.',
    backFormulaHtml: '$\\oint \\vec{E}\\cdot d\\vec{A} = \\frac{q_{enc}}{\\varepsilon_0}$',
  });
  const [takeawaysText, setTakeawaysText] = useState('Flux depends only on enclosed charge\nZero inside hollow conductor');
  const [creatingCard, setCreatingCard] = useState(false);

  // Delete Flashcard Guard Dialog
  const [deleteTarget, setDeleteTarget] = useState<FlashCard | null>(null);
  const [forceSeeded, setForceSeeded] = useState(false);
  const [deleteReason, setDeleteReason] = useState('');
  const [deletingCard, setDeletingCard] = useState(false);
  const [deleteErrMsg, setDeleteErrMsg] = useState<string | null>(null);

  // College Branch Matrix Editor Drawer
  const [editingCollege, setEditingCollege] = useState<College | null>(null);
  const [matrixYear, setMatrixYear] = useState('2025');
  const [matrixDrafts, setMatrixDrafts] = useState<
    Record<string, { cutoffs: Record<string, string>; seats: string }>
  >({});
  const [savingBranchCode, setSavingBranchCode] = useState<string | null>(null);
  const [matrixError, setMatrixError] = useState<string | null>(null);

  // Status notifications
  const [toast, setToast] = useState<string | null>(null);
  const [actionError, setActionError] = useState<string | null>(null);

  const fetchFlashcardsSlice = useCallback(async () => {
    setFcLoading(true);
    setFcError(null);
    try {
      const res = await flashcardsFetcher({
        subject: fcSubject.trim() || undefined,
        chapter: fcChapter.trim() || undefined,
        deck: fcDeck.trim() || undefined,
        limit,
        offset: (fcPage - 1) * limit,
      });
      setFlashcards(res.cards || []);
      setFcTotal(res.totalCount ?? res.total ?? res.cards?.length ?? 0);
    } catch (err: unknown) {
      setFcError(toPanelError(err));
    } finally {
      setFcLoading(false);
    }
  }, [flashcardsFetcher, fcSubject, fcChapter, fcDeck, limit, fcPage]);

  const fetchCollegesSlice = useCallback(async () => {
    setColLoading(true);
    setColError(null);
    try {
      const res = await collegesFetcher({
        q: colAppliedQuery.trim() || undefined,
        type: colType.trim() || undefined,
        limit,
        offset: (colPage - 1) * limit,
      });
      setColleges(res.colleges || []);
      setColTotal(res.totalCount ?? res.total ?? res.colleges?.length ?? 0);
    } catch (err: unknown) {
      setColError(toPanelError(err));
    } finally {
      setColLoading(false);
    }
  }, [collegesFetcher, colAppliedQuery, colType, limit, colPage]);

  useEffect(() => {
    if (initialFlashcards || initialError) return;
    void fetchFlashcardsSlice();
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [fcSubject, fcChapter, fcDeck, fcPage]);

  useEffect(() => {
    if (initialColleges || initialError) return;
    void fetchCollegesSlice();
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [colAppliedQuery, colType, colPage]);

  const openCollegeMatrix = (col: College, yearOverride?: string) => {
    const yr = yearOverride || matrixYear;
    const nextDrafts: Record<string, { cutoffs: Record<string, string>; seats: string }> = {};
    for (const br of col.branches || []) {
      const yearMap = br.cutoffs?.[yr] || {};
      const catDraft: Record<string, string> = {};
      for (const cat of CUTOFF_CATEGORIES) {
        const val = yearMap[cat];
        catDraft[cat] = val !== undefined && val !== null ? String(val) : '';
      }
      nextDrafts[br.branchCode] = {
        cutoffs: catDraft,
        seats: br.seats !== undefined && br.seats !== null ? String(br.seats) : '',
      };
    }
    setEditingCollege(col);
    setMatrixDrafts(nextDrafts);
    setMatrixError(null);
  };

  const handleSaveBranchRow = async (branchCode: string) => {
    if (!editingCollege) return;
    const row = matrixDrafts[branchCode];
    if (!row) return;
    const validated = validateBranchCutoffRow(row);
    if (validated.ok === false) {
      setMatrixError(validated.message);
      return;
    }

    setSavingBranchCode(branchCode);
    setMatrixError(null);
    setActionError(null);
    try {
      const res = await cutoffUpdater(editingCollege.id, {
        branchCode,
        branch: branchCode,
        year: matrixYear,
        cutoffs: validated.cutoffs,
        seats: validated.seats,
      });
      setToast(res.message || `Updated ${branchCode} cutoffs for ${editingCollege.name}`);
      logLocalAudit('update_college_cutoffs', editingCollege.id, `${branchCode} (${matrixYear})`);
      if (res.college) {
        setEditingCollege(res.college);
      }
      await fetchCollegesSlice();
    } catch (err: unknown) {
      setMatrixError(formatApiErrorBanner(toPanelError(err)));
    } finally {
      setSavingBranchCode(null);
    }
  };

  const handleCreateCard = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!newCard.title.trim() || !newCard.frontText.trim() || !newCard.backFormulaHtml.trim()) {
      setActionError('[VALIDATION_ERROR] Title, front prompt, and back formula are required.');
      return;
    }
    setCreatingCard(true);
    setActionError(null);
    try {
      const res = await flashcardCreator({
        ...newCard,
        keyTakeaways: parseKeyTakeaways(takeawaysText),
      });
      setToast(res.message || 'Flashcard created');
      logLocalAudit('create_flashcard', res.card?.cardId || 'new', res.message);
      setCreateOpen(false);
      await fetchFlashcardsSlice();
    } catch (err: unknown) {
      setActionError(formatApiErrorBanner(toPanelError(err)));
    } finally {
      setCreatingCard(false);
    }
  };

  const handleConfirmDeleteCard = async () => {
    if (!deleteTarget) return;
    if ((deleteTarget.is_seeded || forceSeeded) && (!forceSeeded || !deleteReason.trim())) {
      setDeleteErrMsg(
        'Seeded flashcard deletion requires confirming force override and entering an audit reason.'
      );
      return;
    }
    setDeletingCard(true);
    setDeleteErrMsg(null);
    try {
      const res = await flashcardDeleter(
        deleteTarget.cardId,
        forceSeeded ? { force: true, reason: deleteReason.trim() } : undefined
      );
      setToast(res.message || `Deleted flashcard ${deleteTarget.cardId}`);
      logLocalAudit('delete_flashcard', deleteTarget.cardId, res.message);
      setDeleteTarget(null);
      setForceSeeded(false);
      setDeleteReason('');
      await fetchFlashcardsSlice();
    } catch (err: unknown) {
      if (isSeededCardDeleteConflict(err)) {
        setForceSeeded(true);
        setDeleteErrMsg(
          'This card is marked seeded. Enable force override and provide an audit reason to delete.'
        );
      } else {
        setDeleteErrMsg(formatApiErrorBanner(toPanelError(err)));
      }
    } finally {
      setDeletingCard(false);
    }
  };

  const cardColumns: Column<FlashCard>[] = [
    {
      key: 'cardId',
      header: 'Card',
      render: (c) => (
        <div>
          <span className="font-mono text-xs font-bold text-[#6D28D9]">{c.cardId}</span>
          <span className="block font-bold text-[var(--color-text-primary)]">{c.title}</span>
        </div>
      ),
    },
    {
      key: 'scope',
      header: 'Deck / Chapter',
      render: (c) => (
        <span className="text-xs text-[var(--color-text-secondary)]">
          {`${c.subjectId || c.deck || 'General'} · ${c.chapterName || c.topicName || 'Core'}`}
        </span>
      ),
    },
    {
      key: 'frontText',
      header: 'Front & Takeaways',
      render: (c) => (
        <div className="max-w-xs space-y-1">
          <p className="text-xs text-[var(--color-text-primary)] line-clamp-2">{c.frontText}</p>
          {c.keyTakeaways && c.keyTakeaways.length > 0 && (
            <span className="block text-[10px] font-semibold text-[#6D28D9]">
              {`${c.keyTakeaways.length} takeaway(s)`}
            </span>
          )}
        </div>
      ),
    },
    {
      key: 'seeded',
      header: 'Origin',
      render: (c) => (
        <StatusPill
          status={c.is_seeded ? 'INFO' : 'COMPLETED'}
          label={c.is_seeded ? 'Seeded' : 'Custom'}
        />
      ),
    },
    {
      key: 'actions',
      header: 'Actions',
      render: (c) => (
        <button
          type="button"
          onClick={() => {
            setDeleteTarget(c);
            setForceSeeded(Boolean(c.is_seeded));
            setDeleteReason('');
            setDeleteErrMsg(null);
          }}
          aria-label={`Delete flashcard ${c.cardId}`}
          className="min-h-[36px] inline-flex items-center gap-1 px-2.5 py-1 rounded-xl border border-rose-500/35 bg-rose-500/10 hover:bg-rose-500/18 text-rose-800 text-xs font-bold cursor-pointer"
        >
          <Trash2 className="w-3.5 h-3.5" aria-hidden="true" />
          <span>Delete</span>
        </button>
      ),
    },
  ];

  const collegeColumns: Column<College>[] = [
    {
      key: 'name',
      header: 'College',
      render: (col) => (
        <div>
          <span className="font-bold text-[var(--color-text-primary)]">{col.name}</span>
          <span className="block text-[11px] font-mono text-[var(--color-text-secondary)]">
            {`${col.id}${col.city || col.state ? ` · ${[col.city, col.state].filter(Boolean).join(', ')}` : ''}`}
          </span>
        </div>
      ),
    },
    {
      key: 'type',
      header: 'Type',
      render: (col) => <StatusPill status="INFO" label={col.type || 'Institute'} />,
    },
    {
      key: 'branches',
      header: 'Branches',
      render: (col) => (
        <span className="text-xs font-semibold text-[var(--color-text-primary)]">
          {`${col.branch_count ?? col.branches?.length ?? 0} branches`}
        </span>
      ),
    },
    {
      key: 'actions',
      header: 'Cutoff Matrix',
      render: (col) => (
        <button
          type="button"
          onClick={() => openCollegeMatrix(col)}
          className="min-h-[38px] inline-flex items-center gap-1.5 px-3 py-1.5 rounded-xl border border-[#8B5CF6]/35 bg-[#8B5CF6]/10 hover:bg-[#8B5CF6]/18 text-[#5B21B6] text-xs font-bold cursor-pointer"
        >
          <Edit3 className="w-3.5 h-3.5" aria-hidden="true" />
          <span>Edit Cutoffs</span>
        </button>
      ),
    },
  ];

  if (fcLoading && colLoading && flashcards.length === 0 && colleges.length === 0) {
    return (
      <div className="space-y-4" data-testid="content-skeletons">
        <SkeletonLoader height={64} className="w-full rounded-2xl" />
        <SkeletonLoader height={280} className="w-full rounded-2xl" />
      </div>
    );
  }

  return (
    <div className="space-y-6" data-testid="superadmin-content">
      {/* Header + Tabs */}
      <div className="flex flex-wrap items-center justify-between gap-4">
        <div>
          <h2 className="text-xl font-extrabold text-[var(--color-text-primary)] flex items-center gap-2">
            <Layers className="w-5 h-5 text-[#7C3AED]" aria-hidden="true" />
            <span>Content CMS — Flashcards &amp; College Cutoffs</span>
          </h2>
          <p className="text-xs text-[var(--color-text-secondary)] mt-0.5">
            Curate RFC revision flashcards with live KaTeX previews and edit branch closing rank matrices
          </p>
        </div>

        <div className="flex items-center gap-2">
          {activeTab === 'flashcards' && (
            <button
              type="button"
              onClick={() => setCreateOpen(true)}
              className="btn-glow min-h-[40px] inline-flex items-center gap-1.5 px-4 py-2 rounded-xl text-xs font-bold text-white cursor-pointer"
            >
              <Plus className="w-4 h-4" aria-hidden="true" />
              <span>Add Flashcard</span>
            </button>
          )}
          <button
            type="button"
            onClick={() => {
              void fetchFlashcardsSlice();
              void fetchCollegesSlice();
            }}
            className="min-h-[40px] inline-flex items-center gap-1.5 px-3.5 py-2 rounded-xl border border-[var(--color-glass-border)] bg-white/80 hover:bg-white text-xs font-bold text-[var(--color-text-primary)] cursor-pointer"
          >
            <RefreshCw className="w-3.5 h-3.5" aria-hidden="true" />
            <span>Refresh</span>
          </button>
        </div>
      </div>

      <div role="tablist" aria-label="Content tabs" className="flex gap-2">
        <button
          type="button"
          role="tab"
          aria-selected={activeTab === 'flashcards'}
          onClick={() => setActiveTab('flashcards')}
          className={`min-h-[40px] inline-flex items-center gap-2 px-4 py-2 rounded-xl border text-xs font-bold cursor-pointer ${
            activeTab === 'flashcards'
              ? 'bg-[#8B5CF6] text-white border-[#7C3AED]'
              : 'bg-white/75 text-[var(--color-text-secondary)] border-[var(--color-glass-border)]'
          }`}
        >
          <Layers className="w-4 h-4" aria-hidden="true" />
          <span>{`Flashcards (${fcTotal})`}</span>
        </button>
        <button
          type="button"
          role="tab"
          aria-selected={activeTab === 'cutoffs'}
          onClick={() => setActiveTab('cutoffs')}
          className={`min-h-[40px] inline-flex items-center gap-2 px-4 py-2 rounded-xl border text-xs font-bold cursor-pointer ${
            activeTab === 'cutoffs'
              ? 'bg-[#8B5CF6] text-white border-[#7C3AED]'
              : 'bg-white/75 text-[var(--color-text-secondary)] border-[var(--color-glass-border)]'
          }`}
        >
          <Building2 className="w-4 h-4" aria-hidden="true" />
          <span>{`Cutoffs (${colTotal})`}</span>
        </button>
      </div>

      {toast && (
        <div
          role="status"
          aria-live="polite"
          className="p-3.5 rounded-2xl border border-emerald-500/35 bg-emerald-500/10 flex items-center justify-between gap-2"
        >
          <div className="flex items-center gap-2">
            <StatusPill status="COMPLETED" label="Saved" />
            <span className="text-xs font-semibold text-emerald-950">{toast}</span>
          </div>
          <button type="button" onClick={() => setToast(null)} className="text-xs font-bold cursor-pointer">
            ✕
          </button>
        </div>
      )}

      {actionError && (
        <div role="alert" className="p-3.5 rounded-2xl border border-rose-500/35 bg-rose-500/10 text-rose-900 text-xs">
          {actionError}
        </div>
      )}

      {activeTab === 'flashcards' ? (
        <div className="space-y-4">
          <GlassCard className="p-4 soft-3d-card grid grid-cols-1 sm:grid-cols-3 gap-3">
            <input
              type="text"
              aria-label="Filter by deck"
              value={fcDeck}
              onChange={(e) => {
                setFcDeck(e.target.value);
                setFcPage(1);
              }}
              placeholder="Filter deck (e.g. physics_rfc)"
              className="min-h-[40px] px-3 py-1.5 rounded-xl border border-[var(--color-glass-border)] bg-white/85 text-xs"
            />
            <select
              aria-label="Filter by subject"
              value={fcSubject}
              onChange={(e) => {
                setFcSubject(e.target.value);
                setFcPage(1);
              }}
              className="min-h-[40px] px-3 py-1.5 rounded-xl border border-[var(--color-glass-border)] bg-white/85 text-xs font-semibold"
            >
              <option value="">All Subjects</option>
              <option value="physics">Physics</option>
              <option value="chemistry">Chemistry</option>
              <option value="mathematics">Mathematics</option>
              <option value="biology">Biology</option>
            </select>
            <input
              type="text"
              aria-label="Filter by chapter"
              value={fcChapter}
              onChange={(e) => {
                setFcChapter(e.target.value);
                setFcPage(1);
              }}
              placeholder="Filter chapter…"
              className="min-h-[40px] px-3 py-1.5 rounded-xl border border-[var(--color-glass-border)] bg-white/85 text-xs"
            />
          </GlassCard>

          {fcError && flashcards.length === 0 ? (
            <GlassCard className="p-6 soft-3d-card">
              <ErrorState
                title="Flashcards Unavailable"
                message={formatApiErrorBanner(fcError)}
                onRetry={() => void fetchFlashcardsSlice()}
              />
            </GlassCard>
          ) : (
            <DataTable
              caption="Revision Flashcards Deck"
              columns={cardColumns}
              rows={flashcards}
              loading={fcLoading}
              page={fcPage}
              pageSize={limit}
              totalRows={fcTotal}
              onPageChange={(next) => setFcPage(next)}
              emptyTitle="No flashcards found"
              emptyMessage="Adjust deck/subject/chapter filters or add a new flashcard."
            />
          )}
        </div>
      ) : (
        <div className="space-y-4">
          <GlassCard className="p-4 soft-3d-card">
            <form
              onSubmit={(e) => {
                e.preventDefault();
                setColPage(1);
                setColAppliedQuery(colQuery);
              }}
              className="flex flex-wrap items-center gap-2"
            >
              <div className="relative flex-1 min-w-[200px]">
                <Search className="w-4 h-4 text-[var(--color-text-secondary)] absolute left-3 top-1/2 -translate-y-1/2" />
                <input
                  type="search"
                  aria-label="Search colleges"
                  value={colQuery}
                  onChange={(e) => setColQuery(e.target.value)}
                  placeholder="Search college or city…"
                  className="w-full min-h-[40px] pl-9 pr-3 py-1.5 rounded-xl border border-[var(--color-glass-border)] bg-white/85 text-xs"
                />
              </div>
              <select
                aria-label="Filter college type"
                value={colType}
                onChange={(e) => {
                  setColType(e.target.value);
                  setColPage(1);
                }}
                className="min-h-[40px] px-3 py-1.5 rounded-xl border border-[var(--color-glass-border)] bg-white/85 text-xs font-semibold"
              >
                <option value="">All Institute Types</option>
                <option value="IIT">IIT</option>
                <option value="NIT">NIT</option>
                <option value="IIIT">IIIT</option>
                <option value="Medical">Medical</option>
              </select>
              <button
                type="submit"
                className="btn-glow min-h-[40px] px-4 py-1.5 rounded-xl text-xs font-bold text-white cursor-pointer"
              >
                Search
              </button>
            </form>
          </GlassCard>

          {colError && colleges.length === 0 ? (
            <GlassCard className="p-6 soft-3d-card">
              <ErrorState
                title="Colleges Directory Unavailable"
                message={formatApiErrorBanner(colError)}
                onRetry={() => void fetchCollegesSlice()}
              />
            </GlassCard>
          ) : (
            <DataTable
              caption="College Cutoffs Directory"
              columns={collegeColumns}
              rows={colleges}
              loading={colLoading}
              page={colPage}
              pageSize={limit}
              totalRows={colTotal}
              onPageChange={(next) => setColPage(next)}
              emptyTitle="No colleges found"
              emptyMessage="Try clearing your search or institute type filter."
            />
          )}
        </div>
      )}

      {/* Create Flashcard Sheet */}
      <GlassBottomSheet
        isOpen={createOpen}
        onClose={() => setCreateOpen(false)}
        title="Create RFC Flashcard"
      >
        <form onSubmit={(e) => void handleCreateCard(e)} className="space-y-4 text-xs">
          <div className="grid grid-cols-1 sm:grid-cols-3 gap-3">
            <label className="font-bold text-[var(--color-text-primary)]">
              Subject
              <select
                value={newCard.subjectId}
                onChange={(e) => setNewCard({ ...newCard, subjectId: e.target.value })}
                className="mt-1 w-full min-h-[38px] px-2.5 py-1.5 rounded-xl border border-[var(--color-glass-border)] bg-white/85"
              >
                <option value="physics">Physics</option>
                <option value="chemistry">Chemistry</option>
                <option value="mathematics">Mathematics</option>
                <option value="biology">Biology</option>
              </select>
            </label>
            <label className="font-bold text-[var(--color-text-primary)]">
              Chapter
              <input
                type="text"
                value={newCard.chapterName || ''}
                onChange={(e) => setNewCard({ ...newCard, chapterName: e.target.value })}
                className="mt-1 w-full min-h-[38px] px-2.5 py-1.5 rounded-xl border border-[var(--color-glass-border)] bg-white/85"
              />
            </label>
            <label className="font-bold text-[var(--color-text-primary)]">
              Topic
              <input
                type="text"
                value={newCard.topicName || ''}
                onChange={(e) => setNewCard({ ...newCard, topicName: e.target.value })}
                className="mt-1 w-full min-h-[38px] px-2.5 py-1.5 rounded-xl border border-[var(--color-glass-border)] bg-white/85"
              />
            </label>
          </div>

          <label className="block font-bold text-[var(--color-text-primary)]">
            Card Title
            <input
              type="text"
              required
              value={newCard.title}
              onChange={(e) => setNewCard({ ...newCard, title: e.target.value })}
              className="mt-1 w-full min-h-[38px] px-2.5 py-1.5 rounded-xl border border-[var(--color-glass-border)] bg-white/85"
            />
          </label>

          <label className="block font-bold text-[var(--color-text-primary)]">
            Front Prompt
            <textarea
              rows={2}
              required
              value={newCard.frontText}
              onChange={(e) => setNewCard({ ...newCard, frontText: e.target.value })}
              className="mt-1 w-full p-2.5 rounded-xl border border-[var(--color-glass-border)] bg-white/85"
            />
          </label>

          <div>
            <label className="block font-bold text-[var(--color-text-primary)] mb-1">
              Back Formula (HTML + KaTeX)
            </label>
            <textarea
              rows={3}
              required
              value={newCard.backFormulaHtml}
              onChange={(e) => setNewCard({ ...newCard, backFormulaHtml: e.target.value })}
              className="w-full p-2.5 rounded-xl border border-[var(--color-glass-border)] bg-white/85 font-mono"
            />
            <div className="mt-2 p-3 rounded-xl border border-[#8B5CF6]/25 bg-[#8B5CF6]/6">
              <div className="flex items-center gap-1.5 text-[10px] font-bold uppercase text-[#6D28D9] mb-1">
                <Eye className="w-3 h-3" />
                <span>Live KaTeX Preview</span>
              </div>
              <LatexRenderer content={newCard.backFormulaHtml} />
            </div>
          </div>

          <label className="block font-bold text-[var(--color-text-primary)]">
            Key Takeaways (one per line or comma-separated)
            <textarea
              rows={2}
              value={takeawaysText}
              onChange={(e) => setTakeawaysText(e.target.value)}
              className="mt-1 w-full p-2.5 rounded-xl border border-[var(--color-glass-border)] bg-white/85"
            />
          </label>

          <div className="flex justify-end gap-2 pt-2">
            <button
              type="button"
              onClick={() => setCreateOpen(false)}
              className="min-h-[40px] px-4 py-2 rounded-xl border border-[var(--color-glass-border)] bg-white/75 font-bold cursor-pointer"
            >
              Cancel
            </button>
            <button
              type="submit"
              disabled={creatingCard}
              className="btn-glow min-h-[40px] px-5 py-2 rounded-xl font-bold text-white cursor-pointer disabled:opacity-50"
            >
              {creatingCard ? 'Saving…' : 'Create Flashcard'}
            </button>
          </div>
        </form>
      </GlassBottomSheet>

      {/* Branch-Matrix Cutoff Editor Drawer */}
      <GlassBottomSheet
        isOpen={Boolean(editingCollege)}
        onClose={() => setEditingCollege(null)}
        title={editingCollege ? `Branch Cutoff Matrix — ${editingCollege.name}` : 'Branch Cutoffs'}
      >
        {editingCollege && (
          <div className="space-y-4 text-xs">
            <div className="flex flex-wrap items-center justify-between gap-2">
              <label className="flex items-center gap-2 font-bold text-[var(--color-text-primary)]">
                <span>Admission Year:</span>
                <input
                  type="number"
                  min={2015}
                  max={2035}
                  value={matrixYear}
                  onChange={(e) => {
                    const nextYr = e.target.value;
                    setMatrixYear(nextYr);
                    openCollegeMatrix(editingCollege, nextYr);
                  }}
                  className="w-24 min-h-[36px] px-2.5 py-1 rounded-xl border border-[var(--color-glass-border)] bg-white/85"
                />
              </label>
            </div>

            {matrixError && (
              <div role="alert" className="p-3 rounded-xl border border-rose-500/35 bg-rose-500/10 text-rose-900">
                {matrixError}
              </div>
            )}

            <div className="space-y-3">
              {(editingCollege.branches || []).map((br) => {
                const draft = matrixDrafts[br.branchCode] || { cutoffs: {}, seats: '' };
                const rowBusy = savingBranchCode === br.branchCode;
                return (
                  <div
                    key={br.branchCode}
                    className="p-3.5 rounded-2xl border border-[var(--color-glass-border)] bg-white/75 space-y-2.5"
                  >
                    <div className="flex flex-wrap items-center justify-between gap-2">
                      <div>
                        <span className="font-bold text-[var(--color-text-primary)]">
                          {br.branchName}
                        </span>
                        <span className="ml-2 font-mono text-[11px] text-[#6D28D9]">
                          {br.branchCode}
                        </span>
                      </div>
                      <button
                        type="button"
                        disabled={rowBusy}
                        onClick={() => void handleSaveBranchRow(br.branchCode)}
                        className="btn-glow min-h-[34px] px-3 py-1 rounded-xl text-white font-bold cursor-pointer disabled:opacity-50"
                      >
                        {rowBusy ? 'Saving…' : 'Save Row'}
                      </button>
                    </div>

                    <div className="grid grid-cols-3 sm:grid-cols-6 gap-2">
                      {CUTOFF_CATEGORIES.map((cat) => (
                        <label key={cat} className="block font-semibold text-[var(--color-text-secondary)]">
                          {cat}
                          <input
                            type="number"
                            min={1}
                            max={1000000}
                            value={draft.cutoffs[cat] ?? ''}
                            onChange={(e) =>
                              setMatrixDrafts((prev) => ({
                                ...prev,
                                [br.branchCode]: {
                                  ...draft,
                                  cutoffs: { ...draft.cutoffs, [cat]: e.target.value },
                                },
                              }))
                            }
                            placeholder="Rank"
                            className="mt-0.5 w-full px-2 py-1.5 rounded-lg border border-[var(--color-glass-border)] bg-white text-[var(--color-text-primary)]"
                          />
                        </label>
                      ))}
                      <label className="block font-semibold text-[var(--color-text-secondary)]">
                        Seats
                        <input
                          type="number"
                          min={1}
                          max={5000}
                          value={draft.seats}
                          onChange={(e) =>
                            setMatrixDrafts((prev) => ({
                              ...prev,
                              [br.branchCode]: { ...draft, seats: e.target.value },
                            }))
                          }
                          placeholder="Seats"
                          className="mt-0.5 w-full px-2 py-1.5 rounded-lg border border-[var(--color-glass-border)] bg-white text-[var(--color-text-primary)]"
                        />
                      </label>
                    </div>
                  </div>
                );
              })}
            </div>
          </div>
        )}
      </GlassBottomSheet>

      {/* Delete Flashcard Confirmation with Seeded-Card Guard */}
      <GlassDialog
        isOpen={Boolean(deleteTarget)}
        title={`Delete Flashcard ${deleteTarget?.cardId || ''}?`}
        description={
          deleteTarget?.is_seeded || forceSeeded
            ? 'Seeded curriculum card detected. Deletion is blocked unless force override and an audit reason are provided.'
            : 'Remove this flashcard from the revision deck.'
        }
        isDestructive
        isLoading={deletingCard}
        confirmLabel="Delete Flashcard"
        onCancel={() => setDeleteTarget(null)}
        onConfirm={() => void handleConfirmDeleteCard()}
      >
        {(deleteTarget?.is_seeded || forceSeeded || deleteErrMsg) && (
          <div className="space-y-3 text-xs">
            {(deleteTarget?.is_seeded || forceSeeded) && (
              <>
                <div className="p-2.5 rounded-xl border border-amber-500/35 bg-amber-500/10 text-amber-900 flex items-center gap-2 font-semibold">
                  <ShieldAlert className="w-4 h-4 shrink-0" />
                  <span>Seeded Curriculum Card Protection Active</span>
                </div>
                <label className="flex items-center gap-2 font-semibold text-[var(--color-text-primary)]">
                  <input
                    type="checkbox"
                    checked={forceSeeded}
                    onChange={(e) => setForceSeeded(e.target.checked)}
                    className="accent-rose-600"
                  />
                  <span>Force delete seeded flashcard (`force=true`)</span>
                </label>
                <div>
                  <label className="block font-bold text-[var(--color-text-primary)] mb-1">
                    Audit Reason (Required)
                  </label>
                  <input
                    type="text"
                    value={deleteReason}
                    onChange={(e) => setDeleteReason(e.target.value)}
                    placeholder="Reason for removing seeded card…"
                    className="w-full min-h-[38px] px-3 py-1.5 rounded-xl border border-[var(--color-glass-border)] bg-white/85"
                  />
                </div>
              </>
            )}
            {deleteErrMsg && (
              <div role="alert" className="p-2.5 rounded-xl border border-rose-500/35 bg-rose-500/10 text-rose-900">
                {deleteErrMsg}
              </div>
            )}
          </div>
        )}
      </GlassDialog>
    </div>
  );
};

export default SuperAdminContent;
