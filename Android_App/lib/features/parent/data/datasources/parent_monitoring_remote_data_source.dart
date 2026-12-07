import 'package:dio/dio.dart';

/// DTOs + remote data source for parent monitoring (Phase 17 / FR-J10).
///
/// Contracts verified live in Phase 05/06:
/// - `GET /api/hermes/parent/overview?child_id=` → [ParentOverviewDto]
/// - `POST /api/hermes/summary/generate/{cid}`   → [DailySummaryDto]
/// - `GET /api/hermes/summary/{cid}?audience=parent` → [DailySummaryDto]

int _toInt(dynamic v) {
  if (v is int) return v;
  if (v is num) return v.toInt();
  if (v is String) return int.tryParse(v) ?? 0;
  return 0;
}

/// GET `/api/hermes/parent/overview`.
class ParentOverviewDto {
  const ParentOverviewDto({
    required this.childId,
    required this.windowDays,
    required this.activeDays,
    required this.completionPct,
    required this.counts,
    required this.lockedTopics,
    required this.streakDays,
    required this.xp,
    required this.attentionFlags,
    required this.plan,
  });

  final String childId;
  final int windowDays;
  final int activeDays;
  final double completionPct;
  final Map<String, int> counts;
  final List<String> lockedTopics;
  final int streakDays;
  final int xp;
  final List<String> attentionFlags;
  final String plan;

  factory ParentOverviewDto.fromJson(Map<String, dynamic> json) =>
      ParentOverviewDto(
        childId: json['child_id']?.toString() ?? '',
        windowDays: _toInt(json['window_days']),
        activeDays: _toInt(json['active_days']),
        completionPct: json['completion_pct'] is num
            ? (json['completion_pct'] as num).toDouble()
            : 0,
        counts: json['counts'] is Map
            ? (json['counts'] as Map)
                .map((k, v) => MapEntry(k.toString(), _toInt(v)))
            : const {},
        lockedTopics: json['locked_topics'] is List
            ? (json['locked_topics'] as List).map((e) => e.toString()).toList()
            : const [],
        streakDays: _toInt(json['streak_days']),
        xp: _toInt(json['xp']),
        attentionFlags: json['attention_flags'] is List
            ? (json['attention_flags'] as List).map((e) => e.toString()).toList()
            : const [],
        plan: json['plan']?.toString() ?? 'free',
      );
}

/// Daily summary (generate + fetch share the shape).
class DailySummaryDto {
  const DailySummaryDto({
    required this.childId,
    required this.date,
    required this.text,
    required this.language,
    required this.generatedAt,
    required this.quietDay,
  });

  final String childId;
  final String date;
  final String text;
  final String language;
  final String generatedAt;
  final bool quietDay;

  factory DailySummaryDto.fromJson(Map<String, dynamic> json) =>
      DailySummaryDto(
        childId: json['child_id']?.toString() ?? '',
        date: json['date']?.toString() ?? '',
        text: json['text']?.toString() ?? '',
        language: json['language']?.toString() ?? 'en',
        generatedAt: json['generated_at']?.toString() ?? '',
        quietDay: json['quiet_day'] == true,
      );
}

/// Remote data source for the Phase 17 parent monitoring endpoints.
abstract interface class ParentMonitoringRemoteDataSource {
  Future<ParentOverviewDto> getOverview(String childId);
  Future<DailySummaryDto> generateSummary(String childId);
  Future<DailySummaryDto> getSummary(String childId);
}

class ParentMonitoringRemoteDataSourceImpl
    implements ParentMonitoringRemoteDataSource {
  ParentMonitoringRemoteDataSourceImpl({required Dio dio}) : _dio = dio;

  final Dio _dio;

  @override
  Future<ParentOverviewDto> getOverview(String childId) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/api/hermes/parent/overview',
      queryParameters: {'child_id': childId},
    );
    return ParentOverviewDto.fromJson(response.data ?? const {});
  }

  @override
  Future<DailySummaryDto> generateSummary(String childId) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/api/hermes/summary/generate/$childId',
      queryParameters: {'audience': 'parent'},
    );
    return DailySummaryDto.fromJson(response.data ?? const {});
  }

  @override
  Future<DailySummaryDto> getSummary(String childId) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/api/hermes/summary/$childId',
      queryParameters: {'audience': 'parent'},
    );
    return DailySummaryDto.fromJson(response.data ?? const {});
  }
}
