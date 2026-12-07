import 'package:flutter/foundation.dart';

/// Immutable session representation with the 7 documented fields from Phase 01/02.
///
/// Dual-session architecture: Parent and child sessions have separate tokens,
/// are stored under separate keys, and never share or overwrite credentials.
@immutable
class Session {
  const Session({
    required this.token,
    required this.refreshToken,
    required this.actorId,
    this.displayName,
    required this.isStudent,
    required this.obtainedAtEpochMs,
    required this.expiresInSeconds,
  });

  /// Bearer access token issued by login / token refresh.
  final String token;

  /// Long-lived token used exclusively for rotation.
  final String refreshToken;

  /// Principal identifier: `parent_id` for parent, `child_id` for child.
  final String actorId;

  /// User display name from login/profile payload (never hardcoded).
  final String? displayName;

  /// True if session belongs to a student/child, false if parent.
  final bool isStudent;

  /// Timestamp (client epoch ms) when session was established or refreshed.
  final int obtainedAtEpochMs;

  /// Token validity window in seconds from the backend response.
  final int expiresInSeconds;

  /// Checks whether the token has expired relative to [nowEpochMs] (defaults to current time).
  bool isExpired([int? nowEpochMs]) {
    final now = nowEpochMs ?? DateTime.now().millisecondsSinceEpoch;
    final expiryEpochMs = obtainedAtEpochMs + (expiresInSeconds * 1000);
    return now >= expiryEpochMs;
  }

  Session copyWith({
    String? token,
    String? refreshToken,
    String? actorId,
    String? displayName,
    bool? isStudent,
    int? obtainedAtEpochMs,
    int? expiresInSeconds,
  }) {
    return Session(
      token: token ?? this.token,
      refreshToken: refreshToken ?? this.refreshToken,
      actorId: actorId ?? this.actorId,
      displayName: displayName ?? this.displayName,
      isStudent: isStudent ?? this.isStudent,
      obtainedAtEpochMs: obtainedAtEpochMs ?? this.obtainedAtEpochMs,
      expiresInSeconds: expiresInSeconds ?? this.expiresInSeconds,
    );
  }

  Map<String, dynamic> toJson() => {
        'token': token,
        'refresh_token': refreshToken,
        'actor_id': actorId,
        'display_name': displayName,
        'is_student': isStudent,
        'obtained_at': obtainedAtEpochMs,
        'expires_in': expiresInSeconds,
      };

  factory Session.fromJson(Map<String, dynamic> json) {
    return Session(
      token: json['token'] as String,
      refreshToken: json['refresh_token'] as String,
      actorId: json['actor_id'] as String,
      displayName: json['display_name'] as String?,
      isStudent: json['is_student'] as bool? ?? false,
      obtainedAtEpochMs: (json['obtained_at'] as num).toInt(),
      expiresInSeconds: (json['expires_in'] as num).toInt(),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Session &&
          runtimeType == other.runtimeType &&
          token == other.token &&
          refreshToken == other.refreshToken &&
          actorId == other.actorId &&
          displayName == other.displayName &&
          isStudent == other.isStudent &&
          obtainedAtEpochMs == other.obtainedAtEpochMs &&
          expiresInSeconds == other.expiresInSeconds;

  @override
  int get hashCode => Object.hash(
        token,
        refreshToken,
        actorId,
        displayName,
        isStudent,
        obtainedAtEpochMs,
        expiresInSeconds,
      );

  @override
  String toString() =>
      'Session(actorId: $actorId, isStudent: $isStudent, displayName: $displayName, expiresIn: $expiresInSeconds)';
}

