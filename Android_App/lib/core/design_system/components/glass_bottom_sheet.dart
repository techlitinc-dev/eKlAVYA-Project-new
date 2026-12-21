import 'package:material_ui/material_ui.dart';
import '../glass_capabilities.dart';
import '../glass_surface.dart';
import '../tokens/colors.dart';
import '../tokens/shapes.dart';
import '../tokens/spacing.dart';
import '../tokens/typography.dart';

/// Modal bottom sheet styled with strong glassmorphism surface and top radius `xl` (`32`).
class GlassBottomSheet extends StatelessWidget {
  const GlassBottomSheet({
    super.key,
    this.title,
    required this.child,
    this.showDragHandle = true,
  });

  final String? title;
  final Widget child;
  final bool showDragHandle;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: GlassSurface(
        isStrong: true,
        blur: EklavyaShapes.blurLarge,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(EklavyaShapes.xl),
        ),
        elevation: EklavyaShapes.elevationHigh,
        padding: const EdgeInsets.symmetric(
          horizontal: EklavyaSpacing.s6,
          vertical: EklavyaSpacing.s4,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            if (showDragHandle) ...<Widget>[
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: EklavyaColors.primary.withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: EklavyaSpacing.s3),
            ],
            if (title != null) ...<Widget>[
              Semantics(
                header: true,
                child: Text(
                  title!,
                  style: EklavyaTypography.h2.copyWith(
                    color: EklavyaColors.textPrimary,
                  ),
                ),
              ),
              const SizedBox(height: EklavyaSpacing.s4),
            ],
            Flexible(child: child),
            const SizedBox(height: EklavyaSpacing.s4),
          ],
        ),
      ),
    );
  }
}

/// Helper to show a [GlassBottomSheet] with `#30204F @ 26%` scrim and reduced-motion handling.
Future<T?> showGlassBottomSheet<T>({
  required BuildContext context,
  required Widget child,
  String? title,
  bool isScrollControlled = true,
  bool showDragHandle = true,
}) {
  final reducedMotion = GlassCapabilities.isReducedMotion(context);

  return showModalBottomSheet<T>(
    context: context,
    backgroundColor: Colors.transparent,
    barrierColor: EklavyaColors.scrim,
    isScrollControlled: isScrollControlled,
    elevation: 0,
    enableDrag: true,
    showDragHandle: false,
    transitionAnimationController: reducedMotion
        ? AnimationController(
            vsync: Navigator.of(context),
            duration: Duration.zero,
          )
        : null,
    builder: (ctx) => GlassBottomSheet(
      title: title,
      showDragHandle: showDragHandle,
      child: child,
    ),
  );
}
