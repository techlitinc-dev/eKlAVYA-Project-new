/// DTOs for the Phase 14 AI Hub feature (J6).
library;

import '../../../../core/design_system/components/ai_fallback_badge.dart';

double _toDouble(dynamic v) {
  if (v is num) return v.toDouble();
  if (v is String) return double.tryParse(v) ?? 0;
  return 0;
}

/// Result of POST `/api/ai-hub/vision/ocr` (multipart).
class OcrResultDto {
  const OcrResultDto({
    required this.ocrText,
    required this.confidence,
    required this.hasEquations,
    required this.detectedSubject,
    this.isMockFallback = false,
  });

  final String ocrText;
  final double confidence;
  final bool hasEquations;
  final String detectedSubject;
  final bool isMockFallback;

  factory OcrResultDto.fromJson(Map<String, dynamic> json) => OcrResultDto(
        ocrText: json['ocrText']?.toString() ?? json['ocr_text']?.toString() ?? '',
        confidence: _toDouble(json['confidence']),
        hasEquations:
            json['hasEquations'] == true || json['has_equations'] == true,
        detectedSubject: json['detectedSubject']?.toString() ??
            json['detected_subject']?.toString() ??
            'Physics',
        isMockFallback: isAiFallbackPayload(json),
      );
}

/// Request body for POST `/api/ai-hub/chat/stream` (SSE doubt solver — Task 9.4).
class ChatStreamRequest {
  const ChatStreamRequest({
    required this.query,
    required this.subject,
    this.exam = 'jee_main',
    this.language = 'en',
    this.mode = 'step_by_step',
  });

  final String query;
  final String subject;
  final String exam;
  final String language;
  final String mode;

  Map<String, dynamic> toJson() => {
        'query': query,
        'subject': subject,
        'exam': exam,
        'language': language,
        'mode': mode,
      };
}
