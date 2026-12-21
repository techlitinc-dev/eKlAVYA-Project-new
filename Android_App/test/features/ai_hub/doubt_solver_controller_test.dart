import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:eklavya_app/core/network/api_error.dart';
import 'package:eklavya_app/core/network/sse_client.dart';
import 'package:eklavya_app/features/ai_hub/data/datasources/ai_hub_remote_data_source.dart';
import 'package:eklavya_app/features/ai_hub/data/dtos/ai_hub_dtos.dart';
import 'package:eklavya_app/features/ai_hub/presentation/controllers/doubt_solver_controller.dart';
import 'package:eklavya_app/features/ai_hub/presentation/providers/ai_hub_providers.dart';
import 'package:eklavya_app/features/ai_hub/presentation/widgets/doubt_solver_sheet.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _FakeAiHubRemoteDataSource implements AiHubRemoteDataSource {
  StreamController<SseEvent>? streamController;
  CancelToken? lastCancelToken;
  ChatStreamRequest? lastRequest;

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
    lastRequest = request;
    lastCancelToken = cancelToken;
    streamController = StreamController<SseEvent>();
    return streamController!.stream;
  }

  Future<void> closeStream() async {
    await streamController?.close();
    streamController = null;
  }

  @override
  Stream<SseEvent> streamExplanation({
    required String query,
    required String subject,
    String exam = 'jee_main',
    String language = 'en',
    String mode = 'step_by_step',
  }) =>
      streamDoubtSolver(
        ChatStreamRequest(
          query: query,
          subject: subject,
          exam: exam,
          language: language,
          mode: mode,
        ),
      );
}

void main() {
  group('DoubtSolverController', () {
    test('walks analyzing -> reasoning -> solution -> done with per-stage buffers',
        () async {
      final remote = _FakeAiHubRemoteDataSource();
      final controller = DoubtSolverController(remoteDataSource: remote);

      await controller.start(query: 'Solve x^2 = 4', subject: 'Maths');
      expect(controller.state.stage, DoubtSolverStage.analyzing);
      expect(controller.state.isStreaming, isTrue);
      expect(remote.lastRequest?.query, 'Solve x^2 = 4');

      remote.streamController!.add(
        const SseEvent(stage: 'analyzing', delta: 'Identify quadratic form.'),
      );
      await Future<void>.delayed(Duration.zero);
      expect(controller.state.bufferFor('analyzing'), 'Identify quadratic form.');

      remote.streamController!.add(
        const SseEvent(stage: 'reasoning', delta: 'Take square roots.'),
      );
      await Future<void>.delayed(Duration.zero);
      expect(controller.state.stage, DoubtSolverStage.reasoning);
      expect(controller.state.completedStages, contains('analyzing'));
      expect(controller.state.bufferFor('reasoning'), 'Take square roots.');

      remote.streamController!.add(
        const SseEvent(stage: 'solution', delta: r'$$x = \pm 2$$', mock: true),
      );
      await Future<void>.delayed(Duration.zero);
      expect(controller.state.stage, DoubtSolverStage.solution);
      expect(controller.state.completedStages, containsAll(['analyzing', 'reasoning']));
      expect(controller.state.isMockFallback, isTrue);

      await remote.streamController!.close();
      await Future<void>.delayed(Duration.zero);
      expect(controller.state.stage, DoubtSolverStage.done);
      expect(
        controller.state.completedStages,
        containsAll(['analyzing', 'reasoning', 'solution']),
      );
      expect(controller.state.finalAnswer, r'$$x = \pm 2$$');
    });

    test('cancel cancels subscription and CancelToken cleanly without partial leakage',
        () async {
      final remote = _FakeAiHubRemoteDataSource();
      final controller = DoubtSolverController(remoteDataSource: remote);

      await controller.start(query: 'Prove Pythagoras');
      final token = remote.lastCancelToken!;
      expect(token.isCancelled, isFalse);

      await controller.cancel();
      expect(token.isCancelled, isTrue);
      expect(controller.state.stage, DoubtSolverStage.cancelled);
      expect(controller.state.isStreaming, isFalse);
      await remote.closeStream();
    });

    test('surfaces AppError cleanly without fabricating answer on failure',
        () async {
      final remote = _FakeAiHubRemoteDataSource();
      final controller = DoubtSolverController(remoteDataSource: remote);

      await controller.start(query: 'Thermodynamics entropy');
      remote.streamController!.addError(
        const AppError(
          code: 'AI_PROVIDER_ERROR',
          message: 'Upstream LLM provider unavailable (503)',
          httpStatus: 503,
          type: ApiErrorType.server,
        ),
      );
      await Future<void>.delayed(Duration.zero);

      expect(controller.state.stage, DoubtSolverStage.error);
      expect(controller.state.error?.httpStatus, 503);
      expect(controller.state.finalAnswer, isEmpty);
      await remote.closeStream();
    });
  });

  group('DoubtSolverSheet', () {
    testWidgets('streams staged stages and triggers follow-up + similar actions',
        (tester) async {
      final remote = _FakeAiHubRemoteDataSource();
      String? followUpSent;
      String? similarQuery;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            aiHubRemoteDataSourceProvider.overrideWithValue(remote),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: DoubtSolverSheet(
                initialQuery: 'Derive escape velocity',
                onAskFollowUpInChat: (prompt) => followUpSent = prompt,
                onSimilarQuestions: (q) => similarQuery = q,
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      await tester.tap(find.byKey(const Key('doubt_solver_action_btn')));
      await tester.pump();

      expect(find.text('Cancel Stream'), findsOneWidget);
      remote.streamController!.add(
        const SseEvent(stage: 'analyzing', delta: 'Conservation of mechanical energy.'),
      );
      remote.streamController!.add(
        const SseEvent(stage: 'solution', delta: r'$$v_e = \sqrt{\frac{2GM}{R}}$$'),
      );
      await remote.streamController!.close();
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('doubt_stage_card_analyzing')), findsOneWidget);
      expect(find.byKey(const Key('doubt_stage_card_solution')), findsOneWidget);
      expect(find.byKey(const Key('doubt_solver_follow_up_btn')), findsOneWidget);
      expect(find.byKey(const Key('doubt_solver_similar_btn')), findsOneWidget);

      await tester.tap(find.byKey(const Key('doubt_solver_follow_up_btn')));
      await tester.pump();
      expect(followUpSent, contains('Derive escape velocity'));

      await tester.tap(find.byKey(const Key('doubt_solver_similar_btn')));
      await tester.pump();
      expect(similarQuery, 'Derive escape velocity');
    });
  });
}
