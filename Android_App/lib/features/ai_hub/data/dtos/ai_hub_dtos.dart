/// DTOs for the Phase 14 AI Hub feature (J6).
library;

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
  });

  final String ocrText;
  final double confidence;
  final bool hasEquations;
  final String detectedSubject;

  factory OcrResultDto.fromJson(Map<String, dynamic> json) => OcrResultDto(
        ocrText: json['ocrText']?.toString() ?? json['ocr_text']?.toString() ?? '',
        confidence: _toDouble(json['confidence']),
        hasEquations:
            json['hasEquations'] == true || json['has_equations'] == true,
        detectedSubject: json['detectedSubject']?.toString() ??
            json['detected_subject']?.toString() ??
            'Physics',
      );
}
