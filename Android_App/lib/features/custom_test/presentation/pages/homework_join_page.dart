import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/design_system/components/error_state.dart';
import '../../../../core/design_system/components/glass_button.dart';
import '../../../../core/design_system/components/glass_card.dart';
import '../../../../core/design_system/components/glass_text_field.dart';
import '../../../../core/design_system/components/latex_renderer.dart';
import '../../../../core/design_system/components/status_pill.dart';
import '../../../../core/design_system/glass_background.dart';
import '../../../../core/design_system/tokens/colors.dart';
import '../../../../core/design_system/tokens/spacing.dart';
import '../../../../core/design_system/tokens/typography.dart';
import '../../data/dtos/ctg_dtos.dart';
import '../controllers/ctg_controller.dart';
import '../providers/custom_test_providers.dart';

/// Homework assignment join flow (task.md 13.8 / FR-J5-6).
///
/// Enter a 6-character teacher join code → fetch questions → attempt inline →
/// submit → score + classroom rank card.
class HomeworkJoinPage extends ConsumerStatefulWidget {
  const HomeworkJoinPage({super.key});

  @override
  ConsumerState<HomeworkJoinPage> createState() => _HomeworkJoinPageState();
}

class _HomeworkJoinPageState extends ConsumerState<HomeworkJoinPage> {
  final _codeController = TextEditingController();
  bool _runnerStarted = false;
  int _secondsLeft = 0;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    _codeController.dispose();
    super.dispose();
  }

  void _startRunner(int timeLimitMinutes) {
    _timer?.cancel();
    setState(() {
      _runnerStarted = true;
      _secondsLeft = timeLimitMinutes > 0 ? timeLimitMinutes * 60 : 600;
    });
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      if (_secondsLeft > 0) {
        setState(() => _secondsLeft -= 1);
      } else {
        _timer?.cancel();
      }
    });
  }

  String _formatClock(int seconds) {
    final m = (seconds ~/ 60).toString().padLeft(2, '0');
    final s = (seconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(ctgControllerProvider);
    final controller = ref.read(ctgControllerProvider.notifier);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Join Homework Assignment'),
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      body: GlassBackground(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(EklavyaSpacing.space4),
            children: [
              GlassCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Teacher Join Code',
                      style: EklavyaTypography.h2.copyWith(
                        color: EklavyaColors.textPrimary,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: EklavyaSpacing.space2),
                    Text(
                      'Enter the 6-character code shared by your school coordinator (e.g. BBE65D).',
                      style: EklavyaTypography.bodySmall
                          .copyWith(color: EklavyaColors.textSecondary),
                    ),
                    const SizedBox(height: EklavyaSpacing.space3),
                    Row(
                      children: [
                        Expanded(
                          child: GlassTextField(
                            key: const Key('hw_join_code_input'),
                            controller: _codeController,
                            label: 'Join Code',
                            hint: 'ABC123',
                            onChanged: controller.onHomeworkCodeChanged,
                            textInputAction: TextInputAction.done,
                            onSubmitted: (_) => _fetch(controller),
                          ),
                        ),
                        const SizedBox(width: EklavyaSpacing.space2),
                        GlassButton(
                          key: const Key('hw_fetch_btn'),
                          text: 'Fetch',
                          variant: GlassButtonVariant.primary,
                          isLoading: state.isLoadingHomework,
                          onPressed: state.isLoadingHomework
                              ? null
                              : () => _fetch(controller),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: EklavyaSpacing.space3),

              if (state.homeworkError != null)
                Padding(
                  padding:
                      const EdgeInsets.only(bottom: EklavyaSpacing.space3),
                  child: ErrorState(
                    key: const Key('hw_error_state'),
                    title: 'Could not join assignment',
                    message: state.homeworkError!,
                    onRetry: () => _fetch(controller),
                  ),
                ),

              // Result card (after submit)
              if (state.homeworkResult != null)
                _HomeworkResultCard(result: state.homeworkResult!)
              else if (state.homework != null && !_runnerStarted)
                _HomeworkSummaryCard(
                  assignment: state.homework!,
                  onStart: () =>
                      _startRunner(state.homework!.timeLimitMinutes),
                )
              else if (state.homework != null && _runnerStarted)
                _HomeworkQuestions(
                  assignment: state.homework!,
                  timerLabel: _formatClock(_secondsLeft),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _fetch(CtgController controller) async {
    _timer?.cancel();
    setState(() => _runnerStarted = false);
    await controller.loadHomework(_codeController.text);
  }
}

class _HomeworkSummaryCard extends StatelessWidget {
  const _HomeworkSummaryCard({
    required this.assignment,
    required this.onStart,
  });

  final HomeworkAssignmentDto assignment;
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    final subjects = assignment.questions
        .map((q) => q.subject.trim())
        .where((s) => s.isNotEmpty)
        .toSet()
        .join(', ');

    return GlassCard(
      key: const Key('hw_summary_card'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  assignment.title,
                  style: EklavyaTypography.h2.copyWith(
                    color: EklavyaColors.textPrimary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              StatusPill(
                label: assignment.joinCode,
                type: StatusPillType.info,
              ),
            ],
          ),
          const SizedBox(height: EklavyaSpacing.space2),
          Text(
            'Subject: ${subjects.isEmpty ? 'Mixed' : subjects}',
            style: EklavyaTypography.bodySmall
                .copyWith(color: EklavyaColors.textSecondary),
          ),
          Text(
            '${assignment.totalQuestions} questions • ${assignment.timeLimitMinutes} min • Due ${assignment.dueDate}',
            style: EklavyaTypography.bodySmall
                .copyWith(color: EklavyaColors.textSecondary),
          ),
          const SizedBox(height: EklavyaSpacing.space4),
          GlassButton(
            key: const Key('hw_start_assignment_btn'),
            text: 'Start Assignment',
            variant: GlassButtonVariant.primary,
            fullWidth: true,
            onPressed: onStart,
          ),
        ],
      ),
    );
  }
}

class _HomeworkQuestions extends ConsumerWidget {
  const _HomeworkQuestions({
    required this.assignment,
    required this.timerLabel,
  });

  final HomeworkAssignmentDto assignment;
  final String timerLabel;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(ctgControllerProvider);
    final controller = ref.read(ctgControllerProvider.notifier);
    final answeredCount = assignment.questions
        .where((q) => (state.answers[q.id] ?? '').trim().isNotEmpty)
        .length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GlassCard(
          key: const Key('hw_runner_header'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      assignment.title,
                      style: EklavyaTypography.h2.copyWith(
                        color: EklavyaColors.textPrimary,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  StatusPill(
                    key: const Key('hw_timer_pill'),
                    label: timerLabel,
                    type: StatusPillType.info,
                  ),
                ],
              ),
              const SizedBox(height: EklavyaSpacing.space1),
              Text(
                'Answered: $answeredCount • Not Answered: ${assignment.questions.length - answeredCount}',
                style: EklavyaTypography.bodySmall
                    .copyWith(color: EklavyaColors.textSecondary),
              ),
            ],
          ),
        ),
        const SizedBox(height: EklavyaSpacing.space3),
        for (var i = 0; i < assignment.questions.length; i++)
          _HomeworkQuestionCard(
            index: i,
            question: assignment.questions[i],
            answer: state.answers[assignment.questions[i].id] ?? '',
            onAnswer: (a) =>
                controller.answerCurrentQuestionForHomework(
                    assignment.questions[i].id, a),
          ),
        const SizedBox(height: EklavyaSpacing.space3),
        GlassButton(
          key: const Key('hw_submit_btn'),
          text: 'Submit Assignment',
          variant: GlassButtonVariant.primary,
          fullWidth: true,
          isLoading: state.isSubmittingHomework,
          onPressed:
              state.isSubmittingHomework ? null : controller.submitHomework,
        ),
        if (state.submitError != null)
          Padding(
            padding: const EdgeInsets.only(top: EklavyaSpacing.space2),
            child: Text(
              state.submitError!,
              style:
                  EklavyaTypography.bodySmall.copyWith(color: EklavyaColors.error),
            ),
          ),
      ],
    );
  }
}

class _HomeworkQuestionCard extends StatelessWidget {
  const _HomeworkQuestionCard({
    required this.index,
    required this.question,
    required this.answer,
    required this.onAnswer,
  });

  final int index;
  final CtgQuestionDto question;
  final String answer;
  final ValueChanged<String> onAnswer;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: EklavyaSpacing.space3),
      child: GlassCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Q${index + 1} • ${question.exam} ${question.year} • ${question.type}',
              style: EklavyaTypography.caption.copyWith(
                color: EklavyaColors.primaryVariant,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: EklavyaSpacing.space2),
            LatexRenderer(
              content: question.statementHtml,
              style: EklavyaTypography.body
                  .copyWith(color: EklavyaColors.textPrimary),
            ),
            const SizedBox(height: EklavyaSpacing.space2),
            if (question.type == 'MCQ')
              ...question.options.map(
                (opt) => Padding(
                  padding:
                      const EdgeInsets.only(bottom: EklavyaSpacing.space1),
                  child: GestureDetector(
                    onTap: () => onAnswer(opt.key),
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(EklavyaSpacing.space2),
                      decoration: BoxDecoration(
                        color: answer == opt.key
                            ? EklavyaColors.primary.withAlpha(0x33)
                            : EklavyaColors.glassSurface,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: answer == opt.key
                              ? EklavyaColors.primary
                              : EklavyaColors.glassBorder,
                        ),
                      ),
                      child: Row(
                        children: [
                          Text(
                            '${opt.key}. ',
                            style: EklavyaTypography.bodySmall.copyWith(
                              color: EklavyaColors.textPrimary,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Expanded(
                            child: LatexRenderer(
                              content: opt.html,
                              style: EklavyaTypography.bodySmall
                                  .copyWith(color: EklavyaColors.textPrimary),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              )
            else
              TextField(
                keyboardType: const TextInputType.numberWithOptions(
                    decimal: true, signed: true),
                decoration: const InputDecoration(
                  hintText: 'Numerical answer',
                  border: OutlineInputBorder(),
                ),
                onChanged: onAnswer,
              ),
          ],
        ),
      ),
    );
  }
}

class _HomeworkResultCard extends StatelessWidget {
  const _HomeworkResultCard({required this.result});

  final HomeworkSubmitResultDto result;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      borderColor: EklavyaColors.success.withAlpha(0x99),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.emoji_events_rounded,
                  color: EklavyaColors.warning, size: 28),
              const SizedBox(width: EklavyaSpacing.space2),
              Expanded(
                child: Text(
                  'Assignment Graded!',
                  style: EklavyaTypography.h2.copyWith(
                    color: EklavyaColors.textPrimary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: EklavyaSpacing.space3),
          Row(
            children: [
              Expanded(
                child: _stat('Score', '${result.score.toStringAsFixed(0)} / ${result.totalMarks}'),
              ),
              Expanded(
                child: _stat('Class Rank', '#${result.rank} of ${result.totalStudents}'),
              ),
              Expanded(
                child: _stat('Time', '${result.timeTakenSeconds}s'),
              ),
            ],
          ),
          const SizedBox(height: EklavyaSpacing.space2),
          Text(
            '${result.correct} correct • ${result.incorrect} incorrect',
            style: EklavyaTypography.bodySmall
                .copyWith(color: EklavyaColors.textSecondary),
          ),
        ],
      ),
    );
  }

  Widget _stat(String label, String value) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: EklavyaTypography.caption
                .copyWith(color: EklavyaColors.textSecondary),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: EklavyaTypography.h2.copyWith(
              color: EklavyaColors.textPrimary,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      );
}
