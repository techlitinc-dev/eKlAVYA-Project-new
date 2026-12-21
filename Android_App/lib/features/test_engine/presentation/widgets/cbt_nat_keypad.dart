import 'package:material_ui/material_ui.dart';

import '../../../../core/design_system/components/glass_text_field.dart';
import '../../../../core/design_system/glass_surface.dart';
import '../../../../core/design_system/tokens/colors.dart';
import '../../../../core/design_system/tokens/shapes.dart';
import '../../../../core/design_system/tokens/spacing.dart';
import '../../../../core/design_system/tokens/typography.dart';

/// NAT numerical input field paired with a full 0-9 / . / - / Clear / Submit
/// keypad for exact exam entry without external keyboard friction.
class CbtNatKeypad extends StatefulWidget {
  const CbtNatKeypad({
    super.key,
    required this.value,
    required this.onChanged,
    required this.onApply,
  });

  final String value;
  final ValueChanged<String> onChanged;
  final ValueChanged<String> onApply;

  @override
  State<CbtNatKeypad> createState() => _CbtNatKeypadState();
}

class _CbtNatKeypadState extends State<CbtNatKeypad> {
  late final TextEditingController _textController;

  @override
  void initState() {
    super.initState();
    _textController = TextEditingController(text: widget.value);
  }

  @override
  void didUpdateWidget(covariant CbtNatKeypad oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value && _textController.text != widget.value) {
      _textController.text = widget.value;
    }
  }

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  void _setValue(String next) {
    _textController.text = next;
    _textController.selection = TextSelection.collapsed(offset: next.length);
    widget.onChanged(next);
  }

  void _appendChar(String ch) {
    final current = _textController.text;
    if (ch == '-') {
      if (current.startsWith('-')) {
        _setValue(current.substring(1));
      } else {
        _setValue('-$current');
      }
      return;
    }
    if (ch == '.') {
      if (current.contains('.')) return;
      _setValue(current.isEmpty ? '0.' : '$current.');
      return;
    }
    _setValue('$current$ch');
  }

  void _backspace() {
    final current = _textController.text;
    if (current.isEmpty) return;
    _setValue(current.substring(0, current.length - 1));
  }

  void _clear() {
    _setValue('');
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GlassTextField(
          label: 'Numerical Answer',
          hint: 'Enter numeric value (e.g. -12.5 or 42)',
          controller: _textController,
          keyboardType: const TextInputType.numberWithOptions(
            decimal: true,
            signed: true,
          ),
          onChanged: (val) => widget.onChanged(val.trim()),
        ),
        const SizedBox(height: EklavyaSpacing.space3),
        GlassSurface(
          padding: const EdgeInsets.all(EklavyaSpacing.space3),
          borderRadius: EklavyaShapes.borderRadiusM,
          child: Column(
            children: [
              _KeypadRow(
                keys: const ['7', '8', '9', '⌫'],
                onTap: (k) => k == '⌫' ? _backspace() : _appendChar(k),
              ),
              const SizedBox(height: EklavyaSpacing.space2),
              _KeypadRow(
                keys: const ['4', '5', '6', '-'],
                onTap: _appendChar,
              ),
              const SizedBox(height: EklavyaSpacing.space2),
              _KeypadRow(
                keys: const ['1', '2', '3', '.'],
                onTap: _appendChar,
              ),
              const SizedBox(height: EklavyaSpacing.space2),
              Row(
                children: [
                  Expanded(
                    child: _KeypadButton(
                      key: const Key('nat_key_clear'),
                      label: 'Clear',
                      isSecondary: true,
                      onPressed: _clear,
                    ),
                  ),
                  const SizedBox(width: EklavyaSpacing.space2),
                  Expanded(
                    child: _KeypadButton(
                      key: const Key('nat_key_0'),
                      label: '0',
                      onPressed: () => _appendChar('0'),
                    ),
                  ),
                  const SizedBox(width: EklavyaSpacing.space2),
                  Expanded(
                    flex: 2,
                    child: _KeypadButton(
                      key: const Key('nat_key_submit'),
                      label: 'Apply Answer',
                      isPrimary: true,
                      onPressed: () => widget.onApply(_textController.text.trim()),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _KeypadRow extends StatelessWidget {
  const _KeypadRow({required this.keys, required this.onTap});

  final List<String> keys;
  final ValueChanged<String> onTap;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (var i = 0; i < keys.length; i++) ...[
          if (i > 0) const SizedBox(width: EklavyaSpacing.space2),
          Expanded(
            child: _KeypadButton(
              key: Key('nat_key_${keys[i]}'),
              label: keys[i],
              onPressed: () => onTap(keys[i]),
            ),
          ),
        ],
      ],
    );
  }
}

class _KeypadButton extends StatelessWidget {
  const _KeypadButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.isPrimary = false,
    this.isSecondary = false,
  });

  final String label;
  final VoidCallback onPressed;
  final bool isPrimary;
  final bool isSecondary;

  @override
  Widget build(BuildContext context) {
    final bg = isPrimary
        ? EklavyaColors.success
        : (isSecondary
            ? EklavyaColors.error.withAlpha(0x20)
            : EklavyaColors.glassSurfaceStrong);
    final fg = isPrimary
        ? Colors.white
        : (isSecondary ? EklavyaColors.dangerText : EklavyaColors.textPrimary);

    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: EklavyaSpacing.minTouchTarget),
      child: Material(
        color: bg,
        borderRadius: BorderRadius.circular(EklavyaShapes.radiusS),
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(EklavyaShapes.radiusS),
          child: Container(
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(vertical: EklavyaSpacing.space2),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(EklavyaShapes.radiusS),
              border: Border.all(
                color: isPrimary
                    ? EklavyaColors.success
                    : EklavyaColors.glassBorder,
              ),
            ),
            child: Text(
              label,
              style: EklavyaTypography.body.copyWith(
                color: fg,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
