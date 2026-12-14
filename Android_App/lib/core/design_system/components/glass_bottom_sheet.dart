import 'package:material_ui/material_ui.dart';
import '../glass_capabilities.dart';
import '../glass_surface.dart';
import '../tokens/colors.dart';
import '../tokens/shapes.dart';
import '../tokens/spacing.dart';
import '../tokens/typography.dart';

/// Modal bottom sheet styled with glassmorphism surface.
///
/// Features:
/// - Drag handle
/// - Large top radius (`radiusL = 24`) and blur (`blurLarge = 24`)
/// - Optional title header with accessible semantics
/// - Safe area inset handling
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
        blur: EklavyaShapes.blurLarge,
        radius: EklavyaShapes.radiusL,
        elevation: EklavyaShapes.elevationHigh,
        padding: const EdgeInsets.symmetric(
          horizontal: EklavyaSpacing.space6,
          vertical: EklavyaSpacing.space4,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (showDragHandle) ...[
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: EklavyaColors.glassHighlight,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: EklavyaSpacing.space3),
            ],
            if (title != null) ...[
              Semantics(
                header: true,
                child: Text(
                  title!,
                  style: EklavyaTypography.h2.copyWith(
                    color: EklavyaColors.textPrimary,
                  ),
                ),
              ),
              const SizedBox(height: EklavyaSpacing.space4),
            ],
            Flexible(child: child),
            const SizedBox(height: EklavyaSpacing.space4),
          ],
        ),
      ),
    );
  }
}

/// Helper to show a [GlassBottomSheet] with 45% black scrim and reduced-motion handling.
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
    barrierColor: const Color(0x73000000), // 45% black scrim per text.md §4.5
    isScrollControlled: isScrollControlled,
    elevation: 0,
    enableDrag: true,
    showDragHandle: false, // Custom drag handle in GlassBottomSheet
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

