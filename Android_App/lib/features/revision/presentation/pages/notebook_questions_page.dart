import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/design_system/components/empty_state.dart';
import '../../../../core/design_system/components/error_state.dart';
import '../../../../core/design_system/components/glass_button.dart';
import '../../../../core/design_system/components/glass_card.dart';
import '../../../../core/design_system/components/latex_renderer.dart';
import '../../../../core/design_system/components/skeleton_loader.dart';
import '../../../../core/design_system/glass_background.dart';
import '../../../../core/design_system/tokens/colors.dart';
import '../../../../core/design_system/tokens/spacing.dart';
import '../../../../core/design_system/tokens/typography.dart';
import '../../../../router/routes.dart';
import '../providers/revision_providers.dart';

/// Bookmarked questions inside one smart notebook (`Task 12.3`).
class NotebookQuestionsPage extends ConsumerStatefulWidget {
  const NotebookQuestionsPage({
    super.key,
    required this.notebookId,
    required this.title,
  });

  final String notebookId;
  final String title;

  @override
  ConsumerState<NotebookQuestionsPage> createState() =>
      _NotebookQuestionsPageState();
}

class _NotebookQuestionsPageState
    extends ConsumerState<NotebookQuestionsPage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref
          .read(revisionControllerProvider.notifier)
          .openNotebook(widget.notebookId);
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(revisionControllerProvider);
    final controller = ref.read(revisionControllerProvider.notifier);

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title.isEmpty ? 'Notebook' : widget.title),
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      body: GlassBackground(
        child: SafeArea(
          child: state.isLoadingNotebookQuestions
              ? const Padding(
                  padding: EdgeInsets.all(EklavyaSpacing.space4),
                  child: SkeletonLoader(height: 96, width: double.infinity),
                )
              : state.notebookQuestionsError != null
                  ? ErrorState(
                      title: 'Could not load questions',
                      message: state.notebookQuestionsError!,
                      onRetry: () => controller.openNotebook(widget.notebookId),
                    )
                  : state.notebookQuestions.isEmpty
                      ? const EmptyState(
                          title: 'No saved questions',
                          message:
                              'Bookmark PYQs from the question bank into this notebook.',
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.all(EklavyaSpacing.space4),
                          itemCount: state.notebookQuestions.length,
                          itemBuilder: (context, i) {
                            final q = state.notebookQuestions[i];
                            return Padding(
                              padding: const EdgeInsets.only(
                                  bottom: EklavyaSpacing.space2),
                              child: GlassCard(
                                padding:
                                    const EdgeInsets.all(EklavyaSpacing.space3),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${q.exam} ${q.year} • ${q.subject} • ${q.chapter}',
                                      style: EklavyaTypography.caption.copyWith(
                                        color: EklavyaColors.primaryVariant,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    const SizedBox(height: EklavyaSpacing.space1),
                                    LatexRenderer(
                                      content: q.statementHtml,
                                      style: EklavyaTypography.bodySmall
                                          .copyWith(
                                              color:
                                                  EklavyaColors.textPrimary),
                                    ),
                                    if (q.studentNote != null &&
                                        q.studentNote!.isNotEmpty) ...[
                                      const SizedBox(height: EklavyaSpacing.space1),
                                      Text(
                                        'Note: ${q.studentNote}',
                                        style: EklavyaTypography.caption
                                            .copyWith(
                                                color: EklavyaColors.warning),
                                      ),
                                    ],
                                    const SizedBox(height: EklavyaSpacing.space2),
                                    Row(
                                      children: [
                                        Expanded(
                                          child: GlassButton(
                                            key: Key(
                                                'nb_practice_${q.questionId}'),
                                            text: 'Practice this',
                                            variant:
                                                GlassButtonVariant.secondary,
                                            onPressed: () => context
                                                .push(AppRoutes.childPyq),
                                          ),
                                        ),
                                        const SizedBox(
                                            width: EklavyaSpacing.space2),
                                        GlassButton(
                                          key: Key('nb_remove_${q.questionId}'),
                                          text: 'Remove',
                                          variant: GlassButtonVariant.ghost,
                                          onPressed: () => controller
                                              .removeQuestionFromNotebook(
                                            notebookId: widget.notebookId,
                                            questionId: q.questionId,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
        ),
      ),
    );
  }
}
