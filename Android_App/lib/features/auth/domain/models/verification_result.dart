import 'package:flutter/foundation.dart';

/// Result returned from verification send/confirm or password reset code flows.
@immutable
class VerificationResult {
  const VerificationResult({
    required this.target,
    this.sent = false,
    this.verified = false,
    this.message,
    this.devCode,
    this.expiresInSeconds,
  });

  final String target;
  final bool sent;
  final bool verified;
  final String? message;
  final String? devCode;
  final int? expiresInSeconds;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is VerificationResult &&
          runtimeType == other.runtimeType &&
          target == other.target &&
          sent == other.sent &&
          verified == other.verified &&
          message == other.message &&
          devCode == other.devCode &&
          expiresInSeconds == other.expiresInSeconds;

  @override
  int get hashCode => Object.hash(
        target,
        sent,
        verified,
        message,
        devCode,
        expiresInSeconds,
      );
}
