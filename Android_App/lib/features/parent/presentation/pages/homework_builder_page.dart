import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/design_system/components/empty_state.dart';
import '../../../../core/design_system/components/glass_button.dart';
import '../../../../core/design_system/components/glass_card.dart';
import '../../../../core/design_system/components/glass_chip.dart';
import '../../../../core/design_system/components/glass_text_field.dart';
import '../../../../core/design_system/components/latex_renderer.dart';
import '../../../../core/design_system/components/skeleton_loader.dart';
import '../../../../core/design_system/components/status_pill.dart';
import '../../../../core/design_system/glass_background.dart';
import '../../../../core/design_system/tokens/colors.dart';
import '../../../../core/design_system/tokens/spacing.dart';
import '../../../../core/design_system/tokens/typography.dart';
import '../../../../core/network/api_result.dart';
import '../../data/datasources/parent_assignments_remote_data_source.dart';
import '../../../pyq/data/dtos/pyq_dtos.dart';
import '../../../pyq/presentation/providers/pyq_providers.dart';
import '../providers/parent_assignments_providers.dart';

/// Homework Assignment Builder (Phase 17 / FR-J8-1/2).
///
/// Browse PYQs via the shared PYQ repository, select questions, set due date
/// + time limit, create → prominent 6-char join-code card with one-tap copy.
class HomeworkBuilderPage extends ConsumerStatefulWidget {
  const HomeworkBuilderPage({super.key});

  @override
  ConsumerState<HomeworkBuilderPage> createState() =>
      _HomeworkBuilderPageState();
}

class _HomeworkBuilderPageState extends ConsumerState<HomeworkBuilderPage> {
  final _titleController = TextEditingController();
  final _selectedIds = <String>{};
  DateTime _dueDate = DateTime.now().add(const Duration(days: 7));
  double _timeLimitMinutes = 30;
  String _subjectFilter = '';
  bool _creating = false;
  String? _error;
  AssignmentCreatedDto? _created;

  static const _subjects = [
    (value: '', label: 'All'),
    (value: 'physics', label: 'Physics'),
    (value: 'chemistry', label: 'Chemistry'),
    (value: 'mathematics', label: 'Maths'),
    (value: 'biology', label: 'Biology'),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(pyqControllerProvider.notifier).loadQuestions();
    });
  }

  @override
  void dispose() {
    _titleController.dispose();
    super.dispose();
  }

  Future<void> _pickDueDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _dueDate,
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (picked != null) setState(() => _dueDate = picked);
  }

  Future<void> _create() async {
    if (_titleController.text.trim().isEmpty) {
      setState(() => _error = 'Give the assignment a title.');
      return;
    }
    setState(() {
      _creating = true;
      _error = null;
    });
    final result = await ref.read(parentAssignmentsRepositoryProvider).createAssignment(
          title: _titleController.text.trim(),
          subjectId: _subjectFilter.isEmpty ? 'physics' : _subjectFilter,
          questionIds: _selectedIds.toList(),
          dueDate: _dueDate.toIso8601String().split('T').first,
          timeLimitMinutes: _timeLimitMinutes.round(),
        );
    if (!mounted) return;
    setState(() => _creating = false);
    switch (result) {
      case ApiSuccess(:final data):
        setState(() => _created = data);
      case ApiFailure(:final error):
        setState(() => _error = error.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pyqState = ref.watch(pyqControllerProvider);
    final created = _created;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Homework Builder'),
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      body: GlassBackground(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(EklavyaSpacing.space4),
            children: [
              GlassTextField(
                controller: _titleController,
                label: 'Assignment title',
                hint: 'e.g. Rotational Mechanics Drill',
              ),
              const SizedBox(height: EklavyaSpacing.space3),
              Wrap(
                spacing: EklavyaSpacing.space2,
                runSpacing: EklavyaSpacing.space2,
                children: [
                  for (final s in _subjects)
                    GlassChip(
                      label: s.label,
                      isSelected: _subjectFilter == s.value,
                      onSelected: (_) {
                        setState(() => _subjectFilter = s.value);
                        final notifier =
                            ref.read(pyqControllerProvider.notifier);
                        notifier.setSubjectFilter(s.value);
                        notifier.loadQuestions();
                      },
                    ),
                ],
              ),
              const SizedBox(height: EklavyaSpacing.space3),

              // Question picker
              Text(
                'Select Questions (${_selectedIds.length} picked)',
                style: EklavyaTypography.h2.copyWith(
                  color: EklavyaColors.textPrimary,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: EklavyaSpacing.space2),
              if (pyqState.isLoadingList)
                const SkeletonLoader(height: 120, width: double.infinity)
              else if (pyqState.questions.isEmpty)
                const EmptyState(
                  title: 'No questions',
                  message: 'Adjust the subject filter.',
                )
              else
                for (final q in pyqState.questions.take(20))
                  _QuestionPickTile(
                    question: q,
                    selected: _selectedIds.contains(q.id),
                    onToggle: () => setState(() {
                      if (!_selectedIds.remove(q.id)) _selectedIds.add(q.id);
                    }),
                  ),
              const SizedBox(height: EklavyaSpacing.space3),

              // Due date + time limit
              Row(
                children: [
                  Expanded(
                    child: GlassButton(
                      text:
                          'Due: ${_dueDate.toIso8601String().split('T').first}',
                      variant: GlassButtonVariant.secondary,
                      icon: Icons.calendar_today_rounded,
                      onPressed: _pickDueDate,
                    ),
                  ),
                  const SizedBox(width: EklavyaSpacing.space2),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Time limit: ${_timeLimitMinutes.round()} min',
                          style: EklavyaTypography.caption
                              .copyWith(color: EklavyaColors.textSecondary),
                        ),
                        Slider.adaptive(
                          value: _timeLimitMinutes,
                          min: 5,
                          max: 180,
                          divisions: 35,
                          onChanged: (v) =>
                              setState(() => _timeLimitMinutes = v),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: EklavyaSpacing.space2),
                  child: Text(
                    _error!,
                    style: EklavyaTypography.bodySmall
                        .copyWith(color: EklavyaColors.error),
                  ),
                ),
              GlassButton(
                text: _creating ? 'Creating…' : 'Create Assignment',
                variant: GlassButtonVariant.primary,
                fullWidth: true,
                isLoading: _creating,
                onPressed: _creating ? null : _create,
              ),

              // Join code card
              if (created != null) ...[
                const SizedBox(height: EklavyaSpacing.space4),
                GlassCard(
                  borderColor: EklavyaColors.success.withAlpha(0x99),
                  child: Column(
                    children: [
                      Text(
                        'Assignment Created!',
                        style: EklavyaTypography.h2.copyWith(
                          color: EklavyaColors.success,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: EklavyaSpacing.space2),
                      Text(
                        created.joinCode,
                        style: EklavyaTypography.h1.copyWith(
                          color: EklavyaColors.textPrimary,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 6,
                        ),
                      ),
                      Text(
                        '${created.questionCount} questions • ${created.timeLimitMinutes} min • due ${created.dueDate}',
                        style: EklavyaTypography.caption
                            .copyWith(color: EklavyaColors.textSecondary),
                      ),
                      const SizedBox(height: EklavyaSpacing.space2),
                      Row(
                        children: [
                          Expanded(
                            child: GlassButton(
                              text: 'Copy Code',
                              variant: GlassButtonVariant.secondary,
                              icon: Icons.copy_rounded,
                              onPressed: () {
                                Clipboard.setData(
                                    ClipboardData(text: created.joinCode));
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                      content: Text('Join code copied')),
                                );
                              },
                            ),
                          ),
                          const SizedBox(width: EklavyaSpacing.space2),
                          Expanded(
                            child: GlassButton(
                              text: 'Share Text',
                              variant: GlassButtonVariant.secondary,
                              icon: Icons.share_rounded,
                              onPressed: () {
                                Clipboard.setData(ClipboardData(
                                    text:
                                        'Join my eKlAVYA homework "${created.title}" with code ${created.joinCode}: ${created.shareUrl}'));
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                      content:
                                          Text('Share text copied to clipboard')),
                                );
                              },
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: EklavyaSpacing.space2),
                      GlassButton(
                        text: 'View Classroom Analytics →',
                        variant: GlassButtonVariant.primary,
                        onPressed: () => context.push(
                          '/parent/classroom-analytics?code=${created.joinCode}',
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _QuestionPickTile extends StatelessWidget {
  const _QuestionPickTile({
    required this.question,
    required this.selected,
    required this.onToggle,
  });

  final PyqQuestionDto question;
  final bool selected;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: EklavyaSpacing.space2),
      child: GestureDetector(
        onTap: onToggle,
        child: GlassCard(
          padding: const EdgeInsets.all(EklavyaSpacing.space2),
          borderColor:
              selected ? EklavyaColors.primary : EklavyaColors.glassBorder,
          child: Row(
            children: [
              Icon(
                selected
                    ? Icons.check_box_rounded
                    : Icons.check_box_outline_blank_rounded,
                color: selected
                    ? EklavyaColors.primary
                    : EklavyaColors.textSecondary,
              ),
              const SizedBox(width: EklavyaSpacing.space2),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${question.exam} ${question.year} • ${question.type}',
                      style: EklavyaTypography.caption.copyWith(
                        color: EklavyaColors.primaryVariant,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    LatexRenderer(
                      content: question.statementHtml,
                      style: EklavyaTypography.caption
                          .copyWith(color: EklavyaColors.textSecondary),
                    ),
                  ],
                ),
              ),
              StatusPill(
                label: question.difficulty,
                type: StatusPillType.neutral,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
