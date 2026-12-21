import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:eklavya_app/core/network/api_result.dart';
import 'package:eklavya_app/core/network/sse_client.dart';
import 'package:eklavya_app/features/ai_hub/data/datasources/ai_hub_remote_data_source.dart';
import 'package:eklavya_app/features/ai_hub/data/datasources/image_picker_gateway.dart';
import 'package:eklavya_app/features/ai_hub/data/dtos/ai_hub_dtos.dart';
import 'package:eklavya_app/features/ai_hub/domain/repositories/ai_hub_repository.dart';
import 'package:eklavya_app/features/ai_hub/presentation/providers/ai_hub_providers.dart';
import 'package:eklavya_app/features/ai_hub/presentation/widgets/snap_and_solve_sheet.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

class _FakePicker implements ImagePickerGateway {
  XFile? cameraResult;
  XFile? galleryResult;
  bool denyCameraPermission = false;

  @override
  Future<XFile?> pickFromCamera() async {
    if (denyCameraPermission) {
      throw const CameraPermissionDeniedException();
    }
    return cameraResult;
  }

  @override
  Future<XFile?> pickFromGallery() async => galleryResult;
}

class _FakeSettingsLauncher implements AppSettingsLauncher {
  int openCalls = 0;

  @override
  Future<bool> openAppSettings() async {
    openCalls += 1;
    return true;
  }
}

class _FakeOcrRepo implements AiHubRepository {
  Completer<ApiResult<OcrResultDto>>? pendingOcr;
  String? extractedImagePath;

  @override
  Future<ApiResult<OcrResultDto>> extractOcr({
    required File imageFile,
    String? textHint,
    String language = 'en',
  }) {
    extractedImagePath = imageFile.path;
    if (pendingOcr != null) return pendingOcr!.future;
    return Future.value(
      const ApiSuccess(
        OcrResultDto(
          ocrText: r'Find acceleration for $F = ma$',
          confidence: 0.94,
          hasEquations: true,
          detectedSubject: 'Physics',
        ),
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
  }) =>
      const Stream.empty();
}

class _FakeRemoteStream implements AiHubRemoteDataSource {
  ChatStreamRequest? lastStreamRequest;

  @override
  Future<OcrResultDto> extractOcr({
    required File imageFile,
    String? textHint,
    String language = 'en',
  }) =>
      throw UnimplementedError();

  @override
  Stream<SseEvent> streamDoubtSolver(
    ChatStreamRequest request, {
    CancelToken? cancelToken,
  }) {
    lastStreamRequest = request;
    return Stream<SseEvent>.fromIterable(const [
      SseEvent(stage: 'solution', delta: r'$$a = 5\,\text{m/s}^2$$'),
    ]);
  }

  @override
  Stream<SseEvent> streamExplanation({
    required String query,
    required String subject,
    String exam = 'jee_main',
    String language = 'en',
    String mode = 'step_by_step',
  }) =>
      streamDoubtSolver(ChatStreamRequest(query: query, subject: subject));
}

void main() {
  testWidgets(
      'pick -> OCR shimmer -> edit extracted text -> Solve hands edited query to DoubtSolverSheet',
      (tester) async {
    final picker = _FakePicker()..galleryResult = XFile('/tmp/snap_eq.jpg');
    final repo = _FakeOcrRepo()..pendingOcr = Completer<ApiResult<OcrResultDto>>();
    final remote = _FakeRemoteStream();
    final settings = _FakeSettingsLauncher();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          imagePickerGatewayProvider.overrideWithValue(picker),
          aiHubRepositoryProvider.overrideWithValue(repo),
          aiHubRemoteDataSourceProvider.overrideWithValue(remote),
          appSettingsLauncherProvider.overrideWithValue(settings),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => showSnapAndSolveSheet(context),
                child: const Text('Launch Snap'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Launch Snap'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('snap_gallery_btn')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('snap_extract_ocr_btn')));
    await tester.pump();

    // Loading shimmer shown while multipart OCR uploads.
    expect(find.byKey(const Key('snap_ocr_shimmer')), findsOneWidget);

    repo.pendingOcr!.complete(
      const ApiSuccess(
        OcrResultDto(
          ocrText: r'Find acceleration for $F = ma$',
          confidence: 0.94,
          hasEquations: true,
          detectedSubject: 'Physics',
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('snap_subject_pill')), findsOneWidget);
    expect(find.text('Physics'), findsOneWidget);
    expect(find.byKey(const Key('snap_ocr_editable_field')), findsOneWidget);

    // Edit extracted text (GAP-037 parity).
    await tester.enterText(
      find.byKey(const Key('snap_ocr_editable_field')),
      r'Find acceleration when F = 20 N and m = 4 kg',
    );
    await tester.pump();

    await tester.ensureVisible(find.byKey(const Key('snap_solve_btn')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('snap_solve_btn')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pumpAndSettle();

    // Hands off automatically into SSE DoubtSolverSheet with edited query + detected subject.
    expect(find.text('SSE Doubt Solver'), findsOneWidget);
    expect(
      remote.lastStreamRequest?.query,
      r'Find acceleration when F = 20 N and m = 4 kg',
    );
    expect(remote.lastStreamRequest?.subject, 'Physics');
    expect(find.byKey(const Key('doubt_stage_card_solution')), findsOneWidget);
  });

  testWidgets('Looks wrong? Retake resets OCR output back to picker step',
      (tester) async {
    final picker = _FakePicker()..galleryResult = XFile('/tmp/snap_retake.jpg');
    final repo = _FakeOcrRepo();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          imagePickerGatewayProvider.overrideWithValue(picker),
          aiHubRepositoryProvider.overrideWithValue(repo),
        ],
        child: const MaterialApp(home: Scaffold(body: SnapAndSolveSheet())),
      ),
    );

    await tester.tap(find.byKey(const Key('snap_gallery_btn')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('snap_extract_ocr_btn')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('snap_retake_btn')), findsOneWidget);
    await tester.tap(find.byKey(const Key('snap_retake_btn')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('snap_ocr_editable_field')), findsNothing);
    expect(find.byKey(const Key('snap_extract_ocr_btn')), findsNothing);
  });

  testWidgets('camera permission denied renders honest state and opens settings',
      (tester) async {
    final picker = _FakePicker()..denyCameraPermission = true;
    final repo = _FakeOcrRepo();
    final settings = _FakeSettingsLauncher();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          imagePickerGatewayProvider.overrideWithValue(picker),
          aiHubRepositoryProvider.overrideWithValue(repo),
          appSettingsLauncherProvider.overrideWithValue(settings),
        ],
        child: const MaterialApp(home: Scaffold(body: SnapAndSolveSheet())),
      ),
    );

    await tester.tap(find.byKey(const Key('snap_camera_btn')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('snap_permission_denied_card')), findsOneWidget);
    expect(find.text('Camera Permission Denied'), findsOneWidget);

    await tester.tap(find.byKey(const Key('snap_open_settings_btn')));
    await tester.pump();
    expect(settings.openCalls, 1);
  });

  testWidgets('rejects oversized disk image strictly above 2 MB limit',
      (tester) async {
    late File oversizedFile;
    await tester.runAsync(() async {
      final tempDir =
          await Directory.systemTemp.createTemp('eklavya_snap_test');
      oversizedFile = File('${tempDir.path}/huge.jpg');
      await oversizedFile
          .writeAsBytes(List<int>.filled(2 * 1024 * 1024 + 512, 1));
    });
    addTearDown(() async {
      await tester.runAsync(() async {
        final parent = oversizedFile.parent;
        if (await parent.exists()) {
          await parent.delete(recursive: true);
        }
      });
    });

    final picker = _FakePicker()..galleryResult = XFile(oversizedFile.path);
    final repo = _FakeOcrRepo();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          imagePickerGatewayProvider.overrideWithValue(picker),
          aiHubRepositoryProvider.overrideWithValue(repo),
        ],
        child: const MaterialApp(home: Scaffold(body: SnapAndSolveSheet())),
      ),
    );

    await tester.tap(find.byKey(const Key('snap_gallery_btn')));
    await tester.pumpAndSettle();

    expect(find.textContaining('exceeds the 2 MB JPEG limit'), findsOneWidget);
    expect(find.byKey(const Key('snap_extract_ocr_btn')), findsNothing);
  });
}
