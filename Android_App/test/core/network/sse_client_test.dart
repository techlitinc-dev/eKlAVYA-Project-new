import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:eklavya_app/core/network/api_error.dart';
import 'package:eklavya_app/core/network/sse_client.dart';
import 'package:flutter_test/flutter_test.dart';

class _StreamHttpAdapter implements HttpClientAdapter {
  _StreamHttpAdapter(this._onFetch);

  final Future<ResponseBody> Function(RequestOptions options) _onFetch;

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) =>
      _onFetch(options);
}

void main() {
  group('SseClient', () {
    test('parses fragmented UTF-8 chunks across partial data: lines and stops at [DONE]',
        () async {
      final controller = StreamController<Uint8List>();
      final dio = Dio(BaseOptions(baseUrl: 'http://localhost'))
        ..httpClientAdapter = _StreamHttpAdapter((_) async {
          scheduleMicrotask(() {
            controller.add(utf8.encode('data: {"stage":"analy'));
            controller.add(utf8.encode('zing","delta":"Step 1"}\n\n'));
            controller.add(utf8.encode('data: {"stage":"reasoning","delta":" Step 2","mock":true}\r\n'));
            controller.add(utf8.encode(r'data: {"stage":"solution","delta":" $$F=ma$$"}' '\n'));
            controller.add(utf8.encode('data: [DONE]\n'));
            controller.add(utf8.encode('data: {"stage":"solution","delta":" SHOULD_BE_IGNORED"}\n'));
            unawaited(controller.close());
          });
          return ResponseBody(
            controller.stream,
            200,
            headers: {
              Headers.contentTypeHeader: ['text/event-stream'],
            },
          );
        });

      final events = await SseClient(dio: dio)
          .streamEvents(path: '/api/ai-hub/chat/stream', body: const {'query': 'F=ma'})
          .toList();

      expect(events, hasLength(3));
      expect(events[0].stage, 'analyzing');
      expect(events[0].delta, 'Step 1');
      expect(events[0].mock, isFalse);
      expect(events[1].stage, 'reasoning');
      expect(events[1].mock, isTrue);
      expect(events[2].stage, 'solution');
      expect(events[2].delta, r' $$F=ma$$');
    });

    test('maps mid-stream error event frame to AppError', () async {
      final controller = StreamController<Uint8List>();
      final dio = Dio(BaseOptions(baseUrl: 'http://localhost'))
        ..httpClientAdapter = _StreamHttpAdapter((_) async {
          scheduleMicrotask(() {
            controller.add(utf8.encode('data: {"stage":"analyzing","delta":"Reading..."}\n\n'));
            controller.add(utf8.encode('data: {"stage":"error","error":"Gemini upstream timeout"}\n\n'));
            unawaited(controller.close());
          });
          return ResponseBody(
            controller.stream,
            200,
            headers: {
              Headers.contentTypeHeader: ['text/event-stream'],
            },
          );
        });

      final emitted = <SseEvent>[];
      Object? caught;
      try {
        await for (final ev in SseClient(dio: dio).streamEvents(
          path: '/api/ai-hub/chat/stream',
          body: const {'query': 'Gauss law'},
        )) {
          emitted.add(ev);
        }
      } catch (e) {
        caught = e;
      }

      expect(emitted, hasLength(1));
      expect(caught, isA<AppError>());
      expect((caught as AppError).code, 'AI_PROVIDER_ERROR');
      expect(caught.message, contains('Gemini upstream timeout'));
    });

    test('maps HTTP 503 preflight failure to AppError before streaming', () async {
      final dio = Dio(BaseOptions(baseUrl: 'http://localhost'))
        ..httpClientAdapter = _StreamHttpAdapter((options) async {
          throw DioException(
            requestOptions: options,
            type: DioExceptionType.badResponse,
            response: Response<dynamic>(
              requestOptions: options,
              statusCode: 503,
              data: {'detail': 'AI provider unconfigured'},
            ),
          );
        });

      await expectLater(
        () => SseClient(dio: dio)
            .streamEvents(path: '/api/ai-hub/chat/stream', body: const {'query': 'x'})
            .toList(),
        throwsA(isA<AppError>()),
      );
    });
  });
}
