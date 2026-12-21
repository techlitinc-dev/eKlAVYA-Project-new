import 'package:material_ui/material_ui.dart';

import '../../../../core/design_system/components/ai_fallback_badge.dart';
import '../../../../core/design_system/components/latex_renderer.dart';
import '../../../../core/design_system/tokens/colors.dart';
import '../../../../core/design_system/tokens/spacing.dart';
import '../../../../core/design_system/tokens/typography.dart';

/// Date divider pill displayed between chat turns from different calendar days.
class MentorDateDivider extends StatelessWidget {
  const MentorDateDivider({super.key, required this.date, this.now});

  final DateTime date;
  final DateTime? now;

  String _formatDateLabel(DateTime target, DateTime reference) {
    final targetDay = DateTime(target.year, target.month, target.day);
    final refDay = DateTime(reference.year, reference.month, reference.day);
    final diffDays = refDay.difference(targetDay).inDays;
    if (diffDays == 0) return 'Today';
    if (diffDays == 1) return 'Yesterday';
    const months = <String>[
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${target.day} ${months[target.month - 1]} ${target.year}';
  }

  @override
  Widget build(BuildContext context) {
    final label = _formatDateLabel(date, now ?? DateTime.now());
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: EklavyaSpacing.space2),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: EklavyaSpacing.space3,
            vertical: EklavyaSpacing.space1,
          ),
          decoration: BoxDecoration(
            color: EklavyaColors.glassSurfaceStrong,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: EklavyaColors.glassBorder),
          ),
          child: Text(
            label,
            style: EklavyaTypography.caption.copyWith(
              color: EklavyaColors.textSecondary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}

/// Role-styled Hermes Socratic chat bubble with [LatexRenderer], optional mock
/// fallback disclosure badge (`Task 9.6`), and honest error styling (`GAP-017`).
class MentorChatBubble extends StatelessWidget {
  const MentorChatBubble({
    super.key,
    required this.isUser,
    required this.text,
    this.meta,
    this.isMockFallback = false,
    this.isError = false,
    this.onRetry,
  });

  final bool isUser;
  final String text;
  final String? meta;
  final bool isMockFallback;
  final bool isError;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final textColor = isUser
        ? EklavyaColors.pearl
        : (isError ? EklavyaColors.dangerText : EklavyaColors.textPrimary);

    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: EklavyaSpacing.space2),
        padding: const EdgeInsets.all(EklavyaSpacing.space3),
        constraints: const BoxConstraints(maxWidth: 320),
        decoration: BoxDecoration(
          gradient: isUser ? EklavyaColors.ctaGradient : null,
          color: isUser
              ? null
              : (isError
                  ? EklavyaColors.roseBg
                  : EklavyaColors.glassSurfaceStrong),
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(16),
            topRight: const Radius.circular(16),
            bottomLeft: Radius.circular(isUser ? 16 : 4),
            bottomRight: Radius.circular(isUser ? 4 : 16),
          ),
          border: Border.all(
            color: isError
                ? EklavyaColors.error
                : (isUser
                    ? EklavyaColors.primaryStrong.withValues(alpha: 0.35)
                    : EklavyaColors.glassBorder),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (meta != null || isMockFallback || isError)
              Padding(
                padding: const EdgeInsets.only(bottom: EklavyaSpacing.space1),
                child: Wrap(
                  spacing: EklavyaSpacing.space2,
                  runSpacing: EklavyaSpacing.space1,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (meta != null)
                      Text(
                        meta!,
                        style: EklavyaTypography.caption.copyWith(
                          color: isUser
                              ? EklavyaColors.pearl.withValues(alpha: 0.85)
                              : EklavyaColors.primaryVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    if (isMockFallback) const AiFallbackBadge(),
                    if (isError)
                      const Icon(
                        Icons.error_outline_rounded,
                        size: 16,
                        color: EklavyaColors.error,
                      ),
                  ],
                ),
              ),
            LatexRenderer(
              content: text,
              style: EklavyaTypography.bodySmall.copyWith(color: textColor),
            ),
            if (isError && onRetry != null)
              Padding(
                padding: const EdgeInsets.only(top: EklavyaSpacing.space2),
                child: TextButton.icon(
                  onPressed: onRetry,
                  icon: const Icon(Icons.refresh_rounded, size: 16),
                  label: const Text('Retry'),
                  style: TextButton.styleFrom(
                    foregroundColor: EklavyaColors.dangerText,
                    padding: const EdgeInsets.symmetric(
                      horizontal: EklavyaSpacing.space2,
                      vertical: EklavyaSpacing.space1,
                    ),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Animated three-dot bounce typing indicator shown inside a left-aligned mentor
/// bubble while Hermes is generating a reply (`Task 9.3`).
class ThreeDotTypingIndicator extends StatefulWidget {
  const ThreeDotTypingIndicator({super.key});

  @override
  State<ThreeDotTypingIndicator> createState() =>
      _ThreeDotTypingIndicatorState();
}

class _ThreeDotTypingIndicatorState extends State<ThreeDotTypingIndicator>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reducedMotion =
        MediaQuery.maybeOf(context)?.disableAnimations ?? false;

    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        key: const Key('mentor_typing_indicator'),
        margin: const EdgeInsets.only(bottom: EklavyaSpacing.space2),
        padding: const EdgeInsets.symmetric(
          horizontal: EklavyaSpacing.space3,
          vertical: EklavyaSpacing.space2,
        ),
        decoration: BoxDecoration(
          color: EklavyaColors.glassSurfaceStrong,
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(16),
            topRight: Radius.circular(16),
            bottomLeft: Radius.circular(4),
            bottomRight: Radius.circular(16),
          ),
          border: Border.all(color: EklavyaColors.glassBorder),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: List<Widget>.generate(3, (index) {
            return AnimatedBuilder(
              animation: _controller,
              builder: (context, _) {
                final phase = (_controller.value - index * 0.18) % 1.0;
                final bounce = reducedMotion
                    ? 0.0
                    : (phase < 0.5 ? -4.0 * (1 - (phase - 0.25).abs() * 4).clamp(0.0, 1.0) : 0.0);
                return Transform.translate(
                  offset: Offset(0, bounce),
                  child: Container(
                    width: 7,
                    height: 7,
                    margin: EdgeInsets.only(
                      right: index == 2 ? 0 : EklavyaSpacing.space1,
                    ),
                    decoration: BoxDecoration(
                      color: EklavyaColors.primaryStrong.withValues(alpha: 0.7),
                      shape: BoxShape.circle,
                    ),
                  ),
                );
              },
            );
          }),
        ),
      ),
    );
  }
}
