import 'package:flutter/foundation.dart';
import 'session_scope.dart';

/// Immutable session representation with the documented fields from Phase 01/03.
///
/// Dual-session architecture: Parent and student/child sessions have separate
/// tokens, are stored under separate keys, and never share or overwrite credentials.
@immutable
class Session {
  const Session({
    required this.token,
    required this.refreshToken,
    required this.actorId,
    this.displayName,
    this.email,
    this.linkedParentId,
    required this.isStudent,
    required this.obtainedAtEpochMs,
    required this.expiresInSeconds,
  });

  /// Bearer access token issued by login / token refresh.
  final String token;

  /// Long-lived token used exclusively for rotation.
  final String refreshToken;

  /// Principal identifier: `parent_id` for parent, `child_id` for student/child.
  final String actorId;

  /// User display name from login/profile payload (never hardcoded).
  final String? displayName;

  /// Optional email address when available on the authenticated account.
  final String? email;

  /// Linked parent identifier stored on student sessions (`LoginResponse.parent_id`).
  final String? linkedParentId;

  /// True if session belongs to a student/child, false if parent.
  final bool isStudent;

  /// Timestamp (client epoch ms) when session was established or refreshed.
  final int obtainedAtEpochMs;

  /// Token validity window in seconds from the backend response.
  final int expiresInSeconds;

  /// Operational role associated with this session.
  Role get role => isStudent ? Role.child : Role.parent;

  /// Parent identifier when authenticated as a parent.
  String? get parentId => isStudent ? null : actorId;

  /// Student/child identifier when authenticated as a student.
  String? get childId => isStudent ? actorId : null;

  /// Convenience alias for [displayName].
  String? get name => displayName;

  /// Computed expiry timestamp in UTC/local epoch terms.
  DateTime get expiresAt => DateTime.fromMillisecondsSinceEpoch(
        obtainedAtEpochMs + (expiresInSeconds * 1000),
      );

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
    String? email,
    String? linkedParentId,
    bool? isStudent,
    int? obtainedAtEpochMs,
    int? expiresInSeconds,
  }) {
    return Session(
      token: token ?? this.token,
      refreshToken: refreshToken ?? this.refreshToken,
      actorId: actorId ?? this.actorId,
      displayName: displayName ?? this.displayName,
      email: email ?? this.email,
      linkedParentId: linkedParentId ?? this.linkedParentId,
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
        if (email != null) 'email': email,
        if (linkedParentId != null) 'linked_parent_id': linkedParentId,
        'is_student': isStudent,
        'role': isStudent ? 'student' : 'parent',
        if (!isStudent) 'parent_id': actorId else 'child_id': actorId,
        'obtained_at': obtainedAtEpochMs,
        'expires_in': expiresInSeconds,
        'expires_at': expiresAt.toIso8601String(),
      };

  factory Session.fromJson(Map<String, dynamic> json) {
    final parsedRole = Role.tryParse(json['role'] as String?);
    final bool student = json['is_student'] as bool? ??
        (parsedRole != null ? parsedRole.isChild : false);
    final String resolvedActorId = (json['actor_id'] as String?) ??
        (student
            ? (json['child_id'] as String?)
            : (json['parent_id'] as String?)) ??
        '';

    final int? obtainedAt = (json['obtained_at'] as num?)?.toInt();
    final int? expiresIn = (json['expires_in'] as num?)?.toInt();
    final DateTime? parsedExpiresAt = json['expires_at'] is String
        ? DateTime.tryParse(json['expires_at'] as String)
        : null;

    final int resolvedObtainedAt =
        obtainedAt ?? DateTime.now().millisecondsSinceEpoch;
    final int resolvedExpiresIn = expiresIn ??
        (parsedExpiresAt != null
            ? parsedExpiresAt
                .difference(
                  DateTime.fromMillisecondsSinceEpoch(resolvedObtainedAt),
                )
                .inSeconds
                .clamp(0, 1 << 30)
            : 0);

    return Session(
      token: json['token'] as String,
      refreshToken: json['refresh_token'] as String,
      actorId: resolvedActorId,
      displayName:
          (json['display_name'] as String?) ?? (json['name'] as String?),
      email: json['email'] as String?,
      linkedParentId: (json['linked_parent_id'] as String?) ??
          (student ? (json['parent_id'] as String?) : null),
      isStudent: student,
      obtainedAtEpochMs: resolvedObtainedAt,
      expiresInSeconds: resolvedExpiresIn,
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
          email == other.email &&
          linkedParentId == other.linkedParentId &&
          isStudent == other.isStudent &&
          obtainedAtEpochMs == other.obtainedAtEpochMs &&
          expiresInSeconds == other.expiresInSeconds;

  @override
  int get hashCode => Object.hash(
        token,
        refreshToken,
        actorId,
        displayName,
        email,
        linkedParentId,
        isStudent,
        obtainedAtEpochMs,
        expiresInSeconds,
      );

  @override
  String toString() =>
      'Session(actorId: $actorId, isStudent: $isStudent, displayName: $displayName, expiresIn: $expiresInSeconds)';
}
