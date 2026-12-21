import 'package:flutter/foundation.dart';
import 'log_sanitizer.dart';

/// Log severity levels supported by [AppLogger].
enum AppLogLevel {
  debug,
  info,
  warning,
  error,
}

/// Centralized, privacy-safe application logger.
///
/// Behavior:
/// - In debug/profile builds (`kDebugMode`), emits redacted log lines prefixed
///   with `eklavya/<tag>` via `debugPrint`.
/// - In release builds (`!kDebugMode`), acts as a no-op so no internal traces,
///   tokens, API secrets, or personal data leak to device logs.
abstract final class AppLogger {
  static final RegExp _keyValueSecretPattern = RegExp(
    r'\b(password|passcode|token|refresh_token|access_token|secret|api_key|apikey|authorization|otp|credential)\b\s*[:=]\s*([^\s,;\}\]]+)',
    caseSensitive: false,
  );
  static final RegExp _razorpayKeyPattern = RegExp(
    r'rzp_(live|test)_[A-Za-z0-9]+',
    caseSensitive: false,
  );
  static final RegExp _googleKeyPattern = RegExp(r'AIza[0-9A-Za-z\-_]{10,}');
  static final RegExp _jwtPattern = RegExp(
    r'eyJ[A-Za-z0-9_\-]+\.[A-Za-z0-9_\-]+\.[A-Za-z0-9_\-]+',
  );
  static final RegExp _emailPattern = RegExp(
    r'\b[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}\b',
  );

  @visibleForTesting
  static void Function(String line)? debugPrinterOverride;

  @visibleForTesting
  static bool? isDebugOverride;

  static bool get _isDebugEnabled => isDebugOverride ?? kDebugMode;

  /// Sanitizes arbitrary text so tokens, secrets, API keys, and emails never appear in logs.
  static String sanitize(String input) {
    var redacted = LogSanitizer.sanitizeString(input);
    redacted = redacted.replaceAllMapped(
      _keyValueSecretPattern,
      (match) => '${match.group(1)}=[REDACTED]',
    );
    redacted = redacted.replaceAllMapped(
      _razorpayKeyPattern,
      (match) => 'rzp_${match.group(1)}_[REDACTED]',
    );
    redacted = redacted.replaceAll(_googleKeyPattern, '[REDACTED_API_KEY]');
    redacted = redacted.replaceAll(_jwtPattern, '[REDACTED_JWT]');
    redacted = redacted.replaceAll(_emailPattern, '[REDACTED_EMAIL]');
    return redacted;
  }

  static void debug(
    String message, {
    String tag = 'app',
    Object? error,
    StackTrace? stackTrace,
  }) {
    _log(
      AppLogLevel.debug,
      message,
      tag: tag,
      error: error,
      stackTrace: stackTrace,
    );
  }

  static void info(
    String message, {
    String tag = 'app',
    Object? error,
    StackTrace? stackTrace,
  }) {
    _log(
      AppLogLevel.info,
      message,
      tag: tag,
      error: error,
      stackTrace: stackTrace,
    );
  }

  static void warning(
    String message, {
    String tag = 'app',
    Object? error,
    StackTrace? stackTrace,
  }) {
    _log(
      AppLogLevel.warning,
      message,
      tag: tag,
      error: error,
      stackTrace: stackTrace,
    );
  }

  static void error(
    String message, {
    String tag = 'app',
    Object? error,
    StackTrace? stackTrace,
  }) {
    _log(
      AppLogLevel.error,
      message,
      tag: tag,
      error: error,
      stackTrace: stackTrace,
    );
  }

  static void _log(
    AppLogLevel level,
    String message, {
    required String tag,
    Object? error,
    StackTrace? stackTrace,
  }) {
    if (!_isDebugEnabled) {
      return;
    }

    final cleanTag = tag.trim().isEmpty ? 'app' : tag.trim();
    final buffer = StringBuffer(
      '[eklavya/$cleanTag][${level.name.toUpperCase()}] ${sanitize(message)}',
    );
    if (error != null) {
      buffer.write(' | error=${sanitize(error.toString())}');
    }
    if (stackTrace != null) {
      final stackText = sanitize(stackTrace.toString()).trimRight();
      if (stackText.isNotEmpty) {
        buffer.write('\n$stackText');
      }
    }

    final printer = debugPrinterOverride ?? debugPrint;
    printer(buffer.toString());
  }
}
