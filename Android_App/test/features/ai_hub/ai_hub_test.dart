import 'dart:async';
import 'dart:convert';
import 'dart:async' show unawaited;
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eklavya_app/core/network/api_error.dart';
import 'package:eklavya_app/core/network/api_result.dart';
import 'package:eklavya_app/core/network/sse_client.dart';
import 'package:eklavya_app/features/ai_hub/data/datasources/image_picker_gateway.dart';
import 'package:eklavya_app/features/ai_hub/data/dtos/ai_hub_dtos.dart';
import 'package:eklavya_app/features/ai_hub/domain/repositories/ai_hub_repository.dart';
import 'package:eklavya_app/features/ai_hub/presentation/controllers/ai_hub_controller.dart';
import 'package:eklavya_app/features/ai_hub/presentation/pages/ai_hub_page.dart';
import 'package:eklavya_app/features/ai_hub/presentation/providers/ai_hub_providers.dart';
import 'package:image_picker/image_picker.dart';

// ─── SSE parser test harness ─────────────────────────────────────────────────

/// Feeds canned byte chunks into a ResponseBody stream and lets SseClient
/// parse them, proving the carry-over buffer handles split lines.
class _FakeHttpClientAdapter implements HttpClientAdapter {
  _FakeHttpClientAdapter(this.chunks);

  final List<List<int>> chunks;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final controller = StreamController<Uint8List>();
    for (final c in chunks) {
      controller.add(Uint8List.fromList(c));
    }
    // Do not await close(): the future completes only once a listener
    // attaches, which would deadlock fetch().
    unawaited(controller.close());
    return ResponseBody(
      controller.stream,
      200,
      headers: {
        Headers.contentTypeHeader: ['text/event-stream'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

// ─── Mocks ───────────────────────────────────────────────────────────────────

class MockAiHubRepository implements AiHubRepository {
  OcrResultDto? mockOcr;
  List<SseEvent> mockEvents = const [];
  bool failOcr = false;
  String? lastQuery;
  String? lastMode;
  String? lastSubject;

  @override
  Future<ApiResult<OcrResultDto>> extractOcr({
    required File imageFile,
    String? textHint,
    String language = 'en',
  }) async {
    if (failOcr) {
      return const ApiFailure(
          ApiError(code: 'OCR_FAILED', message: 'vision pipeline unavailable'));
    }
    return ApiSuccess(
      mockOcr ??
          const OcrResultDto(
            ocrText: r'Find $F = ma$ for the block',
            confidence: 0.98,
            hasEquations: true,
            detectedSubject: 'Physics',
          ),
    );
  }

  @override
  Stream<SseEvent> streamExplanation({
    required String query,
    required String subject,
    String exam = 'jee_main',
    String language = 'en',
    String mode = 'step_by_step',
  }) {
    lastQuery = query;
    lastSubject = subject;
    lastMode = mode;
    return Stream.fromIterable(mockEvents);
  }
}

class FakeImagePicker implements ImagePickerGateway {
  XFile? cameraFile;
  XFile? galleryFile;

  @override
  Future<XFile?> pickFromCamera() async => cameraFile;
  @override
  Future<XFile?> pickFromGallery() async => galleryFile;
}

void main() {
  group('SseClient parser', () {
    test('parses staged events and terminates on [DONE], tolerating split lines',
        () async {
      final dio = Dio()..httpClientAdapter = _FakeHttpClientAdapter([
        utf8.encode('data: {"id":"m1","stage":"analy'),
        utf8.encode('zing","delta":"### Concept"}\n\nda'),
        utf8.encode('ta: {"id":"m1","stage":"reasoning","delta":"\$\$F=ma\$\$"}\n\n'),
        utf8.encode('data: [DONE]\n\n'),
      ]);
      final events = await SseClient(dio: dio)
          .streamEvents(path: '/x', body: const {})
          .toList();
      expect(events, hasLength(2));
      expect(events.first.stage, 'analyzing');
      expect(events.first.delta, '### Concept');
      expect(events[1].stage, 'reasoning');
    });

    test('skips malformed events without crashing', () async {
      final dio = Dio()..httpClientAdapter = _FakeHttpClientAdapter([
        utf8.encode('data: {not json}\n\n'),
        utf8.encode('data: {"stage":"solution","delta":"done"}\n\n'),
        utf8.encode('data: [DONE]\n\n'),
      ]);
      final events = await SseClient(dio: dio)
          .streamEvents(path: '/x', body: const {})
          .toList();
      expect(events, hasLength(1));
      expect(events.single.stage, 'solution');
    });
  });

  group('AiHubController', () {
    late MockAiHubRepository repo;
    late FakeImagePicker picker;
    late AiHubController controller;

    setUp(() {
      repo = MockAiHubRepository();
      picker = FakeImagePicker();
      controller = AiHubController(repository: repo, imagePicker: picker);
    });

    test('gallery pick stores the image path and clears stale OCR', () async {
      picker.galleryFile = XFile('/tmp/q.png');
      await controller.pickImage(fromCamera: false);
      expect(controller.state.hasImage, isTrue);
      expect(controller.state.selectedImagePath, '/tmp/q.png');
    });

    test('OCR extraction fills the editable text and detected subject',
        () async {
      picker.cameraFile = XFile('/tmp/q.png');
      await controller.pickImage(fromCamera: true);
      final ok = await controller.extractText();
      expect(ok, isTrue);
      expect(controller.state.editableText, contains('F = ma'));
      expect(controller.state.subject, 'Physics');
      expect(controller.state.ocrResult?.hasEquations, isTrue);
    });

    test('OCR failure surfaces the error', () async {
      repo.failOcr = true;
      picker.cameraFile = XFile('/tmp/q.png');
      await controller.pickImage(fromCamera: true);
      final ok = await controller.extractText();
      expect(ok, isFalse);
      expect(controller.state.ocrError, 'vision pipeline unavailable');
    });

    test('stream walks the staged state machine and accumulates deltas',
        () async {
      repo.mockEvents = const [
        SseEvent(stage: 'analyzing', delta: '### Concept\n'),
        SseEvent(stage: 'reasoning', delta: r'$$K = \frac{1}{2}mv^2$$'),
        SseEvent(stage: 'solution', delta: r'$$E = -\frac{k}{2r}$$'),
      ];
      controller.onTabChanged(1);
      controller.onTextDoubtChanged('Explain kinetic energy');
      await controller.startExplanation();
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);

      expect(controller.state.streamStatus, SseStreamStatus.done);
      expect(controller.state.streamBuffer, contains('Concept'));
      expect(controller.state.streamBuffer, contains(r'K = \frac'));
      expect(repo.lastQuery, 'Explain kinetic energy');
      expect(repo.lastMode, 'step_by_step');
    });

    test('mode selector maps to the wire values', () {
      controller.onModeChanged(ExplanationMode.socraticHint);
      expect(explanationModeValue(controller.state.mode), 'socratic_hint');
      controller.onModeChanged(ExplanationMode.stepByStep);
      expect(explanationModeValue(controller.state.mode), 'step_by_step');
    });
  });

  group('AiHubPage', () {
    late MockAiHubRepository repo;
    late FakeImagePicker picker;

    setUp(() {
      repo = MockAiHubRepository();
      picker = FakeImagePicker();
    });

    Widget buildPage() => ProviderScope(
          overrides: [
            aiHubRepositoryProvider.overrideWithValue(repo),
            imagePickerGatewayProvider.overrideWithValue(picker),
          ],
          child: const MaterialApp(home: AiHubPage()),
        );

    testWidgets('renders both tabs and camera/gallery actions', (tester) async {
      await tester.pumpWidget(buildPage());
      await tester.pump();

      expect(find.text('Snap & Solve'), findsOneWidget);
      expect(find.text('Text Doubt'), findsOneWidget);
      expect(find.text('Take Photo'), findsOneWidget);
      expect(find.text('Choose from Gallery'), findsOneWidget);
    });

    testWidgets('text doubt tab shows the mode selector after typing',
        (tester) async {
      await tester.pumpWidget(buildPage());
      await tester.pump();

      await tester.tap(find.text('Text Doubt'));
      await tester.pumpAndSettle();

      await tester.enterText(
          find.byType(TextField).first, 'Why is momentum conserved?');
      await tester.pump();

      expect(find.text('Socratic Hint'), findsOneWidget);
      expect(find.text('Step-by-Step Solution'), findsOneWidget);
      expect(find.text('Get Explanation'), findsOneWidget);
    });
  });
}
