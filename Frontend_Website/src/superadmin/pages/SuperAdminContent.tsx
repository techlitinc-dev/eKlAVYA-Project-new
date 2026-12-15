import React, { useEffect, useState, useCallback, useMemo } from 'react';
import {
  Layers,
  Building2,
  Plus,
  Trash2,
  Edit2,
  X,
  Eye,
  AlertCircle,
} from 'lucide-react';
import {
  getFlashcards,
  createFlashcard,
  deleteFlashcard,
  getColleges,
  updateCollegeCutoffs,
  toPanelError,
} from '../api';
import { logLocalAudit } from '../localAudit';
import type {
  FlashCard,
  FlashCardCreateRequest,
  College,
  Branch,
  CollegeCutoffUpdateRequest,
} from '../types';
import { DataTable, type Column } from '../../components/glass/DataTable';
import { ConfirmDialog } from '../../components/glass/ConfirmDialog';
import { SkeletonLoader } from '../../components/glass/SkeletonLoader';
import { ErrorState } from '../../components/glass/ErrorState';
import { LatexRenderer } from '../../components/LatexRenderer';

export const SuperAdminContent: React.FC = () => {
  const [flashcards, setFlashcards] = useState<FlashCard[]>([]);
  const [colleges, setColleges] = useState<College[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [statusBanner, setStatusBanner] = useState<{ message: string; isError?: boolean } | null>(null);

  // Flashcard creation drawer state
  const [isNewCardOpen, setIsNewCardOpen] = useState(false);
  const [newCard, setNewCard] = useState<FlashCardCreateRequest>({
    subjectId: 'physics',
    chapterName: 'Electrostatics',
    topicName: "Gauss's Law",
    title: 'Gauss’s Law & Hollow Conductor',
    frontText: 'State Gauss’s Law in Electrostatics and explain field inside a hollow conductor.',
    backFormulaHtml: '$\\oint \\vec{E} \\cdot d\\vec{A} = \\frac{q_{enc}}{\\varepsilon_0}$. Inside a hollow conductor $q_{enc}=0 \\implies \\vec{E}=0$.',
  });

  // Flashcard deletion state
  const [deleteCardTarget, setDeleteCardTarget] = useState<FlashCard | null>(null);

  // College branch editor drawer state
  const [editingCollege, setEditingCollege] = useState<College | null>(null);
  const [selectedBranchCode, setSelectedBranchCode] = useState<string>('');
  const [cutoffYear, setCutoffYear] = useState<string>('2025');
  const [cutoffCategory, setCutoffCategory] = useState<string>('OPEN');
  const [cutoffRank, setCutoffRank] = useState<number>(1500);
  const [branchSeats, setBranchSeats] = useState<number | undefined>(undefined);

  const fetchContent = useCallback(async () => {
    setLoading(true);
    setError(null);
    try {
      const [fcRes, colRes] = await Promise.all([getFlashcards(), getColleges()]);
      setFlashcards(fcRes.cards || []);
      setColleges(colRes.colleges || []);
    } catch (err: unknown) {
      const panelErr = toPanelError(err);
      setError(panelErr.detail || panelErr.message);
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => {
    fetchContent();
  }, [fetchContent]);

  // Flashcard Delete
  const handleDeleteCardConfirm = async () => {
    if (!deleteCardTarget) return;
    const cid = deleteCardTarget.cardId;
    setDeleteCardTarget(null);

    try {
      const res = await deleteFlashcard(cid);
      setStatusBanner({ message: res.message });
      logLocalAudit('delete_flashcard', cid, res.message);
      await fetchContent();
    } catch (err: unknown) {
      const panelErr = toPanelError(err);
      const detail = panelErr.detail || panelErr.message;
      setStatusBanner({ message: `Delete flashcard failed: ${detail}`, isError: true });
      logLocalAudit('delete_flashcard', cid, `FAILED: ${detail}`);
    }
  };

  // Flashcard Create
  const handleSaveFlashcard = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!newCard.title.trim() || !newCard.frontText.trim() || !newCard.backFormulaHtml.trim()) {
      return;
    }

    try {
      const res = await createFlashcard(newCard);
      setStatusBanner({ message: res.message });
      logLocalAudit('create_flashcard', res.card?.cardId || 'new', res.message);
      setIsNewCardOpen(false);
      await fetchContent();
    } catch (err: unknown) {
      const panelErr = toPanelError(err);
      const detail = panelErr.detail || panelErr.message;
      setStatusBanner({ message: `Create flashcard failed: ${detail}`, isError: true });
      logLocalAudit('create_flashcard', 'new', `FAILED: ${detail}`);
    }
  };

  // College Branch Save
  const handleSaveCutoffs = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!editingCollege || !selectedBranchCode) return;

    try {
      const res = await updateCollegeCutoffs(editingCollege.id, {
        branchCode: selectedBranchCode,
        year: cutoffYear,
        cutoffs: {
          [cutoffCategory]: Number(cutoffRank),
        },
        seats: branchSeats ? Number(branchSeats) : undefined,
      });

      setStatusBanner({ message: res.message });
      logLocalAudit('update_college_cutoffs', editingCollege.id, res.message);
      setEditingCollege(null);
      await fetchContent();
    } catch (err: unknown) {
      const panelErr = toPanelError(err);
      const detail = panelErr.detail || panelErr.message;
      setStatusBanner({ message: `Update cutoffs failed: ${detail}`, isError: true });
      logLocalAudit('update_college_cutoffs', editingCollege.id, `FAILED: ${detail}`);
    }
  };

  // Flashcard Columns
  const cardColumns: Column<FlashCard>[] = [
    {
      key: 'cardId',
      header: 'Card ID',
      sortable: true,
      render: (c) => <span className="font-mono text-xs font-bold text-sky-400">{c.cardId}</span>,
    },
    { key: 'subjectId', header: 'Subject', sortable: true },
    { key: 'chapterName', header: 'Chapter', sortable: true },
    {
      key: 'title',
      header: 'Card Title',
      sortable: true,
      render: (c) => <span className="font-bold text-white">{c.title}</span>,
    },
    {
      key: 'frontText',
      header: 'Front Concept Preview',
      render: (c) => (
        <span className="text-xs text-slate-400 line-clamp-1 max-w-xs">{c.frontText}</span>
      ),
    },
    {
      key: 'actions',
      header: 'Actions',
      render: (c) => (
        <button
          type="button"
          title="Delete Flashcard"
          onClick={() => setDeleteCardTarget(c)}
          className="p-1.5 rounded-lg bg-rose-500/10 hover:bg-rose-500/20 text-rose-400 border border-rose-500/30 cursor-pointer"
        >
          <Trash2 className="w-3.5 h-3.5" />
        </button>
      ),
    },
  ];

  // College Columns
  const collegeColumns: Column<College>[] = [
    {
      key: 'id',
      header: 'College ID',
      sortable: true,
      render: (col) => <span className="font-mono text-xs font-bold text-emerald-400">{col.id}</span>,
    },
    {
      key: 'name',
      header: 'Institute Name',
      sortable: true,
      render: (col) => (
        <div>
          <span className="font-bold text-white">{col.name}</span>
          {(col.city || col.state) && (
            <span className="block text-[11px] text-slate-500">
              {[col.city, col.state].filter(Boolean).join(', ')}
            </span>
          )}
        </div>
      ),
    },
    {
      key: 'branchesCount',
      header: 'Branches Tracked',
      render: (col) => (
        <span className="text-xs text-slate-300">
          {(col.branches || []).length} Engineering Branches
        </span>
      ),
    },
    {
      key: 'actions',
      header: 'Actions',
      render: (col) => (
        <button
          type="button"
          title="Edit Branch Cutoffs"
          onClick={() => {
            setEditingCollege(col);
            setSelectedBranchCode(col.branches?.[0]?.branchCode || '');
            setBranchSeats(col.branches?.[0]?.seats);
          }}
          className="inline-flex items-center gap-1.5 px-2.5 py-1 text-xs font-bold rounded-lg bg-sky-500/10 hover:bg-sky-500/20 text-sky-400 border border-sky-500/30 cursor-pointer"
        >
          <Edit2 className="w-3.5 h-3.5" />
          <span>Edit Cutoffs</span>
        </button>
      ),
    },
  ];

  if (loading && flashcards.length === 0 && colleges.length === 0) {
    return (
      <div className="space-y-6">
        <SkeletonLoader height={80} className="w-full rounded-2xl" />
        <SkeletonLoader height={240} className="w-full rounded-2xl" />
      </div>
    );
  }

  if (error && flashcards.length === 0 && colleges.length === 0) {
    return (
      <ErrorState
        title="Failed to Load Content"
        message={error}
        onRetry={fetchContent}
        retryLabel="Retry Content Fetch"
      />
    );
  }

  return (
    <div className="space-y-10">
      {statusBanner && (
        <div
          role="status"
          className={`p-4 rounded-xl border text-xs flex items-center justify-between ${
            statusBanner.isError
              ? 'border-rose-500/40 bg-rose-950/20 text-rose-300'
              : 'border-emerald-500/40 bg-emerald-950/20 text-emerald-300'
          }`}
        >
          <span>{statusBanner.message}</span>
          <button
            type="button"
            onClick={() => setStatusBanner(null)}
            className="p-1 text-slate-400 hover:text-white cursor-pointer"
          >
            <X className="w-4 h-4" />
          </button>
        </div>
      )}

      {/* 1. Flashcards Section */}
      <div className="space-y-4">
        <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-4 pb-2 border-b border-slate-800">
          <div>
            <h2 className="text-lg font-bold text-white flex items-center gap-2">
              <Layers className="w-4 h-4 text-violet-400" />
              Revision Flashcards ({flashcards.length})
            </h2>
            <p className="text-xs text-slate-400">
              Rapid formula recall flashcards with mathematical equation support
            </p>
          </div>
          <button
            type="button"
            onClick={() => setIsNewCardOpen(true)}
            className="inline-flex items-center gap-1.5 px-3 py-2 rounded-xl bg-violet-600 hover:bg-violet-500 text-white font-bold text-xs shadow-md transition-colors whitespace-nowrap cursor-pointer"
          >
            <Plus className="w-3.5 h-3.5" />
            <span>Add Flashcard</span>
          </button>
        </div>

        <DataTable columns={cardColumns} rows={flashcards} caption="Flashcards Table" />
      </div>

      {/* 2. Colleges Section */}
      <div className="space-y-4 pt-6">
        <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-4 pb-2 border-b border-slate-800">
          <div>
            <h2 className="text-lg font-bold text-white flex items-center gap-2">
              <Building2 className="w-4 h-4 text-emerald-400" />
              Institutes &amp; Cutoffs Directory ({colleges.length})
            </h2>
            <p className="text-xs text-slate-400">
              IIT, NIT &amp; Medical college branch closing ranks and seat quotas
            </p>
          </div>
        </div>

        <DataTable columns={collegeColumns} rows={colleges} caption="Colleges Table" />
      </div>

      {/* New Flashcard Drawer */}
      {isNewCardOpen && (
        <div
          role="dialog"
          aria-modal="true"
          className="fixed inset-0 z-50 bg-[var(--color-scrim)] backdrop-blur-sm flex justify-end"
        >
          <div className="w-full max-w-xl bg-slate-900 border-l border-slate-800 p-6 h-full overflow-y-auto space-y-5">
            <div className="flex items-center justify-between pb-4 border-b border-slate-800">
              <h3 className="text-lg font-bold text-white">Create New RFC Flashcard</h3>
              <button
                type="button"
                onClick={() => setIsNewCardOpen(false)}
                className="p-2 text-slate-400 hover:text-white rounded-lg hover:bg-slate-800 cursor-pointer"
              >
                <X className="w-5 h-5" />
              </button>
            </div>

            <form onSubmit={handleSaveFlashcard} className="space-y-4 text-xs">
              <div className="grid grid-cols-2 gap-3">
                <div>
                  <label htmlFor="fc-subject" className="text-slate-400 font-semibold uppercase block mb-1">Subject</label>
                  <select
                    id="fc-subject"
                    value={newCard.subjectId}
                    onChange={(e) => setNewCard({ ...newCard, subjectId: e.target.value })}
                    className="w-full px-3 py-2 rounded-xl bg-slate-950 border border-slate-700 text-white"
                  >
                    <option value="physics">Physics</option>
                    <option value="chemistry">Chemistry</option>
                    <option value="mathematics">Mathematics</option>
                    <option value="biology">Biology</option>
                  </select>
                </div>
                <div>
                  <label htmlFor="fc-chapter" className="text-slate-400 font-semibold uppercase block mb-1">Chapter</label>
                  <input
                    id="fc-chapter"
                    type="text"
                    value={newCard.chapterName || ''}
                    onChange={(e) => setNewCard({ ...newCard, chapterName: e.target.value })}
                    className="w-full px-3 py-2 rounded-xl bg-slate-950 border border-slate-700 text-white"
                  />
                </div>
              </div>

              <div>
                <label htmlFor="fc-title" className="text-slate-400 font-semibold uppercase block mb-1">Card Title</label>
                <input
                  id="fc-title"
                  type="text"
                  required
                  value={newCard.title}
                  onChange={(e) => setNewCard({ ...newCard, title: e.target.value })}
                  className="w-full px-3 py-2 rounded-xl bg-slate-950 border border-slate-700 text-white"
                />
              </div>

              <div>
                <label htmlFor="fc-front" className="text-slate-400 font-semibold uppercase block mb-1">Front Prompt Text</label>
                <textarea
                  id="fc-front"
                  rows={3}
                  required
                  value={newCard.frontText}
                  onChange={(e) => setNewCard({ ...newCard, frontText: e.target.value })}
                  className="w-full px-3 py-2 rounded-xl bg-slate-950 border border-slate-700 text-white"
                />
              </div>

              <div>
                <label htmlFor="fc-back" className="text-slate-400 font-semibold uppercase block mb-1">Back Formula HTML / LaTeX</label>
                <textarea
                  id="fc-back"
                  rows={3}
                  required
                  value={newCard.backFormulaHtml}
                  onChange={(e) => setNewCard({ ...newCard, backFormulaHtml: e.target.value })}
                  className="w-full px-3 py-2 rounded-xl bg-slate-950 border border-slate-700 text-white font-mono text-xs"
                />
                <div className="mt-2 p-3 rounded-xl border border-slate-800 bg-slate-950/60">
                  <div className="flex items-center gap-1.5 text-[10px] uppercase font-bold text-violet-400 mb-1">
                    <Eye className="w-3 h-3" /> Live Sanitized LaTeX Preview
                  </div>
                  <LatexRenderer content={newCard.backFormulaHtml} />
                </div>
              </div>

              <div className="pt-4 flex justify-end gap-3 border-t border-slate-800">
                <button
                  type="button"
                  onClick={() => setIsNewCardOpen(false)}
                  className="px-4 py-2 rounded-xl border border-slate-700 text-slate-300 hover:bg-slate-800 cursor-pointer"
                >
                  Cancel
                </button>
                <button
                  type="submit"
                  className="px-5 py-2 rounded-xl bg-violet-600 hover:bg-violet-500 text-white font-bold transition-all cursor-pointer"
                >
                  Save Flashcard
                </button>
              </div>
            </form>
          </div>
        </div>
      )}

      {/* Edit Branch Cutoffs Drawer */}
      {editingCollege && (
        <div
          role="dialog"
          aria-modal="true"
          className="fixed inset-0 z-50 bg-[var(--color-scrim)] backdrop-blur-sm flex justify-end"
        >
          <div className="w-full max-w-lg bg-slate-900 border-l border-slate-800 p-6 h-full overflow-y-auto space-y-5">
            <div className="flex items-center justify-between pb-4 border-b border-slate-800">
              <div>
                <h3 className="text-lg font-bold text-white">Edit Branch Cutoffs</h3>
                <p className="text-xs text-slate-400">{editingCollege.name} ({editingCollege.id})</p>
              </div>
              <button
                type="button"
                onClick={() => setEditingCollege(null)}
                className="p-2 text-slate-400 hover:text-white rounded-lg hover:bg-slate-800 cursor-pointer"
              >
                <X className="w-5 h-5" />
              </button>
            </div>

            <form onSubmit={handleSaveCutoffs} className="space-y-4 text-xs">
              <div>
                <label htmlFor="branch-select" className="text-slate-400 font-semibold uppercase block mb-1">
                  Select Branch (Populated from College)
                </label>
                <select
                  id="branch-select"
                  value={selectedBranchCode}
                  onChange={(e) => {
                    const code = e.target.value;
                    setSelectedBranchCode(code);
                    const b = editingCollege.branches.find((br) => br.branchCode === code);
                    setBranchSeats(b?.seats);
                  }}
                  className="w-full px-3 py-2 rounded-xl bg-slate-950 border border-slate-700 text-white"
                >
                  {editingCollege.branches.map((b) => (
                    <option key={b.branchCode} value={b.branchCode}>
                      {b.branchName} ({b.branchCode})
                    </option>
                  ))}
                </select>
              </div>

              <div className="grid grid-cols-2 gap-3">
                <div>
                  <label htmlFor="cutoff-year" className="text-slate-400 font-semibold uppercase block mb-1">Year</label>
                  <select
                    id="cutoff-year"
                    value={cutoffYear}
                    onChange={(e) => setCutoffYear(e.target.value)}
                    className="w-full px-3 py-2 rounded-xl bg-slate-950 border border-slate-700 text-white"
                  >
                    <option value="2025">2025</option>
                    <option value="2024">2024</option>
                    <option value="2023">2023</option>
                  </select>
                </div>
                <div>
                  <label htmlFor="cutoff-cat" className="text-slate-400 font-semibold uppercase block mb-1">Category</label>
                  <select
                    id="cutoff-cat"
                    value={cutoffCategory}
                    onChange={(e) => setCutoffCategory(e.target.value)}
                    className="w-full px-3 py-2 rounded-xl bg-slate-950 border border-slate-700 text-white"
                  >
                    <option value="OPEN">OPEN (General)</option>
                    <option value="EWS">EWS</option>
                    <option value="OBC-NCL">OBC-NCL</option>
                    <option value="SC">SC</option>
                    <option value="ST">ST</option>
                  </select>
                </div>
              </div>

              <div className="grid grid-cols-2 gap-3">
                <div>
                  <label htmlFor="cutoff-rank" className="text-slate-400 font-semibold uppercase block mb-1">Closing Rank</label>
                  <input
                    id="cutoff-rank"
                    type="number"
                    required
                    value={cutoffRank}
                    onChange={(e) => setCutoffRank(parseInt(e.target.value) || 0)}
                    className="w-full px-3 py-2 rounded-xl bg-slate-950 border border-slate-700 text-white"
                  />
                </div>
                <div>
                  <label htmlFor="cutoff-seats" className="text-slate-400 font-semibold uppercase block mb-1">Total Seats (Optional)</label>
                  <input
                    id="cutoff-seats"
                    type="number"
                    value={branchSeats ?? ''}
                    onChange={(e) =>
                      setBranchSeats(e.target.value === '' ? undefined : parseInt(e.target.value))
                    }
                    placeholder="e.g. 120"
                    className="w-full px-3 py-2 rounded-xl bg-slate-950 border border-slate-700 text-white"
                  />
                </div>
              </div>

              <div className="pt-4 flex justify-end gap-3 border-t border-slate-800">
                <button
                  type="button"
                  onClick={() => setEditingCollege(null)}
                  className="px-4 py-2 rounded-xl border border-slate-700 text-slate-300 hover:bg-slate-800 cursor-pointer"
                >
                  Cancel
                </button>
                <button
                  type="submit"
                  className="px-5 py-2 rounded-xl bg-emerald-600 hover:bg-emerald-500 text-white font-bold transition-all cursor-pointer"
                >
                  Save Cutoffs
                </button>
              </div>
            </form>
          </div>
        </div>
      )}

      {/* Delete Flashcard Confirmation Dialog */}
      {deleteCardTarget && (
        <ConfirmDialog
          isOpen={true}
          title="Delete RFC Flashcard"
          description={`Permanently remove card ${deleteCardTarget.cardId} ("${deleteCardTarget.title}") from the flashcard deck. Type the card ID to confirm.`}
          confirmTextRequired={deleteCardTarget.cardId}
          isDestructive={true}
          confirmLabel="Delete Card"
          onConfirm={handleDeleteCardConfirm}
          onCancel={() => setDeleteCardTarget(null)}
        />
      )}
    </div>
  );
};

export default SuperAdminContent;
