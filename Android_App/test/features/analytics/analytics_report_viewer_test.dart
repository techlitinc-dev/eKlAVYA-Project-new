import 'package:eklavya_app/core/session/session_providers.dart';
import 'package:eklavya_app/features/analytics/data/dto/analytics_dtos.dart';
import 'package:eklavya_app/features/analytics/domain/models/normalized_report.dart';
import 'package:eklavya_app/features/analytics/presentation/providers/analytics_providers.dart';
import 'package:eklavya_app/features/analytics/presentation/widgets/analytics_report_viewer.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    prefs = await SharedPreferences.getInstance();
  });

  const minimalReport = AnalyticsReport(
    overview: AnalyticsOverview(
      testId: 't_min',
      studentId: 's_1',
      examType: 'JEE_MAIN',
      totalScore: 120,
      maxScore: 300,
      percentage: 40.0,
      accuracy: 60.0,
      totalQuestions: 75,
      attempted: 50,
      correct: 30,
      incorrect: 20,
      unattempted: 25,
    ),
  );

  group('AnalyticsReportViewer (Task 7.4)', () {
    testWidgets('renders headline, last-updated, bars, table, bullets, and supports pull-to-refresh', (tester) async {
      var refreshCount = 0;

      const fullReport = AnalyticsReport(
        analyticsId: 'an_viewer_1',
        overview: AnalyticsOverview(
          testId: 't_full',
          studentId: 's_1',
          examType: 'JEE_MAIN',
          totalScore: 210,
          maxScore: 300,
          percentage: 70.0,
          accuracy: 84.0,
          timeTaken: 3600,
          totalQuestions: 75,
          attempted: 65,
          correct: 55,
          incorrect: 10,
          unattempted: 10,
        ),
        metadata: <String, dynamic>{
          'headline': 'Monthly Diagnostic Summary',
          'sections': <Map<String, dynamic>>[
            <String, dynamic>{
              'kind': 'bars',
              'title': 'Difficulty Accuracy Bars',
              'items': <Map<String, dynamic>>[
                <String, dynamic>{
                  'label': 'Easy Questions',
                  'value': 92.0,
                  'suffix': '92%',
                },
              ],
            },
            <String, dynamic>{
              'kind': 'table',
              'title': 'Section Time Table',
              'columns': <String>['Section', 'Spent'],
              'rows': <List<String>>[
                <String>['Physics', '24m'],
              ],
            },
            <String, dynamic>{
              'kind': 'bullets',
              'title': 'Action Takeaways',
              'items': <String>[r'Revisit $E = mc^2$ energy conservation.'],
            },
          ],
        },
        generatedAt: '2026-12-18T11:00:00Z',
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            reportInsightsProvider('an_viewer_1').overrideWith((_) => null),
            reportWeakTopicsProvider('an_viewer_1')
                .overrideWith((_) => const <PriorityTopic>[]),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: AnalyticsReportViewer(
                report: fullReport,
                onRefresh: () async {
                  refreshCount++;
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('analytics_viewer_headline_card')), findsOneWidget);
      expect(find.text('Monthly Diagnostic Summary'), findsOneWidget);
      expect(find.byKey(const Key('analytics_last_updated_label')), findsOneWidget);

      expect(find.text('Difficulty Accuracy Bars'), findsOneWidget);
      expect(find.text('Easy Questions'), findsOneWidget);
      expect(find.text('92%'), findsOneWidget);

      expect(find.text('Section Time Table'), findsOneWidget);
      expect(find.text('Physics'), findsOneWidget);
      expect(find.text('24m'), findsOneWidget);

      expect(find.text('Action Takeaways'), findsOneWidget);

      // Pull-to-refresh gesture invokes callback cleanly.
      await tester.drag(find.byType(SingleChildScrollView), const Offset(0, 300));
      await tester.pumpAndSettle();
      expect(refreshCount, 1);
    });

    testWidgets('skips missing, empty, or malformed sections gracefully without crashing (GAP-043)', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: AnalyticsReportViewer(
                report: minimalReport,
                extraSections: <NormalizedReportSection>[
                  NormalizedReportSection(
                    kind: NormalizedSectionKind.bars,
                    title: 'Empty Bars Should Skip',
                    bars: <NormalizedSectionBarItem>[],
                  ),
                  NormalizedReportSection(
                    kind: NormalizedSectionKind.bullets,
                    title: 'Empty Bullets Should Skip',
                    bullets: <String>[],
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Test Result'), findsOneWidget);
      expect(find.text('Empty Bars Should Skip'), findsNothing);
      expect(find.text('Empty Bullets Should Skip'), findsNothing);
      expect(find.byKey(const Key('analytics_time_analysis_card')), findsNothing);
      expect(find.byKey(const Key('analytics_last_updated_label')), findsNothing);
    });
  });
}
