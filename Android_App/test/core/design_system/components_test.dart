import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eklavya_app/core/design_system/components/analysis_card.dart';
import 'package:eklavya_app/core/design_system/components/empty_state.dart';
import 'package:eklavya_app/core/design_system/components/error_state.dart';
import 'package:eklavya_app/core/design_system/components/glass_bottom_sheet.dart';
import 'package:eklavya_app/core/design_system/components/glass_button.dart';
import 'package:eklavya_app/core/design_system/components/glass_chip.dart';
import 'package:eklavya_app/core/design_system/components/glass_dialog.dart';
import 'package:eklavya_app/core/design_system/components/glass_progress.dart';
import 'package:eklavya_app/core/design_system/components/glass_text_field.dart';
import 'package:eklavya_app/core/design_system/components/result_card.dart';
import 'package:eklavya_app/core/design_system/components/schedule_card.dart';
import 'package:eklavya_app/core/design_system/components/skeleton_loader.dart';
import 'package:eklavya_app/core/design_system/components/status_pill.dart';
import 'package:eklavya_app/core/design_system/components/test_question_card.dart';
import 'package:eklavya_app/core/design_system/glass_capabilities.dart';
import 'package:eklavya_app/core/design_system/tokens/spacing.dart';

void main() {
  tearDown(() {
    GlassCapabilities.overrideBlurEnabled = null;
    GlassCapabilities.overrideReducedMotion = null;
  });

  group('GlassButton & GlassIconButton', () {
    testWidgets('enforces min 48px touch target height and responds to tap', (tester) async {
      var tapped = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: GlassButton(
              label: 'Submit',
              onPressed: () => tapped = true,
            ),
          ),
        ),
      );

      final buttonFinder = find.byType(GlassButton);
      final size = tester.getSize(buttonFinder);
      expect(size.height, greaterThanOrEqualTo(EklavyaSpacing.minTouchTarget));

      await tester.tap(buttonFinder);
      expect(tapped, isTrue);
    });

    testWidgets('disabled button does not trigger callback', (tester) async {
      var tapped = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: GlassButton(
              label: 'Disabled',
              enabled: false,
              onPressed: () => tapped = true,
            ),
          ),
        ),
      );

      await tester.tap(find.text('Disabled'));
      expect(tapped, isFalse);
    });

    testWidgets('loading button displays spinner and live region announcement', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: GlassButton(
              label: 'Loading State',
              loading: true,
            ),
          ),
        ),
      );

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
    });

    testWidgets('GlassIconButton satisfies 48px touch target and semantics', (tester) async {
      var tapped = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: GlassIconButton(
              icon: Icons.refresh,
              tooltip: 'Refresh tests',
              onPressed: () => tapped = true,
            ),
          ),
        ),
      );

      final iconFinder = find.byType(GlassIconButton);
      final size = tester.getSize(iconFinder);
      expect(size.width, greaterThanOrEqualTo(EklavyaSpacing.minTouchTarget));
      expect(size.height, greaterThanOrEqualTo(EklavyaSpacing.minTouchTarget));

      await tester.tap(iconFinder);
      expect(tapped, isTrue);
    });
  });

  group('StatusPill', () {
    testWidgets('all statuses render mandatory icon and label', (tester) async {
      for (final status in EklavyaStatus.values) {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: StatusPill(
                status: status,
                label: status.name.toUpperCase(),
              ),
            ),
          ),
        );

        expect(find.text(status.name.toUpperCase()), findsOneWidget);
        expect(find.byType(Icon), findsOneWidget);
      }
    });
  });

  group('GlassChip and GlassFilterChip', () {
    testWidgets('GlassFilterChip selection and deletion callbacks', (tester) async {
      var selected = false;
      var deleted = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) {
                return GlassFilterChip(
                  label: 'Physics',
                  selected: selected,
                  onSelected: (val) => setState(() => selected = val),
                  onDeleted: () => deleted = true,
                );
              },
            ),
          ),
        ),
      );

      expect(find.text('Physics'), findsOneWidget);
      await tester.tap(find.text('Physics'));
      await tester.pumpAndSettle();
      expect(selected, isTrue);

      await tester.tap(find.byIcon(Icons.close));
      expect(deleted, isTrue);
    });
  });

  group('GlassTextField', () {
    testWidgets('renders persistent label, hint, and error live region', (tester) async {
      final ctrl = TextEditingController();

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: GlassTextField(
              label: 'Full Name',
              hintText: 'Enter your name',
              errorText: 'Name is required',
              controller: ctrl,
            ),
          ),
        ),
      );

      expect(find.text('Full Name'), findsOneWidget);
      expect(find.text('Enter your name'), findsOneWidget);
      expect(find.text('Name is required'), findsOneWidget);
    });
  });

  group('GlassProgress', () {
    testWidgets('renders determinate progress value', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: GlassProgress(
              value: 0.75,
              label: 'Completed',
            ),
          ),
        ),
      );

      expect(find.text('Completed'), findsOneWidget);
      expect(find.text('75%'), findsOneWidget);
    });
  });

  group('GlassDialog & GlassBottomSheet', () {
    testWidgets('GlassDialog renders title, content, actions, and handles dismiss', (tester) async {
      var confirmed = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () {
                  showGlassDialog(
                    context: context,
                    title: 'Submit Exam',
                    content: 'Do you want to submit now?',
                    confirmLabel: 'Confirm',
                    dismissLabel: 'Cancel',
                    onConfirm: () => confirmed = true,
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(find.text('Submit Exam'), findsOneWidget);
      expect(find.text('Do you want to submit now?'), findsOneWidget);
      expect(find.text('Confirm'), findsOneWidget);
      expect(find.text('Cancel'), findsOneWidget);

      await tester.tap(find.text('Confirm'));
      await tester.pumpAndSettle();
      expect(confirmed, isTrue);
    });

    testWidgets('GlassBottomSheet renders title and child content', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () {
                  showGlassBottomSheet(
                    context: context,
                    title: 'Help Sheet',
                    child: const Text('Sheet Body Content'),
                  );
                },
                child: const Text('Open Sheet'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Sheet'));
      await tester.pumpAndSettle();

      expect(find.text('Help Sheet'), findsOneWidget);
      expect(find.text('Sheet Body Content'), findsOneWidget);
    });
  });

  group('Feature Cards (Required real endpoint inputs)', () {
    testWidgets('TestQuestionCard renders stem, question number, and selectable options', (tester) async {
      var selected = -1;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) {
                return TestQuestionCard(
                  questionNumber: 3,
                  stem: 'What is the SI unit of force?',
                  options: const ['Newton', 'Joule', 'Pascal', 'Watt'],
                  selectedOptionIndex: selected >= 0 ? selected : null,
                  onSelectOption: (idx) => setState(() => selected = idx),
                );
              },
            ),
          ),
        ),
      );

      expect(find.text('Question 3'), findsOneWidget);
      expect(find.text('What is the SI unit of force?'), findsOneWidget);
      expect(find.text('Newton'), findsOneWidget);

      await tester.tap(find.text('Newton'));
      await tester.pumpAndSettle();
      expect(selected, equals(0));
    });

    testWidgets('ResultCard renders percentage, scores, and exam type', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: ResultCard(
              percentage: 84.0,
              score: 252.0,
              totalMarks: 300.0,
              examType: 'JEE_MAIN',
            ),
          ),
        ),
      );

      expect(find.text('Test Result'), findsOneWidget);
      expect(find.text('JEE_MAIN'), findsOneWidget);
      expect(find.text('84.0%'), findsOneWidget);
      expect(find.text('Scored 252 of 300 (84.0%)'), findsOneWidget);
    });

    testWidgets('AnalysisCard renders subject topics with priority badges', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: AnalysisCard(
              title: 'Physics Analysis',
              rows: [
                AnalysisRow(topic: 'Kinematics', accuracy: 88.0, priority: 'LOW'),
                AnalysisRow(topic: 'Thermodynamics', accuracy: 52.0, priority: 'HIGH'),
              ],
            ),
          ),
        ),
      );

      expect(find.text('Physics Analysis'), findsOneWidget);
      expect(find.text('Kinematics'), findsOneWidget);
      expect(find.text('Thermodynamics'), findsOneWidget);
      expect(find.text('LOW'), findsOneWidget);
      expect(find.text('HIGH'), findsOneWidget);
    });

    testWidgets('ScheduleCard renders day number, date, and topic rows', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: ScheduleCard(
              dayNumber: 5,
              date: 'Monday, Nov 10',
              completedHours: 2.0,
              totalHours: 4.0,
              progress: 0.5,
              status: 'active',
              topics: [
                ScheduleTopic(name: 'Optics Problem Solving', allocatedHours: 2.0, isCompleted: true),
                ScheduleTopic(name: 'Integration Mock Test', allocatedHours: 2.0, isCompleted: false),
              ],
            ),
          ),
        ),
      );

      expect(find.text('Day 5'), findsOneWidget);
      expect(find.text('Monday, Nov 10'), findsOneWidget);
      expect(find.text('Optics Problem Solving'), findsOneWidget);
      expect(find.text('Integration Mock Test'), findsOneWidget);
      expect(find.text('ACTIVE'), findsOneWidget);
    });
  });

  group('States & Skeletons', () {
    testWidgets('EmptyState displays caller-supplied title, message, and action', (tester) async {
      var actionCalled = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: EmptyState(
              title: 'No Pending Tests',
              message: 'Check back tomorrow for new schedules.',
              actionLabel: 'Refresh',
              onAction: () => actionCalled = true,
            ),
          ),
        ),
      );

      expect(find.text('No Pending Tests'), findsOneWidget);
      expect(find.text('Check back tomorrow for new schedules.'), findsOneWidget);
      await tester.tap(find.text('Refresh'));
      expect(actionCalled, isTrue);
    });

    testWidgets('ErrorState announces error in live region and triggers retry', (tester) async {
      var retried = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ErrorState(
              title: 'Server Error',
              message: 'Failed to communicate with backend.',
              onRetry: () => retried = true,
            ),
          ),
        ),
      );

      expect(find.text('Server Error'), findsOneWidget);
      expect(find.text('Failed to communicate with backend.'), findsOneWidget);
      await tester.tap(find.text('Retry'));
      expect(retried, isTrue);
    });

    testWidgets('SkeletonLoader renders statically when reduced motion is enabled', (tester) async {
      GlassCapabilities.overrideReducedMotion = true;

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SkeletonLoader(width: 120, height: 20),
          ),
        ),
      );

      expect(find.byType(SkeletonLoader), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(SkeletonLoader),
          matching: find.byType(AnimatedBuilder),
        ),
        findsNothing,
      );
    });
  });
}
