import 'package:dio/dio.dart';
import 'package:eklavya_app/core/network/api_error.dart';
import 'package:eklavya_app/core/network/api_error_mapper.dart';
import 'package:eklavya_app/core/network/api_result.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Phase 03 Task 3.1 — table-driven mapDioException & envelopes', () {
    final dioCases = <({
      String name,
      DioExceptionType dioType,
      ApiErrorType expectedType,
      String expectedCode,
    })>[
      (
        name: 'connectionTimeout -> network',
        dioType: DioExceptionType.connectionTimeout,
        expectedType: ApiErrorType.network,
        expectedCode: 'NETWORK_UNAVAILABLE',
      ),
      (
        name: 'sendTimeout -> network',
        dioType: DioExceptionType.sendTimeout,
        expectedType: ApiErrorType.network,
        expectedCode: 'NETWORK_UNAVAILABLE',
      ),
      (
        name: 'receiveTimeout -> network',
        dioType: DioExceptionType.receiveTimeout,
        expectedType: ApiErrorType.network,
        expectedCode: 'NETWORK_UNAVAILABLE',
      ),
      (
        name: 'connectionError -> network',
        dioType: DioExceptionType.connectionError,
        expectedType: ApiErrorType.network,
        expectedCode: 'NETWORK_UNAVAILABLE',
      ),
      (
        name: 'badCertificate -> network',
        dioType: DioExceptionType.badCertificate,
        expectedType: ApiErrorType.network,
        expectedCode: 'NETWORK_UNAVAILABLE',
      ),
      (
        name: 'cancel -> unknown',
        dioType: DioExceptionType.cancel,
        expectedType: ApiErrorType.unknown,
        expectedCode: 'REQUEST_CANCELLED',
      ),
    ];

    for (final c in dioCases) {
      test('maps ${c.name}', () {
        final exception = DioException(
          requestOptions: RequestOptions(path: '/api/probe'),
          type: c.dioType,
        );
        final AppError err = mapDioException(exception);
        expect(err.type, equals(c.expectedType));
        expect(err.code, equals(c.expectedCode));
      });
    }

    final statusCases = <({
      String name,
      int statusCode,
      dynamic body,
      Map<String, List<String>>? headers,
      ApiErrorType expectedType,
      String expectedCode,
      String expectedMessage,
    })>[
      (
        name: '401 unauthenticated envelope',
        statusCode: 401,
        body: {
          'error': {
            'code': 'TOKEN_EXPIRED',
            'message': 'Access token expired',
            'request_id': 'req_401',
          },
        },
        headers: null,
        expectedType: ApiErrorType.authentication,
        expectedCode: 'TOKEN_EXPIRED',
        expectedMessage: 'Access token expired',
      ),
      (
        name: '403 forbidden envelope',
        statusCode: 403,
        body: {
          'error': {
            'code': 'PARENT_ONLY',
            'message': 'Only parent accounts can access this action',
          },
        },
        headers: null,
        expectedType: ApiErrorType.authorization,
        expectedCode: 'PARENT_ONLY',
        expectedMessage: 'Only parent accounts can access this action',
      ),
      (
        name: '403 MAINTENANCE_MODE envelope',
        statusCode: 403,
        body: {
          'error': {
            'code': 'MAINTENANCE_MODE',
            'message': 'Platform undergoing scheduled maintenance',
            'request_id': 'req_maint_1',
          },
        },
        headers: null,
        expectedType: ApiErrorType.maintenanceMode,
        expectedCode: 'MAINTENANCE_MODE',
        expectedMessage: 'Platform undergoing scheduled maintenance',
      ),
      (
        name: '404 not_found envelope',
        statusCode: 404,
        body: {
          'error': {
            'code': 'CHILD_NOT_FOUND',
            'message': 'Child profile does not exist',
          },
        },
        headers: null,
        expectedType: ApiErrorType.notFound,
        expectedCode: 'CHILD_NOT_FOUND',
        expectedMessage: 'Child profile does not exist',
      ),
      (
        name: '409 conflict preserves backend error.code',
        statusCode: 409,
        body: {
          'error': {
            'code': 'SCHEDULE_ALREADY_EXISTS',
            'message': 'Active schedule exists for child',
          },
        },
        headers: null,
        expectedType: ApiErrorType.conflict,
        expectedCode: 'SCHEDULE_ALREADY_EXISTS',
        expectedMessage: 'Active schedule exists for child',
      ),
      (
        name: '422 validation carries field errors in details',
        statusCode: 422,
        body: {
          'detail': [
            {
              'loc': ['body', 'email'],
              'msg': 'invalid email address',
              'type': 'value_error.email',
            },
          ],
        },
        headers: null,
        expectedType: ApiErrorType.validation,
        expectedCode: 'VALIDATION_ERROR',
        expectedMessage: 'invalid email address',
      ),
      (
        name: '429 rate_limited parses Retry-After header',
        statusCode: 429,
        body: {
          'error': {
            'code': 'RATE_LIMITED',
            'message': 'Rate limit exceeded',
          },
        },
        headers: {
          'retry-after': ['30'],
          'x-request-id': ['req_429'],
        },
        expectedType: ApiErrorType.rateLimit,
        expectedCode: 'RATE_LIMITED',
        expectedMessage: 'Rate limit exceeded',
      ),
      (
        name: '500 server envelope',
        statusCode: 500,
        body: {
          'error': {
            'code': 'INTERNAL_FAILURE',
            'message': 'Upstream timeout',
          },
        },
        headers: null,
        expectedType: ApiErrorType.server,
        expectedCode: 'INTERNAL_FAILURE',
        expectedMessage: 'Upstream timeout',
      ),
    ];

    for (final s in statusCases) {
      test('maps HTTP ${s.name}', () {
        final req = RequestOptions(path: '/api/probe');
        final dioEx = DioException(
          requestOptions: req,
          type: DioExceptionType.badResponse,
          response: Response(
            requestOptions: req,
            statusCode: s.statusCode,
            data: s.body,
            headers: s.headers != null ? Headers.fromMap(s.headers!) : Headers(),
          ),
        );

        final err = ApiErrorMapper.mapDioException(dioEx);
        expect(err.type, equals(s.expectedType));
        expect(err.code, equals(s.expectedCode));
        expect(err.message, equals(s.expectedMessage));
        expect(err.statusCode, equals(s.statusCode));

        if (s.statusCode == 403 && s.expectedCode == 'MAINTENANCE_MODE') {
          expect(err.isMaintenanceMode, isTrue);
          expect(err.requestId, equals('req_maint_1'));
        }
        if (s.statusCode == 422) {
          expect(err.details, isA<List>());
        }
        if (s.statusCode == 429) {
          expect(err.isRateLimited, isTrue);
          expect(err.retryAfterSeconds, equals(30));
          expect(err.requestId, equals('req_429'));
        }
      });
    }

    test('ApiResult.when handles ApiSuccess and ApiFailure uniformly', () {
      const ok = ApiSuccess<int>(42);
      const fail = ApiFailure<int>(
        AppError(
          code: 'MAINTENANCE_MODE',
          message: 'Paused',
          httpStatus: 403,
          type: ApiErrorType.maintenanceMode,
        ),
      );

      final okOut = ok.when(
        success: (d) => 'ok:$d',
        failure: (e) => 'err:${e.code}',
      );
      final failOut = fail.when(
        success: (d) => 'ok:$d',
        failure: (e) => 'err:${e.code}',
      );

      expect(okOut, equals('ok:42'));
      expect(failOut, equals('err:MAINTENANCE_MODE'));
      expect(fail.errorOrNull?.isMaintenanceMode, isTrue);
    });

    test('falls back to status message when 502/504 body is raw HTML', () {
      for (final status in [502, 504]) {
        final req = RequestOptions(path: '/api/probe');
        final dioEx = DioException(
          requestOptions: req,
          type: DioExceptionType.badResponse,
          response: Response(
            requestOptions: req,
            statusCode: status,
            data: '<!DOCTYPE html><html><body><h1>$status Bad Gateway</h1></body></html>',
          ),
        );

        final err = ApiErrorMapper.mapDioException(dioEx);
        expect(err.type, equals(ApiErrorType.server));
        expect(err.statusCode, equals(status));
        expect(err.message.toLowerCase(), isNot(contains('<html')));
        expect(err.message.toLowerCase(), isNot(contains('<!doctype')));
      }
    });
  });
}
