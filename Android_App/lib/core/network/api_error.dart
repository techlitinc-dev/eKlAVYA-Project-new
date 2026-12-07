/// Categorized error types for network and contract failures.
enum ApiErrorType {
  authentication, // 401
  authorization,  // 403
  notFound,       // 404
  conflict,       // 409
  validation,     // 400, 422
  rateLimit,      // 429
  server,         // 500, 502, 503
  network,        // socket failure, DNS, timeout
  decode,         // schema parsing / decoding drift
  unknown,
}

/// Typed network error representation specified in Phase 04 text.md §5 & §8.
final class ApiError implements Exception {
  const ApiError({
    required this.code,
    required this.message,
    this.httpStatus = 0,
    this.type = ApiErrorType.unknown,
    this.requestId,
    this.details,
    int? statusCode,
  }) : _statusCode = statusCode ?? (httpStatus > 0 ? httpStatus : null);

  /// Positional constructor matching text.md §8: `ApiError(code, message, httpStatus, requestId)`.
  const ApiError.positional(
    this.code,
    this.message,
    this.httpStatus,
    this.requestId, {
    this.type = ApiErrorType.unknown,
    this.details,
  }) : _statusCode = httpStatus;

  /// Semantic error code (e.g. VALIDATION_ERROR, AUTHENTICATION_REQUIRED, NETWORK_UNAVAILABLE).
  final String code;

  /// User-presentable, non-null error message.
  final String message;

  /// HTTP status code (0 for transport / network failures).
  final int httpStatus;

  final int? _statusCode;

  /// Backwards-compatible getter for statusCode.
  int? get statusCode => _statusCode ?? (httpStatus > 0 ? httpStatus : null);

  /// Request ID extracted from `X-Request-Id` response header or payload.
  final String? requestId;

  /// Categorical error type for UI handling.
  final ApiErrorType type;

  /// Optional detail payload (e.g. Pydantic validation error lists).
  final dynamic details;

  bool get isAuthentication => type == ApiErrorType.authentication || httpStatus == 401;
  bool get isAuthorization => type == ApiErrorType.authorization || httpStatus == 403;
  bool get isNotFound => type == ApiErrorType.notFound || httpStatus == 404;
  bool get isValidation => type == ApiErrorType.validation || httpStatus == 400 || httpStatus == 422;
  bool get isNetwork => type == ApiErrorType.network || httpStatus == 0;

  @override
  String toString() {
    return 'ApiError(code: $code, message: $message, httpStatus: $httpStatus, requestId: $requestId)';
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ApiError &&
          runtimeType == other.runtimeType &&
          code == other.code &&
          message == other.message &&
          httpStatus == other.httpStatus &&
          requestId == other.requestId;

  @override
  int get hashCode => Object.hash(code, message, httpStatus, requestId);
}
