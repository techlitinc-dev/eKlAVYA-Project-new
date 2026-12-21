import 'package:material_ui/material_ui.dart';

import '../../../../core/design_system/components/glass_card.dart';
import '../../../../core/design_system/components/latex_renderer.dart';
import '../../../../core/design_system/tokens/colors.dart';
import '../../../../core/design_system/tokens/shapes.dart';
import '../../../../core/design_system/tokens/spacing.dart';
import '../../../../core/design_system/tokens/typography.dart';
import '../../data/dto/analytics_dtos.dart';

/// Card rendering AI qualitative insights with [LatexRenderer] formula support
/// and weak-topic chips (§6.2.4 / Task 7.3).
/// If [insights] is null and [weakTopicChips] is empty, renders [SizedBox.shrink].
class AiInsightsCard extends StatelessWidget {
  const AiInsightsCard({
    super.key,
    required this.insights,
    this.weakTopicChips = const <String>[],
  });

  final AnalyticsInsights? insights;
  final List<String> weakTopicChips;

  @override
  Widget build(BuildContext context) {
    if (insights == null && weakTopicChips.isEmpty) {
      return const SizedBox.shrink();
    }

    final data = insights;
    final hasInsightContent = data != null &&
        (data.overallAssessment.isNotEmpty ||
            data.studyStrategy.isNotEmpty ||
            data.strengths.isNotEmpty ||
            data.weaknesses.isNotEmpty ||
            data.learningPatterns.isNotEmpty);

    if (!hasInsightContent && weakTopicChips.isEmpty) {
      return const SizedBox.shrink();
    }

    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(
                Icons.psychology_rounded,
                size: 20,
                color: EklavyaColors.primaryVariant,
              ),
              const SizedBox(width: EklavyaSpacing.space2),
              Expanded(
                child: Text(
                  'AI Insights & Study Strategy',
                  style: EklavyaTypography.h2.copyWith(
                    color: EklavyaColors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: EklavyaSpacing.space4),

          if (weakTopicChips.isNotEmpty) ...[
            Text(
              'Weak Topics Focus',
              style: EklavyaTypography.caption.copyWith(
                color: EklavyaColors.warning,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: EklavyaSpacing.space2),
            Wrap(
              spacing: EklavyaSpacing.space2,
              runSpacing: EklavyaSpacing.space2,
              children: weakTopicChips
                  .map(
                    (topic) => Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: EklavyaSpacing.space3,
                        vertical: EklavyaSpacing.space1,
                      ),
                      decoration: BoxDecoration(
                        color: EklavyaColors.amberBg,
                        borderRadius: BorderRadius.circular(
                          EklavyaShapes.radiusChip,
                        ),
                        border: Border.all(
                          color: EklavyaColors.warning.withAlpha(0x66),
                        ),
                      ),
                      child: Text(
                        topic,
                        style: EklavyaTypography.caption.copyWith(
                          color: EklavyaColors.amberText,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  )
                  .toList(growable: false),
            ),
            const SizedBox(height: EklavyaSpacing.space4),
          ],

          if (data != null && data.overallAssessment.isNotEmpty) ...[
            Text(
              'Overall Assessment',
              style: EklavyaTypography.caption.copyWith(
                color: EklavyaColors.textSecondary,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: EklavyaSpacing.space1),
            LatexRenderer(
              content: data.overallAssessment,
              style: EklavyaTypography.body.copyWith(
                color: EklavyaColors.textPrimary,
              ),
            ),
            const SizedBox(height: EklavyaSpacing.space4),
          ],

          if (data != null && data.studyStrategy.isNotEmpty) ...[
            Text(
              'Recommended Study Strategy',
              style: EklavyaTypography.caption.copyWith(
                color: EklavyaColors.textSecondary,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: EklavyaSpacing.space1),
            Container(
              padding: const EdgeInsets.all(EklavyaSpacing.space3),
              decoration: BoxDecoration(
                color: EklavyaColors.glassSurfaceStrong,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: EklavyaColors.glassBorder),
              ),
              child: LatexRenderer(
                content: data.studyStrategy,
                style: EklavyaTypography.body.copyWith(
                  color: EklavyaColors.textPrimary,
                ),
              ),
            ),
            const SizedBox(height: EklavyaSpacing.space4),
          ],

          if (data != null && data.strengths.isNotEmpty) ...[
            Text(
              'Demonstrated Strengths',
              style: EklavyaTypography.caption.copyWith(
                color: EklavyaColors.success,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: EklavyaSpacing.space1),
            for (final item in data.strengths)
              _buildDictBullet(
                item,
                bulletColor: EklavyaColors.success,
              ),
            const SizedBox(height: EklavyaSpacing.space4),
          ],

          if (data != null && data.weaknesses.isNotEmpty) ...[
            Text(
              'Priority Growth Areas',
              style: EklavyaTypography.caption.copyWith(
                color: EklavyaColors.warning,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: EklavyaSpacing.space1),
            for (final item in data.weaknesses)
              _buildDictBullet(
                item,
                bulletColor: EklavyaColors.warning,
              ),
            const SizedBox(height: EklavyaSpacing.space4),
          ],

          if (data != null && data.learningPatterns.isNotEmpty) ...[
            Text(
              'Learning Patterns & Observations',
              style: EklavyaTypography.caption.copyWith(
                color: EklavyaColors.textSecondary,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: EklavyaSpacing.space1),
            for (final pattern in data.learningPatterns)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(top: 6),
                      child: Icon(
                        Icons.circle,
                        size: 6,
                        color: EklavyaColors.secondary,
                      ),
                    ),
                    const SizedBox(width: EklavyaSpacing.space2),
                    Expanded(
                      child: LatexRenderer(
                        content: pattern,
                        style: EklavyaTypography.body.copyWith(
                          color: EklavyaColors.textPrimary,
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

  Widget _buildDictBullet(
    Map<String, dynamic> item, {
    required Color bulletColor,
  }) {
    final topic = item['topic']?.toString();
    final reason = item['reason']?.toString() ??
        item['recommendation']?.toString() ??
        '';

    final text = (topic != null && topic.isNotEmpty)
        ? (reason.isNotEmpty ? '$topic — $reason' : topic)
        : (item.values.isNotEmpty ? item.values.first.toString() : '');

    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Icon(Icons.circle, size: 6, color: bulletColor),
          ),
          const SizedBox(width: EklavyaSpacing.space2),
          Expanded(
            child: LatexRenderer(
              content: text,
              style: EklavyaTypography.body.copyWith(
                color: EklavyaColors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
