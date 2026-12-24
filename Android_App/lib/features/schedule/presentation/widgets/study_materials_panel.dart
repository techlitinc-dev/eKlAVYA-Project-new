import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/design_system/components/empty_state.dart';
import '../../../../core/design_system/components/error_state.dart';
import '../../../../core/design_system/components/glass_button.dart';
import '../../../../core/design_system/components/glass_card.dart';
import '../../../../core/design_system/components/latex_renderer.dart';
import '../../../../core/design_system/components/skeleton_loader.dart';
import '../../../../core/design_system/components/status_pill.dart';
import '../../../../core/design_system/tokens/colors.dart';
import '../../../../core/design_system/tokens/shapes.dart';
import '../../../../core/design_system/tokens/spacing.dart';
import '../../../../core/design_system/tokens/typography.dart';
import '../../../../core/network/api_error.dart';
import '../../../../core/network/api_result.dart';
import '../../../../router/routes.dart';
import '../../domain/models/schedule_models.dart';
import '../providers/schedule_providers.dart';

/// Displays resolved study materials (`pdf`, `video`, `notes`, `practice`) for a
/// scheduled topic, honors `resume_material_id`, tracks view/completion progress,
/// and supports inline/deep-link practice (Task 8.3).
class StudyMaterialsPanel extends ConsumerStatefulWidget {
  const StudyMaterialsPanel({
    super.key,
    required this.examType,
    required this.subject,
    required this.topic,
    required this.studentId,
    this.isParent = false,
    this.onLaunchUrl,
  });

  final String examType;
  final String subject;
  final String topic;
  final String studentId;
  final bool isParent;
  final Future<void> Function(String url)? onLaunchUrl;

  @override
  ConsumerState<StudyMaterialsPanel> createState() =>
      _StudyMaterialsPanelState();
}

class _StudyMaterialsPanelState extends ConsumerState<StudyMaterialsPanel> {
  final Set<String> _optimisticCompleted = <String>{};

  StudyMaterialQuery get _query => (
        examType: widget.examType,
        subject: widget.subject,
        topic: widget.topic,
        studentId: widget.studentId,
      );

  Future<void> _trackMaterial(StudyMaterial material, String action) async {
    if (widget.isParent || widget.studentId.isEmpty) return;
    if (action == 'complete') {
      setState(() => _optimisticCompleted.add(material.materialId));
    }
    final res = await ref.read(childScheduleRepositoryProvider).trackStudyMaterialProgress(
          studentId: widget.studentId,
          materialId: material.materialId,
          action: action,
        );
    if (!mounted) return;
    if (res is ApiFailure<void> && action == 'complete') {
      setState(() => _optimisticCompleted.remove(material.materialId));
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(res.error.message)),
      );
    }
  }

  void _openMaterialViewer(StudyMaterial material, TopicMaterialBundle bundle) {
    unawaited(_trackMaterial(material, 'view'));

    switch (material.kind) {
      case StudyMaterialKind.pdf:
        _showPdfSheet(material);
      case StudyMaterialKind.video:
        _showVideoSheet(material);
      case StudyMaterialKind.notes:
        _showNotesSheet(material);
      case StudyMaterialKind.practice:
        _showPracticeSheet(material, bundle);
    }
  }

  Future<void> _launchMaterialUrl(BuildContext ctx, String url) async {
    if (widget.onLaunchUrl != null) {
      await widget.onLaunchUrl!(url);
      return;
    }
    final uri = Uri.tryParse(url.trim());
    var launched = false;
    if (uri != null && uri.hasScheme) {
      try {
        launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
        if (!launched) {
          launched = await launchUrl(uri, mode: LaunchMode.platformDefault);
        }
      } catch (_) {
        launched = false;
      }
    }
    if (!launched) {
      await Clipboard.setData(ClipboardData(text: url));
      if (ctx.mounted) {
        ScaffoldMessenger.of(ctx).showSnackBar(
          const SnackBar(
            content: Text('Could not open externally — link copied to clipboard.'),
          ),
        );
      }
    }
  }

  void _showPdfSheet(StudyMaterial material) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        key: const Key('material_viewer_pdf'),
        padding: const EdgeInsets.all(EklavyaSpacing.space4),
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(material.title, style: EklavyaTypography.h2),
              const SizedBox(height: EklavyaSpacing.space2),
              Text(
                material.description.isNotEmpty
                    ? material.description
                    : 'NCERT / PDF resource for ${material.topic}.',
                style: EklavyaTypography.body.copyWith(
                  color: EklavyaColors.textSecondary,
                ),
              ),
              if (material.url != null && material.url!.isNotEmpty) ...[
                const SizedBox(height: EklavyaSpacing.space3),
                Container(
                  padding: const EdgeInsets.all(EklavyaSpacing.space3),
                  decoration: BoxDecoration(
                    color: EklavyaColors.glassSurfaceStrong,
                    borderRadius: BorderRadius.circular(EklavyaShapes.radiusS),
                    border: Border.all(color: EklavyaColors.glassBorder),
                  ),
                  child: Text(
                    material.url!,
                    style: EklavyaTypography.caption.copyWith(
                      color: EklavyaColors.primaryStrong,
                    ),
                  ),
                ),
                const SizedBox(height: EklavyaSpacing.space3),
                GlassButton(
                  label: 'Open PDF',
                  variant: GlassButtonVariant.secondary,
                  onPressed: () async {
                    await _launchMaterialUrl(ctx, material.url!);
                    if (ctx.mounted) Navigator.of(ctx).pop();
                  },
                ),
              ],
              if (!widget.isParent) ...[
                const SizedBox(height: EklavyaSpacing.space2),
                GlassButton(
                  label: 'Mark Complete',
                  onPressed: () {
                    Navigator.of(ctx).pop();
                    _trackMaterial(material, 'complete');
                  },
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  void _showVideoSheet(StudyMaterial material) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        key: const Key('material_viewer_video'),
        padding: const EdgeInsets.all(EklavyaSpacing.space4),
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(material.title, style: EklavyaTypography.h2),
              const SizedBox(height: EklavyaSpacing.space1),
              Text(
                material.durationMin != null
                    ? 'Video Lecture • ${material.durationMin} min'
                    : 'Video Lecture • ${material.sourceName}',
                style: EklavyaTypography.caption.copyWith(
                  color: EklavyaColors.textSecondary,
                ),
              ),
              const SizedBox(height: EklavyaSpacing.space3),
              Container(
                padding: const EdgeInsets.all(EklavyaSpacing.space4),
                decoration: BoxDecoration(
                  color: EklavyaColors.primary.withAlpha(0x18),
                  borderRadius: BorderRadius.circular(EklavyaShapes.radiusM),
                  border: Border.all(color: EklavyaColors.primary.withAlpha(0x40)),
                ),
                child: Column(
                  children: [
                    const Icon(
                      Icons.play_circle_fill_rounded,
                      size: 48,
                      color: EklavyaColors.primaryStrong,
                    ),
                    const SizedBox(height: EklavyaSpacing.space2),
                    Text(
                      material.url ?? 'Video stream ready',
                      textAlign: TextAlign.center,
                      style: EklavyaTypography.caption,
                    ),
                  ],
                ),
              ),
              if (material.url != null && material.url!.isNotEmpty) ...[
                const SizedBox(height: EklavyaSpacing.space3),
                GlassButton(
                  label: 'Watch Video',
                  variant: GlassButtonVariant.secondary,
                  onPressed: () async {
                    await _launchMaterialUrl(ctx, material.url!);
                  },
                ),
              ],
              if (!widget.isParent) ...[
                const SizedBox(height: EklavyaSpacing.space2),
                GlassButton(
                  label: 'Mark Complete',
                  onPressed: () {
                    Navigator.of(ctx).pop();
                    _trackMaterial(material, 'complete');
                  },
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  void _showNotesSheet(StudyMaterial material) {
    final content = material.resolvedContent?.trim().isNotEmpty == true
        ? material.resolvedContent!
        : material.description;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        key: const Key('material_viewer_notes'),
        padding: const EdgeInsets.all(EklavyaSpacing.space4),
        child: SafeArea(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(material.title, style: EklavyaTypography.h2),
                const SizedBox(height: EklavyaSpacing.space3),
                LatexRenderer(
                  content: content.isNotEmpty
                      ? content
                      : 'Revision notes for ${material.topic}.',
                  style: EklavyaTypography.body,
                ),
                if (!widget.isParent) ...[
                  const SizedBox(height: EklavyaSpacing.space4),
                  GlassButton(
                    label: 'Mark Complete',
                    onPressed: () {
                      Navigator.of(ctx).pop();
                      _trackMaterial(material, 'complete');
                    },
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showPracticeSheet(StudyMaterial material, TopicMaterialBundle bundle) {
    final matchingSet = bundle.practiceSets.isNotEmpty
        ? bundle.practiceSets.first
        : null;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        key: const Key('material_viewer_practice'),
        padding: const EdgeInsets.all(EklavyaSpacing.space4),
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(material.title, style: EklavyaTypography.h2),
              const SizedBox(height: EklavyaSpacing.space2),
              Text(
                matchingSet != null
                    ? '${matchingSet.title} (${matchingSet.questionCount} questions)'
                    : 'Topic practice sprint for ${widget.topic}',
                style: EklavyaTypography.body.copyWith(
                  color: EklavyaColors.textSecondary,
                ),
              ),
              const SizedBox(height: EklavyaSpacing.space3),
              if (!widget.isParent) ...[
                GlassButton(
                  label: 'Practice Topic in PYQ Bank',
                  onPressed: () {
                    Navigator.of(ctx).pop();
                    final pyqUri = Uri(
                      path: AppRoutes.childPyq,
                      queryParameters: <String, String>{'topic': widget.topic},
                    ).toString();
                    context.go(pyqUri);
                  },
                ),
                const SizedBox(height: EklavyaSpacing.space2),
                GlassButton(
                  label: 'Launch Custom Test Builder',
                  variant: GlassButtonVariant.secondary,
                  onPressed: () {
                    Navigator.of(ctx).pop();
                    context.go(AppRoutes.childCtgStep1);
                  },
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bundleAsync = ref.watch(topicMaterialBundleProvider(_query));

    return bundleAsync.when(
      loading: () => const Column(
        children: [
          SkeletonLoader(height: 64, borderRadius: 12),
          SizedBox(height: EklavyaSpacing.space2),
          SkeletonLoader(height: 64, borderRadius: 12),
        ],
      ),
      error: (err, _) {
        final message = err is ApiError
            ? err.message
            : err.toString().replaceFirst('Exception: ', '');
        return ErrorState(
          title: 'Study materials unavailable',
          message: message,
          onRetry: () => ref.invalidate(topicMaterialBundleProvider(_query)),
        );
      },
      data: (bundle) {
        if (bundle.materials.isEmpty) {
          return const EmptyState(
            title: 'No study materials linked',
            message: 'Resources will appear here as they are mapped to this topic.',
          );
        }

        final resumeId = bundle.resumeMaterialId;
        StudyMaterial? resumeMaterial;
        if (resumeId != null && resumeId.isNotEmpty) {
          for (final m in bundle.materials) {
            if (m.materialId == resumeId) {
              resumeMaterial = m;
              break;
            }
          }
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Study Materials',
                  style: EklavyaTypography.h2.copyWith(fontSize: 16),
                ),
                Text(
                  '${bundle.completedCount}/${bundle.totalCount} done',
                  style: EklavyaTypography.caption.copyWith(
                    color: EklavyaColors.primaryStrong,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: EklavyaSpacing.space2),
            if (resumeMaterial != null) ...[
              GlassCard(
                key: const Key('study_material_resume_card'),
                borderColor: EklavyaColors.primaryVariant,
                child: Row(
                  children: [
                    const Icon(
                      Icons.play_lesson_rounded,
                      color: EklavyaColors.primaryStrong,
                    ),
                    const SizedBox(width: EklavyaSpacing.space2),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Resume where you left off',
                            style: EklavyaTypography.caption.copyWith(
                              color: EklavyaColors.primaryStrong,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            resumeMaterial.title,
                            style: EklavyaTypography.body.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                    TextButton(
                      onPressed: () =>
                          _openMaterialViewer(resumeMaterial!, bundle),
                      child: const Text('Resume'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: EklavyaSpacing.space2),
            ],
            for (final material in bundle.materials) ...[
              _MaterialRowCard(
                material: material,
                isCompleted: material.completed ||
                    _optimisticCompleted.contains(material.materialId),
                isResumeTarget:
                    resumeId != null && resumeId == material.materialId,
                onTap: () => _openMaterialViewer(material, bundle),
              ),
              const SizedBox(height: EklavyaSpacing.space2),
            ],
          ],
        );
      },
    );
  }
}

class _MaterialRowCard extends StatelessWidget {
  const _MaterialRowCard({
    required this.material,
    required this.isCompleted,
    required this.isResumeTarget,
    required this.onTap,
  });

  final StudyMaterial material;
  final bool isCompleted;
  final bool isResumeTarget;
  final VoidCallback onTap;

  IconData _iconForKind(StudyMaterialKind kind) => switch (kind) {
        StudyMaterialKind.pdf => Icons.picture_as_pdf_rounded,
        StudyMaterialKind.video => Icons.play_circle_outline_rounded,
        StudyMaterialKind.notes => Icons.description_outlined,
        StudyMaterialKind.practice => Icons.quiz_outlined,
      };

  String _labelForKind(StudyMaterialKind kind) => switch (kind) {
        StudyMaterialKind.pdf => 'PDF',
        StudyMaterialKind.video => 'Video',
        StudyMaterialKind.notes => 'Notes',
        StudyMaterialKind.practice => 'Practice',
      };

  @override
  Widget build(BuildContext context) {
    return InkWell(
      key: Key('study_material_item_${material.materialId}'),
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: GlassCard(
        child: Row(
          children: [
            Icon(
              _iconForKind(material.kind),
              color: EklavyaColors.primaryStrong,
            ),
            const SizedBox(width: EklavyaSpacing.space3),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    material.title,
                    style: EklavyaTypography.body.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Wrap(
                    spacing: 6,
                    runSpacing: 2,
                    children: [
                      Text(
                        _labelForKind(material.kind),
                        style: EklavyaTypography.caption.copyWith(
                          color: EklavyaColors.textSecondary,
                        ),
                      ),
                      if (material.durationMin != null)
                        Text(
                          '• ${material.durationMin} min',
                          style: EklavyaTypography.caption.copyWith(
                            color: EklavyaColors.textSecondary,
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            if (isResumeTarget) ...[
              const StatusPill(
                status: EklavyaStatus.info,
                label: 'Resume',
              ),
              const SizedBox(width: 6),
            ],
            if (isCompleted)
              const Icon(
                Icons.check_circle_rounded,
                color: EklavyaColors.success,
                size: 20,
              )
            else
              const Icon(
                Icons.chevron_right_rounded,
                color: EklavyaColors.textSecondary,
              ),
          ],
        ),
      ),
    );
  }
}
