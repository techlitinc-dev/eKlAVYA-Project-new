import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../../core/design_system/components/glass_button.dart';
import '../../../../core/design_system/components/glass_card.dart';
import '../../../../core/design_system/components/latex_renderer.dart';
import '../../../../core/design_system/components/status_pill.dart';
import '../../../../core/design_system/tokens/colors.dart';
import '../../../../core/design_system/tokens/spacing.dart';
import '../../../../core/design_system/tokens/typography.dart';
import '../../data/dtos/revision_dtos.dart';

/// Swipeable 3D flashcard runner (`Task 12.2`).
class FlashcardRunner extends StatefulWidget {
  const FlashcardRunner({
    super.key,
    required this.cards,
    required this.masteryByCard,
    required this.onMastery,
  });

  final List<RfcCardDto> cards;
  final Map<String, String> masteryByCard;
  final void Function(String cardId, bool mastered) onMastery;

  @override
  State<FlashcardRunner> createState() => _FlashcardRunnerState();
}

class _FlashcardRunnerState extends State<FlashcardRunner> {
  final PageController _pageController = PageController();
  int _currentPage = 0;

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _handleMastery(int index, String cardId, bool mastered) {
    widget.onMastery(cardId, mastered);
    if (index + 1 < widget.cards.length && _pageController.hasClients) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOut,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Card ${_currentPage + 1} of ${widget.cards.length}',
              style: EklavyaTypography.caption.copyWith(
                color: EklavyaColors.textSecondary,
                fontWeight: FontWeight.w600,
              ),
            ),
            Text(
              'Swipe to navigate',
              style: EklavyaTypography.caption.copyWith(
                color: EklavyaColors.textMuted,
              ),
            ),
          ],
        ),
        const SizedBox(height: EklavyaSpacing.space2),
        SizedBox(
          height: 310,
          child: PageView.builder(
            key: const Key('flashcard_page_view'),
            controller: _pageController,
            itemCount: widget.cards.length,
            onPageChanged: (idx) => setState(() => _currentPage = idx),
            itemBuilder: (context, i) {
              final card = widget.cards[i];
              return Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: EklavyaSpacing.space1),
                child: FlipFlashcard(
                  key: Key('flip_card_${card.cardId}'),
                  card: card,
                  mastery: widget.masteryByCard[card.cardId],
                  onMastery: (mastered) =>
                      _handleMastery(i, card.cardId, mastered),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

/// 3D flip flashcard (`Task 12.2`): `Transform` + `Matrix4` perspective rotation
/// with back-face hidden, front prompt, back LaTeX formula + key takeaways,
/// and "Know it" / "Still learning" mastery actions.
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
            key: Key('flip_gesture_${widget.card.cardId}'),
            onTap: _flip,
            child: AnimatedBuilder(
              animation: _angle,
              builder: (context, child) {
                final angle = _angle.value;
                final showBackFace = angle > math.pi / 2;
                return Transform(
                  key: Key('flip_transform_${widget.card.cardId}'),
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
                key: Key('know_it_btn_${widget.card.cardId}'),
                text: 'Know it',
                variant: GlassButtonVariant.primary,
                onPressed: () => widget.onMastery(true),
              ),
            ),
            const SizedBox(width: EklavyaSpacing.space2),
            Expanded(
              child: GlassButton(
                key: Key('still_learning_btn_${widget.card.cardId}'),
                text: 'Still learning',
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
      key: Key(back ? 'card_back_${card.cardId}' : 'card_front_${card.cardId}'),
      padding: const EdgeInsets.all(EklavyaSpacing.space4),
      borderColor: back
          ? EklavyaColors.success.withAlpha(0x66)
          : EklavyaColors.glassBorder,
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
