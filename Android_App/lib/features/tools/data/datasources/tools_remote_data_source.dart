import 'dart:io';

import 'package:dio/dio.dart';
import '../dtos/tools_dtos.dart';

/// OMR templates supported by the backend (verified live in Phase 05).
const List<({String value, String label})> kOmrTemplates = [
  (value: 'jee_main_paper1_2026', label: 'JEE Main 2026 (75 Qs, +4/−1)'),
  (value: 'jee_advanced_paper1_2026', label: 'JEE Advanced 2026 Paper 1'),
  (value: 'neet_ug_2026', label: 'NEET-UG 2026'),
];

/// Remote data source for the Phase 16 exam utilities (J9).
abstract interface class ToolsRemoteDataSource {
  /// POST `/api/ai-hub/omr/evaluate` — multipart sheet photo + template +
  /// optional detected-bubble overrides.
  Future<OmrResultDto> evaluateOmr({
    File? omrImage,
    required String templateId,
    String? scannedAnswersJson,
  });

  /// POST `/api/ai-hub/rank/predict`
  Future<RankPredictionDto> predictRank({
    required String exam,
    required double rawMarks,
    required double maxMarks,
    required String category,
    String shiftDifficulty = 'moderate',
  });

  /// GET `/api/ai-hub/colleges/cutoffs?exam=&category=&studentAir=`
  Future<List<CollegeCutoffDto>> getCutoffs({
    String? exam,
    String category = 'General',
    int? studentAir,
  });
}

class ToolsRemoteDataSourceImpl implements ToolsRemoteDataSource {
  ToolsRemoteDataSourceImpl({required Dio dio}) : _dio = dio;

  final Dio _dio;

  @override
  Future<OmrResultDto> evaluateOmr({
    File? omrImage,
    required String templateId,
    String? scannedAnswersJson,
  }) async {
    final formData = FormData.fromMap({
      if (omrImage != null)
        'omrImage': await MultipartFile.fromFile(
          omrImage.path,
          filename: omrImage.path.split(Platform.pathSeparator).last,
        ),
      'templateId': templateId,
      if (scannedAnswersJson != null && scannedAnswersJson.isNotEmpty)
        'scannedAnswersJson': scannedAnswersJson,
    });
    final response = await _dio.post<Map<String, dynamic>>(
      '/api/ai-hub/omr/evaluate',
      data: formData,
    );
    return OmrResultDto.fromJson(response.data ?? const {});
  }

  @override
  Future<RankPredictionDto> predictRank({
    required String exam,
    required double rawMarks,
    required double maxMarks,
    required String category,
    String shiftDifficulty = 'moderate',
  }) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/api/ai-hub/rank/predict',
      data: {
        'exam': exam,
        'rawMarks': rawMarks,
        'maxMarks': maxMarks,
        'category': category,
        'shiftDifficulty': shiftDifficulty,
      },
    );
    return RankPredictionDto.fromJson(response.data ?? const {});
  }

  @override
  Future<List<CollegeCutoffDto>> getCutoffs({
    String? exam,
    String category = 'General',
    int? studentAir,
  }) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/api/ai-hub/colleges/cutoffs',
      queryParameters: {
        if (exam != null && exam.isNotEmpty) 'exam': exam,
        'category': category,
        if (studentAir != null) 'studentAir': studentAir,
      },
    );
    final raw = response.data?['colleges'];
    if (raw is List) {
      return raw
          .whereType<Map<String, dynamic>>()
          .map(CollegeCutoffDto.fromJson)
          .toList();
    }
    return const [];
  }
}
