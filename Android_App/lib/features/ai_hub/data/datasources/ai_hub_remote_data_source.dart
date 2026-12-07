import 'dart:io';

import 'package:dio/dio.dart';
import '../../../../core/network/sse_client.dart';
import '../dtos/ai_hub_dtos.dart';

/// Remote data source for the AI Hub (Phase 14 / J6).
abstract interface class AiHubRemoteDataSource {
  /// POST `/api/ai-hub/vision/ocr` — multipart image upload (+ optional hint).
  Future<OcrResultDto> extractOcr({
    required File imageFile,
    String? textHint,
    String language = 'en',
  });

  /// POST `/api/ai-hub/chat/stream` — SSE staged explanation stream.
  Stream<SseEvent> streamExplanation({
    required String query,
    required String subject,
    String exam = 'jee_main',
    String language = 'en',
    String mode = 'step_by_step',
  });
}

class AiHubRemoteDataSourceImpl implements AiHubRemoteDataSource {
  AiHubRemoteDataSourceImpl({required Dio dio}) : _dio = dio;

  final Dio _dio;

  @override
  Future<OcrResultDto> extractOcr({
    required File imageFile,
    String? textHint,
    String language = 'en',
  }) async {
    final formData = FormData.fromMap({
      'image': await MultipartFile.fromFile(
        imageFile.path,
        filename: imageFile.path.split(Platform.pathSeparator).last,
      ),
      'detectMath': 'true',
      'language': language,
      if (textHint != null && textHint.trim().isNotEmpty)
        'textHint': textHint.trim(),
    });
    final response = await _dio.post<Map<String, dynamic>>(
      '/api/ai-hub/vision/ocr',
      data: formData,
    );
    return OcrResultDto.fromJson(response.data ?? const {});
  }

  @override
  Stream<SseEvent> streamExplanation({
    required String query,
    required String subject,
    String exam = 'jee_main',
    String language = 'en',
    String mode = 'step_by_step',
  }) {
    return SseClient(dio: _dio).streamEvents(
      path: '/api/ai-hub/chat/stream',
      body: {
        'query': query,
        'subject': subject,
        'exam': exam,
        'language': language,
        'mode': mode,
      },
    );
  }
}
