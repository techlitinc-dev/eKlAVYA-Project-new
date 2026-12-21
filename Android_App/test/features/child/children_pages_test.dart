import 'package:eklavya_app/core/design_system/eklavya_theme.dart';
import 'package:eklavya_app/core/network/api_error.dart';
import 'package:eklavya_app/core/network/api_result.dart';
import 'package:eklavya_app/features/child/domain/models/child_profile.dart';
import 'package:eklavya_app/features/child/domain/repositories/child_repository.dart';
import 'package:eklavya_app/features/child/presentation/controllers/child_profiles_controller.dart';
import 'package:eklavya_app/features/child/presentation/pages/child_create_page.dart';
import 'package:eklavya_app/features/child/presentation/pages/child_profile_page.dart';
import 'package:eklavya_app/features/child/presentation/pages/children_list_page.dart';
import 'package:eklavya_app/features/child/presentation/providers/child_providers.dart';
import 'package:eklavya_app/router/routes.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

class _MockChildRepository extends Mock implements ChildRepository {}

void main() {
  late _MockChildRepository repository;
  late List<ChildProfile> serverChildren;

  const initialChild = ChildProfile(
    childId: 'child_1',
    parentId: 'parent_1',
    name: 'Aarav Sharma',
    age: 16,
    grade: 11,
    currentLevel: 'intermediate',
    exam: 'JEE',
    username: 'aarav_sharma',
    email: 'aarav@example.com',
  );

  setUpAll(() {
    registerFallbackValue(ChildGradeOption.class11);
    registerFallbackValue(ChildLevelOption.intermediate);
    registerFallbackValue(ChildExamOption.jee);
  });

  setUp(() {
    repository = _MockChildRepository();
    serverChildren = <ChildProfile>[initialChild];

    when(() => repository.listChildren(parentId: 'parent_1'))
        .thenAnswer((_) async => ApiSuccess(List.of(serverChildren)));
  });

  Widget buildRouterTestApp({String initialLocation = AppRoutes.parentChildren}) {
    final router = GoRouter(
      initialLocation: initialLocation,
      routes: [
        GoRoute(
          path: AppRoutes.parentChildren,
          builder: (context, state) => const ChildrenListPage(),
        ),
        GoRoute(
          path: AppRoutes.parentChildrenCreate,
          builder: (context, state) => const ChildCreatePage(),
        ),
        GoRoute(
          path: AppRoutes.parentChildrenLink,
          builder: (context, state) =>
              const Scaffold(body: Text('LinkChildRoute')),
        ),
        GoRoute(
          path: AppRoutes.parentChildDetail,
          builder: (context, state) => ChildProfilePage(
            childId: state.pathParameters['childId'] ?? '',
          ),
        ),
      ],
    );

    return ProviderScope(
      overrides: [
        childRepositoryProvider.overrideWithValue(repository),
        childProfilesControllerProvider.overrideWith(
          (ref) => ChildProfilesController(
            repository: repository,
            parentIdReader: () => 'parent_1',
          ),
        ),
      ],
      child: MaterialApp.router(
        theme: EklavyaTheme.lightTheme,
        routerConfig: router,
      ),
    );
  }

  group('ChildrenListPage, ChildCreatePage & ChildProfilePage (Task 5.3)', () {
    testWidgets(
        'ChildrenListPage renders avatar initial, chips, Linked pill & FAB',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(430, 932));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(buildRouterTestApp());
      await tester.pumpAndSettle();

      expect(find.text('Children'), findsOneWidget);
      expect(find.text('A'), findsOneWidget);
      expect(find.text('Aarav Sharma'), findsOneWidget);
      expect(find.text('Class 11'), findsOneWidget);
      expect(find.text('JEE'), findsOneWidget);
      expect(find.text('Linked'), findsOneWidget);
      expect(find.text('Add Child'), findsOneWidget);
    });

    testWidgets(
        'ChildCreatePage shows inline validation errors and refuses invalid submit',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(430, 932));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        buildRouterTestApp(initialLocation: AppRoutes.parentChildrenCreate),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.descendant(
          of: find.byKey(const Key('child_age_field')),
          matching: find.byType(TextField),
        ),
        '5',
      );
      await tester.enterText(
        find.descendant(
          of: find.byKey(const Key('child_email_field')),
          matching: find.byType(TextField),
        ),
        'bad-email',
      );
      await tester.enterText(
        find.descendant(
          of: find.byKey(const Key('child_password_field')),
          matching: find.byType(TextField),
        ),
        'weak',
      );

      final submitBtn = find.byKey(const Key('create_child_submit_button'));
      await tester.drag(
        find.byType(SingleChildScrollView).first,
        const Offset(0, -500),
      );
      await tester.pumpAndSettle();
      await tester.tap(submitBtn);
      await tester.pumpAndSettle();

      expect(find.text('Name is required.'), findsOneWidget);
      expect(find.text('Age must be between 6 and 18.'), findsOneWidget);
      expect(
        find.text('Please enter a valid student email address.'),
        findsOneWidget,
      );
      expect(
        find.textContaining('8–50 characters with at least one letter'),
        findsOneWidget,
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
    });

    testWidgets(
        'create flow shows credentials GlassDialog before popping and refreshes list',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(430, 932));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      const createdChild = ChildProfile(
        childId: 'child_2',
        parentId: 'parent_1',
        name: 'Diya Patel',
        age: 17,
        grade: 12,
        currentLevel: 'advanced',
        exam: 'NEET',
        username: 'diya_patel',
        email: 'diya@example.com',
      );

      when(
        () => repository.createChild(
          parentId: 'parent_1',
          name: 'Diya Patel',
          age: 17,
          grade: ChildGradeOption.class12,
          level: ChildLevelOption.advanced,
          exam: ChildExamOption.neet,
          email: 'diya@example.com',
          password: 'Password1',
        ),
      ).thenAnswer((_) async {
        serverChildren = [initialChild, createdChild];
        return const ApiSuccess(
          CreateChildResult(
            profile: createdChild,
            username: 'diya_patel',
            temporaryPassword: 'Password1',
          ),
        );
      });

      await tester.pumpWidget(buildRouterTestApp());
      await tester.pumpAndSettle();
      expect(find.text('Aarav Sharma'), findsOneWidget);

      await tester.tap(find.byKey(const Key('add_child_fab')));
      await tester.pumpAndSettle();
      expect(find.text('Create Student Profile'), findsOneWidget);

      await tester.enterText(
        find.descendant(
          of: find.byKey(const Key('child_name_field')),
          matching: find.byType(TextField),
        ),
        'Diya Patel',
      );
      await tester.enterText(
        find.descendant(
          of: find.byKey(const Key('child_age_field')),
          matching: find.byType(TextField),
        ),
        '17',
      );
      await tester.tap(find.byKey(const Key('grade_chip_12')));
      await tester.tap(find.byKey(const Key('level_chip_advanced')));
      await tester.ensureVisible(find.byKey(const Key('exam_chip_NEET')));
      await tester.tap(find.byKey(const Key('exam_chip_NEET')));

      await tester.enterText(
        find.descendant(
          of: find.byKey(const Key('child_email_field')),
          matching: find.byType(TextField),
        ),
        'diya@example.com',
      );
      await tester.enterText(
        find.descendant(
          of: find.byKey(const Key('child_password_field')),
          matching: find.byType(TextField),
        ),
        'Password1',
      );

      final submitBtn = find.byKey(const Key('create_child_submit_button'));
      await tester.drag(
        find.byType(SingleChildScrollView).first,
        const Offset(0, -500),
      );
      await tester.pumpAndSettle();
      await tester.tap(submitBtn);
      await tester.pumpAndSettle();

      // Credentials dialog is displayed BEFORE popping back to ChildrenListPage.
      expect(find.text('Save Student Credentials'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('copy_username_tile')),
          matching: find.text('diya_patel'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('copy_password_tile')),
          matching: find.text('Password1'),
        ),
        findsOneWidget,
      );
      expect(find.text('Create Student Profile'), findsOneWidget);

      // Acknowledge credentials to pop and refresh list.
      await tester.tap(find.text('I saved these'));
      await tester.pumpAndSettle();

      expect(find.text('Children'), findsOneWidget);
      expect(find.text('Diya Patel'), findsOneWidget);
      verify(() => repository.listChildren(parentId: 'parent_1'))
          .called(greaterThanOrEqualTo(2));
    });

    testWidgets(
        'ChildProfilePage supports edit, honest reset-unavailable state, link entry & delete confirm',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(430, 932));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      const updatedChild = ChildProfile(
        childId: 'child_1',
        parentId: 'parent_1',
        name: 'Aarav Updated',
        age: 16,
        grade: 11,
        currentLevel: 'intermediate',
        exam: 'JEE',
        username: 'aarav_sharma',
        email: 'aarav@example.com',
      );

      when(
        () => repository.updateChild(
          parentId: 'parent_1',
          childId: 'child_1',
          name: 'Aarav Updated',
          age: 16,
          grade: ChildGradeOption.class11,
          level: ChildLevelOption.intermediate,
        ),
      ).thenAnswer((_) async {
        serverChildren = [updatedChild];
        return const ApiSuccess(updatedChild);
      });

      when(
        () => repository.deleteChild(parentId: 'parent_1', childId: 'child_1'),
      ).thenAnswer((_) async {
        serverChildren = [];
        return const ApiSuccess('Deleted child_1');
      });

      await tester.pumpWidget(buildRouterTestApp());
      await tester.pumpAndSettle();

      // Open profile from list card.
      await tester.tap(find.byKey(const Key('child_card_child_1')));
      await tester.pumpAndSettle();

      expect(find.text('Aarav Sharma'), findsAtLeastNWidgets(1));
      expect(find.text('Reset Student Credentials'), findsOneWidget);
      expect(find.text('Unavailable'), findsOneWidget);
      expect(find.text('Reset Password (Unavailable)'), findsOneWidget);
      expect(find.text('Link Another Existing Student'), findsOneWidget);

      // Edit profile -> save -> snackbar + refreshed name.
      await tester.tap(find.byKey(const Key('child_profile_edit_button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(
          of: find.byKey(const Key('child_name_field')),
          matching: find.byType(TextField),
        ),
        'Aarav Updated',
      );
      await tester.tap(find.byKey(const Key('save_child_edit_button')));
      await tester.pumpAndSettle();

      expect(find.text('Aarav Updated profile updated'), findsOneWidget);
      expect(find.text('Aarav Updated'), findsAtLeastNWidgets(1));

      // Dismiss snackbar animation and scroll cleanly to delete button.
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();

      // Delete profile -> confirm dialog -> Cancel keeps record, Delete removes & pops.
      final deleteBtn = find.byKey(const Key('delete_child_button'));
      await tester.dragUntilVisible(
        deleteBtn,
        find.byType(SingleChildScrollView).first,
        const Offset(0, -250),
      );
      await tester.tap(deleteBtn);
      await tester.pumpAndSettle();

      expect(find.text('Delete Child Profile'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      verifyNever(
        () => repository.deleteChild(
          parentId: any(named: 'parentId'),
          childId: any(named: 'childId'),
        ),
      );

      await tester.tap(deleteBtn);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();

      expect(find.text('Aarav Updated profile deleted'), findsOneWidget);
      expect(find.text('No Children Linked Yet'), findsOneWidget);
      verify(
        () => repository.deleteChild(parentId: 'parent_1', childId: 'child_1'),
      ).called(1);
    });

    testWidgets(
        'failed create shows ErrorState and never opens credentials dialog (GAP-030)',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(430, 932));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      when(
        () => repository.createChild(
          parentId: 'parent_1',
          name: any(named: 'name'),
          age: 16,
          grade: ChildGradeOption.class11,
          level: ChildLevelOption.intermediate,
          exam: ChildExamOption.jee,
          email: 'taken@example.com',
          password: 'Password1',
        ),
      ).thenAnswer(
        (_) async => const ApiFailure(
          ApiError(
            code: 'DUPLICATE_STUDENT',
            message: 'Student email already exists.',
            httpStatus: 400,
          ),
        ),
      );

      await tester.pumpWidget(
        buildRouterTestApp(initialLocation: AppRoutes.parentChildrenCreate),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.descendant(
          of: find.byKey(const Key('child_name_field')),
          matching: find.byType(TextField),
        ),
        'Kabir Verma',
      );
      await tester.enterText(
        find.descendant(
          of: find.byKey(const Key('child_email_field')),
          matching: find.byType(TextField),
        ),
        'taken@example.com',
      );
      await tester.enterText(
        find.descendant(
          of: find.byKey(const Key('child_password_field')),
          matching: find.byType(TextField),
        ),
        'Password1',
      );

      final submitBtn = find.byKey(const Key('create_child_submit_button'));
      await tester.drag(
        find.byType(SingleChildScrollView).first,
        const Offset(0, -500),
      );
      await tester.pumpAndSettle();
      await tester.tap(submitBtn);
      await tester.pumpAndSettle();

      expect(find.text('Could Not Create Profile'), findsOneWidget);
      expect(find.text('Student email already exists.'), findsOneWidget);
      expect(find.text('Save Student Credentials'), findsNothing);
      expect(find.text('Create Student Profile'), findsOneWidget);
    });
  });
}
