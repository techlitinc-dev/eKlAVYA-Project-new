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

/// Modal bottom sheet for child to record daily study completion (Phase 11 text.md §4.2 & §5.3).
class DayCompletionSheet extends ConsumerStatefulWidget {
  const DayCompletionSheet({
    super.key,
    required this.scheduleId,
    required this.day,
    required this.onProgressUpdated,
  });

  final String scheduleId;
  final ScheduleDay day;
  final ValueChanged<ProgressUpdate> onProgressUpdated;

  @override
  ConsumerState<DayCompletionSheet> createState() => _DayCompletionSheetState();
}

class _DayCompletionSheetState extends ConsumerState<DayCompletionSheet> {
  String _status = 'completed'; // completed | partial | skipped
  late double _totalTimeSpent;
  late double _completionPercentage;
  late List<bool> _topicChecked;
  late List<TextEditingController> _topicTimeControllers;
  late List<TextEditingController> _topicNotesControllers;
  bool _isSubmitting = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _totalTimeSpent = widget.day.totalHours;
    _completionPercentage = widget.day.completionPercentage > 0
        ? widget.day.completionPercentage
        : 100.0;
    _topicChecked = List.generate(
      widget.day.topics.length,
      (_) => true,
    );
    _topicTimeControllers = List.generate(
      widget.day.topics.length,
      (i) => TextEditingController(
        text: widget.day.topics[i].estimatedHours.toStringAsFixed(1),
      ),
    );
    _topicNotesControllers = List.generate(
      widget.day.topics.length,
      (_) => TextEditingController(),
    );
  }

  @override
  void dispose() {
    for (final c in _topicTimeControllers) {
      c.dispose();
    }
    for (final c in _topicNotesControllers) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submitProgress() async {
    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    final now = DateTime.now();
    final todayStr =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';

    final topicsCompletedList = <Map<String, dynamic>>[];
    for (int i = 0; i < widget.day.topics.length; i++) {
      final topic = widget.day.topics[i];
      final spent = double.tryParse(_topicTimeControllers[i].text.trim()) ??
          topic.estimatedHours;
      final isDone = _topicChecked[i];
      final notes = _topicNotesControllers[i].text.trim();

      topicsCompletedList.add({
        'topic': topic.topic,
        'time_spent': spent,
        'completion_percentage': isDone ? 100.0 : 0.0,
        if (notes.isNotEmpty) 'notes': notes,
      });
    }

    final update = ProgressUpdate(
      scheduleId: widget.scheduleId,
      dayNumber: widget.day.dayNumber,
      updateDate: todayStr,
      status: _status,
      topicsCompleted: topicsCompletedList,
      totalTimeSpent: _totalTimeSpent,
      completionPercentage: _completionPercentage,
    );

    final childRepo = ref.read(childScheduleRepositoryProvider);
    final result = await childRepo.updateProgress(update);

    if (!mounted) return;

    switch (result) {
      case ApiSuccess(data: final progressResult):
        setState(() {
          _isSubmitting = false;
        });
        widget.onProgressUpdated(progressResult);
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
    return Container(
      decoration: const BoxDecoration(
        color: EklavyaColors.glassFallbackSolid,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.only(
        top: EklavyaSpacing.space4,
        left: EklavyaSpacing.space4,
        right: EklavyaSpacing.space4,
        bottom: MediaQuery.of(context).viewInsets.bottom + EklavyaSpacing.space4,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Mark Day ${widget.day.dayNumber} Complete',
                  style: EklavyaTypography.h2,
                ),
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            const SizedBox(height: EklavyaSpacing.space3),

            // 1. Status Selection
            Text(
              'Completion Status',
              style: EklavyaTypography.body.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: EklavyaSpacing.space2),
            Row(
              children: [
                _buildStatusChip('Completed', 'completed'),
                const SizedBox(width: EklavyaSpacing.space2),
                _buildStatusChip('Partial', 'partial'),
                const SizedBox(width: EklavyaSpacing.space2),
                _buildStatusChip('Skipped', 'skipped'),
              ],
            ),
            const SizedBox(height: EklavyaSpacing.space4),

            // 2. Topics Checklist
            Text(
              'Topics Studied',
              style: EklavyaTypography.body.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: EklavyaSpacing.space2),
            for (int i = 0; i < widget.day.topics.length; i++) ...[
              GlassCard(
                padding: const EdgeInsets.all(EklavyaSpacing.space2),
                child: Column(
                  children: [
                    Material(
                      type: MaterialType.transparency,
                      child: CheckboxListTile(
                        title: Text(
                          widget.day.topics[i].topic,
                          style: EklavyaTypography.body.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        subtitle: Text(
                          '${widget.day.topics[i].subject} • Est. ${widget.day.topics[i].estimatedHours.toStringAsFixed(1)} hrs',
                          style: EklavyaTypography.caption.copyWith(
                            color: EklavyaColors.textSecondary,
                          ),
                        ),
                        value: _topicChecked[i],
                        activeColor: EklavyaColors.primaryVariant,
                        onChanged: (val) {
                          setState(() {
                            _topicChecked[i] = val ?? false;
                          });
                        },
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _topicTimeControllers[i],
                              keyboardType: const TextInputType.numberWithOptions(decimal: true),
                              decoration: const InputDecoration(
                                labelText: 'Hours Spent',
                                isDense: true,
                              ),
                            ),
                          ),
                          const SizedBox(width: EklavyaSpacing.space2),
                          Expanded(
                            flex: 2,
                            child: TextField(
                              controller: _topicNotesControllers[i],
                              decoration: const InputDecoration(
                                labelText: 'Notes (optional)',
                                isDense: true,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: EklavyaSpacing.space2),
                  ],
                ),
              ),
              const SizedBox(height: EklavyaSpacing.space2),
            ],
            const SizedBox(height: EklavyaSpacing.space3),

            // 3. Completion Percentage Slider
            Text(
              'Overall Completion: ${_completionPercentage.toStringAsFixed(0)}%',
              style: EklavyaTypography.body.copyWith(fontWeight: FontWeight.bold),
            ),
            Slider(
              value: _completionPercentage,
              min: 0.0,
              max: 100.0,
              divisions: 20,
              activeColor: EklavyaColors.primaryVariant,
              label: '${_completionPercentage.toStringAsFixed(0)}%',
              onChanged: (val) {
                setState(() {
                  _completionPercentage = val;
                });
              },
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
              const Center(child: CircularProgressIndicator())
            else
              GlassButton(
                label: 'Save Progress',
                onPressed: _submitProgress,
              ),
            const SizedBox(height: EklavyaSpacing.space2),
          ],
        ),
      ),
    );
  }

  Widget _buildStatusChip(String label, String value) {
    final isSelected = _status == value;
    return Semantics(
      button: true,
      selected: isSelected,
      label: 'Status $label',
      child: ChoiceChip(
        label: Text(
          label,
          style: EklavyaTypography.caption.copyWith(
            color: isSelected ? Colors.black : EklavyaColors.textPrimary,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
          ),
        ),
        selected: isSelected,
        selectedColor: EklavyaColors.primaryVariant,
        backgroundColor: EklavyaColors.glassSurface.withValues(alpha: 0.6),
        onSelected: (_) {
          setState(() {
            _status = value;
            if (value == 'completed') {
              _completionPercentage = 100.0;
            } else if (value == 'skipped') {
              _completionPercentage = 0.0;
            }
          });
        },
      ),
    );
  }
}
