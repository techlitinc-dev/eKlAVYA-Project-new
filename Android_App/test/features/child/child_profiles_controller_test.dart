import 'package:eklavya_app/core/design_system/eklavya_theme.dart';
import 'package:eklavya_app/core/network/api_error.dart';
import 'package:eklavya_app/core/network/api_result.dart';
import 'package:eklavya_app/features/child/domain/models/child_profile.dart';
import 'package:eklavya_app/features/child/domain/repositories/child_repository.dart';
import 'package:eklavya_app/features/child/presentation/controllers/child_profiles_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

class _MockChildRepository extends Mock implements ChildRepository {}

void main() {
  late _MockChildRepository repository;
  late ChildProfilesController controller;
  String? currentParentId;

  const existingChild = ChildProfile(
    childId: 'child_1',
    parentId: 'parent_1',
    name: 'Aarav Sharma',
    age: 16,
    grade: 11,
    currentLevel: 'intermediate',
    exam: 'JEE',
    username: 'aarav_jee',
    email: 'aarav@example.com',
  );

  setUpAll(() {
    registerFallbackValue(ChildGradeOption.class11);
    registerFallbackValue(ChildLevelOption.intermediate);
    registerFallbackValue(ChildExamOption.jee);
  });

  setUp(() {
    repository = _MockChildRepository();
    currentParentId = 'parent_1';
    controller = ChildProfilesController(
      repository: repository,
      parentIdReader: () => currentParentId,
    );
  });

  group('ChildProfilesController list & pull-to-refresh', () {
    test('loadChildren populates children and refresh preserves list on error',
        () async {
      when(() => repository.listChildren(parentId: 'parent_1'))
          .thenAnswer((_) async => const ApiSuccess([existingChild]));

      await controller.loadChildren();
      expect(controller.state.isLoading, isFalse);
      expect(controller.state.children, [existingChild]);
      expect(controller.state.error, isNull);

      when(() => repository.listChildren(parentId: 'parent_1')).thenAnswer(
        (_) async => const ApiFailure(
          ApiError(
            code: 'NETWORK_ERROR',
            message: 'Offline',
            type: ApiErrorType.network,
          ),
        ),
      );

      await controller.refresh();
      expect(controller.state.isRefreshing, isFalse);
      expect(controller.state.children, [existingChild]);
      expect(controller.state.error?.code, 'NETWORK_ERROR');
    });
  });

  group('ChildProfilesController create validation & optimistic-off CRUD', () {
    test('rejects invalid name, age (outside 6–18), grade, level, email, password',
        () async {
      final result = await controller.createChild(
        name: ' ',
        age: 5,
        grade: null,
        level: null,
        email: 'bad-email',
        password: 'short',
      );

      expect(result, isNull);
      expect(controller.state.fieldErrors['name'], 'Name is required.');
      expect(
        controller.state.fieldErrors['age'],
        'Age must be between 6 and 18.',
      );
      expect(
        controller.state.fieldErrors['grade'],
        'Please select a grade/class.',
      );
      expect(
        controller.state.fieldErrors['level'],
        'Please select a preparation level.',
      );
      expect(
        controller.state.fieldErrors['email'],
        'Please enter a valid student email address.',
      );
      expect(
        controller.state.fieldErrors['password'],
        contains('8–50 characters'),
      );
      verifyNever(
        () => repository.createChild(
          parentId: any(named: 'parentId'),
          name: any(named: 'name'),
          age: any(named: 'age'),
          grade: any(named: 'grade'),
          level: any(named: 'level'),
          exam: any(named: 'exam'),
          email: any(named: 'email'),
          password: any(named: 'password'),
        ),
      );

      // Upper age boundary 19 rejected as well.
      final tooOld = await controller.createChild(
        name: 'Aarav',
        age: 19,
        grade: ChildGradeOption.class12,
        level: ChildLevelOption.advanced,
        email: 'aarav@example.com',
        password: 'Password1',
      );
      expect(tooOld, isNull);
      expect(
        controller.state.fieldErrors['age'],
        'Age must be between 6 and 18.',
      );
    });

    test('createChild does not mutate list on failure and exposes 422 field errors',
        () async {
      when(
        () => repository.createChild(
          parentId: 'parent_1',
          name: any(named: 'name'),
          age: 16,
          grade: ChildGradeOption.class11,
          level: ChildLevelOption.intermediate,
          exam: ChildExamOption.jee,
          email: 'aarav@example.com',
          password: 'Password1',
        ),
      ).thenAnswer(
        (_) async => const ApiFailure(
          ApiError(
            code: 'VALIDATION_ERROR',
            message: 'Email already taken',
            httpStatus: 422,
            type: ApiErrorType.validation,
            details: [
              {
                'loc': ['body', 'email'],
                'msg': 'Student email already registered',
              }
            ],
          ),
        ),
      );

      final res = await controller.createChild(
        name: 'Aarav Sharma',
        age: 16,
        grade: ChildGradeOption.class11,
        level: ChildLevelOption.intermediate,
        email: 'aarav@example.com',
        password: 'Password1',
      );

      expect(res, isNull);
      expect(controller.state.isMutating, isFalse);
      expect(controller.state.children, isEmpty);
      expect(
        controller.state.fieldErrors['email'],
        'Student email already registered',
      );
    });

    test('createChild & updateChild mutate state only after ApiSuccess',
        () async {
      const createdOutcome = CreateChildResult(
        profile: existingChild,
        username: 'aarav_jee',
        temporaryPassword: 'Password1',
      );
      when(
        () => repository.createChild(
          parentId: 'parent_1',
          name: 'Aarav Sharma',
          age: 16,
          grade: ChildGradeOption.class11,
          level: ChildLevelOption.intermediate,
          exam: ChildExamOption.jee,
          email: 'aarav@example.com',
          password: 'Password1',
        ),
      ).thenAnswer((_) async => const ApiSuccess(createdOutcome));

      final created = await controller.createChild(
        name: 'Aarav Sharma',
        age: 16,
        grade: ChildGradeOption.class11,
        level: ChildLevelOption.intermediate,
        email: 'aarav@example.com',
        password: 'Password1',
      );

      expect(created, createdOutcome);
      expect(controller.state.children, [existingChild]);
      expect(controller.state.lastCreatedCredentials, createdOutcome);

      const updatedProfile = ChildProfile(
        childId: 'child_1',
        parentId: 'parent_1',
        name: 'Aarav Senior',
        age: 17,
        grade: 12,
        currentLevel: 'advanced',
        exam: 'JEE',
        username: 'aarav_jee',
        email: 'aarav@example.com',
      );
      when(
        () => repository.updateChild(
          parentId: 'parent_1',
          childId: 'child_1',
          name: 'Aarav Senior',
          age: 17,
          grade: ChildGradeOption.class12,
          level: ChildLevelOption.advanced,
        ),
      ).thenAnswer((_) async => const ApiSuccess(updatedProfile));

      final updated = await controller.updateChild(
        childId: 'child_1',
        name: 'Aarav Senior',
        age: 17,
        grade: ChildGradeOption.class12,
        level: ChildLevelOption.advanced,
      );

      expect(updated, updatedProfile);
      expect(controller.state.children, [updatedProfile]);
    });

    test('deleteChild requires confirmation and only removes on API success',
        () async {
      when(() => repository.listChildren(parentId: 'parent_1'))
          .thenAnswer((_) async => const ApiSuccess([existingChild]));
      await controller.loadChildren();

      // Unconfirmed delete does not touch repository or list.
      final unconfirmed = await controller.deleteChild(
        childId: 'child_1',
        confirmed: false,
      );
      expect(unconfirmed, isFalse);
      expect(controller.state.children, [existingChild]);
      verifyNever(
        () => repository.deleteChild(
          parentId: any(named: 'parentId'),
          childId: any(named: 'childId'),
        ),
      );

      // Failure keeps item in list (optimistic-off).
      when(
        () => repository.deleteChild(parentId: 'parent_1', childId: 'child_1'),
      ).thenAnswer(
        (_) async => const ApiFailure(
          ApiError(code: 'SERVER_ERROR', message: 'Delete failed'),
        ),
      );
      final failed = await controller.deleteChild(
        childId: 'child_1',
        confirmed: true,
      );
      expect(failed, isFalse);
      expect(controller.state.children, [existingChild]);
      expect(controller.state.error?.message, 'Delete failed');

      // Confirmed success removes child cleanly.
      when(
        () => repository.deleteChild(parentId: 'parent_1', childId: 'child_1'),
      ).thenAnswer((_) async => const ApiSuccess('Deleted child_1'));
      final deleted = await controller.deleteChild(
        childId: 'child_1',
        confirmed: true,
      );
      expect(deleted, isTrue);
      expect(controller.state.children, isEmpty);
      expect(controller.state.successMessage, 'Deleted child_1');
    });
  });

  group('showDeleteChildConfirmDialog GlassDialog integration', () {
    testWidgets('returns false on Cancel and true on Delete confirm',
        (tester) async {
      bool? lastResult;
      await tester.pumpWidget(
        MaterialApp(
          theme: EklavyaTheme.lightTheme,
          home: Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () async {
                  lastResult = await showDeleteChildConfirmDialog(
                    context,
                    child: existingChild,
                  );
                },
                child: const Text('Open Confirm'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Confirm'));
      await tester.pumpAndSettle();
      expect(find.text('Delete Child Profile'), findsOneWidget);
      expect(
        find.text('Are you sure you want to delete Aarav Sharma?'),
        findsOneWidget,
      );
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(lastResult, isFalse);

      await tester.tap(find.text('Open Confirm'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(lastResult, isTrue);
    });
  });
}
