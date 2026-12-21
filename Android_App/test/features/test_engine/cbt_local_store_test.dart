import 'package:eklavya_app/features/test_engine/data/datasources/cbt_local_store.dart';
import 'package:eklavya_app/features/test_engine/data/models/cbt_models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late CbtLocalStoreImpl store;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final prefs = await SharedPreferences.getInstance();
    store = CbtLocalStoreImpl(preferences: prefs);
  });

  CbtTestPayload makePayload({bool isPractice = false}) {
    return CbtTestPayload(
      testId: 'diag-001',
      title: 'Diagnostic CBT',
      durationSeconds: 3600,
      serverDeadlineIso: '2026-12-18T12:00:00Z',
      isPractice: isPractice,
      questions: const <CbtQuestion>[
        CbtQuestion(
          id: 'q-1',
          questionNumber: 1,
          type: CbtQuestionType.mcq,
          statementHtml: '<p>Force = ?</p>',
          options: <CbtOption>[
            CbtOption(key: 'A', html: 'ma'),
            CbtOption(key: 'B', html: 'mv'),
          ],
          correctKey: 'A',
          marksCorrect: 4,
          marksNegative: -1,
          subject: 'Physics',
          topic: 'Mechanics',
        ),
        CbtQuestion(
          id: 'q-2',
          questionNumber: 2,
          type: CbtQuestionType.nat,
          statementHtml: '<p>2 + 2 = ?</p>',
          correctKey: '4',
          marksCorrect: 4,
          marksNegative: 0,
          subject: 'Maths',
          topic: 'Arithmetic',
        ),
      ],
    );
  }

  group('CbtLocalStoreImpl', () {
    test('uses versioned owner-scoped preference keys', () async {
      const studentId = 'stu-alpha';
      const testId = 'diag-001';

      expect(
        CbtLocalStoreImpl.payloadKey(studentId, testId),
        'eklavya.cbt.v1.stu-alpha.diag-001.payload',
      );
      expect(
        CbtLocalStoreImpl.paletteKey(studentId, testId),
        'eklavya.cbt.v1.stu-alpha.diag-001.palette',
      );
      expect(
        CbtLocalStoreImpl.indexKey(studentId, testId),
        'eklavya.cbt.v1.stu-alpha.diag-001.index',
      );
      expect(
        CbtLocalStoreImpl.secondsLeftKey(studentId, testId),
        'eklavya.cbt.v1.stu-alpha.diag-001.secondsLeft',
      );
      expect(
        CbtLocalStoreImpl.deadlineKey(studentId, testId),
        'eklavya.cbt.v1.stu-alpha.diag-001.deadline',
      );
      expect(
        CbtLocalStoreImpl.pendingSubmissionKey(studentId, testId),
        'eklavya.cbt.v1.pending_submission_diag-001_stu-alpha',
      );
      expect(
        CbtLocalStoreImpl.pendingSubmissionAlias(testId),
        'pending_submission_diag-001',
      );
    });

    test('round-trips payload, palette, index, timing, and pending submission', () async {
      const studentId = 'stu-1';
      const testId = 'diag-001';
      final payload = makePayload(isPractice: false);
      const palette = <PaletteEntry>[
        PaletteEntry(
          status: PaletteStatus.answered,
          selectedOption: 'A',
          timeSpentSeconds: 18,
        ),
        PaletteEntry(
          status: PaletteStatus.answeredAndMarked,
          numericAnswer: '4',
          timeSpentSeconds: 42,
        ),
      ];
      const deadlineEpochMs = 1797595200000;
      const pending = CbtSubmissionPayload(
        testId: testId,
        studentId: studentId,
        idempotencyKey: 'stu-1:diag-001',
        timeTakenSeconds: 60,
        submissionTimeIso: '2026-12-18T11:01:00Z',
        answersByQuestionNumber: <String, String>{'1': 'A', '2': '4'},
        answersByQuestionId: <String, String>{'q-1': 'A', 'q-2': '4'},
        timeSpentByQuestionId: <String, int>{'q-1': 18, 'q-2': 42},
      );

      await store.savePayload(studentId: studentId, payload: payload);
      await store.savePalette(
        studentId: studentId,
        testId: testId,
        palette: palette,
      );
      await store.saveIndex(studentId: studentId, testId: testId, index: 1);
      await store.saveSecondsLeft(
        studentId: studentId,
        testId: testId,
        secondsLeft: 3540,
      );
      await store.saveDeadline(
        studentId: studentId,
        testId: testId,
        deadlineEpochMs: deadlineEpochMs,
      );
      await store.savePendingSubmission(
        studentId: studentId,
        payload: pending,
      );

      expect(
        await store.hasSavedSession(studentId: studentId, testId: testId),
        isTrue,
      );

      final snapshot = await store.loadSnapshot(
        studentId: studentId,
        testId: testId,
      );
      expect(snapshot, isNotNull);
      expect(snapshot!.studentId, studentId);
      expect(snapshot.payload.testId, testId);
      expect(snapshot.payload.questions.length, 2);
      // Graded payload strips answer keys at rest.
      expect(snapshot.payload.questions[0].correctKey, isNull);
      expect(snapshot.payload.questions[1].correctKey, isNull);
      expect(snapshot.currentIndex, 1);
      expect(snapshot.secondsLeft, 3540);
      expect(snapshot.deadlineEpochMs, deadlineEpochMs);
      expect(snapshot.palette.length, 2);
      expect(snapshot.palette[0].status, PaletteStatus.answered);
      expect(snapshot.palette[0].selectedOption, 'A');
      expect(snapshot.palette[0].timeSpentSeconds, 18);
      expect(snapshot.palette[1].status, PaletteStatus.answeredAndMarked);
      expect(snapshot.palette[1].numericAnswer, '4');
      expect(snapshot.palette[1].timeSpentSeconds, 42);

      final loadedPending = await store.loadPendingSubmission(
        studentId: studentId,
        testId: testId,
      );
      expect(loadedPending, isNotNull);
      expect(loadedPending!.idempotencyKey, 'stu-1:diag-001');
      expect(loadedPending.answersByQuestionNumber, <String, String>{
        '1': 'A',
        '2': '4',
      });
    });

    test('preserves correctKey when isPractice is true', () async {
      const studentId = 'stu-practice';
      final practicePayload = makePayload(isPractice: true);

      await store.savePayload(studentId: studentId, payload: practicePayload);
      final loaded = await store.loadPayload(
        studentId: studentId,
        testId: practicePayload.testId,
      );

      expect(loaded, isNotNull);
      expect(loaded!.questions[0].correctKey, 'A');
      expect(loaded.questions[1].correctKey, '4');
    });

    test('blocks cross-account restore and clears previous owner data', () async {
      const accountA = 'stu-A';
      const accountB = 'stu-B';
      final payload = makePayload();

      await store.savePayload(studentId: accountA, payload: payload);
      await store.savePalette(
        studentId: accountA,
        testId: payload.testId,
        palette: const <PaletteEntry>[
          PaletteEntry(status: PaletteStatus.answered, selectedOption: 'A'),
          PaletteEntry(status: PaletteStatus.notVisited),
        ],
      );
      await store.saveIndex(
        studentId: accountA,
        testId: payload.testId,
        index: 1,
      );
      await store.saveSecondsLeft(
        studentId: accountA,
        testId: payload.testId,
        secondsLeft: 3200,
      );
      await store.saveDeadline(
        studentId: accountA,
        testId: payload.testId,
        deadlineEpochMs: 1797595200000,
      );

      // Account B must not see or restore Account A's active session.
      expect(
        await store.hasSavedSession(
          studentId: accountB,
          testId: payload.testId,
        ),
        isFalse,
      );
      final restoredByB = await store.loadSnapshot(
        studentId: accountB,
        testId: payload.testId,
      );
      expect(restoredByB, isNull);

      // Account A's session is wiped when foreign account checks/loads.
      expect(
        await store.loadPayload(studentId: accountA, testId: payload.testId),
        isNull,
      );
    });

    test('clear removes only target test while clearAllFor clears all student tests', () async {
      const studentId = 'stu-multi';
      final payload1 = makePayload();
      const payload2 = CbtTestPayload(
        testId: 'diag-002',
        title: 'Test 2',
        durationSeconds: 1800,
        questions: <CbtQuestion>[
          CbtQuestion(
            id: 'q-99',
            questionNumber: 1,
            type: CbtQuestionType.mcq,
            statementHtml: '<p>Q</p>',
          ),
        ],
      );

      await store.savePayload(studentId: studentId, payload: payload1);
      await store.savePayload(studentId: studentId, payload: payload2);

      await store.clear(studentId: studentId, testId: payload1.testId);
      expect(
        await store.loadPayload(studentId: studentId, testId: payload1.testId),
        isNull,
      );
      expect(
        await store.loadPayload(studentId: studentId, testId: payload2.testId),
        isNotNull,
      );

      await store.clearAllFor(studentId);
      expect(
        await store.loadPayload(studentId: studentId, testId: payload2.testId),
        isNull,
      );
    });
  });
}
