import 'package:flutter/foundation.dart';
import '../../../../core/session/session_scope.dart';

/// Authenticated or newly registered account summary in the domain layer.
@immutable
class AuthUser {
  const AuthUser({
    required this.id,
    required this.role,
    this.name,
    this.email,
    this.phone,
    this.verificationRequired = false,
    this.emailVerified = false,
    this.phoneVerified = false,
  });

  final String id;
  final Role role;
  final String? name;
  final String? email;
  final String? phone;
  final bool verificationRequired;
  final bool emailVerified;
  final bool phoneVerified;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AuthUser &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          role == other.role &&
          name == other.name &&
          email == other.email &&
          phone == other.phone &&
          verificationRequired == other.verificationRequired &&
          emailVerified == other.emailVerified &&
          phoneVerified == other.phoneVerified;

  @override
  int get hashCode => Object.hash(
        id,
        role,
        name,
        email,
        phone,
        verificationRequired,
        emailVerified,
        phoneVerified,
      );
}
