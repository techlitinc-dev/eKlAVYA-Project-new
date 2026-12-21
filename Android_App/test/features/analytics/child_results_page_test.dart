import 'package:eklavya_app/core/session/session.dart';
import 'package:eklavya_app/core/session/session_manager.dart';
import 'package:eklavya_app/core/session/session_providers.dart';
import 'package:eklavya_app/core/session/session_scope.dart';
import 'package:eklavya_app/features/analytics/data/dto/analytics_dtos.dart';
import 'package:eklavya_app/features/analytics/presentation/pages/child_results_page.dart';
import 'package:eklavya_app/features/analytics/presentation/providers/analytics_providers.dart';
import 'package:eklavya_app/router/routes.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeSessionMgr implements SessionManager {
  final Session _session = const Session(
    actorId: 'child_703',
    token: 'jwt',
    refreshToken: 'ref',
    isStudent: true,
    obtainedAtEpochMs: 0,
    expiresInSeconds: 3600,
  );

  @override
  Stream<Session?> get activeSession => Stream<Session?>.value(_session);

  @override
  Future<void> clear(Role role) async {}

  @override
  Role? get currentScope => Role.child;

  @override
  Session? get currentSession => _session;

  @override
  Future<Session?> getSession(Role role) async => _session;

  @override
  Future<String> requireToken(Role role) async => 'jwt';

  @override
  Future<void> saveChildSession(Session session) async {}

  @override
  Future<void> saveParentSession(Session session) async {}

  @override
  Future<void> saveSession(Role role, Session session) async {}

  @override
  Future<void> switchTo(Role role) async {}

  @override
  Future<void> updateTokens(
    Role role,
    String token,
    String refreshToken, {
    int? expiresInSeconds,
  }) async {}
}

void main() {
  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    prefs = await SharedPreferences.getInstance();
  });

  List<TopicAnalysis> make10TopicsUnsorted() => const <TopicAnalysis>[
        TopicAnalysis(
          topic: 'Optics',
          subject: 'Physics',
          accuracy: 92.0,
          totalQuestions: 5,
          correct: 5,
          incorrect: 0,
          priority: 'LOW',
          estimatedHours: 1,
          recommendation: '',
        ),
        TopicAnalysis(
          topic: 'Rotational Motion',
          subject: 'Physics',
          accuracy: 20.0,
          totalQuestions: 5,
          correct: 1,
          incorrect: 4,
          priority: 'HIGH',
          estimatedHours: 6,
          recommendation: 'Revise moment of inertia.',
        ),
        TopicAnalysis(
          topic: 'Electrostatics',
          subject: 'Physics',
          accuracy: 40.0,
          totalQuestions: 5,
          correct: 2,
          incorrect: 3,
          priority: 'HIGH',
          estimatedHours: 5,
          recommendation: '',
        ),
        TopicAnalysis(
          topic: 'Thermodynamics',
          subject: 'Physics',
          accuracy: 55.0,
          totalQuestions: 4,
          correct: 2,
          incorrect: 2,
          priority: 'MEDIUM',
          estimatedHours: 4,
          recommendation: '',
        ),
        TopicAnalysis(
          topic: 'Waves',
          subject: 'Physics',
          accuracy: 60.0,
          totalQuestions: 5,
          correct: 3,
          incorrect: 2,
          priority: 'MEDIUM',
          estimatedHours: 3,
          recommendation: '',
        ),
        TopicAnalysis(
          topic: 'Magnetism',
          subject: 'Physics',
          accuracy: 65.0,
          totalQuestions: 4,
          correct: 3,
          incorrect: 1,
          priority: 'MEDIUM',
          estimatedHours: 3,
          recommendation: '',
        ),
        TopicAnalysis(
          topic: 'Current Electricity',
          subject: 'Physics',
          accuracy: 70.0,
          totalQuestions: 4,
          correct: 3,
          incorrect: 1,
          priority: 'LOW',
          estimatedHours: 2,
          recommendation: '',
        ),
        TopicAnalysis(
          topic: 'Ray Optics',
          subject: 'Physics',
          accuracy: 75.0,
          totalQuestions: 4,
          correct: 3,
          incorrect: 1,
          priority: 'LOW',
          estimatedHours: 2,
          recommendation: '',
        ),
        TopicAnalysis(
          topic: 'Kinematics',
          subject: 'Physics',
          accuracy: 80.0,
          totalQuestions: 5,
          correct: 4,
          incorrect: 1,
          priority: 'LOW',
          estimatedHours: 1,
          recommendation: '',
        ),
        TopicAnalysis(
          topic: 'Mastered Units',
          subject: 'Physics',
          accuracy: 98.0,
          totalQuestions: 5,
          correct: 5,
          incorrect: 0,
          priority: 'LOW',
          estimatedHours: 0.5,
          recommendation: '',
        ),
      ];

  group('ChildResultsPage (Task 7.3)', () {
    testWidgets(
      'renders diagnostic report with worst-first top-8 topics, time analysis, LaTeX insights, and actions',
      (tester) async {
        tester.view.physicalSize = const Size(412, 892);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final diagnosticReport = AnalyticsReport(
          analyticsId: 'an_diag_703',
          overview: const AnalyticsOverview(
            testId: 'test_703',
            studentId: 'child_703',
            examType: 'JEE_MAIN',
            totalScore: 180,
            maxScore: 300,
            percentage: 60.0,
            percentile: 94.5,
            accuracy: 75.0,
            timeTaken: 3600,
            totalQuestions: 75,
            attempted: 60,
            correct: 45,
            incorrect: 15,
            unattempted: 15,
          ),
          subjectAnalysis: const <SubjectAnalysis>[
            SubjectAnalysis(
              subject: 'Physics',
              score: 72,
              maxScore: 100,
              percentage: 72.0,
              accuracy: 80.0,
              totalQuestions: 25,
              attempted: 20,
              correct: 16,
              incorrect: 4,
            ),
          ],
          topicAnalysis: make10TopicsUnsorted(),
          aiInsights: const AnalyticsInsights(
            overallAssessment: r'Strong kinematics using $v^2 - u^2 = 2as$.',
            studyStrategy: r'Apply $\vec{\tau} = \vec{r} \times \vec{F}$ on rigid bodies.',
          ),
          priorityTopics: const <PriorityTopic>[
            PriorityTopic(
              topic: 'Rotational Motion',
              subject: 'Physics',
              priority: 'HIGH',
              reason: 'Low score in rigid body questions',
              estimatedHours: 6,
              currentAccuracy: 20,
              targetAccuracy: 75,
            ),
          ],
          metadata: const <String, dynamic>{
            'type': 'diagnostic',
            'slowest_question': <String, dynamic>{
              'label': 'Q14 (Rotational Motion)',
              'time_seconds': 185,
            },
          },
          generatedAt: '2026-12-18T10:00:00Z',
        );

        String? copiedClipboardText;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.setData') {
            final args = call.arguments as Map<dynamic, dynamic>;
            copiedClipboardText = args['text']?.toString();
          }
          return null;
        });
        addTearDown(() {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(SystemChannels.platform, null);
        });

        final router = GoRouter(
          initialLocation: AppRoutes.childResultsDetailPath('an_diag_703'),
          routes: <RouteBase>[
            GoRoute(
              path: AppRoutes.childResultsDetail,
              builder: (_, st) => ChildResultsPage(
                analyticsId: st.pathParameters['analyticsId'],
              ),
            ),
            GoRoute(
              path: AppRoutes.childSchedule,
              builder: (_, _) => const Scaffold(body: Text('ScheduleTarget')),
            ),
            GoRoute(
              path: AppRoutes.childPyq,
              builder: (_, st) => Scaffold(
                body: Text('PyqTarget:${st.uri.queryParameters['topic']}'),
              ),
            ),
          ],
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              sharedPreferencesProvider.overrideWithValue(prefs),
              sessionManagerProvider.overrideWithValue(_FakeSessionMgr()),
              analyticsReportProvider('an_diag_703')
                  .overrideWith((_) => diagnosticReport),
              reportWeakTopicsProvider('an_diag_703').overrideWith(
                (_) => diagnosticReport.priorityTopics,
              ),
            ],
            child: MaterialApp.router(routerConfig: router),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Diagnostic'), findsOneWidget);
        expect(find.text('94.5 %ile'), findsOneWidget);
        expect(find.text('Physics'), findsWidgets);

        // Topic table shows worst-first top 8 and hides 9th/10th until Show all.
        expect(find.text('Rotational Motion'), findsWidgets);
        expect(find.text('Mastered Units'), findsNothing);
        expect(find.text('Show all (10)'), findsOneWidget);

        await tester.ensureVisible(find.byKey(const Key('topic_table_toggle_all')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('topic_table_toggle_all')));
        await tester.pumpAndSettle();
        expect(find.text('Mastered Units'), findsOneWidget);

        // Time analysis card + slowest question callout
        expect(find.text('Time Analysis'), findsOneWidget);
        expect(find.text('60.0s'), findsOneWidget);
        expect(find.textContaining('Q14 (Rotational Motion)'), findsOneWidget);

        // Share to parent copies deep link summary
        await tester.ensureVisible(find.byKey(const Key('action_share_to_parent')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('action_share_to_parent')));
        await tester.pumpAndSettle();
        expect(copiedClipboardText, contains('/parent/results/detail/an_diag_703'));

        // Practice weak topics navigates with prefiltered weak topic query
        await tester.ensureVisible(find.byKey(const Key('action_practice_weak_topics')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('action_practice_weak_topics')));
        await tester.pumpAndSettle();
        expect(find.text('PyqTarget:Rotational Motion'), findsOneWidget);
      },
    );

    testWidgets('discriminates and renders custom-test report shape cleanly', (tester) async {
      tester.view.physicalSize = const Size(412, 892);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final customPayload = <String, dynamic>{
        'type': 'custom',
        'data': <String, dynamic>{
          'attemptId': 'att_custom_1',
          'testId': 'custom_test_1',
          'testTitle': 'Weekend Mechanics Drill',
          'studentScore': 36,
          'totalMarks': 48,
          'accuracy': 75.0,
          'speedMetrics': <String, dynamic>{
            'averageTimePerQuestionSeconds': 42.5,
          },
          'subjectBreakdown': <Map<String, dynamic>>[
            <String, dynamic>{
              'subject': 'Mechanics',
              'score': 36,
              'maxMarks': 48,
              'accuracy': 75.0,
              'totalQuestions': 12,
              'attempted': 12,
              'correct': 9,
              'incorrect': 3,
            },
          ],
          'weakTopics': <String>['Circular Motion'],
          'strongTopics': <String>['Vectors'],
          'questionDetails': <Map<String, dynamic>>[
            <String, dynamic>{
              'questionNumber': 1,
              'subject': 'Mechanics',
              'topic': 'Vectors',
              'isCorrect': true,
              'timeSpentSeconds': 30,
            },
            <String, dynamic>{
              'questionNumber': 2,
              'subject': 'Mechanics',
              'topic': 'Circular Motion',
              'isCorrect': false,
              'isAttempted': true,
              'timeSpentSeconds': 95,
            },
          ],
          'overallAssessment': r'Check centripetal formula $a_c = \frac{v^2}{r}$.',
        },
      };

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            sessionManagerProvider.overrideWithValue(_FakeSessionMgr()),
            reportInsightsProvider('att_custom_1').overrideWith((_) => null),
            reportWeakTopicsProvider('att_custom_1')
                .overrideWith((_) => const <PriorityTopic>[]),
          ],
          child: MaterialApp(
            home: ChildResultsPage(
              analyticsId: 'att_custom_1',
              initialReportPayload: customPayload,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Custom Test'), findsOneWidget);
      expect(find.text('Weekend Mechanics Drill'), findsOneWidget);
      expect(find.text('75.0%'), findsWidgets);
      expect(find.text('Mechanics'), findsWidgets);
      expect(find.text('Time Analysis'), findsOneWidget);
      expect(find.text('42.5s'), findsOneWidget);
      expect(find.textContaining('Q2 (Circular Motion)'), findsOneWidget);
      expect(find.text('Circular Motion'), findsWidgets);
    });
  });
}
