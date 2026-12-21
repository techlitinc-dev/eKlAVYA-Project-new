import 'package:material_ui/material_ui.dart';

import '../../../../core/design_system/components/glass_button.dart';
import '../../../../core/design_system/components/glass_chip.dart';
import '../../../../core/design_system/tokens/colors.dart';
import '../../../../core/design_system/tokens/spacing.dart';
import '../../../../core/design_system/tokens/typography.dart';
import '../controllers/pyq_controller.dart';

/// Filter bottom sheet for the PYQ bank browser (`Task 10.3`):
/// years multi-select chips, question type chips, attempt-state chips,
/// revision-zone chips, and Reset / Apply controls.
Future<void> showPyqFilterSheet(
  BuildContext context, {
  required List<int> availableYears,
  required Set<int> initialYears,
  required String initialType,
  required String initialAttemptState,
  required String initialZone,
  required void Function({
    required Set<int> years,
    required String qType,
    required String attemptState,
    required String zone,
  }) onApply,
  required VoidCallback onReset,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: EklavyaColors.glassFallbackSolid,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetContext) => _PyqFilterSheetBody(
      availableYears: availableYears,
      initialYears: initialYears,
      initialType: initialType,
      initialAttemptState: initialAttemptState,
      initialZone: initialZone,
      onApply: (years, qType, attemptState, zone) {
        Navigator.of(sheetContext).pop();
        onApply(
          years: years,
          qType: qType,
          attemptState: attemptState,
          zone: zone,
        );
      },
      onReset: () {
        Navigator.of(sheetContext).pop();
        onReset();
      },
    ),
  );
}

class _PyqFilterSheetBody extends StatefulWidget {
  const _PyqFilterSheetBody({
    required this.availableYears,
    required this.initialYears,
    required this.initialType,
    required this.initialAttemptState,
    required this.initialZone,
    required this.onApply,
    required this.onReset,
  });

  final List<int> availableYears;
  final Set<int> initialYears;
  final String initialType;
  final String initialAttemptState;
  final String initialZone;
  final void Function(
    Set<int> years,
    String qType,
    String attemptState,
    String zone,
  ) onApply;
  final VoidCallback onReset;

  @override
  State<_PyqFilterSheetBody> createState() => _PyqFilterSheetBodyState();
}

class _PyqFilterSheetBodyState extends State<_PyqFilterSheetBody> {
  late Set<int> _years;
  late String _qType;
  late String _attemptState;
  late String _zone;

  @override
  void initState() {
    super.initState();
    _years = Set<int>.from(widget.initialYears);
    _qType = widget.initialType;
    _attemptState = widget.initialAttemptState;
    _zone = widget.initialZone;
  }

  @override
  Widget build(BuildContext context) {
    final years = widget.availableYears.isNotEmpty
        ? widget.availableYears
        : const <int>[2025, 2024, 2023, 2022, 2021, 2020];

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          EklavyaSpacing.s5,
          EklavyaSpacing.s4,
          EklavyaSpacing.s5,
          EklavyaSpacing.s6,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Filter PYQ Bank',
                    style: EklavyaTypography.h2.copyWith(
                      color: EklavyaColors.textPrimary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                TextButton(
                  key: const Key('pyq_filter_reset_btn'),
                  onPressed: widget.onReset,
                  child: const Text('Reset'),
                ),
              ],
            ),
            const SizedBox(height: EklavyaSpacing.s3),
            Text(
              'Years (multi-select)',
              style: EklavyaTypography.caption.copyWith(
                color: EklavyaColors.textSecondary,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: EklavyaSpacing.s2),
            Wrap(
              spacing: EklavyaSpacing.space1,
              runSpacing: EklavyaSpacing.space1,
              children: [
                for (final y in years)
                  GlassChip(
                    key: Key('filter_year_$y'),
                    label: '$y',
                    isSelected: _years.contains(y),
                    onSelected: (_) => setState(() {
                      if (!_years.add(y)) _years.remove(y);
                    }),
                  ),
              ],
            ),
            const SizedBox(height: EklavyaSpacing.s4),
            Text(
              'Question Type',
              style: EklavyaTypography.caption.copyWith(
                color: EklavyaColors.textSecondary,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: EklavyaSpacing.s2),
            Wrap(
              spacing: EklavyaSpacing.space1,
              runSpacing: EklavyaSpacing.space1,
              children: [
                for (final t in kTypeFilters)
                  GlassChip(
                    key: Key('filter_type_${t.value}'),
                    label: t.label,
                    isSelected: _qType == t.value,
                    onSelected: (_) => setState(
                      () => _qType = _qType == t.value ? '' : t.value,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: EklavyaSpacing.s4),
            Text(
              'Attempt State',
              style: EklavyaTypography.caption.copyWith(
                color: EklavyaColors.textSecondary,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: EklavyaSpacing.s2),
            Wrap(
              spacing: EklavyaSpacing.space1,
              runSpacing: EklavyaSpacing.space1,
              children: [
                for (final a in kAttemptStateFilters)
                  GlassChip(
                    key: Key('filter_attempt_${a.value}'),
                    label: a.label,
                    isSelected: _attemptState == a.value,
                    onSelected: (_) =>
                        setState(() => _attemptState = a.value),
                  ),
              ],
            ),
            const SizedBox(height: EklavyaSpacing.s4),
            Text(
              'Revision Zone',
              style: EklavyaTypography.caption.copyWith(
                color: EklavyaColors.textSecondary,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: EklavyaSpacing.s2),
            Wrap(
              spacing: EklavyaSpacing.space1,
              runSpacing: EklavyaSpacing.space1,
              children: [
                for (final z in kZoneFilters)
                  GlassChip(
                    key: Key('filter_zone_${z.value}'),
                    label: z.label,
                    isSelected: _zone == z.value,
                    onSelected: (_) => setState(
                      () => _zone = _zone == z.value ? '' : z.value,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: EklavyaSpacing.s5),
            GlassButton(
              key: const Key('pyq_filter_apply_btn'),
              text: 'Apply Filters',
              variant: GlassButtonVariant.primary,
              fullWidth: true,
              onPressed: () =>
                  widget.onApply(_years, _qType, _attemptState, _zone),
            ),
          ],
        ),
      ),
    );
  }
}
