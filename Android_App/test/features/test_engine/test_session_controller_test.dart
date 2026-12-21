import 'dart:async';

import 'package:eklavya_app/core/network/api_error.dart';
import 'package:eklavya_app/core/network/api_result.dart';
import 'package:eklavya_app/features/child/data/dto/diagnostic_test_dtos.dart';
import 'package:eklavya_app/features/test_engine/data/datasources/cbt_local_store.dart';
import 'package:eklavya_app/features/test_engine/data/models/cbt_models.dart';
import 'package:eklavya_app/features/test_engine/domain/cbt_submission_gateway.dart';
import 'package:eklavya_app/features/test_engine/presentation/controllers/test_session_controller.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeGateway implements CbtSubmissionGateway {
  final List<CbtSubmissionPayload> recordedPayloads = <CbtSubmissionPayload>[];
  Future<ApiResult<TestResults?>> Function(CbtSubmissionPayload)? onSubmit;

  @override
  Future<ApiResult<TestResults?>> submit(CbtSubmissionPayload payload) async {
    recordedPayloads.add(payload);
    final handler = onSubmit;
    if (handler != null) {
      return handler(payload);
    }
    return ApiSuccess<TestResults?>(
      TestResults(
        testId: payload.testId,
        studentId: payload.studentId,
        totalScore: 4,
        totalMarks: 8,
        percentage: 50.0,
        sectionScores: const <String, SectionScore>{},
        correctCount: 1,
        incorrectCount: 0,
        unattemptedCount: 1,
      ),
    );
  }
}

void main() {
  late CbtLocalStoreImpl store;
  late _FakeGateway gateway;
  late String? currentStudentId;
  late DateTime fakeNow;
  late StreamController<bool> onlineController;

  CbtTestPayload makePayload({
    String testId = 'diag-001',
    int durationSeconds = 1800,
    String? serverDeadlineIso,
  }) {
    return CbtTestPayload(
      testId: testId,
      title: 'Diagnostic CBT',
      durationSeconds: durationSeconds,
      serverDeadlineIso: serverDeadlineIso,
      questions: const <CbtQuestion>[
        CbtQuestion(
          id: 'q-1',
          questionNumber: 1,
          type: CbtQuestionType.mcq,
          statementHtml: '<p>Question 1</p>',
          options: <CbtOption>[
            CbtOption(key: 'A', html: 'Opt A'),
            CbtOption(key: 'B', html: 'Opt B'),
          ],
        ),
        CbtQuestion(
          id: 'q-2',
          questionNumber: 2,
          type: CbtQuestionType.nat,
          statementHtml: '<p>Question 2</p>',
        ),
        CbtQuestion(
          id: 'q-3',
          questionNumber: 3,
          type: CbtQuestionType.mcq,
          statementHtml: '<p>Question 3</p>',
          options: <CbtOption>[
            CbtOption(key: 'C', html: 'Opt C'),
            CbtOption(key: 'D', html: 'Opt D'),
          ],
        ),
      ],
    );
  }

  TestSessionController createController() {
    return TestSessionController(
      localStore: store,
      gateway: gateway,
      studentIdReader: () => currentStudentId,
      clock: () => fakeNow,
      onlineChanges: onlineController.stream,
      tickInterval: const Duration(seconds: 1),
      persistDebounce: const Duration(milliseconds: 50),
    );
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final prefs = await SharedPreferences.getInstance();
    store = CbtLocalStoreImpl(preferences: prefs);
    gateway = _FakeGateway();
    currentStudentId = 'stu-1';
    fakeNow = DateTime.utc(2026, 12, 18, 10, 0, 0);
    onlineController = StreamController<bool>.broadcast();
  });

  tearDown(() async {
    await onlineController.close();
  });

  group('TestSessionController (shared test_engine)', () {
    test('start persists payload before running and initializes palette', () async {
      final controller = createController();
      addTearDown(controller.dispose);

      await controller.start(makePayload());

      expect(controller.state.hasTest, isTrue);
      expect(controller.state.isRunning, isTrue);
      expect(controller.state.currentIndex, 0);
      expect(controller.state.remainingSeconds, 1800);
      expect(controller.state.palette.length, 3);
      expect(controller.state.palette[0].status, PaletteStatus.notAnswered);
      expect(controller.state.palette[1].status, PaletteStatus.notVisited);
      expect(controller.state.palette[2].status, PaletteStatus.notVisited);

      final persisted = await store.loadPayload(
        studentId: 'stu-1',
        testId: 'diag-001',
      );
      expect(persisted, isNotNull);
      expect(persisted!.questions.length, 3);
    });

    test('palette mutations update state synchronously in < 5ms and debounce persist', () async {
      final controller = createController();
      addTearDown(controller.dispose);
      await controller.start(makePayload());

      final sw = Stopwatch()..start();
      controller.saveAndNext(option: 'A');
      final saveMicros = sw.elapsedMicroseconds;
      sw
        ..reset()
        ..start();
      controller.markForReview(numericAnswer: '42', advance: false);
      final markMicros = sw.elapsedMicroseconds;
      sw
        ..reset()
        ..start();
      controller.clearResponse();
      final clearMicros = sw.elapsedMicroseconds;
      sw
        ..reset()
        ..start();
      controller.jumpTo(2);
      final jumpMicros = sw.elapsedMicroseconds;
      sw.stop();

      debugPrint(
        'CBT palette mutation timings (us): '
        'saveAndNext=$saveMicros, markForReview=$markMicros, '
        'clearResponse=$clearMicros, jumpTo=$jumpMicros',
      );

      expect(saveMicros, lessThan(5000));
      expect(markMicros, lessThan(5000));
      expect(clearMicros, lessThan(5000));
      expect(jumpMicros, lessThan(5000));

      expect(controller.state.palette[0].status, PaletteStatus.answered);
      expect(controller.state.palette[0].selectedOption, 'A');
      expect(controller.state.palette[1].status, PaletteStatus.notAnswered);
      expect(controller.state.palette[1].numericAnswer, isNull);
      expect(controller.state.currentIndex, 2);
      expect(controller.state.palette[2].status, PaletteStatus.notAnswered);

      // Re-mark Q2 with answer to verify answeredAndMarked and debounced persistence.
      controller.jumpTo(1);
      controller.markForReview(numericAnswer: '42', advance: true);
      expect(controller.state.palette[1].status, PaletteStatus.answeredAndMarked);
      expect(controller.state.palette[1].numericAnswer, '42');
      expect(controller.state.currentIndex, 2);

      await Future<void>.delayed(const Duration(milliseconds: 90));
      final savedPalette = await store.loadPalette(
        studentId: 'stu-1',
        testId: 'diag-001',
      );
      final savedIndex = await store.loadIndex(
        studentId: 'stu-1',
        testId: 'diag-001',
      );
      expect(savedIndex, 2);
      expect(savedPalette, isNotNull);
      expect(savedPalette![0].selectedOption, 'A');
      expect(savedPalette[1].status, PaletteStatus.answeredAndMarked);
      expect(savedPalette[1].numericAnswer, '42');
    });

    test('clamps deadline, ignores backward device clock jump, and auto-submits on expiry', () async {
      final serverDeadline =
          fakeNow.add(const Duration(seconds: 120)).toUtc().toIso8601String();
      final controller = createController();
      addTearDown(controller.dispose);

      // Duration is 1800s, but server deadline is 120s ahead -> clamped to 120s.
      await controller.start(
        makePayload(durationSeconds: 1800, serverDeadlineIso: serverDeadline),
      );
      expect(controller.state.remainingSeconds, 120);

      // Device clock jumps backward by 1 hour: remainingSeconds must NOT increase.
      fakeNow = fakeNow.subtract(const Duration(hours: 1));
      controller.tick();
      expect(controller.state.remainingSeconds, lessThanOrEqualTo(120));

      // Device clock jumps past deadline: hits 0 and auto-submits exactly once.
      fakeNow = DateTime.utc(2026, 12, 18, 10, 3, 0);
      controller.tick();
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(controller.state.remainingSeconds, 0);
      expect(controller.state.isRunning, isFalse);
      expect(
        controller.state.submissionOutcome,
        CbtSubmissionOutcome.submitted,
      );
      expect(gateway.recordedPayloads.length, 1);
      expect(
        gateway.recordedPayloads.single.idempotencyKey,
        'stu-1:diag-001',
      );
    });

    test('single-flight submit deduplicates concurrent manual and auto submits', () async {
      final completer = Completer<ApiResult<TestResults?>>();
      gateway.onSubmit = (_) => completer.future;

      final controller = createController();
      addTearDown(controller.dispose);
      await controller.start(makePayload(durationSeconds: 10));
      controller.saveAndNext(option: 'B');

      final f1 = controller.submit();
      final f2 = controller.submit();
      expect(controller.state.submissionOutcome, CbtSubmissionOutcome.submitting);

      completer.complete(
        const ApiSuccess<TestResults?>(
          TestResults(
            testId: 'diag-001',
            studentId: 'stu-1',
            totalScore: 4,
            totalMarks: 12,
            percentage: 33.3,
            sectionScores: <String, SectionScore>{},
            correctCount: 1,
            incorrectCount: 0,
            unattemptedCount: 2,
          ),
        ),
      );
      await Future.wait(<Future<bool>>[f1, f2]);

      expect(gateway.recordedPayloads.length, 1);
      expect(controller.state.submissionOutcome, CbtSubmissionOutcome.submitted);
      expect(
        await store.hasSavedSession(studentId: 'stu-1', testId: 'diag-001'),
        isFalse,
      );
    });

    test('409 Conflict from backend is treated as idempotent success and clears local store', () async {
      gateway.onSubmit = (_) async => const ApiFailure<TestResults?>(
            ApiError(
              code: 'CONFLICT',
              type: ApiErrorType.conflict,
              message: 'Already submitted',
              httpStatus: 409,
            ),
          );

      final controller = createController();
      addTearDown(controller.dispose);
      await controller.start(makePayload());

      final ok = await controller.submit();
      expect(ok, isTrue);
      expect(
        controller.state.submissionOutcome,
        CbtSubmissionOutcome.duplicateConflictSuccess,
      );
      expect(
        await store.hasSavedSession(studentId: 'stu-1', testId: 'diag-001'),
        isFalse,
      );
    });

    test('offline submit queues once and reconnect submits once without double-submit', () async {
      var attempt = 0;
      gateway.onSubmit = (payload) async {
        attempt++;
        if (attempt == 1) {
          return const ApiFailure<TestResults?>(
            ApiError(
              code: 'NETWORK_UNAVAILABLE',
              type: ApiErrorType.network,
              message: 'Offline',
            ),
          );
        }
        return ApiSuccess<TestResults?>(
          TestResults(
            testId: payload.testId,
            studentId: payload.studentId,
            totalScore: 4,
            totalMarks: 12,
            percentage: 33.3,
            sectionScores: const <String, SectionScore>{},
            correctCount: 1,
            incorrectCount: 0,
            unattemptedCount: 2,
          ),
        );
      };

      final controller = createController();
      addTearDown(controller.dispose);
      await controller.start(makePayload());
      controller.saveAndNext(option: 'A');

      // First submit while offline -> queued, store preserved.
      final firstOk = await controller.submit();
      expect(firstOk, isFalse);
      expect(controller.state.submissionOutcome, CbtSubmissionOutcome.queuedOffline);
      expect(controller.state.hasPendingSubmission, isTrue);
      expect(
        await store.loadPendingSubmission(
          studentId: 'stu-1',
          testId: 'diag-001',
        ),
        isNotNull,
      );
      expect(gateway.recordedPayloads.length, 1);

      // Reconnect events fire multiple times -> only 1 retry submission is executed.
      onlineController.add(false);
      onlineController.add(true);
      onlineController.add(true);
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(gateway.recordedPayloads.length, 2);
      expect(controller.state.submissionOutcome, CbtSubmissionOutcome.submitted);
      expect(controller.state.hasPendingSubmission, isFalse);
      expect(
        await store.loadPendingSubmission(
          studentId: 'stu-1',
          testId: 'diag-001',
        ),
        isNull,
      );
      expect(
        await store.hasSavedSession(studentId: 'stu-1', testId: 'diag-001'),
        isFalse,
      );
    });

    test('cross-account restore is blocked (GAP-009)', () async {
      final controllerA = createController();
      await controllerA.start(makePayload());
      controllerA.saveAndNext(option: 'A');
      await Future<void>.delayed(const Duration(milliseconds: 80));
      controllerA.dispose();

      // Account B signs in and attempts restore on the same testId.
      currentStudentId = 'stu-2';
      final controllerB = createController();
      addTearDown(controllerB.dispose);

      final restored = await controllerB.restore('diag-001');
      expect(restored, isFalse);
      expect(controllerB.state.hasTest, isFalse);
      expect(controllerB.state.palette, isEmpty);
    });

    test('local CBT store is preserved on server error (500) and cleared only after confirmed retry', () async {
      var attempt = 0;
      gateway.onSubmit = (payload) async {
        attempt++;
        if (attempt == 1) {
          return const ApiFailure<TestResults?>(
            ApiError(
              code: 'SERVER_ERROR',
              type: ApiErrorType.server,
              message: 'Temporary server failure',
              httpStatus: 500,
            ),
          );
        }
        return ApiSuccess<TestResults?>(
          TestResults(
            testId: payload.testId,
            studentId: payload.studentId,
            totalScore: 4,
            totalMarks: 12,
            percentage: 33.3,
            sectionScores: const <String, SectionScore>{},
            correctCount: 1,
            incorrectCount: 0,
            unattemptedCount: 2,
          ),
        );
      };

      final controller = createController();
      addTearDown(controller.dispose);
      await controller.start(makePayload());
      controller.saveAndNext(option: 'A');

      // Failed submit must preserve local CBT store so student never loses work.
      final firstOk = await controller.submit();
      expect(firstOk, isFalse);
      expect(controller.state.submissionOutcome, CbtSubmissionOutcome.failed);
      expect(
        await store.hasSavedSession(studentId: 'stu-1', testId: 'diag-001'),
        isTrue,
      );
      expect(
        await store.loadPayload(studentId: 'stu-1', testId: 'diag-001'),
        isNotNull,
      );

      // Retrying and receiving server acceptance clears the local CBT store.
      final retryOk = await controller.submit();
      expect(retryOk, isTrue);
      expect(controller.state.submissionOutcome, CbtSubmissionOutcome.submitted);
      expect(
        await store.hasSavedSession(studentId: 'stu-1', testId: 'diag-001'),
        isFalse,
      );
    });
  });
}
