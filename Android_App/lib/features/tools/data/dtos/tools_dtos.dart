/// DTOs for the Phase 16 Exam Utilities feature (J9).
///
/// Field names mirror the live FastAPI contracts verified in Phase 05:
/// - `POST /api/ai-hub/omr/evaluate`      → [OmrResultDto]
/// - `POST /api/ai-hub/rank/predict`      → [RankPredictionDto]
/// - `GET /api/ai-hub/colleges/cutoffs`   → [CollegeCutoffDto]
library;

int _toInt(dynamic v) {
  if (v is int) return v;
  if (v is num) return v.toInt();
  if (v is String) return int.tryParse(v) ?? 0;
  return 0;
}

double _toDouble(dynamic v) {
  if (v is num) return v.toDouble();
  if (v is String) return double.tryParse(v) ?? 0;
  return 0;
}

/// Result of POST `/api/ai-hub/omr/evaluate`.
class OmrResultDto {
  const OmrResultDto({
    required this.templateId,
    required this.detectedRollNumber,
    required this.confidenceScore,
    required this.totalBubblesDetected,
    required this.totalAttempted,
    required this.correctCount,
    required this.incorrectCount,
    required this.marksCalculated,
    required this.maxMarks,
  });

  final String templateId;
  final String detectedRollNumber;
  final double confidenceScore;
  final int totalBubblesDetected;
  final int totalAttempted;
  final int correctCount;
  final int incorrectCount;
  final int marksCalculated;
  final int maxMarks;

  factory OmrResultDto.fromJson(Map<String, dynamic> json) => OmrResultDto(
        templateId: json['templateId']?.toString() ?? '',
        detectedRollNumber: json['detectedRollNumber']?.toString() ?? '',
        confidenceScore: _toDouble(json['confidenceScore']),
        totalBubblesDetected:
            _toInt(json['totalBubblesDetected'] ?? json['total_bubbles_detected']),
        totalAttempted: _toInt(json['totalAttempted'] ?? json['total_attempted']),
        correctCount: _toInt(json['correctCount'] ?? json['correct_count']),
        incorrectCount: _toInt(json['incorrectCount'] ?? json['incorrect_count']),
        marksCalculated: _toInt(json['marksCalculated'] ?? json['marks_calculated']),
        maxMarks: _toInt(json['maxMarks'] ?? json['max_marks']),
      );
}

class TrendPointDto {
  const TrendPointDto({
    required this.year,
    required this.marks,
    required this.percentile,
  });

  final int year;
  final double marks;
  final double percentile;

  factory TrendPointDto.fromJson(Map<String, dynamic> json) => TrendPointDto(
        year: _toInt(json['year']),
        marks: _toDouble(json['marks']),
        percentile: _toDouble(json['percentile']),
      );
}

class EligibleCollegeDto {
  const EligibleCollegeDto({
    required this.institute,
    required this.branch,
    required this.closingRank,
  });

  final String institute;
  final String branch;
  final int closingRank;

  factory EligibleCollegeDto.fromJson(Map<String, dynamic> json) =>
      EligibleCollegeDto(
        institute: json['institute']?.toString() ?? '',
        branch: json['branch']?.toString() ?? '',
        closingRank: _toInt(json['closingRank'] ?? json['closing_rank']),
      );
}

/// Result of POST `/api/ai-hub/rank/predict`.
class RankPredictionDto {
  const RankPredictionDto({
    required this.exam,
    required this.predictedPercentile,
    required this.predictedAir,
    required this.airRangeMin,
    required this.airRangeMax,
    required this.category,
    required this.categoryRank,
    required this.confidenceScore,
    required this.historicalTrend,
    required this.eligibleColleges,
  });

  final String exam;
  final double predictedPercentile;
  final int predictedAir;
  final int airRangeMin;
  final int airRangeMax;
  final String category;
  final int categoryRank;
  final double confidenceScore;
  final List<TrendPointDto> historicalTrend;
  final List<EligibleCollegeDto> eligibleColleges;

  factory RankPredictionDto.fromJson(Map<String, dynamic> json) {
    final range = json['airRange'] is Map<String, dynamic>
        ? json['airRange'] as Map<String, dynamic>
        : const <String, dynamic>{};
    return RankPredictionDto(
      exam: json['exam']?.toString() ?? '',
      predictedPercentile: _toDouble(json['predictedPercentile']),
      predictedAir: _toInt(json['predictedAIR'] ?? json['predictedAir']),
      airRangeMin: _toInt(range['min']),
      airRangeMax: _toInt(range['max']),
      category: json['category']?.toString() ?? 'General',
      categoryRank: _toInt(json['categoryRank']),
      confidenceScore: _toDouble(json['confidenceScore']),
      historicalTrend: json['historicalTrend'] is List
          ? (json['historicalTrend'] as List)
              .whereType<Map<String, dynamic>>()
              .map(TrendPointDto.fromJson)
              .toList()
          : const [],
      eligibleColleges: json['eligibleColleges'] is List
          ? (json['eligibleColleges'] as List)
              .whereType<Map<String, dynamic>>()
              .map(EligibleCollegeDto.fromJson)
              .toList()
          : const [],
    );
  }
}

class BranchCutoffDto {
  const BranchCutoffDto({
    required this.branchCode,
    required this.branchName,
    required this.seats,
    required this.isEligible,
    required this.cutoffForCategory,
  });

  final String branchCode;
  final String branchName;
  final int seats;
  final bool isEligible;
  final int cutoffForCategory;

  factory BranchCutoffDto.fromJson(Map<String, dynamic> json) =>
      BranchCutoffDto(
        branchCode: json['branchCode']?.toString() ?? '',
        branchName: json['branchName']?.toString() ?? '',
        seats: _toInt(json['seats']),
        isEligible: json['isEligible'] == true,
        cutoffForCategory: _toInt(json['cutoffForCategory']),
      );
}

/// One college from GET `/api/ai-hub/colleges/cutoffs`.
class CollegeCutoffDto {
  const CollegeCutoffDto({
    required this.id,
    required this.name,
    required this.exam,
    required this.nirfRank,
    required this.state,
    required this.city,
    required this.branches,
  });

  final String id;
  final String name;
  final String exam;
  final int nirfRank;
  final String state;
  final String city;
  final List<BranchCutoffDto> branches;

  factory CollegeCutoffDto.fromJson(Map<String, dynamic> json) =>
      CollegeCutoffDto(
        id: json['id']?.toString() ?? '',
        name: json['name']?.toString() ?? '',
        exam: json['exam']?.toString() ?? '',
        nirfRank: _toInt(json['nirfRank'] ?? json['nirf_rank']),
        state: json['state']?.toString() ?? '',
        city: json['city']?.toString() ?? '',
        branches: json['branches'] is List
            ? (json['branches'] as List)
                .whereType<Map<String, dynamic>>()
                .map(BranchCutoffDto.fromJson)
                .toList()
            : const [],
      );
}
