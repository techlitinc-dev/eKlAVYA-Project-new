/// Represents the operational role and isolation scope of an active session.
enum Role {
  parent,
  child;

  /// Canonical alias matching backend/spec `'student'` terminology.
  static const Role student = Role.child;

  bool get isParent => this == Role.parent;
  bool get isChild => this == Role.child;
  bool get isStudent => this == Role.child;

  /// Role-isolated key prefix for [FlutterSecureStorage].
  String get storagePrefix => switch (this) {
        Role.parent => 'parent_session',
        Role.child => 'child_session',
      };

  /// Parses a role string (`'parent'`, `'child'`, or `'student'`).
  static Role? tryParse(String? raw) {
    if (raw == null) return null;
    return switch (raw.trim().toLowerCase()) {
      'parent' => Role.parent,
      'child' || 'student' => Role.child,
      _ => null,
    };
  }
}

/// Backward-compatible alias for [Role].
typedef SessionScope = Role;
