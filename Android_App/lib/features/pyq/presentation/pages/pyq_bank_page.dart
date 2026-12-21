import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/design_system/components/empty_state.dart';
import '../../../../core/design_system/components/error_state.dart';
import '../../../../core/design_system/components/glass_card.dart';
import '../../../../core/design_system/components/glass_chip.dart';
import '../../../../core/design_system/components/latex_renderer.dart';
import '../../../../core/design_system/components/skeleton_loader.dart';
import '../../../../core/design_system/components/status_pill.dart';
import '../../../../core/design_system/glass_background.dart';
import '../../../../core/design_system/tokens/colors.dart';
import '../../../../core/design_system/tokens/spacing.dart';
import '../../../../core/design_system/tokens/typography.dart';
import '../../data/dtos/pyq_dtos.dart';
import '../controllers/pyq_controller.dart';
import '../providers/pyq_providers.dart';
import '../widgets/ncert_modules_tab.dart';
import '../widgets/practice_workspace.dart';
import '../widgets/pyq_filter_sheet.dart';

/// Chapter-wise PYQ bank with an integrated practice workspace (Phase 12 / J4).
class PyqBankPage extends ConsumerWidget {
  const PyqBankPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(pyqControllerProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('PYQ Question Bank'),
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: state.showWorkspace
            ? IconButton(
                key: const Key('pyq_workspace_back_btn'),
                icon: const Icon(Icons.arrow_back_rounded),
                onPressed: () => confirmWorkspaceExit(
                  context,
                  onConfirmExit:
                      ref.read(pyqControllerProvider.notifier).closeWorkspace,
                ),
              )
            : null,
      ),
      body: GlassBackground(
        child: SafeArea(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            child: state.showWorkspace
                ? const PracticeWorkspace()
                : Column(
                    children: [
                      if (state.showNcertTab)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(
                            EklavyaSpacing.space4,
                            EklavyaSpacing.space2,
                            EklavyaSpacing.space4,
                            0,
                          ),
                          child: SegmentedButton<int>(
                            segments: const [
                              ButtonSegment(
                                value: 0,
                                label: Text('PYQ Bank'),
                                icon: Icon(Icons.menu_book_rounded),
                              ),
                              ButtonSegment(
                                value: 1,
                                label: Text('NCERT Modules'),
                                icon: Icon(Icons.biotech_outlined),
                              ),
                            ],
                            selected: {state.activeBankTab},
                            onSelectionChanged: (sel) => ref
                                .read(pyqControllerProvider.notifier)
                                .setActiveBankTab(sel.first),
                          ),
                        ),
                      Expanded(
                        child: state.showNcertTab && state.activeBankTab == 1
                            ? const NcertModulesTab()
                            : const _QuestionList(),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

// ─── Filter bar + question list ─────────────────────────────────────────────

class _QuestionList extends ConsumerStatefulWidget {
  const _QuestionList();

  @override
  ConsumerState<_QuestionList> createState() => _QuestionListState();
}

class _QuestionListState extends ConsumerState<_QuestionList> {
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final pos = _scrollController.position;
    if (pos.pixels >= pos.maxScrollExtent - 160) {
      final state = ref.read(pyqControllerProvider);
      if (state.hasMore && !state.isLoadingMore && !state.isLoadingList) {
        ref.read(pyqControllerProvider.notifier).loadQuestions(append: true);
      }
    }
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(pyqControllerProvider);
    final controller = ref.read(pyqControllerProvider.notifier);

    final activeSheetFiltersCount = state.selectedYears.length +
        (state.typeFilter.isNotEmpty ? 1 : 0) +
        (state.attemptStateFilter != 'all' ? 1 : 0) +
        (state.zoneFilter.isNotEmpty ? 1 : 0);

    return ListView(
      controller: _scrollController,
      padding: const EdgeInsets.all(EklavyaSpacing.space4),
      children: [
        // Exam selector row (all 4 exams incl. MHT-CET)
        _FilterRow(
          label: 'Exam',
          options: [
            for (final f in kExamFilters)
              GlassChip(
                key: Key('pyq_exam_${f.value}'),
                label: f.label,
                isSelected: state.examFilter == f.value,
                onSelected: (_) async {
                  controller.setExamFilter(f.value);
                  await Future.wait([
                    controller.loadQuestions(),
                    controller.loadFilterMetadata(),
                  ]);
                },
              ),
          ],
        ),
        // Subject tabs
        _FilterRow(
          label: 'Subject',
          options: [
            for (final f in kSubjectFilters)
              GlassChip(
                key: Key('pyq_subject_${f.value}'),
                label: f.label,
                isSelected: state.subjectFilter == f.value,
                onSelected: (_) async {
                  controller.setSubjectFilter(f.value);
                  await Future.wait([
                    controller.loadQuestions(),
                    controller.loadFilterMetadata(),
                  ]);
                },
              ),
          ],
        ),
        // Quick type + Filter bottom sheet trigger
        _FilterRow(
          label: 'Filters',
          options: [
            ActionChip(
              key: const Key('pyq_open_filter_sheet_btn'),
              avatar: const Icon(Icons.tune_rounded, size: 16),
              label: Text(
                activeSheetFiltersCount > 0
                    ? 'Filters ($activeSheetFiltersCount)'
                    : 'All Filters',
              ),
              onPressed: () => showPyqFilterSheet(
                context,
                availableYears: state.yearOptions,
                initialYears: state.selectedYears,
                initialType: state.typeFilter,
                initialAttemptState: state.attemptStateFilter,
                initialZone: state.zoneFilter,
                onApply: ({
                  required years,
                  required qType,
                  required attemptState,
                  required zone,
                }) async {
                  controller.applySheetFilters(
                    years: years,
                    qType: qType,
                    attemptState: attemptState,
                    zone: zone,
                  );
                  await controller.loadQuestions();
                },
                onReset: () async {
                  controller.resetAllFilters();
                  await controller.loadQuestions();
                },
              ),
            ),
            for (final f in kTypeFilters)
              GlassChip(
                label: f.label,
                isSelected: state.typeFilter == f.value,
                onSelected: (_) async {
                  controller.setTypeFilter(f.value);
                  await controller.loadQuestions();
                },
              ),
          ],
        ),
        // Chapter list with question counts
        if (state.chapterOptions.isNotEmpty)
          _FilterRow(
            label: 'Chapter',
            options: [
              for (final c in state.chapterOptions.take(12))
                ChoiceChip(
                  key: Key('pyq_chapter_${c.id}'),
                  selected: state.chapterFilter == c.id,
                  label: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(c.label),
                      if (c.count > 0) ...[
                        const SizedBox(width: 4),
                        Text(
                          '(${c.count})',
                          style: EklavyaTypography.caption.copyWith(
                            color: EklavyaColors.textSecondary,
                          ),
                        ),
                      ],
                    ],
                  ),
                  onSelected: (_) async {
                    controller.setChapterFilter(c.id);
                    await controller.loadQuestions();
                  },
                ),
            ],
          ),
        // Topic filter chips
        if (state.topicOptions.isNotEmpty)
          _FilterRow(
            label: 'Topic',
            options: [
              for (final t in state.topicOptions.take(10))
                GlassChip(
                  key: Key('pyq_topic_$t'),
                  label: t,
                  isSelected: state.topicFilter == t,
                  onSelected: (_) async {
                    controller.setTopicFilter(t);
                    await controller.loadQuestions();
                  },
                ),
            ],
          ),
        const SizedBox(height: EklavyaSpacing.space3),

        if (state.isLoadingList)
          const Padding(
            key: Key('pyq_loading_skeletons'),
            padding: EdgeInsets.all(EklavyaSpacing.space4),
            child: Column(
              children: [
                SkeletonLoader(height: 84, width: double.infinity),
                SizedBox(height: EklavyaSpacing.space2),
                SkeletonLoader(height: 84, width: double.infinity),
              ],
            ),
          )
        else if (state.listError != null)
          ErrorState(
            title: 'Unable to Load Questions',
            message: state.listError!,
            onRetry: controller.loadQuestions,
          )
        else if (state.questions.isEmpty)
          const EmptyState(
            title: 'No Questions Match',
            message: 'Try widening the filters — exam, subject, or year.',
          )
        else ...[
          Text(
            '${state.totalCount} questions',
            style: EklavyaTypography.caption
                .copyWith(color: EklavyaColors.textSecondary),
          ),
          const SizedBox(height: EklavyaSpacing.space2),
          for (final q in state.questions) _QuestionTile(question: q),
          if (state.isLoadingMore)
            const Padding(
              key: Key('pyq_pagination_skeleton'),
              padding: EdgeInsets.symmetric(vertical: EklavyaSpacing.space2),
              child: SkeletonLoader(height: 72, width: double.infinity),
            ),
        ],
      ],
    );
  }
}

class _FilterRow extends StatelessWidget {
  const _FilterRow({required this.label, required this.options});

  final String label;
  final List<Widget> options;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: EklavyaSpacing.space2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 64,
            child: Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                label,
                style: EklavyaTypography.caption
                    .copyWith(color: EklavyaColors.textSecondary),
              ),
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: [
                for (final o in options) ...[
                  o,
                  const SizedBox(width: EklavyaSpacing.space1),
                ],
              ]),
            ),
          ),
        ],
      ),
    );
  }
}

class _QuestionTile extends ConsumerWidget {
  const _QuestionTile({required this.question});

  final PyqQuestionDto question;

  Icon _attemptIcon(String status) => switch (status.toLowerCase()) {
        'correct' => Icon(
            Icons.check_circle_rounded,
            key: Key('pyq_attempt_icon_${question.id}_correct'),
            size: 18,
            color: EklavyaColors.success,
          ),
        'incorrect' => Icon(
            Icons.cancel_rounded,
            key: Key('pyq_attempt_icon_${question.id}_incorrect'),
            size: 18,
            color: EklavyaColors.error,
          ),
        _ => Icon(
            Icons.radio_button_unchecked_rounded,
            key: Key('pyq_attempt_icon_${question.id}_unattempted'),
            size: 18,
            color: EklavyaColors.textMuted,
          ),
      };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.read(pyqControllerProvider.notifier);

    return Padding(
      padding: const EdgeInsets.only(bottom: EklavyaSpacing.space2),
      child: GestureDetector(
        key: Key('pyq_question_card_${question.id}'),
        onTap: () => controller.openQuestion(question.id),
        child: GlassCard(
          padding: const EdgeInsets.all(EklavyaSpacing.space3),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  _attemptIcon(question.userAttempt.status),
                  const SizedBox(width: EklavyaSpacing.space2),
                  Expanded(
                    child: Text(
                      '${question.exam} ${question.year} • ${question.subject}',
                      style: EklavyaTypography.caption.copyWith(
                        color: EklavyaColors.primaryVariant,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: EklavyaSpacing.space1),
              Wrap(
                spacing: EklavyaSpacing.space1,
                runSpacing: EklavyaSpacing.space1,
                children: [
                  StatusPill(
                    label: '${question.year}',
                    type: StatusPillType.info,
                  ),
                  if (question.shift.isNotEmpty)
                    StatusPill(
                      label: question.shift,
                      type: StatusPillType.neutral,
                    ),
                  StatusPill(
                    label: question.type,
                    type: StatusPillType.neutral,
                  ),
                ],
              ),
              const SizedBox(height: EklavyaSpacing.space1),
              Text(
                question.chapter,
                style: EklavyaTypography.bodySmall.copyWith(
                  color: EklavyaColors.textPrimary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: EklavyaSpacing.space1),
              LatexRenderer(
                content: question.statementHtml,
                style: EklavyaTypography.bodySmall
                    .copyWith(color: EklavyaColors.textSecondary),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
