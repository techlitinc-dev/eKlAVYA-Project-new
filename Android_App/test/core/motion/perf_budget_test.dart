import 'package:eklavya_app/core/network/api_result.dart';
import 'package:eklavya_app/features/child/data/dto/diagnostic_test_dtos.dart';
import 'package:eklavya_app/features/pyq/data/datasources/pyq_remote_data_source.dart';
import 'package:eklavya_app/features/test_engine/data/datasources/cbt_local_store.dart';
import 'package:eklavya_app/features/test_engine/data/models/cbt_models.dart';
import 'package:eklavya_app/features/test_engine/domain/cbt_submission_gateway.dart';
import 'package:eklavya_app/features/test_engine/presentation/controllers/test_session_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _PerfGateway implements CbtSubmissionGateway {
  @override
  Future<ApiResult<TestResults?>> submit(CbtSubmissionPayload payload) async =>
      const ApiSuccess<TestResults?>(null);
}

void main() {
  group('Task 14.5 Performance Budgets', () {
    test('PYQ pagination cap is <= 50 items per page', () {
      const defaultQuery = PyqQuery();
      expect(defaultQuery.limit, lessThanOrEqualTo(50));
    });

    test('CBT palette mutations complete in < 5 ms average', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final controller = TestSessionController(
        localStore: CbtLocalStoreImpl(preferences: prefs),
        gateway: _PerfGateway(),
        studentIdReader: () => 'perf_student',
      );
      addTearDown(controller.dispose);

      await controller.start(
        CbtTestPayload(
          testId: 'perf_cbt',
          title: 'Perf CBT',
          durationSeconds: 3600,
          questions: List<CbtQuestion>.generate(
            50,
            (i) => CbtQuestion(
              id: 'q_$i',
              questionNumber: i + 1,
              type: CbtQuestionType.mcq,
              statementHtml: 'Question ${i + 1}',
            ),
          ),
        ),
      );

      final sw = Stopwatch()..start();
      for (var i = 0; i < 50; i++) {
        controller.saveAndNext(option: 'A');
      }
      sw.stop();

      final avgMs = sw.elapsedMicroseconds / 1000.0 / 50.0;
      expect(avgMs, lessThan(5.0));
    });
  });
}
