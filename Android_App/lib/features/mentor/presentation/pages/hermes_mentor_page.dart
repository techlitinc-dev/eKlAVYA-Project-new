import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/design_system/components/error_state.dart';
import '../../../../core/design_system/components/glass_button.dart';
import '../../../../core/design_system/components/glass_card.dart';
import '../../../../core/design_system/components/latex_renderer.dart';
import '../../../../core/design_system/components/skeleton_loader.dart';
import '../../../../core/design_system/components/status_pill.dart';
import '../../../../core/design_system/glass_background.dart';
import '../../../../core/design_system/tokens/colors.dart';
import '../../../../core/design_system/tokens/spacing.dart';
import '../../../../core/design_system/tokens/typography.dart';
import '../../data/dtos/mentor_dtos.dart';
import '../controllers/mentor_controller.dart';
import '../providers/mentor_providers.dart';

/// Hermes 1-to-1 Socratic mentor screen (Phase 11 / FR-J3).
///
/// Topic tree lives in the [Drawer]; the body hosts three tabs — Socratic
/// chat, the SSE streaming doubt solver, and the mastery-gate quiz.
class HermesMentorPage extends ConsumerStatefulWidget {
  const HermesMentorPage({super.key});

  @override
  ConsumerState<HermesMentorPage> createState() => _HermesMentorPageState();
}

class _HermesMentorPageState extends ConsumerState<HermesMentorPage> {
  final _chatController = TextEditingController();
  final _sseController = TextEditingController();
  int _tab = 0; // 0 chat | 1 doubt solver | 2 quiz

  @override
  void dispose() {
    _chatController.dispose();
    _sseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(mentorControllerProvider);
    final controller = ref.read(mentorControllerProvider.notifier);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Hermes AI Mentor'),
        backgroundColor: Colors.transparent,
        elevation: 0,
        actions: [
          // 11-language selector (FR-J3-2)
          Padding(
            padding: const EdgeInsets.only(right: EklavyaSpacing.space3),
            child: DropdownButton<String>(
              value: state.language,
              underline: const SizedBox.shrink(),
              dropdownColor: EklavyaColors.glassSurfaceStrong,
              style: EklavyaTypography.bodySmall
                  .copyWith(color: EklavyaColors.textPrimary),
              items: [
                for (final l in kMentorLanguages)
                  DropdownMenuItem(value: l.code, child: Text(l.label)),
              ],
              onChanged: (v) => v != null ? controller.onLanguageChanged(v) : null,
            ),
          ),
        ],
      ),
      drawer: _TopicDrawer(state: state, onSelect: (id) {
        controller.selectTopic(id);
        Navigator.of(context).pop();
      }),
      body: GlassBackground(
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: EklavyaSpacing.space4,
                  vertical: EklavyaSpacing.space2,
                ),
                child: SegmentedButton<int>(
                  segments: const [
                    ButtonSegment(value: 0, label: Text('Socratic Chat')),
                    ButtonSegment(value: 1, label: Text('Doubt Solver')),
                    ButtonSegment(value: 2, label: Text('Mastery Quiz')),
                  ],
                  selected: {_tab},
                  onSelectionChanged: (s) =>
                      setState(() => _tab = s.first),
                ),
              ),
              Expanded(
                child: switch (_tab) {
                  0 => _ChatTab(
                      state: state,
                      controller: controller,
                      inputController: _chatController,
                    ),
                  1 => _DoubtSolverTab(
                      state: state,
                      controller: controller,
                      inputController: _sseController,
                    ),
                  _ => _QuizTab(state: state, controller: controller),
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Topic tree drawer ──────────────────────────────────────────────────────

class _TopicDrawer extends StatelessWidget {
  const _TopicDrawer({required this.state, required this.onSelect});

  final MentorState state;
  final ValueChanged<String> onSelect;

  StatusPillType _pillType(String displayState) => switch (displayState) {
        'MASTERED' => StatusPillType.success,
        'LEARNING' => StatusPillType.info,
        'WALL' => StatusPillType.warning,
        _ => StatusPillType.neutral,
      };

  @override
  Widget build(BuildContext context) {
    return Drawer(
      child: GlassBackground(
        child: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.all(EklavyaSpacing.space4),
                child: Text(
                  'Micro-Topic State Tree',
                  style: EklavyaTypography.h2.copyWith(
                    color: EklavyaColors.textPrimary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              if (state.progress != null)
                Padding(
                  padding: const EdgeInsets.symmetric(
                      horizontal: EklavyaSpacing.space4),
                  child: Text(
                    '${state.progress!.totalInScope} syllabus nodes • ${state.progress!.completionPct.toStringAsFixed(1)}% complete',
                    style: EklavyaTypography.caption
                        .copyWith(color: EklavyaColors.textSecondary),
                  ),
                ),
              const SizedBox(height: EklavyaSpacing.space2),
              Expanded(
                child: state.isLoadingTopics
                    ? const Padding(
                        padding: EdgeInsets.all(EklavyaSpacing.space4),
                        child: SkeletonLoader(height: 72, width: double.infinity),
                      )
                    : state.topicsError != null && state.topics.isEmpty
                        ? ErrorState(
                            title: 'Could not load topics',
                            message: state.topicsError!,
                            onRetry: () {},
                          )
                        : ListView(
                            padding: const EdgeInsets.symmetric(
                                horizontal: EklavyaSpacing.space3),
                            children: [
                              for (final group in _grouped(state.topics)) ...[
                                Padding(
                                  padding: const EdgeInsets.only(
                                      top: EklavyaSpacing.space3,
                                      bottom: EklavyaSpacing.space1),
                                  child: Text(
                                    group.subject.toUpperCase(),
                                    style: EklavyaTypography.caption.copyWith(
                                      color: EklavyaColors.primaryVariant,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                                for (final t in group.topics)
                                  Padding(
                                    padding: const EdgeInsets.only(
                                        bottom: EklavyaSpacing.space1),
                                    child: GestureDetector(
                                      onTap: () => onSelect(t.microTopicId),
                                      child: GlassCard(
                                        padding: const EdgeInsets.all(
                                            EklavyaSpacing.space2),
                                        borderColor: t.microTopicId ==
                                                state.selectedTopicId
                                            ? EklavyaColors.primary
                                            : EklavyaColors.glassBorder,
                                        child: Row(
                                          children: [
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    t.name,
                                                    style: EklavyaTypography
                                                        .bodySmall
                                                        .copyWith(
                                                      color: EklavyaColors
                                                          .textPrimary,
                                                      fontWeight: FontWeight.w600,
                                                    ),
                                                  ),
                                                  Text(
                                                    t.chapter,
                                                    style: EklavyaTypography
                                                        .caption
                                                        .copyWith(
                                                      color: EklavyaColors
                                                          .textSecondary,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            StatusPill(
                                              label: t.displayState,
                                              type: _pillType(t.displayState),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ],
                          ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<({String subject, List<MentorTopicDto> topics})> _grouped(
      List<MentorTopicDto> topics) {
    final order = <String>[];
    final map = <String, List<MentorTopicDto>>{};
    for (final t in topics) {
      map.putIfAbsent(t.subject, () {
        order.add(t.subject);
        return [];
      }).add(t);
    }
    return [
      for (final s in order) (subject: s, topics: map[s]!),
    ];
  }
}

// ─── Tab 1: Socratic chat ───────────────────────────────────────────────────

class _ChatTab extends ConsumerWidget {
  const _ChatTab({
    required this.state,
    required this.controller,
    required this.inputController,
  });

  final MentorState state;
  final MentorController controller;
  final TextEditingController inputController;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final topic = state.selectedTopic;
    return Column(
      children: [
        // Concept Wall banner (FR-J3-4, persistent while active)
        if (state.conceptWallActive)
          Padding(
            padding: const EdgeInsets.all(EklavyaSpacing.space3),
            child: GlassCard(
              borderColor: EklavyaColors.warning,
              child: Row(
                children: [
                  const Icon(Icons.warning_amber_rounded,
                      color: EklavyaColors.warning),
                  const SizedBox(width: EklavyaSpacing.space2),
                  Expanded(
                    child: Text(
                      'Concept Wall active — remediation chat unlocked for this topic.',
                      style: EklavyaTypography.bodySmall
                          .copyWith(color: EklavyaColors.warning),
                    ),
                  ),
                ],
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.symmetric(
              horizontal: EklavyaSpacing.space4),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  topic == null
                      ? 'Select a micro-topic from the menu'
                      : 'Node: ${topic.name} (${topic.subject})',
                  style: EklavyaTypography.bodySmall.copyWith(
                    color: EklavyaColors.primaryVariant,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              StatusPill(
                label: '${state.turnsRemaining} turns left',
                type: state.turnsRemaining > 0
                    ? StatusPillType.success
                    : StatusPillType.error,
              ),
            ],
          ),
        ),
        const SizedBox(height: EklavyaSpacing.space2),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.symmetric(
                horizontal: EklavyaSpacing.space4),
            itemCount: state.messages.length + (state.chatLoading ? 1 : 0),
            itemBuilder: (context, i) {
              if (i >= state.messages.length) {
                return const Padding(
                  padding: EdgeInsets.all(EklavyaSpacing.space3),
                  child: Center(child: CircularProgressIndicator()),
                );
              }
              final m = state.messages[i];
              final isUser = m.role == 'user';
              return Align(
                alignment:
                    isUser ? Alignment.centerRight : Alignment.centerLeft,
                child: Container(
                  margin: const EdgeInsets.only(
                      bottom: EklavyaSpacing.space2),
                  padding: const EdgeInsets.all(EklavyaSpacing.space3),
                  constraints: const BoxConstraints(maxWidth: 320),
                  decoration: BoxDecoration(
                    color: isUser
                        ? EklavyaColors.primary.withAlpha(0x33)
                        : EklavyaColors.glassSurfaceStrong,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: EklavyaColors.glassBorder),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (m.meta != null)
                        Text(
                          m.meta!,
                          style: EklavyaTypography.caption.copyWith(
                            color: EklavyaColors.primaryVariant,
                          ),
                        ),
                      LatexRenderer(
                        content: m.text,
                        style: EklavyaTypography.bodySmall
                            .copyWith(color: EklavyaColors.textPrimary),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        if (state.chatError != null)
          Padding(
            padding:
                const EdgeInsets.symmetric(horizontal: EklavyaSpacing.space4),
            child: Text(
              state.chatError!,
              style: EklavyaTypography.caption
                  .copyWith(color: EklavyaColors.error),
            ),
          ),
        Padding(
          padding: const EdgeInsets.all(EklavyaSpacing.space3),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: inputController,
                  decoration: const InputDecoration(
                    hintText: 'Ask a conceptual doubt…',
                    border: OutlineInputBorder(),
                  ),
                  onSubmitted: (_) => _send(),
                ),
              ),
              const SizedBox(width: EklavyaSpacing.space2),
              GlassButton(
                text: 'Ask',
                variant: GlassButtonVariant.primary,
                icon: Icons.send_rounded,
                isLoading: state.chatLoading,
                onPressed: state.chatLoading ? null : _send,
              ),
            ],
          ),
        ),
      ],
    );
  }

  void _send() {
    final text = inputController.text;
    inputController.clear();
    controller.sendMessage(text);
  }
}

// ─── Tab 2: SSE doubt solver ────────────────────────────────────────────────

class _DoubtSolverTab extends ConsumerWidget {
  const _DoubtSolverTab({
    required this.state,
    required this.controller,
    required this.inputController,
  });

  final MentorState state;
  final MentorController controller;
  final TextEditingController inputController;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reachedIdx =
        kSseStages.indexWhere((s) => s == state.sseStageReached);
    return ListView(
      padding: const EdgeInsets.all(EklavyaSpacing.space4),
      children: [
        TextField(
          controller: inputController,
          maxLines: 3,
          decoration: const InputDecoration(
            hintText:
                'Paste a complex JEE / NEET problem for staged SSE streaming…',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: EklavyaSpacing.space3),
        GlassButton(
          text: state.sseStreaming ? 'Stop Stream' : 'Stream Solution',
          variant: GlassButtonVariant.primary,
          icon: Icons.stream_rounded,
          onPressed: state.sseStreaming
              ? controller.stopDoubtSolver
              : () {
                  controller.onSsePromptChanged(inputController.text);
                  controller.runDoubtSolver();
                },
        ),
        const SizedBox(height: EklavyaSpacing.space4),
        Row(
          children: [
            for (var i = 0; i < kSseStages.length; i++) ...[
              Expanded(
                child: GlassCard(
                  padding: const EdgeInsets.all(EklavyaSpacing.space2),
                  borderColor: reachedIdx >= i
                      ? EklavyaColors.success
                      : EklavyaColors.glassBorder,
                  child: Column(
                    children: [
                      Icon(
                        reachedIdx > i
                            ? Icons.check_circle_rounded
                            : reachedIdx == i
                                ? (state.sseStreaming
                                    ? Icons.sync_rounded
                                    : Icons.check_circle_rounded)
                                : Icons.circle_outlined,
                        color: reachedIdx >= i
                            ? EklavyaColors.success
                            : EklavyaColors.textSecondary,
                        size: 18,
                      ),
                      Text(
                        kSseStages[i],
                        style: EklavyaTypography.caption.copyWith(
                          color: reachedIdx >= i
                              ? EklavyaColors.success
                              : EklavyaColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (i < kSseStages.length - 1)
                const SizedBox(width: EklavyaSpacing.space2),
            ],
          ],
        ),
        if (state.sseError != null) ...[
          const SizedBox(height: EklavyaSpacing.space3),
          ErrorState(title: 'Stream failed', message: state.sseError!),
        ],
        if (state.sseBuffer.isNotEmpty) ...[
          const SizedBox(height: EklavyaSpacing.space4),
          GlassCard(
            child: LatexRenderer(
              content: state.sseBuffer,
              style: EklavyaTypography.body
                  .copyWith(color: EklavyaColors.textPrimary),
            ),
          ),
          if (!state.sseStreaming)
            Padding(
              padding: const EdgeInsets.only(top: EklavyaSpacing.space2),
              child: Text(
                'Stream complete — [DONE]',
                style: EklavyaTypography.caption
                    .copyWith(color: EklavyaColors.success),
              ),
            ),
        ],
      ],
    );
  }
}

// ─── Tab 3: Mastery quiz ────────────────────────────────────────────────────

class _QuizTab extends ConsumerWidget {
  const _QuizTab({required this.state, required this.controller});

  final MentorState state;
  final MentorController controller;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final topic = state.selectedTopic;
    final result = state.quizResult; // legacy DTO retained for API stability
    return ListView(
      padding: const EdgeInsets.all(EklavyaSpacing.space4),
      children: [
        Text(
          'Mastery Gate Quiz',
          style: EklavyaTypography.h2.copyWith(
            color: EklavyaColors.textPrimary,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: EklavyaSpacing.space2),
        Text(
          'Answer 5 real questions on "${topic?.name ?? 'the selected topic'}". The server grades your answers and derives the score — passing twice (≥70%) transitions the node to MASTERED; three failures lock a Concept Wall.',
          style: EklavyaTypography.bodySmall
              .copyWith(color: EklavyaColors.textSecondary),
        ),
        const SizedBox(height: EklavyaSpacing.space4),
        // GAP-016: server-graded quiz — questions come from the backend and
        // the score is derived server-side (no self-reported slider).
        if (state.quizPhase == MasteryQuizPhase.running) ...[
          for (final q in state.quizQuestions) ...[
            GlassCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    q.type,
                    style: EklavyaTypography.caption
                        .copyWith(color: EklavyaColors.primaryVariant),
                  ),
                  const SizedBox(height: EklavyaSpacing.space1),
                  Text(
                    q.statementHtml.replaceAll(RegExp(r'<[^>]*>'), ''),
                    style: EklavyaTypography.body,
                  ),
                  const SizedBox(height: EklavyaSpacing.space2),
                  for (final opt in q.options) ...[
                    RadioGroup<String>(
                      groupValue: state.quizAnswers[q.questionId],
                      onChanged: (v) =>
                          controller.selectQuizAnswer(q.questionId, v),
                      child: RadioListTile<String>(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        value: opt['key']?.toString() ?? '',
                        title: Text(
                          '${opt['key']}. ${(opt['html'] ?? '').toString().replaceAll(RegExp(r'<[^>]*>'), '')}',
                          style: EklavyaTypography.bodySmall,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: EklavyaSpacing.space2),
          ],
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed:
                  state.quizSubmitting ? null : controller.submitQuizAnswers,
              icon: const Icon(Icons.fact_check_outlined),
              label: Text(state.quizSubmitting
                  ? 'Grading on the server…'
                  : 'Submit answers for grading'),
            ),
          ),
          const SizedBox(height: EklavyaSpacing.space3),
        ] else if (state.quizPhase == MasteryQuizPhase.graded &&
            state.quizGraded != null) ...[
          GlassCard(
            child: Column(
              children: [
                Text(
                  'Server-graded score: ${state.quizGraded!.scorePct}%',
                  style: EklavyaTypography.h2.copyWith(
                    color: state.quizGraded!.passed
                        ? EklavyaColors.success
                        : EklavyaColors.warning,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  '${state.quizGraded!.correct}/${state.quizGraded!.totalQuestions} correct — state: ${state.quizGraded!.state}',
                  style: EklavyaTypography.bodySmall
                      .copyWith(color: EklavyaColors.textSecondary),
                ),
              ],
            ),
          ),
          const SizedBox(height: EklavyaSpacing.space3),
        ] else ...[
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed:
                  (topic == null || state.quizSubmitting) ? null : controller.startQuiz,
              icon: const Icon(Icons.quiz_outlined),
              label: const Text('Start 5-question mastery quiz'),
            ),
          ),
          const SizedBox(height: EklavyaSpacing.space3),
        ],
        if (state.quizError != null)
          Padding(
            padding: const EdgeInsets.only(bottom: EklavyaSpacing.space2),
            child: ErrorState(
              title: 'Quiz attempt failed',
              message: state.quizError!,
              onRetry: state.quizPhase == MasteryQuizPhase.running
                  ? controller.submitQuizAnswers
                  : controller.startQuiz,
            ),
          ),
        // GAP-016: the old client-score submission button is gone — grading
        // flows through startQuiz → submitQuizAnswers above.
        if (result != null) ...[
          const SizedBox(height: EklavyaSpacing.space4),
          GlassCard(
            borderColor: result.conceptWallLocked
                ? EklavyaColors.warning
                : result.passed
                    ? EklavyaColors.success
                    : EklavyaColors.glassBorder,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      result.conceptWallLocked
                          ? Icons.lock_rounded
                          : result.passed
                              ? Icons.emoji_events_rounded
                              : Icons.refresh_rounded,
                      color: result.conceptWallLocked
                          ? EklavyaColors.warning
                          : result.passed
                              ? EklavyaColors.success
                              : EklavyaColors.textSecondary,
                    ),
                    const SizedBox(width: EklavyaSpacing.space2),
                    Expanded(
                      child: Text(
                        'State: ${result.state} — ${result.passed ? 'quiz passed' : 'quiz failed'}',
                        style: EklavyaTypography.h2.copyWith(
                          color: EklavyaColors.textPrimary,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: EklavyaSpacing.space2),
                Text(
                  'Consecutive passes: ${result.consecutivePasses} • failures: ${result.consecutiveFailures}'
                  '${result.conceptWallLocked ? ' • Concept Wall LOCKED' : ''}'
                  '${result.events.isNotEmpty ? ' • Events: ${result.events.join(', ')}' : ''}',
                  style: EklavyaTypography.bodySmall
                      .copyWith(color: EklavyaColors.textSecondary),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
