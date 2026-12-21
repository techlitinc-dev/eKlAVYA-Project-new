import 'package:flutter/widgets.dart';
import '../glass_capabilities.dart';
import '../tokens/colors.dart';
import '../tokens/elevation.dart';
import '../tokens/shapes.dart';
import '../tokens/spacing.dart';
import 'dart:ui';

/// Visual surface variants matching the web Light Lavender Luxury classes.
enum GlassCardVariant {
  standard,
  strong,
  well,
  soft3d,
}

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
    this.variant,
    this.borderColor,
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
  final GlassCardVariant? variant;
  final Color? borderColor;
  final double? width;
  final double? height;

  GlassCardVariant get _effectiveVariant =>
      variant ?? (isStrong ? GlassCardVariant.strong : GlassCardVariant.standard);

  @override
  Widget build(BuildContext context) {
    final effectiveVariant = _effectiveVariant;
    final effectiveRadius = borderRadius ?? EklavyaShapes.borderRadiusL;
    final blurEnabled = GlassCapabilities.isBlurEnabled(context);

    final Color effectiveBorder = borderColor ??
        switch (effectiveVariant) {
          GlassCardVariant.well => EklavyaColors.primary.withValues(alpha: 0.30),
          GlassCardVariant.soft3d => EklavyaColors.primary.withValues(alpha: 0.28),
          GlassCardVariant.standard || GlassCardVariant.strong => EklavyaColors.glassBorder,
        };

    final List<BoxShadow>? shadows = elevation <= 0
        ? null
        : switch (effectiveVariant) {
            GlassCardVariant.soft3d => EklavyaElevation.lgShadow,
            GlassCardVariant.well => EklavyaElevation.smShadow,
            GlassCardVariant.standard || GlassCardVariant.strong => EklavyaElevation.mdShadow,
          };

    final BoxDecoration surfaceDecoration = switch (effectiveVariant) {
      GlassCardVariant.standard => BoxDecoration(
          color: blurEnabled
              ? EklavyaColors.glassSurface
              : EklavyaColors.glassFallbackSolid,
          borderRadius: effectiveRadius,
        ),
      GlassCardVariant.strong => BoxDecoration(
          color: blurEnabled
              ? EklavyaColors.glassSurfaceStrong
              : EklavyaColors.glassFallbackSolid,
          borderRadius: effectiveRadius,
        ),
      GlassCardVariant.well => BoxDecoration(
          color: EklavyaColors.pearl.withValues(alpha: 0.86),
          borderRadius: effectiveRadius,
        ),
      GlassCardVariant.soft3d => BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: <Color>[
              EklavyaColors.pearl.withValues(alpha: 0.90),
              EklavyaColors.glassBgGradientMid.withValues(alpha: 0.72),
            ],
          ),
          borderRadius: effectiveRadius,
        ),
    };

    Widget baseLayer = Container(decoration: surfaceDecoration);
    if (blurEnabled && effectiveVariant != GlassCardVariant.well) {
      baseLayer = ClipRRect(
        borderRadius: effectiveRadius,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
          child: baseLayer,
        ),
      );
    }

    return Container(
      width: width,
      height: height,
      margin: margin,
      decoration: BoxDecoration(
        borderRadius: effectiveRadius,
        boxShadow: shadows,
      ),
      child: Stack(
        fit: StackFit.passthrough,
        children: <Widget>[
          Positioned.fill(child: baseLayer),
          // 1 px border + top specular highlight line
          Positioned.fill(
            child: IgnorePointer(
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: effectiveRadius,
                  border: Border.all(color: effectiveBorder, width: 1.0),
                ),
                child: Align(
                  alignment: Alignment.topCenter,
                  child: Container(
                    height: 1.0,
                    margin: const EdgeInsets.symmetric(horizontal: 12.0),
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        colors: <Color>[
                          Color(0x00FFFFFF),
                          EklavyaColors.glassHighlight,
                          EklavyaColors.glassHighlight,
                          Color(0x00FFFFFF),
                        ],
                        stops: <double>[0.0, 0.3, 0.7, 1.0],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: padding,
            child: child,
          ),
        ],
      ),
    );
  }
}
