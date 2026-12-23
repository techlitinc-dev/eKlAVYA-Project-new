import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/design_system/components/empty_state.dart';
import '../../../../core/design_system/components/error_state.dart';
import '../../../../core/design_system/components/glass_button.dart';
import '../../../../core/design_system/components/glass_card.dart';
import '../../../../core/design_system/components/glass_chip.dart';
import '../../../../core/design_system/components/glass_text_field.dart';
import '../../../../core/design_system/components/latex_renderer.dart';
import '../../../../core/design_system/components/skeleton_loader.dart';
import '../../../../core/design_system/components/status_pill.dart';
import '../../../../core/design_system/glass_background.dart';
import '../../../../core/design_system/tokens/colors.dart';
import '../../../../core/utils/text_formatter.dart';
import '../../../../core/design_system/tokens/spacing.dart';
import '../../../../core/design_system/tokens/typography.dart';
import '../../../../router/routes.dart';
import '../../data/dtos/revision_dtos.dart';
import '../controllers/revision_controller.dart';
import '../providers/revision_providers.dart';
import '../widgets/flashcard_runner.dart';

/// Revision Hub — Flashcards, Smart Notebooks, Error Notebook (Phase 15 / J7).
class RevisionHubPage extends ConsumerStatefulWidget {
  const RevisionHubPage({super.key});

  @override
  ConsumerState<RevisionHubPage> createState() => _RevisionHubPageState();
}

class _RevisionHubPageState extends ConsumerState<RevisionHubPage> {
  @override
  Widget build(BuildContext context) {
    final state = ref.watch(revisionControllerProvider);
    final controller = ref.read(revisionControllerProvider.notifier);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Revision Hub'),
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      body: GlassBackground(
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                    horizontal: EklavyaSpacing.space4,
                    vertical: EklavyaSpacing.space2),
                child: _RevisionHubTabBar(
                  activeTab: state.activeTab,
                  onTabChanged: controller.onTabChanged,
                ),
              ),
              Expanded(
                child: switch (state.activeTab) {
                  0 => _FlashcardsTab(state: state, controller: controller),
                  1 => _NotebooksTab(state: state, controller: controller),
                  _ => _ErrorsTab(state: state, controller: controller),
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Tab 1: Flashcards ──────────────────────────────────────────────────────

class _FlashcardsTab extends ConsumerWidget {
  const _FlashcardsTab({required this.state, required this.controller});

  final RevisionState state;
  final RevisionController controller;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ListView(
      padding: const EdgeInsets.all(EklavyaSpacing.space4),
      children: [
        Wrap(
          spacing: EklavyaSpacing.space2,
          runSpacing: EklavyaSpacing.space2,
          children: [
            for (final s in kRevisionSubjects)
              GlassChip(
                label: s.label,
                isSelected: state.deckSubject == s.value,
                onSelected: (_) => controller.onDeckSubjectChanged(s.value),
              ),
          ],
        ),
        const SizedBox(height: EklavyaSpacing.space2),
        Wrap(
          spacing: EklavyaSpacing.space2,
          runSpacing: EklavyaSpacing.space2,
          children: [
            for (final c in kRevisionChapters)
              GlassChip(
                label: c.label,
                isSelected: state.deckChapter == c.value,
                onSelected: (_) => controller.onDeckChapterChanged(c.value),
              ),
          ],
        ),
        const SizedBox(height: EklavyaSpacing.space3),

        if (state.isLoadingDeck)
          const Padding(
            padding: EdgeInsets.all(EklavyaSpacing.space4),
            child: SkeletonLoader(height: 200, width: double.infinity),
          )
        else if (state.deckError != null)
          ErrorState(
            title: 'Could not load flashcards',
            message: state.deckError!,
            onRetry: controller.loadDeck,
          )
        else if (state.deck == null || state.deck!.cards.isEmpty)
          const EmptyState(
            title: 'No cards in this deck',
            message: 'Try another subject or chapter combination.',
          )
        else ...[
          _DeckSummaryCard(
            subject: state.deckSubject,
            chapter: state.deckChapter,
            deck: state.deck!,
          ),
          const SizedBox(height: EklavyaSpacing.space3),
          FlashcardRunner(
            cards: state.deck!.cards,
            masteryByCard: state.masteryByCard,
            onMastery: (cardId, mastered) =>
                controller.markMastery(cardId, mastered: mastered),
          ),
        ],
      ],
    );
  }
}

class _DeckSummaryCard extends StatelessWidget {
  const _DeckSummaryCard({
    required this.subject,
    required this.chapter,
    required this.deck,
  });

  final String subject;
  final String chapter;
  final RfcDeckDto deck;

  @override
  Widget build(BuildContext context) {
    final total = deck.totalCards > 0 ? deck.totalCards : deck.cards.length;
    final fraction = total > 0 ? (deck.masteredCount / total).clamp(0.0, 1.0) : 0.0;

    return GlassCard(
      key: const Key('flashcard_deck_card'),
      padding: const EdgeInsets.all(EklavyaSpacing.space3),
      child: Row(
        children: [
          SizedBox(
            width: 48,
            height: 48,
            child: Stack(
              alignment: Alignment.center,
              children: [
                CircularProgressIndicator(
                  key: const Key('flashcard_mastery_ring'),
                  value: fraction,
                  strokeWidth: 5,
                  backgroundColor: EklavyaColors.glassSurface,
                  valueColor: const AlwaysStoppedAnimation<Color>(
                    EklavyaColors.success,
                  ),
                ),
                Text(
                  '${(fraction * 100).round()}%',
                  style: EklavyaTypography.caption.copyWith(
                    fontWeight: FontWeight.bold,
                    color: EklavyaColors.textPrimary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: EklavyaSpacing.space3),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${EklavyaTextFormatter.formatLabel(subject)} • ${EklavyaTextFormatter.formatLabel(chapter)}',
                  style: EklavyaTypography.bodySmall.copyWith(
                    fontWeight: FontWeight.bold,
                    color: EklavyaColors.textPrimary,
                  ),
                ),
                const SizedBox(height: EklavyaSpacing.space1),
                Wrap(
                  spacing: EklavyaSpacing.space1,
                  runSpacing: EklavyaSpacing.space1,
                  children: [
                    StatusPill(
                      label: '$total cards',
                      type: StatusPillType.info,
                    ),
                    StatusPill(
                      key: const Key('deck_mastered_chip'),
                      label: '${deck.masteredCount} mastered',
                      type: StatusPillType.success,
                    ),
                    StatusPill(
                      key: const Key('deck_revision_chip'),
                      label: '${deck.needsRevisionCount} still learning',
                      type: StatusPillType.warning,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Tab 2: Smart Notebooks ─────────────────────────────────────────────────

class _NotebooksTab extends ConsumerWidget {
  const _NotebooksTab({required this.state, required this.controller});

  final RevisionState state;
  final RevisionController controller;

  static const _palette = ['#1589EE', '#10B981', '#F59E0B', '#EF4444', '#8B5CF6'];

  Future<void> _showCreateDialog(BuildContext context) async {
    final titleController = TextEditingController();
    var selectedColor = _palette.first;
    final created = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => Dialog(
          backgroundColor: Colors.transparent,
          child: GlassCard(
            padding: const EdgeInsets.all(EklavyaSpacing.space4),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'New Smart Notebook',
                  style: EklavyaTypography.h2.copyWith(
                    color: EklavyaColors.textPrimary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: EklavyaSpacing.space3),
                GlassTextField(
                  controller: titleController,
                  label: 'Notebook title',
                  hint: 'e.g. Organic Named Reactions',
                ),
                const SizedBox(height: EklavyaSpacing.space3),
                Wrap(
                  spacing: EklavyaSpacing.space2,
                  children: [
                    for (final hex in _palette)
                      GestureDetector(
                        onTap: () => setState(() => selectedColor = hex),
                        child: Container(
                          width: 32,
                          height: 32,
                          decoration: BoxDecoration(
                            color:
                                Color(int.parse(hex.substring(1), radix: 16)),
                            shape: BoxShape.circle,
                            border: selectedColor == hex
                                ? Border.all(color: Colors.white, width: 2)
                                : null,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: EklavyaSpacing.space4),
                Row(
                  children: [
                    Expanded(
                      child: GlassButton(
                        text: 'Cancel',
                        variant: GlassButtonVariant.ghost,
                        onPressed: () => Navigator.of(ctx).pop(false),
                      ),
                    ),
                    const SizedBox(width: EklavyaSpacing.space2),
                    Expanded(
                      child: GlassButton(
                        text: 'Create',
                        variant: GlassButtonVariant.primary,
                        onPressed: () async {
                          final ok = await controller.createNotebook(
                            title: titleController.text,
                            colorHex: selectedColor,
                          );
                          if (ctx.mounted) Navigator.of(ctx).pop(ok);
                        },
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (created == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Notebook created')),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ListView(
      padding: const EdgeInsets.all(EklavyaSpacing.space4),
      children: [
        GlassButton(
          text: 'New Notebook',
          variant: GlassButtonVariant.secondary,
          icon: Icons.add_rounded,
          onPressed: () => _showCreateDialog(context),
        ),
        const SizedBox(height: EklavyaSpacing.space2),
        GlassCard(
          key: const Key('notebooks_gap048_info'),
          padding: const EdgeInsets.all(EklavyaSpacing.space3),
          child: Row(
            children: [
              const Icon(
                Icons.info_outline_rounded,
                size: 18,
                color: EklavyaColors.primaryVariant,
              ),
              const SizedBox(width: EklavyaSpacing.space2),
              Expanded(
                child: Text(
                  'Freeform rich notes are internal-only. Bookmark PYQs into notebooks to review them here.',
                  style: EklavyaTypography.caption.copyWith(
                    color: EklavyaColors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: EklavyaSpacing.space3),
        if (state.isLoadingNotebooks)
          const Padding(
            padding: EdgeInsets.all(EklavyaSpacing.space4),
            child: SkeletonLoader(height: 72, width: double.infinity),
          )
        else if (state.notebooksError != null)
          ErrorState(
            title: 'Could not load notebooks',
            message: state.notebooksError!,
            onRetry: controller.loadNotebooks,
          )
        else if (state.notebooks.isEmpty)
          const EmptyState(
            title: 'No notebooks yet',
            message: 'Create one, then bookmark PYQs into it from the PYQ Bank.',
          )
        else
          for (final nb in state.notebooks)
            Padding(
              padding: const EdgeInsets.only(bottom: EklavyaSpacing.space2),
              child: GestureDetector(
                onTap: () => context.push(
                  '${AppRoutes.childRevisionNotebook}?notebookId=${nb.notebookId}&title=${Uri.encodeComponent(nb.title)}',
                ),
                child: GlassCard(
                  padding: const EdgeInsets.all(EklavyaSpacing.space3),
                  child: Row(
                    children: [
                      Container(
                        width: 14,
                        height: 14,
                        decoration: BoxDecoration(
                          color: Color(
                              int.parse(nb.colorHex.substring(1), radix: 16)),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: EklavyaSpacing.space3),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              nb.title,
                              style: EklavyaTypography.body.copyWith(
                                color: EklavyaColors.textPrimary,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Text(
                              '${nb.questionCount} saved questions${nb.isPinned ? ' • pinned' : ''}',
                              style: EklavyaTypography.caption
                                  .copyWith(color: EklavyaColors.textSecondary),
                            ),
                          ],
                        ),
                      ),
                      const Icon(Icons.arrow_forward_ios_rounded,
                          size: 14, color: EklavyaColors.primaryVariant),
                    ],
                  ),
                ),
              ),
            ),
      ],
    );
  }
}

// ─── Tab 3: Error Notebook ──────────────────────────────────────────────────

class _ErrorsTab extends ConsumerStatefulWidget {
  const _ErrorsTab({required this.state, required this.controller});

  final RevisionState state;
  final RevisionController controller;

  @override
  ConsumerState<_ErrorsTab> createState() => _ErrorsTabState();
}

class _ErrorsTabState extends ConsumerState<_ErrorsTab> {
  String _sourceFilter = 'all';

  bool _matchesSource(ErrorNotebookItemDto e) {
    final name = e.testName.toLowerCase();
    return switch (_sourceFilter) {
      'practice' => name.contains('practice') || name.contains('cpyqb'),
      'diagnostic' => name.contains('diagnostic'),
      'custom' => name.contains('custom'),
      _ => true,
    };
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final controller = widget.controller;
    final visibleErrors = state.errors.where(_matchesSource).toList();

    return ListView(
      padding: const EdgeInsets.all(EklavyaSpacing.space4),
      children: [
        Wrap(
          spacing: EklavyaSpacing.space2,
          runSpacing: EklavyaSpacing.space2,
          children: [
            for (final src in const [
              (value: 'all', label: 'All Sources'),
              (value: 'practice', label: 'Practice'),
              (value: 'diagnostic', label: 'Diagnostic'),
              (value: 'custom', label: 'Custom'),
            ])
              GlassChip(
                key: Key('err_source_${src.value}'),
                label: src.label,
                isSelected: _sourceFilter == src.value,
                onSelected: (_) => setState(() => _sourceFilter = src.value),
              ),
          ],
        ),
        const SizedBox(height: EklavyaSpacing.space2),
        Wrap(
          spacing: EklavyaSpacing.space2,
          runSpacing: EklavyaSpacing.space2,
          children: [
            for (final t in kMistakeTypes)
              GlassChip(
                label: EklavyaTextFormatter.formatLabel(t),
                isSelected: state.errorMistakeFilter == t,
                onSelected: (_) => controller.onMistakeFilterChanged(t),
              ),
          ],
        ),
        const SizedBox(height: EklavyaSpacing.space3),
        if (state.resolveMessage != null) ...[
          GlassCard(
            borderColor: EklavyaColors.success.withAlpha(0x66),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    state.resolveMessage!,
                    style: EklavyaTypography.bodySmall
                        .copyWith(color: EklavyaColors.success),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded, size: 16),
                  onPressed: controller.clearResolveMessage,
                ),
              ],
            ),
          ),
          const SizedBox(height: EklavyaSpacing.space2),
        ],
        if (state.isLoadingErrors)
          const Padding(
            padding: EdgeInsets.all(EklavyaSpacing.space4),
            child: SkeletonLoader(height: 96, width: double.infinity),
          )
        else if (state.errorsError != null)
          ErrorState(
            title: 'Could not load errors',
            message: state.errorsError!,
            onRetry: controller.loadErrors,
          )
        else if (visibleErrors.isEmpty)
          const EmptyState(
            title: 'No unresolved errors',
            message: 'Wrong answers collect here automatically.',
          )
        else
          for (final e in visibleErrors)
            _ErrorCard(
              error: e,
              resolving: state.resolvingErrorId == e.errorId,
              onResolve: () => controller.resolveError(e.errorId),
            ),
      ],
    );
  }
}

class _ErrorCard extends StatefulWidget {
  const _ErrorCard({
    required this.error,
    required this.resolving,
    required this.onResolve,
  });

  final ErrorNotebookItemDto error;
  final bool resolving;
  final VoidCallback onResolve;

  @override
  State<_ErrorCard> createState() => _ErrorCardState();
}

class _ErrorCardState extends State<_ErrorCard> {
  bool _reAttemptOpen = false;
  final _reAttemptController = TextEditingController();
  String? _reAttemptResult;

  @override
  void dispose() {
    _reAttemptController.dispose();
    super.dispose();
  }

  void _checkReAttempt() {
    final given = _reAttemptController.text.trim().toUpperCase();
    final correct = widget.error.correctOption.trim().toUpperCase();
    setState(() {
      _reAttemptResult = given == correct
          ? 'Correct! You can mark this error mastered now.'
          : 'Not quite — the correct key is ${widget.error.correctOption}.';
    });
  }

  @override
  Widget build(BuildContext context) {
    final e = widget.error;
    return Padding(
      padding: const EdgeInsets.only(bottom: EklavyaSpacing.space3),
      child: GlassCard(
        borderColor: EklavyaColors.error.withAlpha(0x55),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                StatusPill(
                  label: EklavyaTextFormatter.formatLabel(e.mistakeType),
                  type: StatusPillType.error,
                ),
                const SizedBox(width: EklavyaSpacing.space2),
                Expanded(
                  child: Text(
                    '${e.subject} • ${e.chapter}${e.topic.isNotEmpty ? ' • ${e.topic}' : ''} • from ${e.testName}',
                    style: EklavyaTypography.caption
                        .copyWith(color: EklavyaColors.textSecondary),
                  ),
                ),
              ],
            ),
            if (e.createdAt.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(
                'Last wrong: ${e.createdAt}',
                style: EklavyaTypography.caption
                    .copyWith(color: EklavyaColors.textMuted),
              ),
            ],
            const SizedBox(height: EklavyaSpacing.space2),
            LatexRenderer(
              content: e.questionText,
              style: EklavyaTypography.body
                  .copyWith(color: EklavyaColors.textPrimary),
            ),
            const SizedBox(height: EklavyaSpacing.space2),
            Text(
              'Your answer: ${e.studentSelectedOption.isEmpty ? '—' : e.studentSelectedOption} • Correct key: ${e.correctOption}'
              '${e.attemptCount > 1 ? ' • ${e.attemptCount} attempts' : ''}',
              style: EklavyaTypography.caption
                  .copyWith(color: EklavyaColors.textSecondary),
            ),
            const SizedBox(height: EklavyaSpacing.space2),
            Row(
              children: [
                Expanded(
                  child: GlassButton(
                    key: Key('err_reattempt_${e.errorId}'),
                    text: _reAttemptOpen ? 'Hide Re-attempt' : 'Re-attempt',
                    variant: GlassButtonVariant.secondary,
                    onPressed: () =>
                        setState(() => _reAttemptOpen = !_reAttemptOpen),
                  ),
                ),
                const SizedBox(width: EklavyaSpacing.space2),
                Expanded(
                  child: GlassButton(
                    key: Key('err_resolve_${e.errorId}'),
                    text: '+10 pts — Mark Mastered',
                    variant: GlassButtonVariant.primary,
                    isLoading: widget.resolving,
                    onPressed: widget.resolving ? null : widget.onResolve,
                  ),
                ),
              ],
            ),
            if (_reAttemptOpen) ...[
              const SizedBox(height: EklavyaSpacing.space2),
              TextField(
                controller: _reAttemptController,
                decoration: const InputDecoration(
                  hintText: 'Type your answer (option key or value)…',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: EklavyaSpacing.space2),
              GlassButton(
                text: 'Check Answer',
                variant: GlassButtonVariant.secondary,
                onPressed: _checkReAttempt,
              ),
              if (_reAttemptResult != null)
                Padding(
                  padding: const EdgeInsets.only(top: EklavyaSpacing.space2),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _reAttemptResult!,
                        style: EklavyaTypography.bodySmall.copyWith(
                          color: _reAttemptResult!.startsWith('Correct')
                              ? EklavyaColors.success
                              : EklavyaColors.warning,
                        ),
                      ),
                      if (e.solutionText.isNotEmpty) ...[
                        const SizedBox(height: EklavyaSpacing.space1),
                        LatexRenderer(
                          content: e.solutionText,
                          style: EklavyaTypography.caption
                              .copyWith(color: EklavyaColors.textSecondary),
                        ),
                      ],
                    ],
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Responsive single-line segmented tab bar for Revision Hub.
///
/// Prevents awkward mid-word wrapping ("Flashca/rds", "Noteboo/ks") on
/// standard mobile widths while preserving the Soft Glass Violet styling.
class _RevisionHubTabBar extends StatelessWidget {
  const _RevisionHubTabBar({
    required this.activeTab,
    required this.onTabChanged,
  });

  final int activeTab;
  final ValueChanged<int> onTabChanged;

  static const _tabs = <({int index, String label, IconData icon})>[
    (index: 0, label: 'Flashcards', icon: Icons.style_rounded),
    (index: 1, label: 'Notebooks', icon: Icons.bookmark_rounded),
    (index: 2, label: 'Errors', icon: Icons.error_outline_rounded),
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: EklavyaColors.glassSurfaceStrong,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: EklavyaColors.glassBorder),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isCompact = constraints.maxWidth < 330;
          final items = [
            for (final tab in _tabs)
              _buildTab(
                tab: tab,
                selected: activeTab == tab.index,
                expand: !isCompact,
              ),
          ];
          if (isCompact) {
            return SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: items),
            );
          }
          return Row(children: items);
        },
      ),
    );
  }

  Widget _buildTab({
    required ({int index, String label, IconData icon}) tab,
    required bool selected,
    required bool expand,
  }) {
    final color =
        selected ? EklavyaColors.primaryDeep : EklavyaColors.textSecondary;
    final child = InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () => onTabChanged(tab.index),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        decoration: BoxDecoration(
          color: selected
              ? EklavyaColors.primary.withValues(alpha: 0.16)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected
                ? EklavyaColors.primaryStrong.withValues(alpha: 0.35)
                : Colors.transparent,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(tab.icon, size: 16, color: color),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                tab.label,
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.fade,
                style: EklavyaTypography.button.copyWith(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: color,
                ),
              ),
            ),
          ],
        ),
      ),
    );
    if (!expand) return child;
    // Give Flashcards/Notebooks slightly more flex than Errors so all 3 fit on 1 line.
    final flex = tab.index == 2 ? 8 : 11;
    return Expanded(flex: flex, child: child);
  }
}
