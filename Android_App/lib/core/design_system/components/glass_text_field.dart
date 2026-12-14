import 'package:material_ui/material_ui.dart';
import '../tokens/colors.dart';
import '../tokens/shapes.dart';
import '../tokens/spacing.dart';
import '../tokens/typography.dart';

/// Form text field with persistent label, glass surface styling, and bound error semantics.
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
      setState(() => _isFocused = _focusNode.hasFocus);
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

    Color borderColor;
    if (hasError) {
      borderColor = EklavyaColors.error;
    } else if (_isFocused) {
      borderColor = EklavyaColors.primaryVariant;
    } else {
      borderColor = EklavyaColors.glassBorder;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        // Persistent label
        Text(
          widget.label,
          style: EklavyaTypography.caption.copyWith(
            color: widget.isEnabled ? EklavyaColors.textSecondary : EklavyaColors.textDisabled,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: EklavyaSpacing.space1),

        // Text input surface
        Container(
          constraints: const BoxConstraints(minHeight: EklavyaSpacing.minTouchTarget),
          decoration: BoxDecoration(
            color: EklavyaColors.glassSurfaceStrong,
            borderRadius: EklavyaShapes.borderRadiusM,
            border: Border.all(
              color: borderColor,
              width: _isFocused ? 2.0 : 1.0,
            ),
            boxShadow: _isFocused
                ? const [
                    BoxShadow(
                      color: EklavyaColors.focusRing,
                      blurRadius: 4.0,
                      spreadRadius: 1.0,
                    ),
                  ]
                : null,
          ),
          padding: const EdgeInsets.symmetric(horizontal: EklavyaSpacing.space3),
          child: Row(
            children: [
              if (_resolveIcon(widget.prefixIcon) != null) ...[
                _resolveIcon(widget.prefixIcon)!,
                const SizedBox(width: EklavyaSpacing.space2),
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
                  buildCounter: (context, {required currentLength, required isFocused, maxLength}) => null,
                  style: EklavyaTypography.body.copyWith(
                    color: widget.isEnabled ? EklavyaColors.textPrimary : EklavyaColors.textDisabled,
                  ),
                  cursorColor: EklavyaColors.primaryVariant,
                  decoration: InputDecoration(
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(vertical: EklavyaSpacing.space3),
                    hintText: widget.effectiveHint,
                    hintStyle: EklavyaTypography.body.copyWith(
                      color: EklavyaColors.textDisabled,
                    ),
                  ),
                  onChanged: widget.onChanged,
                  onSubmitted: widget.onSubmitted,
                ),
              ),
              if (_resolveIcon(widget.suffixIcon) != null) ...[
                const SizedBox(width: EklavyaSpacing.space2),
                _resolveIcon(widget.suffixIcon)!,
              ],
            ],
          ),
        ),

        // Bound error message with live region alert semantics
        if (hasError) ...[
          const SizedBox(height: EklavyaSpacing.space1),
          Semantics(
            liveRegion: true,
            label: 'Error: ${widget.errorText}',
            child: Text(
              widget.errorText!,
              style: EklavyaTypography.caption.copyWith(
                color: EklavyaColors.error,
              ),
            ),
          ),
        ],

        if (widget.counterText != null) ...[
          const SizedBox(height: EklavyaSpacing.space1),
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
