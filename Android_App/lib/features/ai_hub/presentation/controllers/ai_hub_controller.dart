import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/legacy.dart';
import '../../../../core/network/api_result.dart';
import '../../../../core/network/sse_client.dart';
import '../../data/datasources/image_picker_gateway.dart';
import '../../data/dtos/ai_hub_dtos.dart';
import '../../domain/repositories/ai_hub_repository.dart';

/// Explanation modes (FR-J6-2).
enum ExplanationMode { socraticHint, stepByStep }

String explanationModeValue(ExplanationMode mode) => switch (mode) {
      ExplanationMode.socraticHint => 'socratic_hint',
      ExplanationMode.stepByStep => 'step_by_step',
    };

/// Streaming state machine (FR-J6-3).
enum SseStreamStatus { idle, analyzing, reasoning, solution, done, error }

@immutable
class AiHubState {
  const AiHubState({
    this.activeTab = 0, // 0 snap & solve | 1 text doubt
    this.selectedImagePath,
    this.isExtractingOcr = false,
    this.ocrResult,
    this.ocrError,
    this.editableText = '',
    this.subject = 'Physics',
    this.mode = ExplanationMode.stepByStep,
    this.streamStatus = SseStreamStatus.idle,
    this.streamBuffer = '',
    this.streamError,
    this.textDoubtInput = '',
  });

  final int activeTab;
  final String? selectedImagePath;
  final bool isExtractingOcr;
  final OcrResultDto? ocrResult;
  final String? ocrError;
  final String editableText;
  final String subject;
  final ExplanationMode mode;
  final SseStreamStatus streamStatus;
  final String streamBuffer;
  final String? streamError;
  final String textDoubtInput;

  bool get hasImage => selectedImagePath != null;
  bool get isStreaming =>
      streamStatus == SseStreamStatus.analyzing ||
      streamStatus == SseStreamStatus.reasoning ||
      streamStatus == SseStreamStatus.solution;

  /// The query sent to the stream: editable OCR text on the snap tab,
  /// or the typed doubt on the text tab.
  String get effectiveQuery =>
      activeTab == 0 ? editableText.trim() : textDoubtInput.trim();

  AiHubState copyWith({
    int? activeTab,
    String? Function()? selectedImagePath,
    bool? isExtractingOcr,
    OcrResultDto? Function()? ocrResult,
    String? Function()? ocrError,
    String? editableText,
    String? subject,
    ExplanationMode? mode,
    SseStreamStatus? streamStatus,
    String? streamBuffer,
    String? Function()? streamError,
    String? textDoubtInput,
  }) {
    return AiHubState(
      activeTab: activeTab ?? this.activeTab,
      selectedImagePath: selectedImagePath != null
          ? selectedImagePath()
          : this.selectedImagePath,
      isExtractingOcr: isExtractingOcr ?? this.isExtractingOcr,
      ocrResult: ocrResult != null ? ocrResult() : this.ocrResult,
      ocrError: ocrError != null ? ocrError() : this.ocrError,
      editableText: editableText ?? this.editableText,
      subject: subject ?? this.subject,
      mode: mode ?? this.mode,
      streamStatus: streamStatus ?? this.streamStatus,
      streamBuffer: streamBuffer ?? this.streamBuffer,
      streamError: streamError != null ? streamError() : this.streamError,
      textDoubtInput: textDoubtInput ?? this.textDoubtInput,
    );
  }
}

/// Controller for the AI Hub (task.md 14.4).
class AiHubController extends StateNotifier<AiHubState> {
  AiHubController({
    required AiHubRepository repository,
    required ImagePickerGateway imagePicker,
  })  : _repository = repository,
        _imagePicker = imagePicker,
        super(const AiHubState());

  final AiHubRepository _repository;
  final ImagePickerGateway _imagePicker;
  StreamSubscription<SseEvent>? _subscription;

  void onTabChanged(int tab) =>
      state = state.copyWith(activeTab: tab, streamError: () => null);

  void onModeChanged(ExplanationMode mode) =>
      state = state.copyWith(mode: mode);

  void onSubjectChanged(String subject) =>
      state = state.copyWith(subject: subject);

  void onEditableTextChanged(String text) =>
      state = state.copyWith(editableText: text);

  void onTextDoubtChanged(String text) =>
      state = state.copyWith(textDoubtInput: text);

  // ── Snap & Solve (task.md 14.5) ─────────────────────────────────────────

  Future<void> pickImage({required bool fromCamera}) async {
    final file = fromCamera
        ? await _imagePicker.pickFromCamera()
        : await _imagePicker.pickFromGallery();
    if (file == null) return;
    state = state.copyWith(
      selectedImagePath: () => file.path,
      ocrResult: () => null,
      ocrError: () => null,
    );
  }

  /// Multipart upload to `/api/ai-hub/vision/ocr`; the extracted text is
  /// placed in the editable field for review before streaming.
  Future<bool> extractText() async {
    final path = state.selectedImagePath;
    if (path == null || state.isExtractingOcr) return false;
    state = state.copyWith(isExtractingOcr: true, ocrError: () => null);
    final result = await _repository.extractOcr(
      imageFile: File(path),
      textHint: state.editableText,
    );
    switch (result) {
      case ApiSuccess(:final data):
        state = state.copyWith(
          isExtractingOcr: false,
          ocrResult: () => data,
          editableText: data.ocrText,
          subject: data.detectedSubject,
        );
        return true;
      case ApiFailure(:final error):
        state = state.copyWith(
          isExtractingOcr: false,
          ocrError: () => error.message,
        );
        return false;
    }
  }

  // ── SSE stream (task.md 14.5/14.6) ──────────────────────────────────────

  Future<void> startExplanation() async {
    final query = state.effectiveQuery;
    if (query.isEmpty || state.isStreaming) return;
    await _subscription?.cancel();
    state = state.copyWith(
      streamStatus: SseStreamStatus.analyzing,
      streamBuffer: '',
      streamError: () => null,
    );

    final stream = _repository.streamExplanation(
      query: query,
      subject: state.subject,
      mode: explanationModeValue(state.mode),
    );

    _subscription = stream.listen(
      (event) {
        final status = switch (event.stage) {
          'analyzing' => SseStreamStatus.analyzing,
          'reasoning' => SseStreamStatus.reasoning,
          'solution' => SseStreamStatus.solution,
          _ => state.streamStatus,
        };
        state = state.copyWith(
          streamStatus: status,
          streamBuffer: state.streamBuffer + event.delta,
        );
      },
      onError: (Object err) {
        state = state.copyWith(
          streamStatus: SseStreamStatus.error,
          streamError: () => err.toString(),
        );
      },
      onDone: () {
        state = state.copyWith(streamStatus: SseStreamStatus.done);
      },
      cancelOnError: true,
    );
  }

  void stopExplanation() {
    _subscription?.cancel();
    _subscription = null;
    if (state.isStreaming) {
      state = state.copyWith(streamStatus: SseStreamStatus.done);
    }
  }

  void resetStream() {
    _subscription?.cancel();
    _subscription = null;
    state = state.copyWith(
      streamStatus: SseStreamStatus.idle,
      streamBuffer: '',
      streamError: () => null,
    );
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }
}
