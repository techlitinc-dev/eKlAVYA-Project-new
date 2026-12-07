/// Represents the operational role and isolation scope of an active session.
enum Role {
  parent,
  child;

  bool get isParent => this == Role.parent;
  bool get isChild => this == Role.child;

  /// Role-isolated key prefix for [FlutterSecureStorage].
  String get storagePrefix => switch (this) {
        Role.parent => 'parent_session',
        Role.child => 'child_session',
      };
}

/// Backward-compatible alias for [Role].
typedef SessionScope = Role;
