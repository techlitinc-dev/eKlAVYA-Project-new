/// DTOs for the Phase 10 student-dashboard daily habit loop (J2).
///
/// Field names mirror the live FastAPI contracts verified in Phase 05:
/// - `GET /api/hermes/today`                → [HermesTodayDto]
/// - `GET /api/targets/daily-dose`          → [DailyDoseDto] (payload nests under `data`)
/// - `POST /api/targets/daily-dose/submit`  → [DailyDoseResultDto] (under `data`)
/// - `GET /api/targets/heatmap?month=`      → [MonthlyHeatmapDto]
/// - `GET /api/leaderboard/achievements`    → [LeagueStandingsDto]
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

List<String> _toStringList(dynamic v) =>
    v is List ? v.map((e) => e.toString()).toList() : const <String>[];

/// GET `/api/hermes/today` — countdown, Concept Wall, chat cap, streak, XP.
class HermesTodayDto {
  const HermesTodayDto({
    required this.daysUntilExam,
    required this.chatTurnsToday,
    required this.chatDailyCap,
    required this.plan,
    required this.streakDays,
    required this.xp,
    required this.lockedTopics,
    required this.examScope,
    required this.completionPct,
  });

  final int daysUntilExam;
  final int chatTurnsToday;
  final int chatDailyCap;
  final String plan;
  final int streakDays;
  final int xp;
  final List<String> lockedTopics;
  final List<String> examScope;
  final double completionPct;

  bool get hasConceptWall => lockedTopics.isNotEmpty;

  factory HermesTodayDto.fromJson(Map<String, dynamic> json) => HermesTodayDto(
        daysUntilExam: _toInt(json['days_until_exam']),
        chatTurnsToday: _toInt(json['chat_turns_today']),
        chatDailyCap: _toInt(json['chat_daily_cap']),
        plan: json['plan']?.toString() ?? 'free',
        streakDays: _toInt(json['streak_days']),
        xp: _toInt(json['xp']),
        lockedTopics: _toStringList(json['locked_topics']),
        examScope: _toStringList(json['exam_scope']),
        completionPct: _toDouble(json['completion_pct']),
      );
}

/// A single Daily Dose question (server-graded — no answer key is exposed).
class DailyDoseQuestionDto {
  const DailyDoseQuestionDto({
    required this.id,
    required this.questionNumber,
    required this.subject,
    required this.chapter,
    required this.type,
    required this.statementHtml,
    required this.options,
  });

  final String id;
  final int questionNumber;
  final String subject;
  final String chapter;
  final String type; // MCQ | NAT
  final String statementHtml;
  final List<DailyDoseOptionDto> options;

  factory DailyDoseQuestionDto.fromJson(Map<String, dynamic> json) =>
      DailyDoseQuestionDto(
        id: json['id']?.toString() ?? '',
        questionNumber: _toInt(json['questionNumber'] ?? json['question_number']),
        subject: json['subject']?.toString() ?? '',
        chapter: json['chapter']?.toString() ?? '',
        type: json['type']?.toString() ?? 'MCQ',
        statementHtml: json['statementHtml']?.toString() ??
            json['statement_html']?.toString() ??
            '',
        options: json['options'] is List
            ? (json['options'] as List)
                .whereType<Map<String, dynamic>>()
                .map(DailyDoseOptionDto.fromJson)
                .toList()
            : const [],
      );
}

class DailyDoseOptionDto {
  const DailyDoseOptionDto({required this.key, required this.html});

  final String key;
  final String html;

  factory DailyDoseOptionDto.fromJson(Map<String, dynamic> json) =>
      DailyDoseOptionDto(
        key: json['key']?.toString() ?? '',
        html: json['html']?.toString() ?? '',
      );
}

/// GET `/api/targets/daily-dose` — the response nests under `data`.
class DailyDoseDto {
  const DailyDoseDto({
    required this.doseId,
    required this.date,
    required this.examId,
    required this.totalQuestions,
    required this.streakBonusPoints,
    required this.questions,
  });

  final String doseId;
  final String date;
  final String examId;
  final int totalQuestions;
  final int streakBonusPoints;
  final List<DailyDoseQuestionDto> questions;

  factory DailyDoseDto.fromJson(Map<String, dynamic> json) {
    final data = json['data'] is Map<String, dynamic>
        ? json['data'] as Map<String, dynamic>
        : json;
    return DailyDoseDto(
      doseId: data['doseId']?.toString() ?? data['dose_id']?.toString() ?? '',
      date: data['date']?.toString() ?? '',
      examId: data['examId']?.toString() ?? data['exam_id']?.toString() ?? '',
      totalQuestions: _toInt(data['totalQuestions'] ?? data['total_questions']),
      streakBonusPoints:
          _toInt(data['streakBonusPoints'] ?? data['streak_bonus_points']),
      questions: data['questions'] is List
          ? (data['questions'] as List)
              .whereType<Map<String, dynamic>>()
              .map(DailyDoseQuestionDto.fromJson)
              .toList()
          : const [],
    );
  }
}

/// Per-question response item for POST `/api/targets/daily-dose/submit`.
class DailyDoseResponseItem {
  const DailyDoseResponseItem({
    required this.questionId,
    this.selectedOption,
    this.numericalValue,
    this.status = 'answered',
    this.timeTaken = 45,
  });

  final String questionId;
  final String? selectedOption;
  final double? numericalValue;
  final String status;
  final int timeTaken;

  Map<String, dynamic> toJson() => {
        'questionId': questionId,
        if (selectedOption != null) 'selectedOption': selectedOption,
        if (numericalValue != null) 'numericalValue': numericalValue,
        'status': status,
        'timeTaken': timeTaken,
      };
}

/// POST `/api/targets/daily-dose/submit` — result nests under `data`.
class DailyDoseResultDto {
  const DailyDoseResultDto({
    required this.date,
    required this.attempted,
    required this.correct,
    required this.incorrect,
    required this.pointsEarned,
    required this.weeklyPointsTotal,
  });

  final String date;
  final int attempted;
  final int correct;
  final int incorrect;
  final int pointsEarned;
  final int weeklyPointsTotal;

  factory DailyDoseResultDto.fromJson(Map<String, dynamic> json) {
    final data = json['data'] is Map<String, dynamic>
        ? json['data'] as Map<String, dynamic>
        : json;
    return DailyDoseResultDto(
      date: data['date']?.toString() ?? '',
      attempted: _toInt(data['attempted']),
      correct: _toInt(data['correct']),
      incorrect: _toInt(data['incorrect']),
      pointsEarned: _toInt(data['pointsEarned'] ?? data['points_earned']),
      weeklyPointsTotal:
          _toInt(data['weeklyPointsTotal'] ?? data['weekly_points_total']),
    );
  }
}

/// One cell of GET `/api/targets/heatmap`.
class HeatmapDayDto {
  const HeatmapDayDto({
    required this.date,
    required this.solvedCount,
    required this.targetMet,
  });

  final String date;
  final int solvedCount;
  final bool targetMet;

  /// Intensity 0–4 derived from solved volume vs the daily target.
  int intensity(int dailyTarget) {
    if (targetMet) {
      final level = 1 + solvedCount ~/ (dailyTarget <= 0 ? 25 : dailyTarget);
      return level > 4 ? 4 : level;
    }
    return solvedCount > 0 ? 1 : 0;
  }

  factory HeatmapDayDto.fromJson(Map<String, dynamic> json) => HeatmapDayDto(
        date: json['date']?.toString() ?? '',
        solvedCount: _toInt(json['solvedCount'] ?? json['solved_count']),
        targetMet: json['targetMet'] == true || json['target_met'] == true,
      );
}

class MonthlyHeatmapDto {
  const MonthlyHeatmapDto({
    required this.month,
    required this.dailyTargetQuestions,
    required this.days,
    required this.longestStreak,
    required this.currentStreak,
  });

  final String month;
  final int dailyTargetQuestions;
  final List<HeatmapDayDto> days;
  final int longestStreak;
  final int currentStreak;

  factory MonthlyHeatmapDto.fromJson(Map<String, dynamic> json) =>
      MonthlyHeatmapDto(
        month: json['month']?.toString() ?? '',
        dailyTargetQuestions:
            _toInt(json['dailyTargetQuestions'] ?? json['daily_target_questions']),
        days: json['days'] is List
            ? (json['days'] as List)
                .whereType<Map<String, dynamic>>()
                .map(HeatmapDayDto.fromJson)
                .toList()
            : const [],
        longestStreak: _toInt(json['longestStreak'] ?? json['longest_streak']),
        currentStreak: _toInt(json['currentStreak'] ?? json['current_streak']),
      );
}

/// GET `/api/leaderboard/achievements`.
class LeagueStandingsDto {
  const LeagueStandingsDto({
    required this.currentLeague,
    required this.userRank,
    required this.totalCompetitors,
    required this.weeklyPoints,
    required this.nextLeagueThreshold,
    required this.topRankers,
  });

  final String currentLeague;
  final int userRank;
  final int totalCompetitors;
  final int weeklyPoints;
  final int? nextLeagueThreshold;
  final List<LeagueRankerDto> topRankers;

  int? get xpToNextLeague {
    final t = nextLeagueThreshold;
    if (t == null) return null;
    final diff = t - weeklyPoints;
    return diff < 0 ? 0 : diff;
  }

  factory LeagueStandingsDto.fromJson(Map<String, dynamic> json) =>
      LeagueStandingsDto(
        currentLeague: json['currentLeague']?.toString() ??
            json['current_league']?.toString() ??
            'Bronze',
        userRank: _toInt(json['userRank'] ?? json['user_rank']),
        totalCompetitors:
            _toInt(json['totalCompetitors'] ?? json['total_competitors']),
        weeklyPoints: _toInt(json['weeklyPoints'] ?? json['weekly_points']),
        nextLeagueThreshold: (json['nextLeagueThreshold'] ??
                    json['next_league_threshold']) ==
                null
            ? null
            : _toInt(json['nextLeagueThreshold'] ?? json['next_league_threshold']),
        topRankers: json['topRankers'] is List || json['top_rankers'] is List
            ? ((json['topRankers'] ?? json['top_rankers']) as List)
                .whereType<Map<String, dynamic>>()
                .map(LeagueRankerDto.fromJson)
                .toList()
            : const [],
      );
}

class LeagueRankerDto {
  const LeagueRankerDto({
    required this.rank,
    required this.name,
    required this.points,
  });

  final int rank;
  final String name;
  final int points;

  factory LeagueRankerDto.fromJson(Map<String, dynamic> json) =>
      LeagueRankerDto(
        rank: _toInt(json['rank']),
        name: json['name']?.toString() ?? '',
        points: _toInt(json['points']),
      );
}
