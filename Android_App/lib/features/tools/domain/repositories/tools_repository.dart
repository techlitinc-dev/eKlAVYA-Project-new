import 'dart:io';

import '../../../../core/network/api_result.dart';
import '../../data/dtos/tools_dtos.dart';

/// Domain repository contract for the exam utilities (Phase 16).
abstract interface class ToolsRepository {
  Future<ApiResult<OmrResultDto>> evaluateOmr({
    File? omrImage,
    required String templateId,
    String? scannedAnswersJson,
  });
  Future<ApiResult<RankPredictionDto>> predictRank({
    required String exam,
    required double rawMarks,
    required double maxMarks,
    required String category,
    String shiftDifficulty = 'moderate',
  });
  Future<ApiResult<List<CollegeCutoffDto>>> getCutoffs({
    String? exam,
    String category = 'General',
    int? studentAir,
  });
}
