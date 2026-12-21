import 'package:material_ui/material_ui.dart';

import '../../../../core/design_system/components/glass_button.dart';
import '../../../../core/design_system/components/glass_card.dart';
import '../../../../core/design_system/tokens/colors.dart';
import '../../../../core/design_system/tokens/spacing.dart';
import '../../../../core/design_system/tokens/typography.dart';
import '../../data/dtos/mentor_dtos.dart';
import '../../domain/models/mentor_models.dart';

/// Top collapsible micro-topic state strip (`Task 9.3`).
///
/// Renders chips per micro-topic using state-specific colors:
/// untouched = glass, learning = amber, mastered = emerald, locked = violet + lock icon.
class MicroTopicPanel extends StatefulWidget {
  const MicroTopicPanel({
    super.key,
    required this.topics,
    required this.selectedTopicId,
    required this.onSelectTopic,
    required this.onLockedTopicTap,
  });

  final List<MentorTopicDto> topics;
  final String? selectedTopicId;
  final ValueChanged<String> onSelectTopic;
  final ValueChanged<MentorTopicDto> onLockedTopicTap;

  @override
  State<MicroTopicPanel> createState() => _MicroTopicPanelState();
}

class _MicroTopicPanelState extends State<MicroTopicPanel> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    if (widget.topics.isEmpty) return const SizedBox.shrink();

    MentorTopicDto? selected;
    for (final t in widget.topics) {
      if (t.microTopicId == widget.selectedTopicId) {
        selected = t;
        break;
      }
    }

    final masteredCount =
        widget.topics.where((t) => t.displayState == 'MASTERED').length;

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: EklavyaSpacing.space4,
        vertical: EklavyaSpacing.space1,
      ),
      child: GlassCard(
        padding: const EdgeInsets.symmetric(
          horizontal: EklavyaSpacing.space3,
          vertical: EklavyaSpacing.space2,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            InkWell(
              key: const Key('micro_topic_panel_toggle'),
              onTap: () => setState(() => _expanded = !_expanded),
              child: Row(
                children: [
                  const Icon(
                    Icons.hub_outlined,
                    size: 16,
                    color: EklavyaColors.primaryStrong,
                  ),
                  const SizedBox(width: EklavyaSpacing.space2),
                  Expanded(
                    child: Text(
                      selected != null
                          ? 'Topics ($masteredCount/${widget.topics.length} mastered) • ${selected.name}'
                          : 'Micro-Topics ($masteredCount/${widget.topics.length} mastered)',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: EklavyaTypography.caption.copyWith(
                        color: EklavyaColors.textPrimary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Icon(
                    _expanded
                        ? Icons.expand_less_rounded
                        : Icons.expand_more_rounded,
                    size: 20,
                    color: EklavyaColors.textSecondary,
                  ),
                ],
              ),
            ),
            if (_expanded) ...[
              const SizedBox(height: EklavyaSpacing.space2),
              Wrap(
                spacing: EklavyaSpacing.space2,
                runSpacing: EklavyaSpacing.space1,
                children: [
                  for (final topic in widget.topics)
                    _MicroTopicChip(
                      topic: topic,
                      selected: topic.microTopicId == widget.selectedTopicId,
                      onTap: () {
                        if (topic.conceptWallLocked) {
                          widget.onLockedTopicTap(topic);
                        } else {
                          widget.onSelectTopic(topic.microTopicId);
                        }
                      },
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _MicroTopicChip extends StatelessWidget {
  const _MicroTopicChip({
    required this.topic,
    required this.selected,
    required this.onTap,
  });

  final MentorTopicDto topic;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isLocked = topic.conceptWallLocked;
    final stateUpper = topic.displayState.toUpperCase();

    final Color bg;
    final Color fg;
    final Color border;
    if (isLocked || stateUpper == 'WALL' || stateUpper == 'LOCKED') {
      bg = EklavyaColors.softPink;
      fg = EklavyaColors.primaryDeep;
      border = EklavyaColors.primaryStrong;
    } else if (stateUpper == 'MASTERED') {
      bg = EklavyaColors.emeraldBg;
      fg = EklavyaColors.emeraldText;
      border = EklavyaColors.success;
    } else if (stateUpper == 'LEARNING') {
      bg = EklavyaColors.amberBg;
      fg = EklavyaColors.amberText;
      border = EklavyaColors.warning;
    } else {
      bg = EklavyaColors.glassSurfaceStrong;
      fg = EklavyaColors.textPrimary;
      border = EklavyaColors.glassBorder;
    }

    return ActionChip(
      key: Key('micro_topic_chip_${topic.microTopicId}'),
      backgroundColor: bg,
      side: BorderSide(
        color: selected ? EklavyaColors.primaryStrong : border,
        width: selected ? 1.8 : 1.0,
      ),
      avatar: isLocked
          ? const Icon(
              Icons.lock_rounded,
              size: 14,
              color: EklavyaColors.primaryDeep,
            )
          : stateUpper == 'MASTERED'
              ? const Icon(
                  Icons.check_circle_outline_rounded,
                  size: 14,
                  color: EklavyaColors.emeraldText,
                )
              : null,
      label: Text(
        topic.name,
        style: EklavyaTypography.caption.copyWith(
          color: fg,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
        ),
      ),
      onPressed: onTap,
    );
  }
}

/// Concept Wall explainer sheet shown when a student taps a locked topic (`Task 9.3`).
Future<void> showConceptWallSheet(
  BuildContext context, {
  required MentorTopicDto topic,
  VoidCallback? onPracticeWithHermes,
  VoidCallback? onTakeMasteryQuiz,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: EklavyaColors.glassFallbackSolid,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetContext) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          EklavyaSpacing.s5,
          EklavyaSpacing.s4,
          EklavyaSpacing.s5,
          EklavyaSpacing.s6,
        ),
        child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(EklavyaSpacing.s2),
                decoration: BoxDecoration(
                  color: EklavyaColors.softPink,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.lock_rounded,
                  color: EklavyaColors.primaryStrong,
                ),
              ),
              const SizedBox(width: EklavyaSpacing.s3),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Concept Wall Locked',
                      style: EklavyaTypography.h3.copyWith(
                        color: EklavyaColors.textPrimary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      '${topic.name} • ${topic.subject}',
                      style: EklavyaTypography.caption.copyWith(
                        color: EklavyaColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: EklavyaSpacing.s3),
          Text(
            'Why is this locked?\n'
            'Three consecutive failures on "${topic.name}" triggered a Concept Wall so you build solid intuition before advancing.',
            style: EklavyaTypography.bodySmall.copyWith(
              color: EklavyaColors.textPrimary,
            ),
          ),
          const SizedBox(height: EklavyaSpacing.s2),
          Text(
            'How to unlock:\n'
            '1. Complete prerequisite remediation with Hermes in Socratic chat.\n'
            '2. Score ≥70% twice in the Mastery Quiz or request an unlock via your Parent / SuperAdmin.',
            style: EklavyaTypography.bodySmall.copyWith(
              color: EklavyaColors.textSecondary,
            ),
          ),
          const SizedBox(height: EklavyaSpacing.s4),
          Row(
            children: [
              if (onPracticeWithHermes != null)
                Expanded(
                  child: GlassButton(
                    text: 'Remediate in Chat',
                    variant: GlassButtonVariant.secondary,
                    onPressed: () {
                      Navigator.of(sheetContext).pop();
                      onPracticeWithHermes();
                    },
                  ),
                ),
              if (onPracticeWithHermes != null && onTakeMasteryQuiz != null)
                const SizedBox(width: EklavyaSpacing.s2),
              if (onTakeMasteryQuiz != null)
                Expanded(
                  child: GlassButton(
                    text: 'Mastery Quiz',
                    variant: GlassButtonVariant.primary,
                    onPressed: () {
                      Navigator.of(sheetContext).pop();
                      onTakeMasteryQuiz();
                    },
                  ),
                ),
            ],
          ),
        ],
        ),
      ),
    ),
  );
}

/// Turn-cap & plan info sheet opened from the AppBar remaining-turns chip (`Task 9.3`).
Future<void> showMentorTurnCapSheet(
  BuildContext context, {
  required int turnsRemaining,
  required int dailyCap,
  required String plan,
}) {
  final isExhausted = turnsRemaining <= 0;
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: EklavyaColors.glassFallbackSolid,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetContext) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          EklavyaSpacing.s5,
          EklavyaSpacing.s4,
          EklavyaSpacing.s5,
          EklavyaSpacing.s6,
        ),
        child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            isExhausted ? 'Daily Turn Limit Reached' : 'Hermes Turn Budget',
            style: EklavyaTypography.h3.copyWith(
              color: isExhausted
                  ? EklavyaColors.dangerText
                  : EklavyaColors.textPrimary,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: EklavyaSpacing.s2),
          Text(
            'Remaining today: $turnsRemaining / $dailyCap turns (${plan.toUpperCase()} plan)',
            style: EklavyaTypography.body.copyWith(
              color: EklavyaColors.textPrimary,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: EklavyaSpacing.s2),
          Text(
            '• Free tier: 5 Hermes turns/day\n'
            '• Premium tier: 50 Hermes turns/day + priority multi-language reasoning\n\n'
            'Ask your Parent account to upgrade under Plan & Billing if you need higher daily capacity.',
            style: EklavyaTypography.bodySmall.copyWith(
              color: EklavyaColors.textSecondary,
            ),
          ),
          const SizedBox(height: EklavyaSpacing.s4),
          SizedBox(
            width: double.infinity,
            child: GlassButton(
              text: 'Got it',
              variant: GlassButtonVariant.primary,
              onPressed: () => Navigator.of(sheetContext).pop(),
            ),
          ),
        ],
        ),
      ),
    ),
  );
}

/// Daily study summary card rendered when `GET /api/hermes/today` returns one (`Task 9.3`).
class DailySummaryCard extends StatelessWidget {
  const DailySummaryCard({
    super.key,
    required this.summary,
    this.onDismiss,
  });

  final HermesDailySummary summary;
  final VoidCallback? onDismiss;

  @override
  Widget build(BuildContext context) {
    final text = summary.summaryText?.trim();
    if (!summary.summaryAvailable || text == null || text.isEmpty) {
      return const SizedBox.shrink();
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        EklavyaSpacing.space4,
        EklavyaSpacing.space2,
        EklavyaSpacing.space4,
        0,
      ),
      child: GlassCard(
        key: const Key('hermes_daily_summary_card'),
        borderColor: EklavyaColors.primary.withValues(alpha: 0.45),
        padding: const EdgeInsets.all(EklavyaSpacing.space3),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.auto_awesome_outlined,
                  size: 16,
                  color: EklavyaColors.primaryStrong,
                ),
                const SizedBox(width: EklavyaSpacing.space2),
                Expanded(
                  child: Text(
                    "Today's Hermes Summary (${summary.chatTurnsToday}/${summary.chatDailyCap} turns)",
                    style: EklavyaTypography.caption.copyWith(
                      color: EklavyaColors.primaryStrong,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (onDismiss != null)
                  IconButton(
                    icon: const Icon(Icons.close_rounded, size: 16),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                    onPressed: onDismiss,
                  ),
              ],
            ),
            const SizedBox(height: EklavyaSpacing.space1),
            Text(
              text,
              style: EklavyaTypography.bodySmall.copyWith(
                color: EklavyaColors.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
