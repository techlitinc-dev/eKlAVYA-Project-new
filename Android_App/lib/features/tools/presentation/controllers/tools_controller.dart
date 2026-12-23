import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/legacy.dart';
import '../../../ai_hub/data/datasources/image_picker_gateway.dart';
import '../../../../core/network/api_result.dart';
import '../../data/dtos/tools_dtos.dart';
import '../../domain/repositories/tools_repository.dart';

/// Rank predictor exam options (wire values per the backend contract).
const List<({String value, String label, double maxMarks})> kPredictorExams = [
  (value: 'jee_main', label: 'JEE Main (300)', maxMarks: 300),
  (value: 'jee_advanced', label: 'JEE Advanced (360)', maxMarks: 360),
  (value: 'neet', label: 'NEET-UG (720)', maxMarks: 720),
];

const List<String> kPredictorCategories = [
  'General',
  'OBC-NCL',
  'EWS',
  'SC',
  'ST',
];

const List<({String value, String label})> kShiftDifficulties = [
  (value: 'easy', label: 'Easy shift'),
  (value: 'moderate', label: 'Moderate shift'),
  (value: 'tough', label: 'Tough shift'),
];

@immutable
class ToolsState {
  const ToolsState({
    this.activeTab = 0,
    // OMR
    this.omrImagePath,
    this.omrTemplate = 'jee_main_paper1_2026',
    this.omrDetectedAnswers = '1:A, 2:C, 3:B, 4:D, 5:A',
    this.isEvaluatingOmr = false,
    this.omrResult,
    this.omrError,
    // Predictor
    this.predictorExam = 'jee_main',
    this.rawMarks = 245,
    this.maxMarks = 300,
    this.category = 'General',
    this.shiftDifficulty = 'moderate',
    this.isPredicting = false,
    this.prediction,
    this.predictionError,
    // Cutoffs
    this.cutoffExam = '',
    this.isLoadingCutoffs = false,
    this.colleges = const [],
    this.cutoffsError,
  });

  final int activeTab;

  final String? omrImagePath;
  final String omrTemplate;
  final String omrDetectedAnswers;
  final bool isEvaluatingOmr;
  final OmrResultDto? omrResult;
  final String? omrError;

  final String predictorExam;
  final double rawMarks;
  final double maxMarks;
  final String category;
  final String shiftDifficulty;
  final bool isPredicting;
  final RankPredictionDto? prediction;
  final String? predictionError;

  final String cutoffExam;
  final bool isLoadingCutoffs;
  final List<CollegeCutoffDto> colleges;
  final String? cutoffsError;

  ToolsState copyWith({
    int? activeTab,
    String? Function()? omrImagePath,
    String? omrTemplate,
    String? omrDetectedAnswers,
    bool? isEvaluatingOmr,
    OmrResultDto? Function()? omrResult,
    String? Function()? omrError,
    String? predictorExam,
    double? rawMarks,
    double? maxMarks,
    String? category,
    String? shiftDifficulty,
    bool? isPredicting,
    RankPredictionDto? Function()? prediction,
    String? Function()? predictionError,
    String? cutoffExam,
    bool? isLoadingCutoffs,
    List<CollegeCutoffDto>? colleges,
    String? Function()? cutoffsError,
  }) {
    return ToolsState(
      activeTab: activeTab ?? this.activeTab,
      omrImagePath: omrImagePath != null ? omrImagePath() : this.omrImagePath,
      omrTemplate: omrTemplate ?? this.omrTemplate,
      omrDetectedAnswers: omrDetectedAnswers ?? this.omrDetectedAnswers,
      isEvaluatingOmr: isEvaluatingOmr ?? this.isEvaluatingOmr,
      omrResult: omrResult != null ? omrResult() : this.omrResult,
      omrError: omrError != null ? omrError() : this.omrError,
      predictorExam: predictorExam ?? this.predictorExam,
      rawMarks: rawMarks ?? this.rawMarks,
      maxMarks: maxMarks ?? this.maxMarks,
      category: category ?? this.category,
      shiftDifficulty: shiftDifficulty ?? this.shiftDifficulty,
      isPredicting: isPredicting ?? this.isPredicting,
      prediction: prediction != null ? prediction() : this.prediction,
      predictionError:
          predictionError != null ? predictionError() : this.predictionError,
      cutoffExam: cutoffExam ?? this.cutoffExam,
      isLoadingCutoffs: isLoadingCutoffs ?? this.isLoadingCutoffs,
      colleges: colleges ?? this.colleges,
      cutoffsError: cutoffsError != null ? cutoffsError() : this.cutoffsError,
    );
  }
}

/// Controller for the Phase 16 exam utilities.
class ToolsController extends StateNotifier<ToolsState> {
  ToolsController({
    required ToolsRepository repository,
    required ImagePickerGateway imagePicker,
  })  : _repository = repository,
        _imagePicker = imagePicker,
        super(const ToolsState()) {
    loadCutoffs();
  }

  final ToolsRepository _repository;
  final ImagePickerGateway _imagePicker;

  void onTabChanged(int tab) => state = state.copyWith(activeTab: tab);

  // ── OMR Grader (task.md 16.4) ───────────────────────────────────────────

  Future<void> pickOmrImage() async {
    final file = await _imagePicker.pickFromGallery();
    if (file == null) return;
    state = state.copyWith(
      omrImagePath: () => file.path,
      omrResult: () => null,
      omrError: () => null,
    );
  }

  void onOmrTemplateChanged(String template) =>
      state = state.copyWith(omrTemplate: template);

  void onOmrDetectedAnswersChanged(String value) =>
      state = state.copyWith(omrDetectedAnswers: value);

  /// Converts "1:A, 2:C" pairs into the backend's `scannedAnswersJson`
  /// (a JSON object string like `{"1":"A","2":"C"}`).
  static String? toScannedAnswersJson(String raw) {
    final out = <String, String>{};
    for (final part in raw.split(',')) {
      final kv = part.split(':');
      if (kv.length == 2) {
        final k = kv[0].trim();
        final v = kv[1].trim().toUpperCase();
        if (k.isNotEmpty && v.isNotEmpty) out[k] = v;
      }
    }
    if (out.isEmpty) return null;
    final inner =
        out.entries.map((e) => '"${e.key}":"${e.value}"').join(',');
    return '{$inner}';
  }

  Future<bool> evaluateOmr() async {
    if (state.isEvaluatingOmr) return false;
    final pairs = toScannedAnswersJson(state.omrDetectedAnswers);
    state = state.copyWith(isEvaluatingOmr: true, omrError: () => null);
    final result = await _repository.evaluateOmr(
      omrImage:
          state.omrImagePath != null ? File(state.omrImagePath!) : null,
      templateId: state.omrTemplate,
      scannedAnswersJson: pairs,
    );
    switch (result) {
      case ApiSuccess(:final data):
        state = state.copyWith(
          isEvaluatingOmr: false,
          omrResult: () => data,
        );
        return true;
      case ApiFailure(:final error):
        state = state.copyWith(
          isEvaluatingOmr: false,
          omrError: () => error.message,
        );
        return false;
    }
  }

  /// "Use These Marks" — pipes the OMR score into the predictor and
  /// switches to that tab (FR-J9-3).
  void useOmrMarksInPredictor() {
    final r = state.omrResult;
    if (r == null) return;
    state = state.copyWith(
      activeTab: 1,
      rawMarks: r.marksCalculated.toDouble(),
      maxMarks: r.maxMarks.toDouble(),
    );
  }

  // ── Rank Predictor (task.md 16.5) ───────────────────────────────────────

  void onPredictorExamChanged(String exam) {
    final preset = kPredictorExams.where((e) => e.value == exam);
    state = state.copyWith(
      predictorExam: exam,
      maxMarks: preset.isEmpty ? state.maxMarks : preset.first.maxMarks,
    );
  }

  void onRawMarksChanged(double marks) =>
      state = state.copyWith(rawMarks: marks);
  void onMaxMarksChanged(double marks) =>
      state = state.copyWith(maxMarks: marks);
  void onCategoryChanged(String category) =>
      state = state.copyWith(category: category);
  void onShiftDifficultyChanged(String difficulty) =>
      state = state.copyWith(shiftDifficulty: difficulty);

  Future<bool> predict() async {
    if (state.isPredicting) return false;
    state = state.copyWith(isPredicting: true, predictionError: () => null);
    final result = await _repository.predictRank(
      exam: state.predictorExam,
      rawMarks: state.rawMarks,
      maxMarks: state.maxMarks,
      category: state.category,
      shiftDifficulty: state.shiftDifficulty,
    );
    switch (result) {
      case ApiSuccess(:final data):
        state = state.copyWith(
          isPredicting: false,
          prediction: () => data,
          cutoffExam: state.predictorExam,
        );
        // Auto-populate the cutoff explorer with the predicted exam & AIR.
        await loadCutoffs();
        return true;
      case ApiFailure(:final error):
        state = state.copyWith(
          isPredicting: false,
          predictionError: () => error.message,
        );
        return false;
    }
  }

  // ── College Cutoffs (task.md 16.6) ──────────────────────────────────────

  void onCutoffExamChanged(String exam) {
    state = state.copyWith(cutoffExam: exam);
    loadCutoffs();
  }

  Future<void> loadCutoffs() async {
    state = state.copyWith(isLoadingCutoffs: true, cutoffsError: () => null);
    final result = await _repository.getCutoffs(
      exam: state.cutoffExam.isEmpty ? null : state.cutoffExam,
      category: state.category,
      studentAir: state.prediction?.predictedAir,
    );
    switch (result) {
      case ApiSuccess(:final data):
        state = state.copyWith(
          isLoadingCutoffs: false,
          colleges: data,
          cutoffsError: () => null,
        );
      case ApiFailure(:final error):
        state = state.copyWith(
          isLoadingCutoffs: false,
          cutoffsError: () => error.message,
        );
    }
  }
}
