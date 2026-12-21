import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/design_system/components/ai_fallback_badge.dart';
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
import '../../../ai_hub/presentation/widgets/doubt_solver_sheet.dart';
import '../../../ai_hub/presentation/widgets/snap_and_solve_sheet.dart';
import '../../data/dtos/mentor_dtos.dart';
import '../controllers/mentor_controller.dart';
import '../providers/mentor_providers.dart';
import '../widgets/mastery_quiz_sheet.dart';
import '../widgets/mentor_chat_bubbles.dart';
import '../widgets/mentor_language_sheet.dart';
import '../widgets/micro_topic_panel.dart';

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
          // Turn-cap chip opening Free/Premium budget breakdown (Task 9.3)
          Padding(
            padding: const EdgeInsets.only(right: EklavyaSpacing.space2),
            child: InkWell(
              key: const Key('mentor_turn_cap_chip'),
              borderRadius: BorderRadius.circular(999),
              onTap: () => showMentorTurnCapSheet(
                context,
                turnsRemaining: state.turnsRemaining,
                dailyCap: state.dailyCap,
                plan: state.plan,
              ),
              child: StatusPill(
                label: state.turnsRemaining > 0
                    ? '${state.turnsRemaining} turns left'
                    : '0 left • Upgrade',
                type: state.turnsRemaining > 0
                    ? StatusPillType.success
                    : StatusPillType.error,
              ),
            ),
          ),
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
      drawer: _TopicDrawer(
        state: state,
        onSelect: (id) {
          controller.selectTopic(id);
          Navigator.of(context).pop();
        },
        onRetry: controller.loadTopics,
      ),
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
                      onSwitchTab: (tabIndex) =>
                          setState(() => _tab = tabIndex),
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
  const _TopicDrawer({
    required this.state,
    required this.onSelect,
    required this.onRetry,
  });

  final MentorState state;
  final ValueChanged<String> onSelect;
  final VoidCallback onRetry;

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
                            onRetry: onRetry,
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

class _ChatTab extends StatefulWidget {
  const _ChatTab({
    required this.state,
    required this.controller,
    required this.inputController,
    required this.onSwitchTab,
  });

  final MentorState state;
  final MentorController controller;
  final TextEditingController inputController;
  final ValueChanged<int> onSwitchTab;

  @override
  State<_ChatTab> createState() => _ChatTabState();
}

class _ChatTabState extends State<_ChatTab> {
  final ScrollController _scrollController = ScrollController();
  bool _summaryDismissed = false;

  @override
  void didUpdateWidget(covariant _ChatTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.state.messages.length != oldWidget.state.messages.length ||
        widget.state.chatLoading != oldWidget.state.chatLoading ||
        widget.state.chatError != oldWidget.state.chatError) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!_scrollController.hasClients) return;
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      });
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  bool _isSameDay(DateTime? a, DateTime? b) {
    if (a == null || b == null) return true;
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final controller = widget.controller;
    final topic = state.selectedTopic;
    final summary = state.dailySummary;
    final hasErrorBubble = state.chatError != null;
    final totalListItems = state.messages.length +
        (state.chatLoading ? 1 : 0) +
        (hasErrorBubble ? 1 : 0);

    return Column(
      children: [
        if (!_summaryDismissed && summary != null)
          DailySummaryCard(
            summary: summary,
            onDismiss: () => setState(() => _summaryDismissed = true),
          ),
        // Collapsible micro-topic strip (Task 9.3)
        MicroTopicPanel(
          topics: state.topics,
          selectedTopicId: state.selectedTopicId,
          onSelectTopic: controller.selectTopic,
          onLockedTopicTap: (lockedTopic) => showConceptWallSheet(
            context,
            topic: lockedTopic,
            onPracticeWithHermes: () =>
                controller.selectTopic(lockedTopic.microTopicId),
            onTakeMasteryQuiz: () {
              controller.selectTopic(lockedTopic.microTopicId);
              showMasteryQuizSheet(context);
            },
          ),
        ),
        // Concept Wall banner (FR-J3-4, persistent while active)
        if (state.conceptWallActive)
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: EklavyaSpacing.space4,
              vertical: EklavyaSpacing.space1,
            ),
            child: GlassCard(
              borderColor: EklavyaColors.warning,
              child: Row(
                children: [
                  const Icon(
                    Icons.warning_amber_rounded,
                    color: EklavyaColors.warning,
                  ),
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
          padding:
              const EdgeInsets.symmetric(horizontal: EklavyaSpacing.space4),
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
              TextButton.icon(
                key: const Key('mentor_open_quiz_sheet_btn'),
                onPressed: topic == null
                    ? null
                    : () => showMasteryQuizSheet(context),
                icon: const Icon(Icons.quiz_outlined, size: 16),
                label: const Text('Quiz'),
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: EklavyaSpacing.space1),
        Expanded(
          child: ListView.builder(
            controller: _scrollController,
            padding: const EdgeInsets.symmetric(
              horizontal: EklavyaSpacing.space4,
            ),
            itemCount: totalListItems,
            itemBuilder: (context, i) {
              if (i < state.messages.length) {
                final m = state.messages[i];
                final prevDate = i > 0 ? state.messages[i - 1].createdAt : null;
                final showDivider = m.createdAt != null &&
                    (i == 0 || !_isSameDay(prevDate, m.createdAt));

                final bubble = MentorChatBubble(
                  isUser: m.role == 'user',
                  text: m.text,
                  meta: m.meta,
                  isMockFallback: m.isMockFallback,
                  isError: m.isError,
                );

                if (!showDivider) return bubble;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    MentorDateDivider(date: m.createdAt!),
                    bubble,
                  ],
                );
              }

              if (state.chatLoading && i == state.messages.length) {
                return const ThreeDotTypingIndicator();
              }

              return MentorChatBubble(
                key: const Key('mentor_error_bubble'),
                isUser: false,
                isError: true,
                text: 'Mentor unavailable — try again (${state.chatError})',
                onRetry: controller.retryLastMessage,
              );
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(EklavyaSpacing.space3),
          child: Row(
            children: [
              ActionChip(
                key: const Key('mentor_input_lang_chip'),
                avatar: const Icon(Icons.translate_rounded, size: 16),
                label: Text(state.language.toUpperCase()),
                onPressed: () async {
                  final picked = await showMentorLanguageSheet(
                    context,
                    selectedCode: state.language,
                  );
                  if (picked != null) {
                    controller.onLanguageChanged(picked);
                  }
                },
              ),
              const SizedBox(width: EklavyaSpacing.space1),
              IconButton(
                key: const Key('mentor_snap_solve_shortcut'),
                tooltip: 'Snap & Solve OCR',
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.photo_camera_outlined),
                onPressed: () => showSnapAndSolveSheet(
                  context,
                  onAskFollowUpInChat: (prompt) {
                    widget.inputController.text = prompt;
                  },
                  onSimilarQuestions: (_) => widget.onSwitchTab(1),
                ),
              ),
              IconButton(
                key: const Key('mentor_doubt_solver_shortcut'),
                tooltip: 'Open Doubt Solver',
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.psychology_alt_outlined),
                onPressed: () => showDoubtSolverSheet(
                  context,
                  initialQuery: widget.inputController.text,
                  subject: topic?.subject ?? 'Physics',
                  language: state.language,
                  onAskFollowUpInChat: (prompt) {
                    widget.inputController.text = prompt;
                  },
                  onSimilarQuestions: (_) => widget.onSwitchTab(1),
                ),
              ),
              Expanded(
                child: TextField(
                  controller: widget.inputController,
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
    final text = widget.inputController.text;
    widget.inputController.clear();
    widget.controller.sendMessage(text);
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
          ErrorState(
            title: 'Stream failed',
            message: state.sseError!,
            onRetry: controller.runDoubtSolver,
          ),
        ],
        if (state.sseBuffer.isNotEmpty) ...[
          const SizedBox(height: EklavyaSpacing.space4),
          GlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (state.sseIsMockFallback) ...[
                  const AiFallbackBadge(),
                  const SizedBox(height: EklavyaSpacing.space2),
                ],
                LatexRenderer(
                  content: state.sseBuffer,
                  style: EklavyaTypography.body
                      .copyWith(color: EklavyaColors.textPrimary),
                ),
              ],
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

class _QuizTab extends StatelessWidget {
  const _QuizTab({required this.state, required this.controller});

  final MentorState state;
  final MentorController controller;

  @override
  Widget build(BuildContext context) {
    return MasteryQuizPanel(
      state: state,
      controller: controller,
    );
  }
}
