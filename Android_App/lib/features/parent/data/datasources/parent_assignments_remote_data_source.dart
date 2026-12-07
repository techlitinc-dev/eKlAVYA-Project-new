import 'package:dio/dio.dart';

/// DTOs + remote data source for parent homework assignments (Phase 17 /
/// FR-J8). Contracts verified live in Phase 05/06.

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

/// Result of POST `/api/assignment/teacher/create`.
class AssignmentCreatedDto {
  const AssignmentCreatedDto({
    required this.assignmentId,
    required this.joinCode,
    required this.shareUrl,
    required this.title,
    required this.questionCount,
    required this.timeLimitMinutes,
    required this.dueDate,
  });

  final String assignmentId;
  final String joinCode;
  final String shareUrl;
  final String title;
  final int questionCount;
  final int timeLimitMinutes;
  final String dueDate;

  factory AssignmentCreatedDto.fromJson(Map<String, dynamic> json) =>
      AssignmentCreatedDto(
        assignmentId: json['assignmentId']?.toString() ?? '',
        joinCode: json['joinCode']?.toString() ?? '',
        shareUrl: json['shareUrl']?.toString() ?? '',
        title: json['title']?.toString() ?? '',
        questionCount: _toInt(json['questionCount']),
        timeLimitMinutes: _toInt(json['timeLimitMinutes']),
        dueDate: json['dueDate']?.toString() ?? '',
      );
}

class QuestionErrorRateDto {
  const QuestionErrorRateDto({
    required this.questionId,
    required this.topic,
    required this.errorRatePercentage,
    required this.incorrectOrSkippedCount,
  });

  final String questionId;
  final String topic;
  final double errorRatePercentage;
  final int incorrectOrSkippedCount;

  factory QuestionErrorRateDto.fromJson(Map<String, dynamic> json) =>
      QuestionErrorRateDto(
        questionId: json['questionId']?.toString() ?? '',
        topic: json['topic']?.toString() ?? '',
        errorRatePercentage:
            _toDouble(json['errorRatePercentage']),
        incorrectOrSkippedCount:
            _toInt(json['incorrectOrSkippedCount']),
      );
}

class LeaderboardRowDto {
  const LeaderboardRowDto({
    required this.rank,
    required this.studentId,
    required this.score,
    required this.totalMarks,
    required this.timeTakenSeconds,
  });

  final int rank;
  final String studentId;
  final double score;
  final int totalMarks;
  final int timeTakenSeconds;

  factory LeaderboardRowDto.fromJson(Map<String, dynamic> json) =>
      LeaderboardRowDto(
        rank: _toInt(json['rank']),
        studentId: json['studentId']?.toString() ?? '',
        score: _toDouble(json['score']),
        totalMarks: _toInt(json['totalMarks']),
        timeTakenSeconds: _toInt(json['timeTakenSeconds']),
      );
}

/// GET `/api/assignment/student/id/{code}/analysis`.
class ClassroomAnalyticsDto {
  const ClassroomAnalyticsDto({
    required this.assignmentId,
    required this.title,
    required this.joinCode,
    required this.totalSubmissions,
    required this.averageScore,
    required this.highestScore,
    required this.averageTimeSeconds,
    required this.questionErrorRates,
    required this.leaderboard,
  });

  final String assignmentId;
  final String title;
  final String joinCode;
  final int totalSubmissions;
  final double averageScore;
  final double highestScore;
  final double averageTimeSeconds;
  final List<QuestionErrorRateDto> questionErrorRates;
  final List<LeaderboardRowDto> leaderboard;

  factory ClassroomAnalyticsDto.fromJson(Map<String, dynamic> json) =>
      ClassroomAnalyticsDto(
        assignmentId: json['assignmentId']?.toString() ?? '',
        title: json['title']?.toString() ?? '',
        joinCode: json['joinCode']?.toString() ?? '',
        totalSubmissions: _toInt(json['totalSubmissions']),
        averageScore: _toDouble(json['averageScore']),
        highestScore: _toDouble(json['highestScore']),
        averageTimeSeconds: _toDouble(json['averageTimeSeconds']),
        questionErrorRates: json['questionErrorRates'] is List
            ? (json['questionErrorRates'] as List)
                .whereType<Map<String, dynamic>>()
                .map(QuestionErrorRateDto.fromJson)
                .toList()
            : const [],
        leaderboard: json['leaderboard'] is List
            ? (json['leaderboard'] as List)
                .whereType<Map<String, dynamic>>()
                .map(LeaderboardRowDto.fromJson)
                .toList()
            : const [],
      );
}

/// Remote data source for parent homework management.
abstract interface class ParentAssignmentsRemoteDataSource {
  /// POST `/api/assignment/teacher/create`
  Future<AssignmentCreatedDto> createAssignment({
    required String title,
    required String subjectId,
    required List<String> questionIds,
    required String dueDate,
    required int timeLimitMinutes,
  });

  /// GET `/api/assignment/student/id/{code}/analysis`
  Future<ClassroomAnalyticsDto> getAnalysis(String code);
}

class ParentAssignmentsRemoteDataSourceImpl
    implements ParentAssignmentsRemoteDataSource {
  ParentAssignmentsRemoteDataSourceImpl({required Dio dio}) : _dio = dio;

  final Dio _dio;

  @override
  Future<AssignmentCreatedDto> createAssignment({
    required String title,
    required String subjectId,
    required List<String> questionIds,
    required String dueDate,
    required int timeLimitMinutes,
  }) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/api/assignment/teacher/create',
      data: {
        'title': title,
        'subjectId': subjectId,
        'questionIds': questionIds,
        'dueDate': dueDate,
        'timeLimitMinutes': timeLimitMinutes,
      },
    );
    return AssignmentCreatedDto.fromJson(response.data ?? const {});
  }

  @override
  Future<ClassroomAnalyticsDto> getAnalysis(String code) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/api/assignment/student/id/$code/analysis',
    );
    return ClassroomAnalyticsDto.fromJson(response.data ?? const {});
  }
}
