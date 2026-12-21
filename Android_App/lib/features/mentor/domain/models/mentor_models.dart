import '../../../../core/design_system/components/ai_fallback_badge.dart';
import '../../data/dtos/mentor_dtos.dart';

/// Role of a message in Hermes Socratic mentor conversations.
enum ChatMessageRole {
  user,
  mentor,
  system;

  static ChatMessageRole fromRaw(String? raw) {
    switch ((raw ?? '').toLowerCase().trim()) {
      case 'student':
      case 'user':
        return ChatMessageRole.user;
      case 'system':
        return ChatMessageRole.system;
      case 'hermes':
      case 'assistant':
      case 'mentor':
      default:
        return ChatMessageRole.mentor;
    }
  }
}

/// Domain chat message model (Task 9.2).
class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.role,
    required this.text,
    required this.createdAt,
    this.metadata = const <String, dynamic>{},
    this.isError = false,
  });

  final String id;
  final ChatMessageRole role;
  final String text;
  final DateTime createdAt;
  final Map<String, dynamic> metadata;
  final bool isError;

  bool get isMockFallback => isAiFallbackPayload(metadata);
}

/// Domain model for a persisted Hermes mentor session (Task 9.2 / F031).
class MentorSession {
  const MentorSession({
    required this.sessionId,
    required this.title,
    required this.createdAt,
    required this.language,
    this.status = 'active',
    this.messageCount = 0,
  });

  final String sessionId;
  final String title;
  final DateTime createdAt;
  final String language;
  final String status;
  final int messageCount;

  factory MentorSession.fromDto(HermesSessionDto dto, {String? savedLanguage}) {
    final parsedDate = DateTime.tryParse(dto.createdAt) ?? DateTime.now();
    return MentorSession(
      sessionId: dto.sessionId,
      title: dto.title.isNotEmpty
          ? dto.title
          : 'Session ${dto.createdAt.split('T').first}',
      createdAt: parsedDate,
      language: savedLanguage ?? dto.language ?? 'en',
      status: dto.status,
      messageCount: dto.messageCount,
    );
  }
}

/// Mastery state of a curriculum [MicroTopic].
enum MicroTopicState {
  untouched,
  learning,
  mastered,
  locked;

  static MicroTopicState fromRaw(String raw, {bool conceptWallLocked = false}) {
    if (conceptWallLocked) return MicroTopicState.locked;
    switch (raw.toUpperCase().trim()) {
      case 'LEARNING':
        return MicroTopicState.learning;
      case 'MASTERED':
        return MicroTopicState.mastered;
      case 'WALL':
      case 'LOCKED':
        return MicroTopicState.locked;
      case 'UNTOUCHED':
      default:
        return MicroTopicState.untouched;
    }
  }
}

/// Domain curriculum micro-topic (Task 9.2).
class MicroTopic {
  const MicroTopic({
    required this.id,
    required this.title,
    required this.subject,
    required this.chapter,
    required this.state,
  });

  final String id;
  final String title;
  final String subject;
  final String chapter;
  final MicroTopicState state;

  factory MicroTopic.fromDto(MentorTopicDto dto) => MicroTopic(
        id: dto.microTopicId,
        title: dto.name,
        subject: dto.subject,
        chapter: dto.chapter,
        state: MicroTopicState.fromRaw(
          dto.state,
          conceptWallLocked: dto.conceptWallLocked,
        ),
      );
}

/// Supported language option for the 11-language Hermes selector sheet (Task 9.2).
class HermesLanguageOption {
  const HermesLanguageOption({
    required this.code,
    required this.englishName,
    required this.nativeLabel,
  });

  final String code;
  final String englishName;
  final String nativeLabel;
}

/// Canonical 11-language set matching Task 9.2 & web parity.
const List<HermesLanguageOption> kHermesLanguages = <HermesLanguageOption>[
  HermesLanguageOption(code: 'en', englishName: 'English', nativeLabel: 'English'),
  HermesLanguageOption(code: 'hi', englishName: 'Hindi', nativeLabel: 'हिन्दी'),
  HermesLanguageOption(code: 'mr', englishName: 'Marathi', nativeLabel: 'मराठी'),
  HermesLanguageOption(code: 'ta', englishName: 'Tamil', nativeLabel: 'தமிழ்'),
  HermesLanguageOption(code: 'te', englishName: 'Telugu', nativeLabel: 'తెలుగు'),
  HermesLanguageOption(code: 'bn', englishName: 'Bengali', nativeLabel: 'বাংলা'),
  HermesLanguageOption(code: 'kn', englishName: 'Kannada', nativeLabel: 'ಕನ್ನಡ'),
  HermesLanguageOption(code: 'ml', englishName: 'Malayalam', nativeLabel: 'മലയാളം'),
  HermesLanguageOption(code: 'gu', englishName: 'Gujarati', nativeLabel: 'ગુજરાતી'),
  HermesLanguageOption(code: 'pa', englishName: 'Punjabi', nativeLabel: 'ਪੰਜਾਬੀ'),
  HermesLanguageOption(code: 'ur', englishName: 'Urdu', nativeLabel: 'اردو'),
];

/// Normalized daily usage & summary state from `GET /api/hermes/today`.
class HermesDailySummary {
  const HermesDailySummary({
    this.chatTurnsToday = 0,
    this.chatDailyCap = 5,
    this.plan = 'free',
    this.summaryAvailable = false,
    this.summaryText,
    this.lockedTopics = const <String>[],
  });

  final int chatTurnsToday;
  final int chatDailyCap;
  final String plan;
  final bool summaryAvailable;
  final String? summaryText;
  final List<String> lockedTopics;

  int get turnsRemaining =>
      chatDailyCap > chatTurnsToday ? chatDailyCap - chatTurnsToday : 0;

  factory HermesDailySummary.fromDto(HermesTodayDto dto) => HermesDailySummary(
        chatTurnsToday: dto.chatTurnsToday,
        chatDailyCap: dto.chatDailyCap,
        plan: dto.plan,
        summaryAvailable: dto.summaryAvailable,
        summaryText: dto.summaryText,
        lockedTopics: dto.lockedTopics,
      );
}
