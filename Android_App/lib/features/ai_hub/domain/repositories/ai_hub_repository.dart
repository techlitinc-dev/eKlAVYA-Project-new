import 'dart:io';

import '../../../../core/network/api_result.dart';
import '../../../../core/network/sse_client.dart';
import '../../data/dtos/ai_hub_dtos.dart';

/// Domain repository contract for the AI Hub (Phase 14).
abstract interface class AiHubRepository {
  Future<ApiResult<OcrResultDto>> extractOcr({
    required File imageFile,
    String? textHint,
    String language = 'en',
  });

  /// SSE stream is exposed directly (not wrapped in ApiResult) because it is
  /// long-lived; errors surface on the stream.
  Stream<SseEvent> streamExplanation({
    required String query,
    required String subject,
    String exam = 'jee_main',
    String language = 'en',
    String mode = 'step_by_step',
  });
}
