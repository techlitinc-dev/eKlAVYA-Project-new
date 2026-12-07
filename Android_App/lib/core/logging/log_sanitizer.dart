/// Log sanitizer to ensure tokens, passwords, and sensitive credentials
/// are never written to device logs, consoles, or analytics.
class LogSanitizer {
  LogSanitizer._();

  static const List<String> _sensitiveKeys = [
    'password',
    'token',
    'refresh_token',
    'refreshtoken',
    'authorization',
    'secret',
    'otp',
    'credential',
    'credentials',
    'cookie',
  ];

  /// Redacts a header map, replacing any `authorization` or cookie value with `[REDACTED]`.
  static Map<String, dynamic> sanitizeHeaders(Map<String, dynamic>? headers) {
    if (headers == null) return {};
    final sanitized = <String, dynamic>{};
    for (final entry in headers.entries) {
      final keyLower = entry.key.toLowerCase();
      if (_sensitiveKeys.contains(keyLower)) {
        sanitized[entry.key] = '[REDACTED]';
      } else {
        sanitized[entry.key] = entry.value;
      }
    }
    return sanitized;
  }

  /// Recursively redacts sensitive keys from a JSON-like request/response body.
  static dynamic sanitizeBody(dynamic data) {
    if (data is Map) {
      final sanitized = <String, dynamic>{};
      for (final entry in data.entries) {
        final key = entry.key.toString();
        final keyLower = key.toLowerCase();
        if (_sensitiveKeys.any((s) => keyLower.contains(s))) {
          sanitized[key] = '[REDACTED]';
        } else {
          sanitized[key] = sanitizeBody(entry.value);
        }
      }
      return sanitized;
    } else if (data is List) {
      return data.map(sanitizeBody).toList();
    }
    return data;
  }

  /// Sanitizes a raw string, redacting Bearer tokens.
  static String sanitizeString(String text) {
    return text.replaceAllMapped(
      RegExp(r'Bearer\s+([A-Za-z0-9\-_.]+)', caseSensitive: false),
      (match) => 'Bearer [REDACTED]',
    );
  }
}

