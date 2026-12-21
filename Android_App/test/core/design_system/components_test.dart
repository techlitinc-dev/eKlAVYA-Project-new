import 'package:eklavya_app/core/design_system/design_system.dart';
import 'package:flutter_math_fork/flutter_math.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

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

    testWidgets('SkeletonLoader respects MediaQuery.disableAnimations', (tester) async {
      await tester.pumpWidget(
        const MediaQuery(
          data: MediaQueryData(disableAnimations: true),
          child: MaterialApp(
            home: Scaffold(
              body: SkeletonLoader(width: 100, height: 16),
            ),
          ),
        ),
      );

      expect(
        find.descendant(
          of: find.byType(SkeletonLoader),
          matching: find.byType(AnimatedBuilder),
        ),
        findsNothing,
      );
    });
  });

  group('Phase 02 Task 2.4 Component Kit Coverage', () {
    testWidgets('GlassCard renders all four variants', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: Column(
                children: [
                  GlassCard(variant: GlassCardVariant.standard, child: Text('Standard')),
                  GlassCard(variant: GlassCardVariant.strong, child: Text('Strong')),
                  GlassCard(variant: GlassCardVariant.well, child: Text('Well')),
                  GlassCard(variant: GlassCardVariant.soft3d, child: Text('Soft3D')),
                ],
              ),
            ),
          ),
        ),
      );

      expect(find.text('Standard'), findsOneWidget);
      expect(find.text('Strong'), findsOneWidget);
      expect(find.text('Well'), findsOneWidget);
      expect(find.text('Soft3D'), findsOneWidget);
    });

    testWidgets('GlassButton renders all variants and desaturated lavender disabled state', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                GlassButton(label: 'Primary', kind: GlassButtonKind.primary, onPressed: () {}),
                GlassButton(label: 'Secondary', kind: GlassButtonKind.secondary, onPressed: () {}),
                GlassButton(label: 'Ghost', kind: GlassButtonKind.ghost, onPressed: () {}),
                GlassButton(label: 'Danger', kind: GlassButtonKind.danger, onPressed: () {}),
                GlassButton(label: 'Disabled', enabled: false, onPressed: () {}),
              ],
            ),
          ),
        ),
      );

      expect(find.text('Primary'), findsOneWidget);
      expect(find.text('Secondary'), findsOneWidget);
      expect(find.text('Ghost'), findsOneWidget);
      expect(find.text('Danger'), findsOneWidget);

      final disabledText = tester.widget<Text>(find.text('Disabled'));
      expect(disabledText.style?.color?.toARGB32(), equals(0xFF71648C));
    });

    testWidgets('StatusPill renders all StatusPillType variants', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Wrap(
              children: [
                StatusPill(type: StatusPillType.success, label: 'Done'),
                StatusPill(type: StatusPillType.warning, label: 'Warn'),
                StatusPill(type: StatusPillType.error, label: 'Err'),
                StatusPill(type: StatusPillType.info, label: 'Info'),
                StatusPill(type: StatusPillType.neutral, label: 'Neutral'),
              ],
            ),
          ),
        ),
      );

      expect(find.byType(StatusPill), findsNWidgets(5));
    });

    testWidgets('GlassProgress circular variant renders', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: GlassProgress.circular(value: 0.6, label: 'Syncing'),
          ),
        ),
      );

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
    });

    testWidgets('GlassDataTable renders sortable columns, rows, and handles sort & tap', (tester) async {
      String? sortedBy;
      String? tappedRow;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: GlassDataTable<Map<String, String>>(
              caption: 'Students',
              sortKey: 'name',
              sortAscending: true,
              onSort: (k) => sortedBy = k,
              onRowTap: (row) => tappedRow = row['id'],
              columns: [
                EklavyaDataColumn(
                  key: 'name',
                  header: 'Name',
                  sortable: true,
                  cellBuilder: (r) => Text(r['name']!),
                ),
                EklavyaDataColumn(
                  key: 'exam',
                  header: 'Exam',
                  cellBuilder: (r) => Text(r['exam']!),
                ),
              ],
              rows: const [
                {'id': 's1', 'name': 'Aarav', 'exam': 'JEE Main'},
              ],
            ),
          ),
        ),
      );

      expect(find.text('Name'), findsOneWidget);
      expect(find.text('Aarav'), findsOneWidget);
      await tester.tap(find.text('Name'));
      expect(sortedBy, equals('name'));
      await tester.tap(find.text('Aarav'));
      expect(tappedRow, equals('s1'));
    });

    testWidgets('LatexRenderer splits 3 inline + 2 display math segments and unescapes entities', (tester) async {
      const sample =
          r'Given $a &gt; 0$, $b = 2$, and $c = 3$: $$x = \frac{-b}{2a}$$ and $$E = mc^2$$';
      final segments = LatexRenderer.tokenize(sample);
      final mathSegs = segments.where((s) => s.isMath).toList();
      final inlineMath = mathSegs.where((s) => !s.display).toList();
      final displayMath = mathSegs.where((s) => s.display).toList();

      expect(inlineMath.length, equals(3));
      expect(displayMath.length, equals(2));
      expect(inlineMath.first.text, equals('a > 0'));

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: LatexRenderer(content: sample),
          ),
        ),
      );

      expect(find.byType(Math), findsNWidgets(5));
    });

    testWidgets('EklavyaAppShell renders student 5-tab nav and parent 4-tab nav', (tester) async {
      var selectedIdx = 0;

      await tester.pumpWidget(
        MaterialApp(
          theme: EklavyaTheme.lightTheme,
          home: StatefulBuilder(
            builder: (context, setState) => EklavyaAppShell(
              role: EklavyaShellRole.student,
              staticOrbs: true,
              currentIndex: selectedIdx,
              onSelectTab: (i) => setState(() => selectedIdx = i),
              child: const Center(child: Text('Student Body')),
            ),
          ),
        ),
      );

      for (final label in ['Dashboard', 'Mentor', 'Tests', 'Revision', 'More']) {
        expect(find.text(label), findsOneWidget);
      }
      await tester.tap(find.text('Mentor'));
      expect(selectedIdx, equals(1));

      await tester.pumpWidget(
        MaterialApp(
          theme: EklavyaTheme.lightTheme,
          home: EklavyaAppShell(
            role: EklavyaShellRole.parent,
            staticOrbs: true,
            currentIndex: 0,
            onSelectTab: (_) {},
            child: const Center(child: Text('Parent Body')),
          ),
        ),
      );

      for (final label in ['Home', 'Reports', 'Schedule', 'More']) {
        expect(find.text(label), findsOneWidget);
      }
    });
  });
}
