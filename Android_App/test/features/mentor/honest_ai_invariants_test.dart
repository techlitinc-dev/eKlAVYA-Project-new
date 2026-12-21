import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:eklavya_app/core/design_system/components/ai_fallback_badge.dart';
import 'package:eklavya_app/core/design_system/components/glass_button.dart';
import 'package:eklavya_app/core/network/api_error.dart';
import 'package:eklavya_app/core/network/api_result.dart';
import 'package:eklavya_app/core/network/sse_client.dart';
import 'package:eklavya_app/features/ai_hub/data/datasources/ai_hub_remote_data_source.dart';
import 'package:eklavya_app/features/ai_hub/data/datasources/image_picker_gateway.dart';
import 'package:eklavya_app/features/ai_hub/data/dtos/ai_hub_dtos.dart';
import 'package:eklavya_app/features/ai_hub/domain/repositories/ai_hub_repository.dart';
import 'package:eklavya_app/features/ai_hub/presentation/pages/ai_hub_page.dart';
import 'package:eklavya_app/features/ai_hub/presentation/providers/ai_hub_providers.dart';
import 'package:eklavya_app/features/ai_hub/presentation/widgets/doubt_solver_sheet.dart';
import 'package:eklavya_app/features/mentor/data/datasources/mentor_remote_data_source.dart';
import 'package:eklavya_app/features/mentor/data/dtos/mentor_dtos.dart';
import 'package:eklavya_app/features/mentor/domain/repositories/mentor_repository.dart';
import 'package:eklavya_app/features/mentor/presentation/pages/hermes_mentor_page.dart';
import 'package:eklavya_app/features/mentor/presentation/providers/mentor_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

class _HonestMentorRepo implements MentorRepository {
  int sendCount = 0;
  bool failNextSend = false;

  @override
  Future<ApiResult<List<MentorTopicDto>>> getTopics({String? exam}) async =>
      const ApiSuccess([]);

  @override
  Future<ApiResult<MentorProgressDto>> getProgress() async => const ApiSuccess(
        MentorProgressDto(
          childId: 'c1',
          examScope: ['JEE_MAIN'],
          totalInScope: 0,
          counts: {},
          completionPct: 0,
          lockedTopics: [],
        ),
      );

  @override
  Future<ApiResult<MentorChatResponseDto>> sendChat(
    MentorChatRequest request,
  ) async {
    sendCount += 1;
    if (failNextSend) {
      failNextSend = false;
      return const ApiFailure(
        ApiError(
          code: 'SERVICE_UNAVAILABLE',
          message: 'Upstream provider timeout',
          httpStatus: 503,
        ),
      );
    }
    return ApiSuccess(
      MentorChatResponseDto.fromJson(const {
        'message_id': 'm_fallback',
        'session_id': 's_1',
        'answer': 'Fallback response explanation.',
        'language': 'en',
        'tokens_used': 12,
        'provider_status': 'fallback',
      }),
    );
  }

  @override
  Future<ApiResult<MasteryQuizIssueResponseDto>> issueMasteryQuiz({
    required String microTopicId,
    int count = 5,
  }) =>
      throw UnimplementedError();

  @override
  Future<ApiResult<MasteryQuizSubmitResponseDto>> submitMasteryQuiz({
    required String attemptId,
    required Map<String, String?> answers,
  }) =>
      throw UnimplementedError();

  @override
  Future<ApiResult<MentorQuizResultDto>> submitQuizAttempt(
    MentorQuizAttemptRequest request,
  ) =>
      throw UnimplementedError();
}

class _NoopRemote implements MentorRemoteDataSource {
  @override
  Future<List<MentorTopicDto>> getTopics({String? exam}) async => const [];
  @override
  Future<MentorProgressDto> getProgress() => throw UnimplementedError();
  @override
  Future<MentorChatResponseDto> sendChat(MentorChatRequest request) =>
      throw UnimplementedError();
  @override
  Future<MasteryQuizIssueResponseDto> issueMasteryQuiz({
    required String microTopicId,
    int count = 5,
  }) =>
      throw UnimplementedError();
  @override
  Future<MasteryQuizSubmitResponseDto> submitMasteryQuiz({
    required String attemptId,
    required Map<String, String?> answers,
  }) =>
      throw UnimplementedError();
  @override
  Future<MentorQuizResultDto> submitQuizAttempt(
    MentorQuizAttemptRequest request,
  ) =>
      throw UnimplementedError();
  @override
  Stream<DoubtSseChunkDto> streamDoubtSolution({
    required String query,
    required String subject,
    String exam = 'jee_main',
    String language = 'en',
    String mode = 'step_by_step',
  }) =>
      const Stream.empty();
}

class _HonestAiHubRepo implements AiHubRepository {
  bool failStreamOnce = true;
  int streamCalls = 0;

  @override
  Future<ApiResult<OcrResultDto>> extractOcr({
    required File imageFile,
    String? textHint,
    String language = 'en',
  }) async =>
      ApiSuccess(
        OcrResultDto.fromJson(const {
          'ocrText': r'Find $x$',
          'confidence': 0.88,
          'hasEquations': true,
          'detectedSubject': 'Maths',
          'provider_status': 'mock',
        }),
      );

  @override
  Stream<SseEvent> streamExplanation({
    required String query,
    required String subject,
    String exam = 'jee_main',
    String language = 'en',
    String mode = 'step_by_step',
  }) {
    streamCalls += 1;
    if (failStreamOnce) {
      failStreamOnce = false;
      return Stream<SseEvent>.error(
        const AppError(
          code: 'AI_PROVIDER_ERROR',
          message: 'Provider offline (503)',
          httpStatus: 503,
        ),
      );
    }
    return Stream<SseEvent>.fromIterable(const [
      SseEvent(stage: 'solution', delta: 'Fallback SSE step.', mock: true),
    ]);
  }
}

class _HonestAiRemote implements AiHubRemoteDataSource {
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
  }) =>
      Stream<SseEvent>.fromIterable(const [
        SseEvent(stage: 'solution', delta: 'Degraded answer.', mock: true),
      ]);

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

class _NoopPicker implements ImagePickerGateway {
  @override
  Future<XFile?> pickFromCamera() async => null;
  @override
  Future<XFile?> pickFromGallery() async => XFile('/tmp/ocr_fallback.jpg');
}

void main() {
  test('isAiFallbackPayload recognizes mock, fallback, and provider_status flags', () {
    expect(isAiFallbackPayload({'mock': true}), isTrue);
    expect(isAiFallbackPayload({'fallback': true}), isTrue);
    expect(isAiFallbackPayload({'provider_status': 'fallback'}), isTrue);
    expect(isAiFallbackPayload({'providerStatus': 'degraded'}), isTrue);
    expect(
      isAiFallbackPayload({
        'metadata': {'provider_status': 'mock'},
      }),
      isTrue,
    );
    expect(
      isAiFallbackPayload({'mock': false, 'provider_status': 'live'}),
      isFalse,
    );
  });

  testWidgets(
      'HermesMentorPage never auto-retries silently, offers explicit Retry, and renders AI fallback badge',
      (tester) async {
    final repo = _HonestMentorRepo()..failNextSend = true;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          mentorRepositoryProvider.overrideWithValue(repo),
          mentorRemoteDataSourceProvider.overrideWithValue(_NoopRemote()),
        ],
        child: const MaterialApp(home: HermesMentorPage()),
      ),
    );
    await tester.pump();

    await tester.enterText(find.byType(TextField), 'What is Gauss law?');
    await tester.tap(find.text('Ask'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    // Errors never auto-retry silently (>1 attempt prohibited); Retry button shown.
    expect(repo.sendCount, 1);
    expect(find.byKey(const Key('mentor_error_bubble')), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);

    // Tapping Retry explicitly resends and flags fallback response honestly.
    await tester.tap(find.text('Retry'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(repo.sendCount, 2);
    expect(find.byType(AiFallbackBadge), findsOneWidget);
    expect(find.text('AI fallback'), findsOneWidget);
  });

  testWidgets(
      'DoubtSolverSheet renders AI fallback badge on flagged SSE stream payloads',
      (tester) async {
    final remote = _HonestAiRemote();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          aiHubRemoteDataSourceProvider.overrideWithValue(remote),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: DoubtSolverSheet(
              initialQuery: 'Derive work-energy theorem',
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.byKey(const Key('doubt_solver_action_btn')));
    await tester.pumpAndSettle();

    expect(find.byType(AiFallbackBadge), findsOneWidget);
    expect(find.text('AI fallback'), findsOneWidget);
  });

  testWidgets(
      'AiHubPage exposes Retry on stream error and renders AI fallback badge on flagged OCR & stream responses',
      (tester) async {
    final repo = _HonestAiHubRepo();
    final picker = _NoopPicker();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          aiHubRepositoryProvider.overrideWithValue(repo),
          imagePickerGatewayProvider.overrideWithValue(picker),
        ],
        child: const MaterialApp(home: AiHubPage()),
      ),
    );

    // 1. OCR fallback payload renders AI fallback badge.
    await tester.tap(find.text('Choose from Gallery'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Extract Text (Vision OCR)'));
    await tester.pumpAndSettle();

    expect(find.byType(AiFallbackBadge), findsOneWidget);
    expect(find.text('AI fallback'), findsOneWidget);

    // 2. First stream fails -> Retry offered; Retry succeeds with fallback badge.
    await tester.tap(find.text('Get Explanation'));
    await tester.pumpAndSettle();

    expect(find.text('Stream failed'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);

    final retryFinder = find.widgetWithText(GlassButton, 'Retry');
    await tester.ensureVisible(retryFinder);
    await tester.pumpAndSettle();
    await tester.tap(retryFinder);
    await tester.pumpAndSettle();

    expect(repo.streamCalls, 2);
    expect(find.textContaining('Fallback SSE step.'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(SseStreamViewer),
        matching: find.byType(AiFallbackBadge),
      ),
      findsOneWidget,
    );
  });
}
