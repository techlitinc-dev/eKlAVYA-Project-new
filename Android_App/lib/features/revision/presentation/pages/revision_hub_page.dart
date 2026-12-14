import 'dart:math' as math;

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
import '../../../../core/design_system/tokens/spacing.dart';
import '../../../../core/design_system/tokens/typography.dart';
import '../../../../router/routes.dart';
import '../../data/dtos/revision_dtos.dart';
import '../controllers/revision_controller.dart';
import '../providers/revision_providers.dart';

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
                child: SegmentedButton<int>(
                  segments: const [
                    ButtonSegment(
                        value: 0,
                        icon: Icon(Icons.style_rounded),
                        label: Text('Flashcards')),
                    ButtonSegment(
                        value: 1,
                        icon: Icon(Icons.bookmark_rounded),
                        label: Text('Notebooks')),
                    ButtonSegment(
                        value: 2,
                        icon: Icon(Icons.error_outline_rounded),
                        label: Text('Errors')),
                  ],
                  selected: {state.activeTab},
                  onSelectionChanged: (s) => controller.onTabChanged(s.first),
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
          Text(
            '${state.deck!.totalCards} cards • ${state.deck!.masteredCount} mastered • ${state.deck!.needsRevisionCount} need revision',
            style: EklavyaTypography.caption
                .copyWith(color: EklavyaColors.textSecondary),
          ),
          const SizedBox(height: EklavyaSpacing.space2),
          SizedBox(
            height: 300,
            child: PageView.builder(
              itemCount: state.deck!.cards.length,
              itemBuilder: (context, i) => Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: EklavyaSpacing.space2),
                child: FlipFlashcard(
                  card: state.deck!.cards[i],
                  mastery: state.masteryByCard[state.deck!.cards[i].cardId],
                  onMastery: (mastered) => controller.markMastery(
                    state.deck!.cards[i].cardId,
                    mastered: mastered,
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// 3D flip flashcard (task.md 15.4): front prompt, back LaTeX formula +
/// key takeaways, with Got It / Needs Revision mastery actions.
class FlipFlashcard extends StatefulWidget {
  const FlipFlashcard({
    super.key,
    required this.card,
    required this.mastery,
    required this.onMastery,
  });

  final RfcCardDto card;
  final String? mastery;
  final ValueChanged<bool> onMastery;

  @override
  State<FlipFlashcard> createState() => _FlipFlashcardState();
}

class _FlipFlashcardState extends State<FlipFlashcard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _angle;
  bool _showBack = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 400),
    );
    _angle = Tween<double>(begin: 0, end: math.pi).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _flip() {
    setState(() => _showBack = !_showBack);
    if (_showBack) {
      _controller.forward();
    } else {
      _controller.reverse();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Expanded(
          child: GestureDetector(
            onTap: _flip,
            child: AnimatedBuilder(
              animation: _angle,
              builder: (context, child) {
                final angle = _angle.value;
                final showBackFace = angle > math.pi / 2;
                return Transform(
                  transform: Matrix4.identity()
                    ..setEntry(3, 2, 0.001)
                    ..rotateY(angle),
                  alignment: Alignment.center,
                  child: showBackFace
                      ? Transform(
                          transform: Matrix4.identity()..rotateY(math.pi),
                          alignment: Alignment.center,
                          child: _buildFace(back: true),
                        )
                      : _buildFace(back: false),
                );
              },
            ),
          ),
        ),
        const SizedBox(height: EklavyaSpacing.space2),
        Row(
          children: [
            Expanded(
              child: GlassButton(
                text: '✓ Got It',
                variant: GlassButtonVariant.primary,
                onPressed: () => widget.onMastery(true),
              ),
            ),
            const SizedBox(width: EklavyaSpacing.space2),
            Expanded(
              child: GlassButton(
                text: '↻ Needs Revision',
                variant: GlassButtonVariant.secondary,
                onPressed: () => widget.onMastery(false),
              ),
            ),
          ],
        ),
        if (widget.mastery != null)
          Padding(
            padding: const EdgeInsets.only(top: EklavyaSpacing.space1),
            child: Text(
              widget.mastery == 'mastered'
                  ? 'Marked as mastered'
                  : 'Queued for revision',
              style: EklavyaTypography.caption.copyWith(
                color: widget.mastery == 'mastered'
                    ? EklavyaColors.success
                    : EklavyaColors.warning,
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildFace({required bool back}) {
    final card = widget.card;
    return GlassCard(
      padding: const EdgeInsets.all(EklavyaSpacing.space4),
      borderColor: back ? EklavyaColors.success.withAlpha(0x66) : EklavyaColors.glassBorder,
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    card.chapterName.isEmpty ? card.subjectId : card.chapterName,
                    style: EklavyaTypography.caption.copyWith(
                      color: EklavyaColors.primaryVariant,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                StatusPill(
                  label: back ? 'BACK' : 'TAP TO FLIP',
                  type: back ? StatusPillType.success : StatusPillType.neutral,
                ),
              ],
            ),
            const SizedBox(height: EklavyaSpacing.space2),
            Text(
              card.title,
              style: EklavyaTypography.h2.copyWith(
                color: EklavyaColors.textPrimary,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: EklavyaSpacing.space3),
            if (back) ...[
              LatexRenderer(
                content: card.backFormulaHtml,
                style: EklavyaTypography.body
                    .copyWith(color: EklavyaColors.textPrimary),
              ),
              if (card.keyTakeaways.isNotEmpty) ...[
                const SizedBox(height: EklavyaSpacing.space2),
                Text(
                  'Key takeaways: ${card.keyTakeaways}',
                  style: EklavyaTypography.bodySmall
                      .copyWith(color: EklavyaColors.textSecondary),
                ),
              ],
            ] else
              LatexRenderer(
                content: card.frontText,
                style: EklavyaTypography.body
                    .copyWith(color: EklavyaColors.textPrimary),
              ),
          ],
        ),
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

class _ErrorsTab extends ConsumerWidget {
  const _ErrorsTab({required this.state, required this.controller});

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
            for (final t in kMistakeTypes)
              GlassChip(
                label: t.replaceAll('_', ' '),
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
        else if (state.errors.isEmpty)
          const EmptyState(
            title: 'No unresolved errors',
            message:
                'Mistakes from PYQ practice and custom tests appear here automatically.',
          )
        else
          for (final e in state.errors)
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
                  label: e.mistakeType.replaceAll('_', ' ').toUpperCase(),
                  type: StatusPillType.error,
                ),
                const SizedBox(width: EklavyaSpacing.space2),
                Expanded(
                  child: Text(
                    '${e.subject} • ${e.chapter} • from ${e.testName}',
                    style: EklavyaTypography.caption
                        .copyWith(color: EklavyaColors.textSecondary),
                  ),
                ),
              ],
            ),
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
                    text: _reAttemptOpen ? 'Hide Re-attempt' : 'Re-attempt',
                    variant: GlassButtonVariant.secondary,
                    onPressed: () =>
                        setState(() => _reAttemptOpen = !_reAttemptOpen),
                  ),
                ),
                const SizedBox(width: EklavyaSpacing.space2),
                Expanded(
                  child: GlassButton(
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
