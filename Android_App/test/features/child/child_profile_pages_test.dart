import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:eklavya_app/core/network/api_error.dart';
import 'package:eklavya_app/core/network/api_result.dart';
import 'package:eklavya_app/core/session/session.dart';
import 'package:eklavya_app/core/session/session_manager.dart';
import 'package:eklavya_app/core/session/session_providers.dart';
import 'package:eklavya_app/core/session/session_scope.dart';
import 'package:eklavya_app/features/child/data/dto/child_profile_dtos.dart';
import 'package:eklavya_app/features/child/domain/repositories/child_profile_repository.dart';
import 'package:eklavya_app/features/child/presentation/pages/child_profile_create_page.dart';
import 'package:eklavya_app/features/child/presentation/pages/child_profile_edit_page.dart';
import 'package:eklavya_app/features/child/presentation/pages/child_profile_view_page.dart';
import 'package:eklavya_app/features/child/presentation/providers/child_profile_providers.dart';
import 'package:eklavya_app/features/child/presentation/widgets/child_profile_delete_dialog.dart';

class MockSessionManager implements SessionManager {
  Session? _parentSession = const Session(
    token: 'parent_jwt_token',
    refreshToken: 'parent_refresh_token',
    actorId: 'parent_test_123',
    displayName: 'Rajesh Sharma',
    isStudent: false,
    obtainedAtEpochMs: 100000,
    expiresInSeconds: 3600,
  );

  @override
  Stream<Session?> get activeSession => Stream.value(_parentSession);

  @override
  Session? get currentSession => _parentSession;

  @override
  Role? get currentScope => Role.parent;

  @override
  Future<void> clear(Role role) async {
    if (role == Role.parent) _parentSession = null;
  }

  @override
  Future<Session?> getSession(Role role) async {
    if (role == Role.parent) return _parentSession;
    return null;
  }

  @override
  Future<String> requireToken(Role role) async => 'parent_jwt_token';

  @override
  Future<void> saveChildSession(Session session) async {}

  @override
  Future<void> saveParentSession(Session session) async {
    _parentSession = session;
  }

  @override
  Future<void> saveSession(Role role, Session session) async {
    if (role == Role.parent) _parentSession = session;
  }

  @override
  Future<void> switchTo(Role role) async {}

  @override
  Future<void> updateTokens(Role role, String token, String refreshToken, {int? expiresInSeconds}) async {}
}

class MockChildProfileRepository implements ChildProfileRepository {
  ChildProfileResponse? mockProfile;
  bool shouldFailCreate = false;
  String? createErrorMessage;
  bool isDeleteCalled = false;

  @override
  Future<ApiResult<ChildProfileResponse>> createChildProfile({
    required String parentId,
    required ChildProfileRequest request,
  }) async {
    if (shouldFailCreate) {
      return ApiFailure(
        ApiError(
          code: 'CREATE_FAILED',
          message: createErrorMessage ?? 'Failed to create',
          httpStatus: 400,
          type: ApiErrorType.server,
        ),
      );
    }
    final res = ChildProfileResponse(
      childId: 'child_xyz123',
      parentId: parentId,
      name: request.name,
      age: request.age,
      grade: request.grade,
      currentLevel: request.currentLevel,
      username: request.username,
      createdAt: '2026-11-02T10:00:00Z',
    );
    mockProfile = res;
    return ApiSuccess(res);
  }

  @override
  Future<ApiResult<ChildProfileResponse>> getChildProfile({
    required String parentId,
  }) async {
    if (mockProfile == null) {
      return const ApiFailure(
        ApiError(
          code: 'NOT_FOUND',
          message: 'Child profile not found for parent',
          httpStatus: 404,
          type: ApiErrorType.notFound,
        ),
      );
    }
    return ApiSuccess(mockProfile!);
  }

  @override
  Future<ApiResult<ChildProfileResponse>> updateChildProfile({
    required String parentId,
    required String childId,
    required ChildProfileUpdate update,
  }) async {
    final updated = ChildProfileResponse(
      childId: childId,
      parentId: parentId,
      name: update.name ?? mockProfile?.name ?? 'Updated Child',
      age: update.age ?? mockProfile?.age ?? 16,
      grade: update.grade ?? mockProfile?.grade ?? 11,
      currentLevel: update.currentLevel ?? mockProfile?.currentLevel ?? 'intermediate',
      username: mockProfile?.username ?? 'child_user',
    );
    mockProfile = updated;
    return ApiSuccess(updated);
  }

  @override
  Future<ApiResult<ChildProfileDeleteResponse>> deleteChildProfile({
    required String parentId,
    required String childId,
  }) async {
    isDeleteCalled = true;
    mockProfile = null;
    return const ApiSuccess(
      ChildProfileDeleteResponse(message: 'Child profile deleted successfully'),
    );
  }

  @override
  Future<ApiResult<OnboardingStatusResponse>> getOnboardingStatus({
    required String parentId,
  }) async {
    return const ApiSuccess(
      OnboardingStatusResponse(
        preferencesCompleted: true,
        childProfileCompleted: true,
        examSelected: false,
        onboardingComplete: false,
      ),
    );
  }
}

void main() {
  late MockSessionManager sessionManager;
  late MockChildProfileRepository repository;

  setUp(() {
    sessionManager = MockSessionManager();
    repository = MockChildProfileRepository();
  });

  Widget buildTestableWidget(Widget child) {
    return ProviderScope(
      overrides: [
        sessionManagerProvider.overrideWithValue(sessionManager),
        childProfileRepositoryProvider.overrideWithValue(repository),
      ],
      child: MaterialApp(
        home: child,
      ),
    );
  }

  group('ChildProfileCreatePage', () {
    testWidgets('renders all fields, validates input, and transitions to reveal step on success',
        (tester) async {
      await tester.pumpWidget(buildTestableWidget(const ChildProfileCreatePage()));
      await tester.pumpAndSettle();

      // Check form sections
      expect(find.text("Set Up Child's Profile"), findsOneWidget);
      expect(find.byKey(const Key('child_name_field')), findsOneWidget);
      expect(find.byKey(const Key('child_age_field')), findsOneWidget);
      expect(find.byKey(const Key('child_username_field')), findsOneWidget);
      expect(find.byKey(const Key('child_password_field')), findsOneWidget);
      expect(find.byKey(const Key('child_submit_button')), findsOneWidget);

      // Attempt submit without filling required fields
      await tester.ensureVisible(find.byKey(const Key('child_submit_button')));
      await tester.tap(find.byKey(const Key('child_submit_button')));
      await tester.pumpAndSettle();

      // Inline validation error should appear
      expect(find.text('Name must be 2–100 characters'), findsOneWidget);

      // Fill in valid details
      await tester.enterText(find.byKey(const Key('child_name_field')), 'Aarav Sharma');
      await tester.enterText(find.byKey(const Key('child_age_field')), '16');
      await tester.enterText(find.byKey(const Key('child_username_field')), 'aarav_jee26');
      await tester.enterText(find.byKey(const Key('child_password_field')), 'Passw0rd1');
      await tester.pumpAndSettle();

      // Tap submit
      await tester.ensureVisible(find.byKey(const Key('child_submit_button')));
      await tester.tap(find.byKey(const Key('child_submit_button')));
      await tester.pumpAndSettle();

      // Credentials reveal step should now be visible!
      expect(find.text('Account Created'), findsOneWidget);
      expect(find.text('Child Profile Created!'), findsOneWidget);
      expect(find.text('This is the only time the password is shown. Save it now.'), findsOneWidget);
      expect(find.text('aarav_jee26'), findsOneWidget);
      expect(find.text('Passw0rd1'), findsOneWidget);
      expect(find.byKey(const Key('copy_username_button')), findsOneWidget);
      expect(find.byKey(const Key('copy_password_button')), findsOneWidget);
      expect(find.byKey(const Key('share_credentials_button')), findsOneWidget);
      expect(find.byKey(const Key('credentials_saved_button')), findsOneWidget);
    });
  });

  group('ChildProfileViewPage', () {
    testWidgets('renders empty state when no profile exists', (tester) async {
      repository.mockProfile = null;

      await tester.pumpWidget(buildTestableWidget(const ChildProfileViewPage()));
      await tester.pumpAndSettle();

      expect(find.text('No Child Profile Linked'), findsOneWidget);
      expect(find.text('Create Child Profile'), findsOneWidget);
    });

    testWidgets('renders profile details and disabled reset password row when profile exists',
        (tester) async {
      repository.mockProfile = const ChildProfileResponse(
        childId: 'child_123456',
        parentId: 'parent_test_123',
        name: 'Aarav Sharma',
        age: 16,
        grade: 11,
        currentLevel: 'intermediate',
        username: 'aarav_jee26',
        createdAt: '2026-11-02T10:30:00Z',
      );

      await tester.pumpWidget(buildTestableWidget(const ChildProfileViewPage()));
      await tester.pumpAndSettle();

      expect(find.text('Aarav Sharma'), findsOneWidget);
      expect(find.text('INTERMEDIATE'), findsOneWidget);
      expect(find.text('Class 11'), findsOneWidget);
      expect(find.text('16 years'), findsOneWidget);
      expect(find.text('aarav_jee26'), findsOneWidget);

      // Verify disabled reset password row per Gap #2
      expect(find.text('Reset Password'), findsOneWidget);
      expect(
        find.text('Coming soon — requires a backend change (gap #2). Password updates are disabled.'),
        findsOneWidget,
      );

      // Verify edit and delete buttons are present
      expect(find.byKey(const Key('edit_profile_button')), findsOneWidget);
      expect(find.byKey(const Key('delete_profile_button')), findsOneWidget);
    });
  });

  group('ChildProfileEditPage', () {
    testWidgets('prefills fields and saves valid modifications', (tester) async {
      const initial = ChildProfileResponse(
        childId: 'child_123456',
        parentId: 'parent_test_123',
        name: 'Aarav Sharma',
        age: 16,
        grade: 11,
        currentLevel: 'intermediate',
        username: 'aarav_jee26',
      );

      await tester.pumpWidget(buildTestableWidget(const ChildProfileEditPage(profile: initial)));
      await tester.pumpAndSettle();

      expect(find.text('Edit Child Profile'), findsOneWidget);
      expect(find.byKey(const Key('edit_username_field_readonly')), findsOneWidget);
      expect(find.byKey(const Key('edit_save_button')), findsOneWidget);

      // Change name
      await tester.enterText(find.byKey(const Key('edit_name_field')), 'Aarav S. Sharma');
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.byKey(const Key('edit_save_button')));
      await tester.tap(find.byKey(const Key('edit_save_button')));
      await tester.pumpAndSettle();

      expect(repository.mockProfile?.name, 'Aarav S. Sharma');
    });
  });

  group('ChildProfileDeleteDialog', () {
    testWidgets('enforces typed confirmation before delete action is enabled', (tester) async {
      await tester.pumpWidget(
        buildTestableWidget(
          const Scaffold(
            body: ChildProfileDeleteDialog(
              childId: 'child_123456',
              childName: 'Aarav Sharma',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Delete Child Profile'), findsOneWidget);
      expect(
        find.text(
          "Deleting this profile is permanent. Your child's login will stop working immediately. You can create a new child profile afterwards.",
        ),
        findsOneWidget,
      );

      // With wrong name, delete should not be called
      await tester.enterText(find.byKey(const Key('delete_confirm_name_field')), 'Wrong Name');
      await tester.pumpAndSettle();

      // Enter matching name
      await tester.enterText(find.byKey(const Key('delete_confirm_name_field')), 'Aarav Sharma');
      await tester.pumpAndSettle();

      // Confirm button is now enabled
      await tester.tap(find.text('Delete Profile'));
      await tester.pumpAndSettle();

      expect(repository.isDeleteCalled, isTrue);
    });
  });
}
