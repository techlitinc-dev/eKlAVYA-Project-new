import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/design_system/components/glass_button.dart';
import '../../../../core/design_system/components/glass_card.dart';
import '../../../../core/design_system/tokens/colors.dart';
import '../../../../core/design_system/tokens/spacing.dart';
import '../../../../core/design_system/tokens/typography.dart';
import '../../../../core/network/api_result.dart';
import '../../data/dto/schedule_dtos.dart';
import '../providers/schedule_providers.dart';

/// Adaptive schedule regeneration dialog for parent (Phase 11 text.md §5.5).
class RegenerateDialog extends ConsumerStatefulWidget {
  const RegenerateDialog({
    super.key,
    required this.schedule,
    required this.onRegenerated,
  });

  final Schedule schedule;
  final ValueChanged<Schedule> onRegenerated;

  @override
  ConsumerState<RegenerateDialog> createState() => _RegenerateDialogState();
}

class _RegenerateDialogState extends ConsumerState<RegenerateDialog> {
  static const List<({String code, String label})> _reasons = [
    (code: 'MISSED_SESSION', label: 'Missed Session'),
    (code: 'PRACTICE_TEST', label: 'Practice Test'),
  ];

  late TextEditingController _dayController;
  String _selectedReason = 'MISSED_SESSION';
  bool _isSubmitting = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    // Default current_day: first incomplete day_number (Phase 11 text.md §5.5)
    final firstIncomplete = widget.schedule.days.firstWhere(
      (d) => !d.completed && d.completionPercentage < 100.0,
      orElse: () => widget.schedule.days.isNotEmpty
          ? widget.schedule.days.last
          : const ScheduleDay(dayNumber: 1, scheduleDate: '', totalHours: 0),
    );
    _dayController = TextEditingController(
      text: firstIncomplete.dayNumber.toString(),
    );
  }

  @override
  void dispose() {
    _dayController.dispose();
    super.dispose();
  }

  Future<void> _handleRegenerate() async {
    final dayNum = int.tryParse(_dayController.text.trim());
    if (dayNum == null || dayNum <= 0) {
      setState(() {
        _errorMessage = 'Please enter a valid day number (> 0)';
      });
      return;
    }

    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    final parentRepo = ref.read(parentScheduleRepositoryProvider);
    final result = await parentRepo.regenerateSchedule(
      widget.schedule.scheduleId,
      dayNum,
      reason: _selectedReason,
    );

    if (!mounted) return;

    switch (result) {
      case ApiSuccess(data: final updatedSchedule):
        setState(() {
          _isSubmitting = false;
        });
        widget.onRegenerated(updatedSchedule);
        Navigator.of(context).pop();
      case ApiFailure(error: final err):
        setState(() {
          _isSubmitting = false;
          _errorMessage = err.message;
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentDay = int.tryParse(_dayController.text.trim()) ?? 1;

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(EklavyaSpacing.space4),
      child: GlassCard(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Row(
              children: [
                Icon(Icons.auto_mode, color: EklavyaColors.primaryVariant),
                SizedBox(width: EklavyaSpacing.space2),
                Expanded(
                  child: Text(
                    'Regenerate Study Plan',
                    style: EklavyaTypography.h2,
                  ),
                ),
              ],
            ),
            const SizedBox(height: EklavyaSpacing.space3),
            Text(
              'Days from day $currentDay onward will be re-planned by the AI. Completed days and recorded progress are kept. Your exam date and daily hours stay unchanged.',
              style: EklavyaTypography.body.copyWith(
                color: EklavyaColors.textSecondary,
              ),
            ),
            const SizedBox(height: EklavyaSpacing.space4),
            Semantics(
              label: 'Current day number from which to regenerate',
              child: TextField(
                controller: _dayController,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: 'Current Day Number',
                  hintText: 'e.g. 5',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  filled: true,
                  fillColor: EklavyaColors.glassSurface.withValues(alpha: 0.5),
                ),
                onChanged: (_) => setState(() {}),
              ),
            ),
            const SizedBox(height: EklavyaSpacing.space3),
            Text(
              'Reason',
              style: EklavyaTypography.caption.copyWith(
                color: EklavyaColors.textSecondary,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: EklavyaSpacing.space1),
            Wrap(
              spacing: EklavyaSpacing.space2,
              children: [
                for (final r in _reasons)
                  ChoiceChip(
                    key: ValueKey<String>('regenerate_reason_${r.code}'),
                    label: Text(r.label),
                    selected: _selectedReason == r.code,
                    onSelected: (_) => setState(() => _selectedReason = r.code),
                  ),
              ],
            ),
            if (_errorMessage != null) ...[
              const SizedBox(height: EklavyaSpacing.space2),
              Text(
                _errorMessage!,
                style: EklavyaTypography.caption.copyWith(
                  color: EklavyaColors.error,
                ),
              ),
            ],
            const SizedBox(height: EklavyaSpacing.space4),
            if (_isSubmitting)
              Center(
                child: Semantics(
                  label: 'Regenerating schedule',
                  child: const CircularProgressIndicator(),
                ),
              )
            else
              Row(
                children: [
                  Expanded(
                    child: TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: Text(
                        'Cancel',
                        style: EklavyaTypography.button.copyWith(
                          color: EklavyaColors.textSecondary,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: EklavyaSpacing.space2),
                  Expanded(
                    child: GlassButton(
                      label: 'Regenerate',
                      onPressed: _handleRegenerate,
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
