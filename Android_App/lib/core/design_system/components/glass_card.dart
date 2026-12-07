import 'package:flutter/widgets.dart';
import '../glass_surface.dart';
import '../tokens/colors.dart';
import '../tokens/shapes.dart';
import '../tokens/spacing.dart';

/// Non-interactive glass container card for displaying grouped content.
class GlassCard extends StatelessWidget {
  const GlassCard({
    super.key,
    required this.child,
    this.padding = EklavyaSpacing.insets4,
    this.margin,
    this.borderRadius,
    this.elevation = EklavyaShapes.elevationMedium,
    this.blur = EklavyaShapes.blurMedium,
    this.isStrong = false,
    this.borderColor = EklavyaColors.glassBorder,
    this.width,
    this.height,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final BorderRadius? borderRadius;
  final double elevation;
  final double blur;
  final bool isStrong;
  final Color borderColor;
  final double? width;
  final double? height;

  @override
  Widget build(BuildContext context) {
    return GlassSurface(
      borderRadius: borderRadius ?? EklavyaShapes.borderRadiusM,
      elevation: elevation,
      blur: blur,
      isStrong: isStrong,
      borderColor: borderColor,
      padding: padding,
      margin: margin,
      width: width,
      height: height,
      child: child,
    );
  }
}

