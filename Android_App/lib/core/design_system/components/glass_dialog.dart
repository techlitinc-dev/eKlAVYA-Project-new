import 'package:material_ui/material_ui.dart';
import '../glass_surface.dart';
import '../tokens/colors.dart';
import '../tokens/shapes.dart';
import '../tokens/spacing.dart';
import '../tokens/typography.dart';
import 'glass_button.dart';

/// Modal dialog styled with strong Light Lavender pearl-glass surface and `#30204F @ 26%` scrim.
class GlassDialog extends StatelessWidget {
  const GlassDialog({
    super.key,
    required this.title,
    required this.content,
    required this.confirmLabel,
    this.onConfirm,
    this.dismissLabel,
    this.onDismiss,
    this.isDestructive = false,
    this.child,
    this.confirmEnabled = true,
    this.confirmLoading = false,
  });

  final String title;
  final String content;
  final String confirmLabel;
  final VoidCallback? onConfirm;
  final String? dismissLabel;
  final VoidCallback? onDismiss;
  final bool isDestructive;
  final Widget? child;
  final bool confirmEnabled;
  final bool confirmLoading;

  @override
  Widget build(BuildContext context) {
    final maxDialogHeight =
        MediaQuery.sizeOf(context).height - (EklavyaSpacing.s6 * 2);

    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(
        horizontal: EklavyaSpacing.s6,
        vertical: EklavyaSpacing.s6,
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 420,
          maxHeight: maxDialogHeight > 0 ? maxDialogHeight : 420,
        ),
        child: GlassSurface(
          isStrong: true,
          blur: EklavyaShapes.blurMedium,
          radius: EklavyaShapes.l,
          elevation: EklavyaShapes.elevationHigh,
          padding: const EdgeInsets.all(EklavyaSpacing.s6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Flexible(
                fit: FlexFit.loose,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Semantics(
                        header: true,
                        child: Text(
                          title,
                          style: EklavyaTypography.h2.copyWith(
                            color: EklavyaColors.textPrimary,
                          ),
                        ),
                      ),
                      const SizedBox(height: EklavyaSpacing.s3),
                      if (content.isNotEmpty)
                        Text(
                          content,
                          style: EklavyaTypography.body.copyWith(
                            color: EklavyaColors.textSecondary,
                          ),
                        ),
                      if (child != null) ...<Widget>[
                        const SizedBox(height: EklavyaSpacing.s4),
                        child!,
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: EklavyaSpacing.s6),
              Wrap(
                alignment: WrapAlignment.end,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: EklavyaSpacing.s3,
                runSpacing: EklavyaSpacing.s2,
                children: <Widget>[
                  if (dismissLabel != null)
                    GlassButton(
                      label: dismissLabel!,
                      kind: GlassButtonKind.ghost,
                      onPressed: onDismiss ?? () => Navigator.of(context).pop(false),
                    ),
                  GlassButton(
                    label: confirmLabel,
                    kind: isDestructive
                        ? GlassButtonKind.danger
                        : GlassButtonKind.primary,
                    enabled: confirmEnabled,
                    loading: confirmLoading,
                    onPressed: onConfirm ?? () => Navigator.of(context).pop(true),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Helper function to show a [GlassDialog] with `#30204F @ 26%` scrim.
Future<T?> showGlassDialog<T>({
  required BuildContext context,
  required String title,
  required String content,
  required String confirmLabel,
  VoidCallback? onConfirm,
  String? dismissLabel,
  VoidCallback? onDismiss,
  bool isDestructive = false,
  bool barrierDismissible = false,
  Widget? child,
}) {
  return showDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    barrierColor: EklavyaColors.scrim,
    builder: (ctx) => GlassDialog(
      title: title,
      content: content,
      confirmLabel: confirmLabel,
      onConfirm: onConfirm != null ? () => onConfirm() : null,
      dismissLabel: dismissLabel,
      onDismiss: onDismiss != null ? () => onDismiss() : null,
      isDestructive: isDestructive,
      child: child,
    ),
  );
}
