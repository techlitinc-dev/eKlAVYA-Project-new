import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eklavya_app/core/network/api_error.dart';
import 'package:eklavya_app/core/network/api_result.dart';
import 'package:eklavya_app/features/ai_hub/data/datasources/image_picker_gateway.dart';
import 'package:eklavya_app/features/ai_hub/presentation/providers/ai_hub_providers.dart';
import 'package:eklavya_app/features/tools/data/dtos/tools_dtos.dart';
import 'package:eklavya_app/features/tools/domain/repositories/tools_repository.dart';
import 'package:eklavya_app/features/tools/presentation/controllers/tools_controller.dart';
import 'package:eklavya_app/features/tools/presentation/pages/exam_tools_page.dart';
import 'package:eklavya_app/features/tools/presentation/providers/tools_providers.dart';
import 'package:image_picker/image_picker.dart';

class MockToolsRepository implements ToolsRepository {
  OmrResultDto mockOmr = const OmrResultDto(
    templateId: 'jee_main_paper1_2026',
    detectedRollNumber: '1029481',
    confidenceScore: 0.99,
    totalBubblesDetected: 180,
    totalAttempted: 5,
    correctCount: 3,
    incorrectCount: 2,
    marksCalculated: 10,
    maxMarks: 40,
  );
  RankPredictionDto mockPrediction = const RankPredictionDto(
    exam: 'jee_main',
    predictedPercentile: 99.2,
    predictedAir: 8500,
    airRangeMin: 7900,
    airRangeMax: 9100,
    category: 'General',
    categoryRank: 8500,
    confidenceScore: 0.94,
    historicalTrend: [
      TrendPointDto(year: 2025, marks: 245, percentile: 98.9),
      TrendPointDto(year: 2024, marks: 245, percentile: 99.1),
    ],
    eligibleColleges: [
      EligibleCollegeDto(
          institute: 'NIT Trichy', branch: 'CSE', closingRank: 1100),
    ],
  );
  List<CollegeCutoffDto> mockColleges = const [
    CollegeCutoffDto(
      id: 'iit_bombay',
      name: 'IIT Bombay',
      exam: 'jee_advanced',
      nirfRank: 3,
      state: 'Maharashtra',
      city: 'Mumbai',
      branches: [
        BranchCutoffDto(
            branchCode: 'CSE',
            branchName: 'Computer Science',
            seats: 120,
            isEligible: false,
            cutoffForCategory: 68),
      ],
    ),
  ];

  String? lastOmrTemplate;
  String? lastScannedJson;
  String? lastExam;
  String? lastCategory;
  double? lastRawMarks;
  int? lastStudentAir;
  bool failPredict = false;

  @override
  Future<ApiResult<OmrResultDto>> evaluateOmr({
    File? omrImage,
    required String templateId,
    String? scannedAnswersJson,
  }) async {
    lastOmrTemplate = templateId;
    lastScannedJson = scannedAnswersJson;
    return ApiSuccess(mockOmr);
  }

  @override
  Future<ApiResult<RankPredictionDto>> predictRank({
    required String exam,
    required double rawMarks,
    required double maxMarks,
    required String category,
    String shiftDifficulty = 'moderate',
  }) async {
    lastExam = exam;
    lastRawMarks = rawMarks;
    lastCategory = category;
    if (failPredict) {
      return const ApiFailure(
          ApiError(code: 'INTERNAL_ERROR', message: 'predictor offline'));
    }
    return ApiSuccess(mockPrediction);
  }

  @override
  Future<ApiResult<List<CollegeCutoffDto>>> getCutoffs({
    String? exam,
    String category = 'General',
    int? studentAir,
  }) async {
    lastCategory = category;
    lastStudentAir = studentAir;
    return ApiSuccess(mockColleges);
  }
}

class FakeImagePicker implements ImagePickerGateway {
  XFile? galleryFile;
  @override
  Future<XFile?> pickFromCamera() async => null;
  @override
  Future<XFile?> pickFromGallery() async => galleryFile;
}

void main() {
  late MockToolsRepository repo;
  late FakeImagePicker picker;

  setUp(() {
    repo = MockToolsRepository();
    picker = FakeImagePicker();
  });

  ToolsController buildController() =>
      ToolsController(repository: repo, imagePicker: picker);

  group('ToolsController', () {
    test('scanned-answers parser builds the backend JSON object', () {
      final json = ToolsController.toScannedAnswersJson('1:a, 2: c ,3:B');
      expect(json, '{"1":"A","2":"C","3":"B"}');
      expect(ToolsController.toScannedAnswersJson(''), isNull);
    });

    test('OMR evaluation posts the template and detected pairs', () async {
      final controller = buildController();
      controller
        ..onOmrTemplateChanged('neet_ug_2026')
        ..onOmrDetectedAnswersChanged('1:A, 2:B');
      final ok = await controller.evaluateOmr();
      expect(ok, isTrue);
      expect(repo.lastOmrTemplate, 'neet_ug_2026');
      expect(repo.lastScannedJson, '{"1":"A","2":"B"}');
      expect(controller.state.omrResult?.marksCalculated, 10);
    });

    test('Use These Marks pipes OMR score into the predictor and switches tab',
        () async {
      final controller = buildController();
      await controller.evaluateOmr();
      controller.useOmrMarksInPredictor();
      expect(controller.state.activeTab, 1);
      expect(controller.state.rawMarks, 10);
      expect(controller.state.maxMarks, 40);
    });

    test('predict posts the form and auto-loads cutoffs with the predicted AIR',
        () async {
      final controller = buildController();
      controller
        ..onPredictorExamChanged('neet')
        ..onRawMarksChanged(655)
        ..onCategoryChanged('OBC-NCL');
      expect(controller.state.maxMarks, 720); // preset applied
      final ok = await controller.predict();
      expect(ok, isTrue);
      expect(repo.lastExam, 'neet');
      expect(repo.lastRawMarks, 655);
      expect(repo.lastCategory, 'OBC-NCL');
      expect(controller.state.prediction?.predictedAir, 8500);
      expect(repo.lastStudentAir, 8500);
    });

    test('predict failure surfaces the error', () async {
      repo.failPredict = true;
      final controller = buildController();
      final ok = await controller.predict();
      expect(ok, isFalse);
      expect(controller.state.predictionError, 'predictor offline');
    });
  });

  group('ExamToolsPage', () {
    Widget buildPage() => ProviderScope(
          overrides: [
            toolsRepositoryProvider.overrideWithValue(repo),
            imagePickerGatewayProvider.overrideWithValue(picker),
          ],
          child: const MaterialApp(home: ExamToolsPage()),
        );

    testWidgets('renders the three tabs and OMR template chips', (tester) async {
      await tester.pumpWidget(buildPage());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('OMR Grader'), findsOneWidget);
      expect(find.text('Rank Predictor'), findsOneWidget);
      expect(find.text('Cutoffs'), findsOneWidget);
      expect(find.text('JEE Main 2026 (75 Qs, +4/−1)'), findsOneWidget);
      expect(find.text('Upload OMR Sheet Photo'), findsOneWidget);
    });

    testWidgets('predictor tab shows the result card after predicting',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(1080, 2400));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(buildPage());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      await tester.tap(find.text('Rank Predictor'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Predict All-India Rank'));
      await tester.pumpAndSettle();

      expect(find.text('#8500'), findsWidgets);
      expect(find.text('99.20'), findsOneWidget);
      expect(find.text('2-Year Historical Trend (same marks)'), findsOneWidget);
      expect(find.text('NIT Trichy'), findsOneWidget);
    });

    testWidgets('cutoffs tab lists colleges with eligibility pills',
        (tester) async {
      await tester.pumpWidget(buildPage());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      await tester.tap(find.text('Cutoffs'));
      await tester.pumpAndSettle();

      expect(find.text('IIT Bombay'), findsOneWidget);
      expect(find.textContaining('Computer Science'), findsOneWidget);
      expect(find.text('Out of Range'), findsOneWidget);
      expect(find.text('NIRF #3'), findsOneWidget);
    });

    testWidgets(
        'Task 12.5 OMR backend notice, predictor confidence + explore CTA, and cutoff search + GAP-044 year label',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(1080, 2400));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(buildPage());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      // OMR honest backend-pending notice
      expect(find.byKey(const Key('omr_backend_notice')), findsOneWidget);

      // Predictor confidence badge & Explore colleges CTA switches to Cutoffs tab
      await tester.tap(find.text('Rank Predictor'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Predict All-India Rank'));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('predictor_confidence_badge')), findsOneWidget);
      expect(find.byKey(const Key('explore_colleges_btn')), findsOneWidget);

      await tester.tap(find.byKey(const Key('explore_colleges_btn')));
      await tester.pumpAndSettle();

      // Cutoffs tab: GAP-044 year label + search filter
      expect(find.byKey(const Key('cutoff_year_label')), findsOneWidget);
      await tester.enterText(
          find.byKey(const Key('cutoff_search_input')), 'NonExistentCollege');
      await tester.pumpAndSettle();
      expect(find.text('No institutes found'), findsOneWidget);
    });
  });
}
