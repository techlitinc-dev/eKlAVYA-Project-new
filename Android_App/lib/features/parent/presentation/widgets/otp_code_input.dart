import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../../../../core/design_system/tokens/colors.dart';
import '../../../../core/design_system/tokens/shapes.dart';
import '../../../../core/design_system/tokens/spacing.dart';
import '../../../../core/design_system/tokens/typography.dart';

/// Single backing [TextField] paired with 6 per-character Light Lavender boxes.
///
/// Supports paste, autofill, widget test `enterText`, and auto-submits once
/// 6 characters have been entered.
class OtpCodeInput extends StatefulWidget {
  const OtpCodeInput({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.onCompleted,
    this.digitsOnly = false,
    this.errorText,
    this.enabled = true,
  });

  final String label;
  final String value;
  final ValueChanged<String> onChanged;
  final ValueChanged<String>? onCompleted;
  final bool digitsOnly;
  final String? errorText;
  final bool enabled;

  @override
  State<OtpCodeInput> createState() => _OtpCodeInputState();
}

class _OtpCodeInputState extends State<OtpCodeInput> {
  late final TextEditingController _controller;
  final FocusNode _focusNode = FocusNode();
  bool _hasFocus = false;
  String _lastSubmitted = '';

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.value);
    _focusNode.addListener(() {
      if (mounted) {
        setState(() => _hasFocus = _focusNode.hasFocus);
      }
    });
  }

  @override
  void didUpdateWidget(covariant OtpCodeInput oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value != _controller.text && !_hasFocus) {
      _controller.text = widget.value;
    }
    if (widget.value.length < 6) {
      _lastSubmitted = '';
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _handleChanged(String raw) {
    final normalized = widget.digitsOnly
        ? raw.replaceAll(RegExp(r'\D'), '')
        : raw.trim().toUpperCase();
    final clipped =
        normalized.length > 6 ? normalized.substring(0, 6) : normalized;
    widget.onChanged(clipped);
    if (clipped.length == 6 && clipped != _lastSubmitted) {
      _lastSubmitted = clipped;
      widget.onCompleted?.call(clipped);
    }
  }

  @override
  Widget build(BuildContext context) {
    final code = widget.value;
    final hasError = widget.errorText != null && widget.errorText!.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          widget.label,
          style: EklavyaTypography.bodySmall.copyWith(
            fontWeight: FontWeight.w600,
            color: EklavyaColors.textPrimary,
          ),
        ),
        const SizedBox(height: EklavyaSpacing.s2),
        GestureDetector(
          onTap: widget.enabled ? () => _focusNode.requestFocus() : null,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: List<Widget>.generate(6, (index) {
              final char = index < code.length ? code[index] : '';
              final isActive = _hasFocus &&
                  (index == code.length ||
                      (code.length == 6 && index == 5));
              return Expanded(
                child: Padding(
                  padding: EdgeInsets.only(
                    right: index == 5 ? 0 : EklavyaSpacing.s2,
                  ),
                  child: Container(
                    height: 48,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: EklavyaColors.glassSurfaceStrong,
                      borderRadius: EklavyaShapes.borderRadiusS,
                      border: Border.all(
                        width: isActive ? 1.8 : 1.0,
                        color: hasError
                            ? EklavyaColors.dangerText
                            : isActive
                                ? EklavyaColors.primaryMid
                                : EklavyaColors.glassBorder,
                      ),
                    ),
                    child: Text(
                      char,
                      style: EklavyaTypography.h3.copyWith(
                        color: EklavyaColors.textPrimary,
                      ),
                    ),
                  ),
                ),
              );
            }),
          ),
        ),
        const SizedBox(height: EklavyaSpacing.s2),
        TextField(
          controller: _controller,
          focusNode: _focusNode,
          enabled: widget.enabled,
          maxLength: 6,
          keyboardType:
              widget.digitsOnly ? TextInputType.number : TextInputType.text,
          textCapitalization: widget.digitsOnly
              ? TextCapitalization.none
              : TextCapitalization.characters,
          inputFormatters: widget.digitsOnly
              ? <TextInputFormatter>[FilteringTextInputFormatter.digitsOnly]
              : <TextInputFormatter>[
                  FilteringTextInputFormatter.allow(RegExp(r'[a-zA-Z0-9]')),
                ],
          textInputAction: TextInputAction.done,
          style: EklavyaTypography.body.copyWith(
            letterSpacing: 3,
            color: EklavyaColors.textPrimary,
          ),
          decoration: InputDecoration(
            counterText: '',
            hintText: widget.digitsOnly ? '6-digit OTP' : '6-character code',
            hintStyle: EklavyaTypography.bodySmall.copyWith(
              color: EklavyaColors.textMuted,
            ),
            filled: true,
            fillColor: EklavyaColors.glassSurfaceStrong,
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: EklavyaSpacing.s3,
              vertical: EklavyaSpacing.s3,
            ),
            border: const OutlineInputBorder(
              borderRadius: EklavyaShapes.borderRadiusM,
              borderSide: BorderSide(color: EklavyaColors.glassBorder),
            ),
            enabledBorder: const OutlineInputBorder(
              borderRadius: EklavyaShapes.borderRadiusM,
              borderSide: BorderSide(color: EklavyaColors.glassBorder),
            ),
            focusedBorder: const OutlineInputBorder(
              borderRadius: EklavyaShapes.borderRadiusM,
              borderSide: BorderSide(
                color: EklavyaColors.primaryMid,
                width: 1.5,
              ),
            ),
          ),
          onChanged: _handleChanged,
          onSubmitted: (val) {
            final clean = val.trim();
            if (clean.length == 6) {
              widget.onCompleted?.call(
                widget.digitsOnly ? clean : clean.toUpperCase(),
              );
            }
          },
        ),
        if (hasError) ...[
          const SizedBox(height: EklavyaSpacing.s2),
          Semantics(
            liveRegion: true,
            child: Text(
              widget.errorText!,
              style: EklavyaTypography.caption.copyWith(
                color: EklavyaColors.dangerText,
              ),
            ),
          ),
        ],
      ],
    );
  }
}
