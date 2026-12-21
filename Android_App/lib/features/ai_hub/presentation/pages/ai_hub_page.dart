import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/design_system/components/ai_fallback_badge.dart';
import '../../../../core/design_system/components/error_state.dart';
import '../../../../core/design_system/components/glass_button.dart';
import '../../../../core/design_system/components/glass_card.dart';
import '../../../../core/design_system/components/glass_chip.dart';
import '../../../../core/design_system/components/latex_renderer.dart';
import '../../../../core/design_system/components/status_pill.dart';
import '../../../../core/design_system/glass_background.dart';
import '../../../../core/design_system/tokens/colors.dart';
import '../../../../core/design_system/tokens/spacing.dart';
import '../../../../core/design_system/tokens/typography.dart';
import '../controllers/ai_hub_controller.dart';
import '../providers/ai_hub_providers.dart';

/// AI Hub — Snap & Solve vision OCR + staged SSE doubt solver (Phase 14 / J6).
class AiHubPage extends ConsumerStatefulWidget {
  const AiHubPage({super.key});

  @override
  ConsumerState<AiHubPage> createState() => _AiHubPageState();
}

class _AiHubPageState extends ConsumerState<AiHubPage> {
  final _ocrTextController = TextEditingController();
  final _doubtController = TextEditingController();

  @override
  void dispose() {
    _ocrTextController.dispose();
    _doubtController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(aiHubControllerProvider);
    final controller = ref.read(aiHubControllerProvider.notifier);

    // Keep the editable OCR field in sync after extraction.
    if (_ocrTextController.text != state.editableText) {
      _ocrTextController.text = state.editableText;
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('AI Doubt Hub'),
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      body: GlassBackground(
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                    horizontal: EklavyaSpacing.space4,
                    vertical: EklavyaSpacing.space2),
                child: SegmentedButton<int>(
                  segments: const [
                    ButtonSegment(
                        value: 0,
                        icon: Icon(Icons.photo_camera_rounded),
                        label: Text('Snap & Solve')),
                    ButtonSegment(
                        value: 1,
                        icon: Icon(Icons.edit_note_rounded),
                        label: Text('Text Doubt')),
                  ],
                  selected: {state.activeTab},
                  onSelectionChanged: (s) => controller.onTabChanged(s.first),
                ),
              ),
              Expanded(
                child: state.activeTab == 0
                    ? _SnapSolveTab(
                        state: state,
                        controller: controller,
                        ocrTextController: _ocrTextController,
                      )
                    : _TextDoubtTab(
                        state: state,
                        controller: controller,
                        doubtController: _doubtController,
                      ),
              ),
              // Shared: mode selector + stream trigger + SSE viewer
              if (state.effectiveQuery.isNotEmpty || state.isStreaming)
                _StreamSection(state: state, controller: controller),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Tab 1: Snap & Solve ─────────────────────────────────────────────────────

class _SnapSolveTab extends ConsumerWidget {
  const _SnapSolveTab({
    required this.state,
    required this.controller,
    required this.ocrTextController,
  });

  final AiHubState state;
  final AiHubController controller;
  final TextEditingController ocrTextController;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ListView(
      padding: const EdgeInsets.all(EklavyaSpacing.space4),
      children: [
        Row(
          children: [
            Expanded(
              child: GlassButton(
                text: 'Take Photo',
                variant: GlassButtonVariant.secondary,
                icon: Icons.photo_camera_rounded,
                onPressed: () => controller.pickImage(fromCamera: true),
              ),
            ),
            const SizedBox(width: EklavyaSpacing.space2),
            Expanded(
              child: GlassButton(
                text: 'Choose from Gallery',
                variant: GlassButtonVariant.secondary,
                icon: Icons.photo_library_rounded,
                onPressed: () => controller.pickImage(fromCamera: false),
              ),
            ),
          ],
        ),
        if (state.hasImage) ...[
          const SizedBox(height: EklavyaSpacing.space3),
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.file(
              File(state.selectedImagePath!),
              height: 180,
              fit: BoxFit.cover,
              errorBuilder: (context, error, stack) => Container(
                height: 180,
                color: EklavyaColors.glassSurface,
                alignment: Alignment.center,
                child: Text(
                  'Image preview unavailable',
                  style: EklavyaTypography.bodySmall
                      .copyWith(color: EklavyaColors.textSecondary),
                ),
              ),
            ),
          ),
          const SizedBox(height: EklavyaSpacing.space3),
          GlassButton(
            text: state.isExtractingOcr ? 'Extracting…' : 'Extract Text (Vision OCR)',
            variant: GlassButtonVariant.primary,
            fullWidth: true,
            icon: Icons.document_scanner_rounded,
            isLoading: state.isExtractingOcr,
            onPressed:
                state.isExtractingOcr ? null : controller.extractText,
          ),
        ],
        if (state.ocrError != null) ...[
          const SizedBox(height: EklavyaSpacing.space3),
          ErrorState(
            title: 'OCR failed',
            message: state.ocrError!,
            onRetry: controller.extractText,
          ),
        ],
        if (state.ocrResult != null) ...[
          const SizedBox(height: EklavyaSpacing.space3),
          Wrap(
            spacing: EklavyaSpacing.space2,
            runSpacing: EklavyaSpacing.space1,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              StatusPill(
                label: state.subject,
                type: StatusPillType.info,
              ),
              Text(
                'Confidence: ${(state.ocrResult!.confidence * 100).toStringAsFixed(0)}%'
                '${state.ocrResult!.hasEquations ? ' • equations detected' : ''}',
                style: EklavyaTypography.caption
                    .copyWith(color: EklavyaColors.textSecondary),
              ),
              if (state.ocrResult!.isMockFallback) const AiFallbackBadge(),
            ],
          ),
          const SizedBox(height: EklavyaSpacing.space2),
          GlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Extracted text (editable):',
                  style: EklavyaTypography.caption
                      .copyWith(color: EklavyaColors.textSecondary),
                ),
                const SizedBox(height: EklavyaSpacing.space1),
                TextField(
                  controller: ocrTextController,
                  maxLines: 4,
                  decoration: const InputDecoration(
                    border: OutlineInputBorder(),
                  ),
                  onChanged: controller.onEditableTextChanged,
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

// ─── Tab 2: Text Doubt ──────────────────────────────────────────────────────

class _TextDoubtTab extends ConsumerWidget {
  const _TextDoubtTab({
    required this.state,
    required this.controller,
    required this.doubtController,
  });

  final AiHubState state;
  final AiHubController controller;
  final TextEditingController doubtController;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ListView(
      padding: const EdgeInsets.all(EklavyaSpacing.space4),
      children: [
        TextField(
          controller: doubtController,
          maxLines: 5,
          decoration: const InputDecoration(
            hintText: 'Type your JEE / NEET doubt directly…',
            border: OutlineInputBorder(),
          ),
          onChanged: controller.onTextDoubtChanged,
        ),
      ],
    );
  }
}

// ─── Shared stream section ──────────────────────────────────────────────────

class _StreamSection extends ConsumerWidget {
  const _StreamSection({required this.state, required this.controller});

  final AiHubState state;
  final AiHubController controller;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Container(
      constraints: const BoxConstraints(maxHeight: 340),
      padding: const EdgeInsets.all(EklavyaSpacing.space4),
      decoration: const BoxDecoration(
        color: EklavyaColors.glassSurfaceStrong,
        border: Border(top: BorderSide(color: EklavyaColors.glassBorder)),
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
          // Mode selector (FR-J6-2)
          Row(
            children: [
              GlassChip(
                label: 'Socratic Hint',
                isSelected: state.mode == ExplanationMode.socraticHint,
                onSelected: (_) =>
                    controller.onModeChanged(ExplanationMode.socraticHint),
              ),
              const SizedBox(width: EklavyaSpacing.space2),
              GlassChip(
                label: 'Step-by-Step Solution',
                isSelected: state.mode == ExplanationMode.stepByStep,
                onSelected: (_) =>
                    controller.onModeChanged(ExplanationMode.stepByStep),
              ),
            ],
          ),
          const SizedBox(height: EklavyaSpacing.space2),
          GlassButton(
            text: state.isStreaming
                ? 'Stop'
                : 'Get Explanation',
            variant: GlassButtonVariant.primary,
            fullWidth: true,
            icon: state.isStreaming
                ? Icons.stop_rounded
                : Icons.psychology_rounded,
            onPressed: state.isStreaming
                ? controller.stopExplanation
                : controller.startExplanation,
          ),
          const SizedBox(height: EklavyaSpacing.space3),
          SseStreamViewer(
            state: state,
            onRetry: controller.startExplanation,
          ),
          ],
        ),
      ),
    );
  }
}

/// Staged SSE progress viewer (task.md 14.6): analyzing → reasoning →
/// solution steps, live LaTeX buffer, and the [DONE] indicator.
class SseStreamViewer extends StatelessWidget {
  const SseStreamViewer({
    super.key,
    required this.state,
    this.onRetry,
  });

  final AiHubState state;
  final VoidCallback? onRetry;

  static const _stages = [
    (key: SseStreamStatus.analyzing, label: 'analyzing'),
    (key: SseStreamStatus.reasoning, label: 'reasoning'),
    (key: SseStreamStatus.solution, label: 'solution'),
  ];

  int get _reachedIndex {
    final order = [
      SseStreamStatus.analyzing,
      SseStreamStatus.reasoning,
      SseStreamStatus.solution,
    ];
    final idx = order.indexOf(state.streamStatus);
    if (idx >= 0) return idx;
    return state.streamStatus == SseStreamStatus.done ? 2 : -1;
  }

  @override
  Widget build(BuildContext context) {
    if (state.streamStatus == SseStreamStatus.idle &&
        state.streamBuffer.isEmpty) {
      return const SizedBox.shrink();
    }
    final reached = _reachedIndex;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            for (var i = 0; i < _stages.length; i++) ...[
              Expanded(
                child: Column(
                  children: [
                    Icon(
                      reached > i
                          ? Icons.check_circle_rounded
                          : reached == i && state.isStreaming
                              ? Icons.sync_rounded
                              : reached == i
                                  ? Icons.check_circle_rounded
                                  : Icons.circle_outlined,
                      size: 18,
                      color: reached >= i
                          ? EklavyaColors.success
                          : EklavyaColors.textSecondary,
                    ),
                    Text(
                      _stages[i].label,
                      style: EklavyaTypography.caption.copyWith(
                        color: reached >= i
                            ? EklavyaColors.success
                            : EklavyaColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              if (i < _stages.length - 1)
                const SizedBox(width: EklavyaSpacing.space2),
            ],
          ],
        ),
        if (state.streamError != null) ...[
          const SizedBox(height: EklavyaSpacing.space2),
          ErrorState(
            title: 'Stream failed',
            message: state.streamError!,
            onRetry: onRetry,
          ),
        ],
        if (state.streamBuffer.isNotEmpty) ...[
          const SizedBox(height: EklavyaSpacing.space3),
          GlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (state.streamIsMockFallback) ...[
                  const AiFallbackBadge(),
                  const SizedBox(height: EklavyaSpacing.space2),
                ],
                LatexRenderer(
                  content: state.streamBuffer,
                  style: EklavyaTypography.body
                      .copyWith(color: EklavyaColors.textPrimary),
                ),
              ],
            ),
          ),
          if (state.streamStatus == SseStreamStatus.done)
            Padding(
              padding: const EdgeInsets.only(top: EklavyaSpacing.space2),
              child: Text(
                'Explanation complete — [DONE]',
                style: EklavyaTypography.caption
                    .copyWith(color: EklavyaColors.success),
              ),
            ),
        ],
      ],
    );
  }
}
