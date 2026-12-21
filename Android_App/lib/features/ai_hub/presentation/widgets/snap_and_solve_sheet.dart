import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/design_system/components/ai_fallback_badge.dart';
import '../../../../core/design_system/components/error_state.dart';
import '../../../../core/design_system/components/glass_button.dart';
import '../../../../core/design_system/components/glass_card.dart';
import '../../../../core/design_system/components/skeleton_loader.dart';
import '../../../../core/design_system/components/status_pill.dart';
import '../../../../core/design_system/tokens/colors.dart';
import '../../../../core/design_system/tokens/spacing.dart';
import '../../../../core/design_system/tokens/typography.dart';
import '../providers/ai_hub_providers.dart';
import 'doubt_solver_sheet.dart';

/// Opens the Snap & Solve OCR modal bottom sheet (`Task 9.5`).
///
/// Handles camera/gallery picking, `<= 2 MB` JPEG validation, loading shimmer,
/// detected subject + editable OCR text (`GAP-037`), `"Solve"` handoff to
/// [showDoubtSolverSheet], `"Looks wrong? Retake"`, and camera permission denial.
Future<void> showSnapAndSolveSheet(
  BuildContext context, {
  ValueChanged<String>? onAskFollowUpInChat,
  ValueChanged<String>? onSimilarQuestions,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: EklavyaColors.glassFallbackSolid,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetContext) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.84,
      minChildSize: 0.55,
      maxChildSize: 0.95,
      builder: (_, scrollController) => SnapAndSolveSheet(
        scrollController: scrollController,
        onSolve: (query, subject) {
          Navigator.of(sheetContext).pop();
          showDoubtSolverSheet(
            context,
            initialQuery: query,
            subject: subject,
            autoStart: true,
            onAskFollowUpInChat: onAskFollowUpInChat,
            onSimilarQuestions: onSimilarQuestions,
          );
        },
      ),
    ),
  );
}

/// Snap & Solve OCR sheet content (`Task 9.5`).
class SnapAndSolveSheet extends ConsumerStatefulWidget {
  const SnapAndSolveSheet({
    super.key,
    this.scrollController,
    this.onSolve,
  });

  final ScrollController? scrollController;
  final void Function(String query, String subject)? onSolve;

  @override
  ConsumerState<SnapAndSolveSheet> createState() => _SnapAndSolveSheetState();
}

class _SnapAndSolveSheetState extends ConsumerState<SnapAndSolveSheet> {
  final TextEditingController _ocrTextController = TextEditingController();

  @override
  void dispose() {
    _ocrTextController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(aiHubControllerProvider);
    final controller = ref.read(aiHubControllerProvider.notifier);

    if (_ocrTextController.text != state.editableText &&
        state.ocrResult != null) {
      _ocrTextController.text = state.editableText;
    }

    final sizeKb = state.imageSizeBytes != null
        ? '${(state.imageSizeBytes! / 1024).toStringAsFixed(0)} KB'
        : 'Compressed JPEG ≤ 2 MB';

    return SafeArea(
      child: SingleChildScrollView(
        controller: widget.scrollController,
        padding: const EdgeInsets.fromLTRB(
          EklavyaSpacing.s5,
          EklavyaSpacing.s4,
          EklavyaSpacing.s5,
          EklavyaSpacing.s6,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
          Row(
            children: [
              const Icon(
                Icons.document_scanner_rounded,
                color: EklavyaColors.primaryStrong,
              ),
              const SizedBox(width: EklavyaSpacing.s2),
              Expanded(
                child: Text(
                  'Snap & Solve OCR',
                  style: EklavyaTypography.h2.copyWith(
                    color: EklavyaColors.textPrimary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: EklavyaSpacing.s1),
          Text(
            'Capture or upload a clear photo of your question (≤ 2 MB JPEG). Review or edit the extracted equation before solving.',
            style: EklavyaTypography.bodySmall.copyWith(
              color: EklavyaColors.textSecondary,
            ),
          ),
          const SizedBox(height: EklavyaSpacing.s4),
          Row(
            children: [
              Expanded(
                child: GlassButton(
                  key: const Key('snap_camera_btn'),
                  text: 'Camera',
                  variant: GlassButtonVariant.secondary,
                  icon: Icons.photo_camera_rounded,
                  onPressed: () => controller.pickImage(fromCamera: true),
                ),
              ),
              const SizedBox(width: EklavyaSpacing.s2),
              Expanded(
                child: GlassButton(
                  key: const Key('snap_gallery_btn'),
                  text: 'Gallery',
                  variant: GlassButtonVariant.secondary,
                  icon: Icons.photo_library_rounded,
                  onPressed: () => controller.pickImage(fromCamera: false),
                ),
              ),
            ],
          ),
          if (state.cameraPermissionDenied) ...[
            const SizedBox(height: EklavyaSpacing.s3),
            GlassCard(
              key: const Key('snap_permission_denied_card'),
              borderColor: EklavyaColors.warning,
              padding: const EdgeInsets.all(EklavyaSpacing.s3),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.no_photography_outlined,
                        color: EklavyaColors.warning,
                      ),
                      const SizedBox(width: EklavyaSpacing.s2),
                      Expanded(
                        child: Text(
                          'Camera Permission Denied',
                          style: EklavyaTypography.body.copyWith(
                            color: EklavyaColors.textPrimary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: EklavyaSpacing.s1),
                  Text(
                    state.ocrError ??
                        'Enable camera access in your device settings to capture questions directly.',
                    style: EklavyaTypography.bodySmall.copyWith(
                      color: EklavyaColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: EklavyaSpacing.s2),
                  GlassButton(
                    key: const Key('snap_open_settings_btn'),
                    text: 'Open Settings',
                    variant: GlassButtonVariant.primary,
                    icon: Icons.settings_outlined,
                    onPressed: controller.openAppSettings,
                  ),
                ],
              ),
            ),
          ],
          if (state.hasImage) ...[
            const SizedBox(height: EklavyaSpacing.s3),
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.file(
                File(state.selectedImagePath!),
                height: 160,
                width: double.infinity,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => Container(
                  height: 120,
                  color: EklavyaColors.glassSurface,
                  alignment: Alignment.center,
                  child: Text(
                    'Selected image ready ($sizeKb)',
                    style: EklavyaTypography.bodySmall.copyWith(
                      color: EklavyaColors.textSecondary,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: EklavyaSpacing.s2),
            if (state.ocrResult == null && !state.isExtractingOcr)
              GlassButton(
                key: const Key('snap_extract_ocr_btn'),
                text: 'Extract Text (Vision OCR)',
                variant: GlassButtonVariant.primary,
                fullWidth: true,
                icon: Icons.document_scanner_rounded,
                onPressed: controller.extractText,
              ),
          ],
          if (state.isExtractingOcr) ...[
            const SizedBox(height: EklavyaSpacing.s3),
            const Column(
              key: Key('snap_ocr_shimmer'),
              children: [
                SkeletonLoader(height: 24, width: double.infinity),
                SizedBox(height: EklavyaSpacing.s2),
                SkeletonLoader(height: 96, width: double.infinity),
              ],
            ),
          ],
          if (state.ocrError != null && !state.cameraPermissionDenied) ...[
            const SizedBox(height: EklavyaSpacing.s3),
            ErrorState(
              title: 'OCR extraction failed',
              message: state.ocrError!,
              onRetry: state.hasImage ? controller.extractText : null,
            ),
          ],
          if (state.ocrResult != null && !state.isExtractingOcr) ...[
            const SizedBox(height: EklavyaSpacing.s4),
            Row(
              children: [
                StatusPill(
                  key: const Key('snap_subject_pill'),
                  label: state.subject,
                  type: StatusPillType.info,
                ),
                const SizedBox(width: EklavyaSpacing.s2),
                Text(
                  'Confidence ${(state.ocrResult!.confidence * 100).toStringAsFixed(0)}%',
                  style: EklavyaTypography.caption.copyWith(
                    color: EklavyaColors.textSecondary,
                  ),
                ),
                if (state.ocrResult!.isMockFallback) ...[
                  const SizedBox(width: EklavyaSpacing.s2),
                  const AiFallbackBadge(),
                ],
              ],
            ),
            const SizedBox(height: EklavyaSpacing.s2),
            Text(
              'Extracted question (editable — fix any symbol before solving):',
              style: EklavyaTypography.caption.copyWith(
                color: EklavyaColors.textSecondary,
              ),
            ),
            const SizedBox(height: EklavyaSpacing.s1),
            TextField(
              key: const Key('snap_ocr_editable_field'),
              controller: _ocrTextController,
              maxLines: 4,
              onChanged: controller.onEditableTextChanged,
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: EklavyaSpacing.s3),
            Row(
              children: [
                Expanded(
                  child: GlassButton(
                    key: const Key('snap_retake_btn'),
                    text: 'Looks wrong? Retake',
                    variant: GlassButtonVariant.secondary,
                    onPressed: () {
                      _ocrTextController.clear();
                      controller.clearSnapSelection();
                    },
                  ),
                ),
                const SizedBox(width: EklavyaSpacing.s2),
                Expanded(
                  child: GlassButton(
                    key: const Key('snap_solve_btn'),
                    text: 'Solve',
                    variant: GlassButtonVariant.primary,
                    icon: Icons.auto_fix_high_rounded,
                    onPressed: state.editableText.trim().isEmpty
                        ? null
                        : () {
                            final text = state.editableText.trim();
                            final subject = state.subject;
                            if (widget.onSolve != null) {
                              widget.onSolve!(text, subject);
                            } else {
                              Navigator.of(context).pop();
                              showDoubtSolverSheet(
                                context,
                                initialQuery: text,
                                subject: subject,
                                autoStart: true,
                              );
                            }
                          },
                  ),
                ),
              ],
            ),
          ],
          ],
        ),
      ),
    );
  }
}
