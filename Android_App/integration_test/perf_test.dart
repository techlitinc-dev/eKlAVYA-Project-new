import 'package:eklavya_app/features/parent/presentation/pages/welcome_page.dart';
import 'package:eklavya_app/features/pyq/data/datasources/pyq_remote_data_source.dart';
import 'package:eklavya_app/features/test_engine/data/datasources/cbt_local_store.dart';
import 'package:eklavya_app/features/test_engine/data/models/cbt_models.dart';
import 'package:eklavya_app/features/test_engine/domain/cbt_submission_gateway.dart';
import 'package:eklavya_app/features/test_engine/presentation/controllers/test_session_controller.dart';
import 'package:eklavya_app/core/network/api_result.dart';
import 'package:eklavya_app/features/child/data/dto/diagnostic_test_dtos.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _NoopGateway implements CbtSubmissionGateway {
  @override
  Future<ApiResult<TestResults?>> submit(CbtSubmissionPayload payload) async =>
      const ApiSuccess<TestResults?>(null);
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Task 14.5 performance budgets: cold welcome, PYQ page cap, palette < 5ms',
      (tester) async {
    final swStart = Stopwatch()..start();
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: WelcomePage()),
      ),
    );
    await tester.pumpAndSettle();
    swStart.stop();
    expect(swStart.elapsedMilliseconds, lessThan(3000));

    const query = PyqQuery();
    expect(query.limit, lessThanOrEqualTo(50));

    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final ctrl = TestSessionController(
      localStore: CbtLocalStoreImpl(preferences: prefs),
      gateway: _NoopGateway(),
      studentIdReader: () => 'perf_student',
    );
    addTearDown(ctrl.dispose);

    await ctrl.start(
      CbtTestPayload(
        testId: 'perf_test',
        title: 'Perf',
        durationSeconds: 1800,
        questions: List<CbtQuestion>.generate(
          30,
          (i) => CbtQuestion(
            id: 'q_$i',
            questionNumber: i + 1,
            type: CbtQuestionType.mcq,
            statementHtml: 'Q${i + 1}',
          ),
        ),
      ),
    );

    final swPalette = Stopwatch()..start();
    for (var i = 0; i < 30; i++) {
      ctrl.saveAndNext(option: 'A');
    }
    swPalette.stop();
    expect(swPalette.elapsedMilliseconds / 30.0, lessThan(5.0));
  });
}
