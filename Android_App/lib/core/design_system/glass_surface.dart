import 'dart:ui';
import 'package:flutter/widgets.dart';
import 'glass_capabilities.dart';
import 'tokens/colors.dart';
import 'tokens/shapes.dart';

/// Core glassmorphism surface component implementing the 7-layer anatomy
/// specified in Phase 03 text.md §3.
///
/// Clips BackdropFilter strictly behind the surface while rendering
/// child content outside the filter to keep text and vector graphics crisp.
class GlassSurface extends StatelessWidget {
  const GlassSurface({
    super.key,
    required this.child,
    this.borderRadius,
    this.radius,
    this.elevation = EklavyaShapes.elevationMedium,
    this.blur = EklavyaShapes.blurMedium,
    this.isStrong = false,
    this.strong = false,
    this.borderColor = EklavyaColors.glassBorder,
    this.borderWidth = 1.0,
    this.padding,
    this.margin,
    this.width,
    this.height,
  });

  final Widget child;
  final BorderRadius? borderRadius;
  final double? radius;
  final double elevation;
  final double blur;
  final bool isStrong;
  final bool strong;
  final Color borderColor;
  final double borderWidth;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final double? width;
  final double? height;

  @override
  Widget build(BuildContext context) {
    final effectiveRadius = radius != null
        ? BorderRadius.circular(radius!)
        : (borderRadius ?? EklavyaShapes.borderRadiusM);
    final effectiveStrong = isStrong || strong;
    final blurEnabled = GlassCapabilities.isBlurEnabled(context);

    // Box shadows based on elevation token
    final shadows = elevation > 0
        ? [
            BoxShadow(
              color: EklavyaColors.shadow,
              offset: Offset(0, elevation),
              blurRadius: elevation * 2.5,
              spreadRadius: 0,
            ),
          ]
        : null;

    final surfaceColor = blurEnabled
        ? (effectiveStrong ? EklavyaColors.glassSurfaceStrong : EklavyaColors.glassSurface)
        : EklavyaColors.glassFallbackSolid;

    Widget surfaceLayer;

    if (blurEnabled) {
      surfaceLayer = ClipRRect(
        borderRadius: effectiveRadius,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
          child: Container(
            color: surfaceColor,
          ),
        ),
      );
    } else {
      surfaceLayer = Container(
        decoration: BoxDecoration(
          color: surfaceColor,
          borderRadius: effectiveRadius,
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
        children: [
          // 1. Blurred / solid surface base layer
          Positioned.fill(child: surfaceLayer),

          // 2. Top highlight specular gradient
          Positioned.fill(
            child: IgnorePointer(
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: effectiveRadius,
                  border: Border.all(
                    color: borderColor,
                    width: borderWidth,
                  ),
                  gradient: const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: [0.0, 0.25],
                    colors: [
                      EklavyaColors.glassHighlight,
                      Color(0x00FFFFFF),
                    ],
                  ),
                ),
              ),
            ),
          ),

          // 3. Crisp unfiltered content layer
          Padding(
            padding: padding ?? EdgeInsets.zero,
            child: child,
          ),
        ],
      ),
    );
  }
}
