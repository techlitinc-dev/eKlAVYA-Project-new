import 'package:material_ui/material_ui.dart';
import '../tokens/colors.dart';
import '../tokens/shapes.dart';
import '../tokens/spacing.dart';
import '../tokens/typography.dart';

/// Form text field with persistent label, `glassSurfaceStrong` fill,
/// `focusRing` highlight, and `dangerText` error live region.
class GlassTextField extends StatefulWidget {
  const GlassTextField({
    super.key,
    required this.label,
    this.controller,
    this.hintText,
    this.hint,
    this.errorText,
    this.obscureText = false,
    this.keyboardType,
    this.textInputAction,
    this.prefixIcon,
    this.suffixIcon,
    this.onChanged,
    this.onSubmitted,
    this.maxLength,
    this.counterText,
    this.isEnabled = true,
  });

  final String label;
  final TextEditingController? controller;
  final String? hintText;
  final String? hint;
  final String? errorText;
  final bool obscureText;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final dynamic prefixIcon;
  final dynamic suffixIcon;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final int? maxLength;
  final String? counterText;
  final bool isEnabled;

  String? get effectiveHint => hint ?? hintText;

  @override
  State<GlassTextField> createState() => _GlassTextFieldState();
}

class _GlassTextFieldState extends State<GlassTextField> {
  final FocusNode _focusNode = FocusNode();
  TextEditingController? _internalController;
  bool _isFocused = false;

  TextEditingController get _effectiveController =>
      widget.controller ?? (_internalController ??= TextEditingController());

  Widget? _resolveIcon(dynamic icon) {
    if (icon == null) return null;
    if (icon is Widget) return icon;
    if (icon is IconData) {
      return Icon(icon, size: 20.0, color: EklavyaColors.textSecondary);
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(() {
      if (mounted) {
        setState(() => _isFocused = _focusNode.hasFocus);
      }
    });
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _internalController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hasError = widget.errorText != null && widget.errorText!.isNotEmpty;

    final Color borderColor = hasError
        ? EklavyaColors.error
        : (_isFocused ? EklavyaColors.primaryStrong : EklavyaColors.glassBorder);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(
          widget.label,
          style: EklavyaTypography.caption.copyWith(
            color: widget.isEnabled
                ? EklavyaColors.textPrimary
                : EklavyaColors.textDisabled,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: EklavyaSpacing.s1),
        Container(
          constraints: const BoxConstraints(
            minHeight: EklavyaSpacing.minTouchTarget,
          ),
          decoration: BoxDecoration(
            color: EklavyaColors.glassSurfaceStrong,
            borderRadius: EklavyaShapes.borderRadiusM,
            border: Border.all(
              color: borderColor,
              width: _isFocused ? 2.0 : 1.0,
            ),
            boxShadow: _isFocused
                ? const <BoxShadow>[
                    BoxShadow(
                      color: EklavyaColors.focusRing,
                      blurRadius: 6.0,
                      spreadRadius: 1.0,
                    ),
                  ]
                : null,
          ),
          padding: const EdgeInsets.symmetric(horizontal: EklavyaSpacing.s3),
          child: Row(
            children: <Widget>[
              if (_resolveIcon(widget.prefixIcon) != null) ...<Widget>[
                _resolveIcon(widget.prefixIcon)!,
                const SizedBox(width: EklavyaSpacing.s2),
              ],
              Expanded(
                child: TextField(
                  controller: _effectiveController,
                  focusNode: _focusNode,
                  enabled: widget.isEnabled,
                  obscureText: widget.obscureText,
                  keyboardType: widget.keyboardType,
                  textInputAction: widget.textInputAction,
                  maxLength: widget.maxLength,
                  buildCounter: (
                    BuildContext context, {
                    required int currentLength,
                    required bool isFocused,
                    required int? maxLength,
                  }) =>
                      null,
                  style: EklavyaTypography.body.copyWith(
                    color: widget.isEnabled
                        ? EklavyaColors.textPrimary
                        : EklavyaColors.textDisabled,
                  ),
                  cursorColor: EklavyaColors.primaryStrong,
                  decoration: InputDecoration(
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      vertical: EklavyaSpacing.s3,
                    ),
                    hintText: widget.effectiveHint,
                    hintStyle: EklavyaTypography.body.copyWith(
                      color: EklavyaColors.textMuted,
                    ),
                  ),
                  onChanged: widget.onChanged,
                  onSubmitted: widget.onSubmitted,
                ),
              ),
              if (_resolveIcon(widget.suffixIcon) != null) ...<Widget>[
                const SizedBox(width: EklavyaSpacing.s2),
                _resolveIcon(widget.suffixIcon)!,
              ],
            ],
          ),
        ),
        if (hasError) ...<Widget>[
          const SizedBox(height: EklavyaSpacing.s1),
          Semantics(
            liveRegion: true,
            label: 'Error: ${widget.errorText}',
            child: Text(
              widget.errorText!,
              style: EklavyaTypography.caption.copyWith(
                color: EklavyaColors.dangerText,
              ),
            ),
          ),
        ],
        if (widget.counterText != null) ...<Widget>[
          const SizedBox(height: EklavyaSpacing.s1),
          Align(
            alignment: Alignment.centerRight,
            child: Text(
              widget.counterText!,
              style: EklavyaTypography.caption.copyWith(
                color: EklavyaColors.textSecondary,
              ),
            ),
          ),
        ],
      ],
    );
  }
}
