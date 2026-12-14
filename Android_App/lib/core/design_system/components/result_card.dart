import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import '../glass_surface.dart';
import '../tokens/colors.dart';
import '../tokens/shapes.dart';
import '../tokens/spacing.dart';
import '../tokens/typography.dart';

/// Test result summary card with circular score ring.
///
/// Requires real endpoint values:
/// - [percentage] (0.0 to 100.0)
/// - [score]
/// - [totalMarks]
/// - [examType]
///
/// Contains NO default score, mock exam, or fabricated results.
class ResultCard extends StatelessWidget {
  const ResultCard({
    super.key,
    required this.percentage,
    required this.score,
    required this.totalMarks,
    required this.examType,
  });

  /// Real percentage from endpoint (0.0 to 100.0).
  final double percentage;

  /// Real user score.
  final double score;

  /// Real total marks possible.
  final double totalMarks;

  /// Exam type string (e.g. JEE_MAIN, NEET, etc.).
  final String examType;

  String _formatNumber(double n) {
    return n.truncateToDouble() == n ? n.toInt().toString() : n.toStringAsFixed(1);
  }

  @override
  Widget build(BuildContext context) {
    final scoreStr = _formatNumber(score);
    final totalMarksStr = _formatNumber(totalMarks);
    final pctStr = '${percentage.toStringAsFixed(1)}%';
    final announcement = 'Scored $scoreStr of $totalMarksStr ($pctStr) in $examType';

    return Semantics(
      label: announcement,
      container: true,
      child: GlassSurface(
        blur: EklavyaShapes.blurMedium,
        radius: EklavyaShapes.radiusM,
        elevation: EklavyaShapes.elevationMedium,
        padding: const EdgeInsets.all(EklavyaSpacing.space6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    'Test Result',
                    style: EklavyaTypography.h2.copyWith(
                      color: EklavyaColors.textPrimary,
                    ),
                  ),
                ),
                const SizedBox(width: EklavyaSpacing.space2),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: EklavyaSpacing.space2,
                    vertical: EklavyaSpacing.space1,
                  ),
                  decoration: BoxDecoration(
                    color: EklavyaColors.primary.withAlpha(0x3D), // 24%
                    borderRadius: BorderRadius.circular(EklavyaShapes.radiusS),
                    border: Border.all(color: EklavyaColors.primaryVariant),
                  ),
                  child: Text(
                    examType,
                    style: EklavyaTypography.caption.copyWith(
                      color: EklavyaColors.primaryVariant,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: EklavyaSpacing.space6),
            SizedBox(
              width: 140,
              height: 140,
              child: CustomPaint(
                painter: _ScoreRingPainter(
                  progress: (percentage / 100.0).clamp(0.0, 1.0),
                ),
                child: Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        pctStr,
                        style: EklavyaTypography.display.copyWith(
                          color: EklavyaColors.textPrimary,
                        ),
                      ),
                      Text(
                        'Accuracy',
                        style: EklavyaTypography.caption.copyWith(
                          color: EklavyaColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: EklavyaSpacing.space6),
            Text(
              'Scored $scoreStr of $totalMarksStr ($pctStr)',
              style: EklavyaTypography.body.copyWith(
                color: EklavyaColors.textSecondary,
                fontWeight: FontWeight.w500,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

class _ScoreRingPainter extends CustomPainter {
  const _ScoreRingPainter({required this.progress});

  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    const strokeWidth = 10.0;
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.width - strokeWidth) / 2;

    // Track background
    final trackPaint = Paint()
      ..color = EklavyaColors.glassSurfaceStrong
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;

    canvas.drawCircle(center, radius, trackPaint);

    // Progress arc
    if (progress > 0) {
      final progressPaint = Paint()
        ..color = EklavyaColors.primary
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round;

      const startAngle = -math.pi / 2;
      final sweepAngle = 2 * math.pi * progress;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        startAngle,
        sweepAngle,
        false,
        progressPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _ScoreRingPainter oldDelegate) {
    return oldDelegate.progress != progress;
  }
}
