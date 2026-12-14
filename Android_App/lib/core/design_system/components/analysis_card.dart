import 'package:material_ui/material_ui.dart';
import '../glass_surface.dart';
import '../tokens/colors.dart';
import '../tokens/shapes.dart';
import '../tokens/spacing.dart';
import '../tokens/typography.dart';
import 'glass_progress.dart';

/// Single row item for performance analysis.
class AnalysisRow {
  const AnalysisRow({
    required this.topic,
    required this.accuracy,
    required this.priority,
    this.performance,
  });

  /// Topic or subject name.
  final String topic;

  /// Accuracy percentage in [0.0, 100.0].
  final double accuracy;

  /// Priority level from backend: 'HIGH', 'MEDIUM', 'LOW'.
  final String priority;

  /// Optional performance level: 'strong', 'moderate', 'weak'.
  final String? performance;
}

/// Card presenting endpoint-backed topic and subject performance analysis.
///
/// Requires real endpoint values:
/// - [title]
/// - [rows]
///
/// Contains NO default analysis rows or mock topics.
class AnalysisCard extends StatelessWidget {
  const AnalysisCard({
    super.key,
    required this.title,
    required this.rows,
  });

  final String title;
  final List<AnalysisRow> rows;

  @override
  Widget build(BuildContext context) {
    return GlassSurface(
      blur: EklavyaShapes.blurMedium,
      radius: EklavyaShapes.radiusM,
      elevation: EklavyaShapes.elevationMedium,
      padding: const EdgeInsets.all(EklavyaSpacing.space4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(
                Icons.analytics_outlined,
                size: 20,
                color: EklavyaColors.primaryVariant,
              ),
              const SizedBox(width: EklavyaSpacing.space2),
              Expanded(
                child: Text(
                  title,
                  style: EklavyaTypography.h2.copyWith(
                    color: EklavyaColors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: EklavyaSpacing.space4),
          if (rows.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: EklavyaSpacing.space4),
              child: Text(
                'No analysis data available',
                style: EklavyaTypography.body.copyWith(
                  color: EklavyaColors.textSecondary,
                ),
                textAlign: TextAlign.center,
              ),
            )
          else
            for (var i = 0; i < rows.length; i++) ...[
              _AnalysisRowWidget(row: rows[i]),
              if (i < rows.length - 1)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: EklavyaSpacing.space3),
                  child: Divider(
                    color: EklavyaColors.glassBorder,
                    height: 1,
                    thickness: 1,
                  ),
                ),
            ],
        ],
      ),
    );
  }
}

class _AnalysisRowWidget extends StatelessWidget {
  const _AnalysisRowWidget({required this.row});

  final AnalysisRow row;

  (Color, IconData, String) _getPriorityMeta(String p) {
    switch (p.toUpperCase()) {
      case 'HIGH':
        return (EklavyaColors.error, Icons.priority_high, 'HIGH');
      case 'MEDIUM':
        return (EklavyaColors.warning, Icons.drag_handle, 'MEDIUM');
      case 'LOW':
        return (EklavyaColors.success, Icons.arrow_downward, 'LOW');
      default:
        return (EklavyaColors.primaryVariant, Icons.info_outline, p);
    }
  }

  @override
  Widget build(BuildContext context) {
    final (priColor, priIcon, priText) = _getPriorityMeta(row.priority);
    final pctProgress = (row.accuracy / 100.0).clamp(0.0, 1.0);

    return Semantics(
      container: true,
      label: '${row.topic}, accuracy ${row.accuracy.toStringAsFixed(1)}%, priority $priText',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  row.topic,
                  style: EklavyaTypography.body.copyWith(
                    color: EklavyaColors.textPrimary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              const SizedBox(width: EklavyaSpacing.space2),
              // Priority badge with icon + text (never color alone)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: EklavyaSpacing.space2,
                  vertical: 2,
                ),
                decoration: BoxDecoration(
                  color: priColor.withAlpha(0x1F), // ~12%
                  borderRadius: BorderRadius.circular(EklavyaShapes.radiusS),
                  border: Border.all(color: priColor, width: 1),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(priIcon, size: 12, color: priColor),
                    const SizedBox(width: 4),
                    Text(
                      priText,
                      style: EklavyaTypography.caption.copyWith(
                        color: priColor,
                        fontWeight: FontWeight.w600,
                        fontSize: 10,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: EklavyaSpacing.space2),
          GlassProgress(
            value: pctProgress,
            label: '${row.accuracy.toStringAsFixed(1)}% Accuracy',
          ),
        ],
      ),
    );
  }
}

