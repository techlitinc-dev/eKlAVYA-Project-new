import 'package:material_ui/material_ui.dart';

import '../../../../core/design_system/components/glass_card.dart';
import '../../../../core/design_system/tokens/colors.dart';
import '../../../../core/design_system/tokens/spacing.dart';
import '../../../../core/design_system/tokens/typography.dart';
import '../../data/dto/analytics_dtos.dart';

/// Subject performance card displaying score, accuracy bar, strengths/weaknesses chips,
/// top/weak topics, and optional AI insights (§6.2.2).
class SubjectAnalysisCard extends StatelessWidget {
  const SubjectAnalysisCard({
    super.key,
    required this.subject,
  });

  final SubjectAnalysis subject;

  @override
  Widget build(BuildContext context) {
    final accuracyNormalized = (subject.accuracy / 100.0).clamp(0.0, 1.0);

    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header: Subject Name and Score / MaxScore
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  subject.subject,
                  style: EklavyaTypography.h2.copyWith(
                    color: EklavyaColors.textPrimary,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: EklavyaSpacing.space2,
                  vertical: EklavyaSpacing.space1,
                ),
                decoration: BoxDecoration(
                  color: EklavyaColors.primary.withAlpha(0x1F),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  '${subject.score} / ${subject.maxScore} (${subject.percentage.toStringAsFixed(1)}%)',
                  style: EklavyaTypography.body.copyWith(
                    fontWeight: FontWeight.bold,
                    color: EklavyaColors.primaryVariant,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: EklavyaSpacing.space3),

          // Accuracy Progress Bar with accessible semantics (§6.4)
          Semantics(
            label:
                '${subject.subject} accuracy ${subject.accuracy.toStringAsFixed(1)} percent',
            value: '${subject.accuracy.toStringAsFixed(1)}%',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Accuracy',
                      style: EklavyaTypography.caption.copyWith(
                        color: EklavyaColors.textSecondary,
                      ),
                    ),
                    Text(
                      '${subject.accuracy.toStringAsFixed(1)}%',
                      style: EklavyaTypography.caption.copyWith(
                        color: EklavyaColors.textPrimary,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: EklavyaSpacing.space1),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: accuracyNormalized,
                    minHeight: 6,
                    backgroundColor: EklavyaColors.glassBorder,
                    valueColor: AlwaysStoppedAnimation<Color>(
                      _getAccuracyColor(subject.accuracy),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: EklavyaSpacing.space3),

          // Question Statistics
          Row(
            children: [
              _StatItem(
                label: 'Attempted',
                value: '${subject.attempted}/${subject.totalQuestions}',
              ),
              const SizedBox(width: EklavyaSpacing.space4),
              _StatItem(
                label: 'Correct',
                value: '${subject.correct}',
                color: EklavyaColors.success,
              ),
              const SizedBox(width: EklavyaSpacing.space4),
              _StatItem(
                label: 'Incorrect',
                value: '${subject.incorrect}',
                color: EklavyaColors.error,
              ),
            ],
          ),

          // Top Topics
          if (subject.topTopics.isNotEmpty) ...[
            const SizedBox(height: EklavyaSpacing.space3),
            Text(
              'Top Topics',
              style: EklavyaTypography.caption.copyWith(
                color: EklavyaColors.textSecondary,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: EklavyaSpacing.space1),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: subject.topTopics
                  .map((t) => _TopicChip(
                        label: t,
                        color: EklavyaColors.success,
                        icon: Icons.trending_up,
                      ))
                  .toList(),
            ),
          ],

          // Weak Topics
          if (subject.weakTopics.isNotEmpty) ...[
            const SizedBox(height: EklavyaSpacing.space3),
            Text(
              'Weak Topics',
              style: EklavyaTypography.caption.copyWith(
                color: EklavyaColors.textSecondary,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: EklavyaSpacing.space1),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: subject.weakTopics
                  .map((t) => _TopicChip(
                        label: t,
                        color: EklavyaColors.warning,
                        icon: Icons.trending_down,
                      ))
                  .toList(),
            ),
          ],

          // Strengths
          if (subject.strengths.isNotEmpty) ...[
            const SizedBox(height: EklavyaSpacing.space3),
            Text(
              'Strengths',
              style: EklavyaTypography.caption.copyWith(
                color: EklavyaColors.textSecondary,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: EklavyaSpacing.space1),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: subject.strengths
                  .map((s) => _PillChip(
                        label: s,
                        bgColor: EklavyaColors.success.withAlpha(0x1F),
                        borderColor: EklavyaColors.success.withAlpha(0x40),
                        textColor: EklavyaColors.success,
                      ))
                  .toList(),
            ),
          ],

          // Weaknesses
          if (subject.weaknesses.isNotEmpty) ...[
            const SizedBox(height: EklavyaSpacing.space3),
            Text(
              'Areas for Improvement',
              style: EklavyaTypography.caption.copyWith(
                color: EklavyaColors.textSecondary,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: EklavyaSpacing.space1),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: subject.weaknesses
                  .map((w) => _PillChip(
                        label: w,
                        bgColor: EklavyaColors.warning.withAlpha(0x1F),
                        borderColor: EklavyaColors.warning.withAlpha(0x40),
                        textColor: EklavyaColors.warning,
                      ))
                  .toList(),
            ),
          ],

          // AI Insights Paragraph
          if (subject.aiInsights != null &&
              subject.aiInsights!.trim().isNotEmpty) ...[
            const SizedBox(height: EklavyaSpacing.space3),
            Container(
              padding: const EdgeInsets.all(EklavyaSpacing.space3),
              decoration: BoxDecoration(
                color: EklavyaColors.glassSurfaceStrong,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: EklavyaColors.glassBorder),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.psychology_rounded,
                    size: 18,
                    color: EklavyaColors.primaryVariant,
                  ),
                  const SizedBox(width: EklavyaSpacing.space2),
                  Expanded(
                    child: Text(
                      subject.aiInsights!,
                      style: EklavyaTypography.body.copyWith(
                        color: EklavyaColors.textPrimary,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Color _getAccuracyColor(double accuracy) {
    if (accuracy >= 75) return EklavyaColors.success;
    if (accuracy >= 50) return EklavyaColors.warning;
    return EklavyaColors.error;
  }
}

class _StatItem extends StatelessWidget {
  const _StatItem({
    required this.label,
    required this.value,
    this.color,
  });

  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: EklavyaTypography.caption.copyWith(
            color: EklavyaColors.textSecondary,
            fontSize: 11,
          ),
        ),
        Text(
          value,
          style: EklavyaTypography.body.copyWith(
            fontWeight: FontWeight.bold,
            color: color ?? EklavyaColors.textPrimary,
          ),
        ),
      ],
    );
  }
}

class _TopicChip extends StatelessWidget {
  const _TopicChip({
    required this.label,
    required this.color,
    required this.icon,
  });

  final String label;
  final Color color;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withAlpha(0x1F),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withAlpha(0x40)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: EklavyaTypography.caption.copyWith(
              color: color,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _PillChip extends StatelessWidget {
  const _PillChip({
    required this.label,
    required this.bgColor,
    required this.borderColor,
    required this.textColor,
  });

  final String label;
  final Color bgColor;
  final Color borderColor;
  final Color textColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
      ),
      child: Text(
        label,
        style: EklavyaTypography.caption.copyWith(
          color: textColor,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }
}
