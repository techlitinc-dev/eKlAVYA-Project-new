import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eklavya_app/core/network/api_result.dart';
import 'package:eklavya_app/features/child/data/datasources/child_profile_remote_data_source.dart';
import 'package:eklavya_app/features/child/data/dto/child_profile_dtos.dart';
import 'package:eklavya_app/features/child/data/repositories/child_profile_repository_impl.dart';

class FakeChildProfileRemoteDataSource implements ChildProfileRemoteDataSource {
  ChildProfileResponse? mockProfile;
  OnboardingStatusResponse? mockStatus;
  ChildProfileDeleteResponse? mockDeleteResponse;
  DioException? errorToThrow;

  @override
  Future<ChildProfileResponse> createChildProfile({
    required String parentId,
    required ChildProfileRequest request,
  }) async {
    if (errorToThrow != null) throw errorToThrow!;
    return mockProfile ??
        ChildProfileResponse(
          childId: 'child_123',
          parentId: parentId,
          name: request.name,
          age: request.age,
          grade: request.grade,
          currentLevel: request.currentLevel,
          username: request.username,
          createdAt: '2026-11-02T10:00:00Z',
          updatedAt: '2026-11-02T10:00:00Z',
        );
  }

  @override
  Future<ChildProfileResponse> getChildProfile({
    required String parentId,
  }) async {
    if (errorToThrow != null) throw errorToThrow!;
    if (mockProfile == null) {
      throw DioException(
        requestOptions: RequestOptions(path: '/api/onboarding/child'),
        response: Response(
          statusCode: 404,
          data: {'detail': 'Child profile not found for parent: $parentId'},
          requestOptions: RequestOptions(path: '/api/onboarding/child'),
        ),
        type: DioExceptionType.badResponse,
      );
    }
    return mockProfile!;
  }

  @override
  Future<ChildProfileResponse> updateChildProfile({
    required String parentId,
    required String childId,
    required ChildProfileUpdate update,
  }) async {
    if (errorToThrow != null) throw errorToThrow!;
    final base = mockProfile ??
        ChildProfileResponse(
          childId: childId,
          parentId: parentId,
          name: 'Original Name',
          age: 16,
          grade: 11,
          currentLevel: 'intermediate',
          username: 'original_user',
        );

    return ChildProfileResponse(
      childId: base.childId,
      parentId: base.parentId,
      name: update.name ?? base.name,
      age: update.age ?? base.age,
      grade: update.grade ?? base.grade,
      currentLevel: update.currentLevel ?? base.currentLevel,
      username: base.username, // username never changed per Gap #2
      createdAt: base.createdAt,
      updatedAt: '2026-11-02T12:00:00Z',
    );
  }

  @override
  Future<ChildProfileDeleteResponse> deleteChildProfile({
    required String parentId,
    required String childId,
  }) async {
    if (errorToThrow != null) throw errorToThrow!;
    return mockDeleteResponse ??
        const ChildProfileDeleteResponse(message: 'Child profile deleted successfully');
  }

  @override
  Future<OnboardingStatusResponse> getOnboardingStatus({
    required String parentId,
  }) async {
    if (errorToThrow != null) throw errorToThrow!;
    return mockStatus ??
        const OnboardingStatusResponse(
          preferencesCompleted: true,
          childProfileCompleted: true,
          examSelected: false,
          onboardingComplete: false,
        );
  }
}

void main() {
  late FakeChildProfileRemoteDataSource fakeRemote;
  late ChildProfileRepositoryImpl repository;

  setUp(() {
    fakeRemote = FakeChildProfileRemoteDataSource();
    repository = ChildProfileRepositoryImpl(remoteDataSource: fakeRemote);
  });

  group('ChildProfileRepository - createChildProfile (E1)', () {
    const req = ChildProfileRequest(
      name: 'Aarav Sharma',
      age: 16,
      grade: 11,
      currentLevel: 'intermediate',
      username: 'aarav_jee',
      password: 'Passw0rd1',
    );

    test('returns ApiSuccess with 201 ChildProfileResponse on success', () async {
      final result = await repository.createChildProfile(
        parentId: 'parent_123',
        request: req,
      );

      expect(result, isA<ApiSuccess<ChildProfileResponse>>());
      final value = (result as ApiSuccess<ChildProfileResponse>).data;
      expect(value.childId, 'child_123');
      expect(value.name, 'Aarav Sharma');
      expect(value.username, 'aarav_jee');
    });

    test('maps 400 one-child conflict to ApiFailure', () async {
      fakeRemote.errorToThrow = DioException(
        requestOptions: RequestOptions(path: '/api/onboarding/child'),
        response: Response(
          statusCode: 400,
          data: {
            'detail':
                'Parent can only have one child profile. Delete existing profile to create a new one.'
          },
          requestOptions: RequestOptions(path: '/api/onboarding/child'),
        ),
        type: DioExceptionType.badResponse,
      );

      final result = await repository.createChildProfile(
        parentId: 'parent_123',
        request: req,
      );

      expect(result, isA<ApiFailure<ChildProfileResponse>>());
      final err = (result as ApiFailure<ChildProfileResponse>).error;
      expect(err.httpStatus, 400);
      expect(err.message, contains('Parent can only have one child profile'));
    });

    test('maps 400 username taken to ApiFailure', () async {
      fakeRemote.errorToThrow = DioException(
        requestOptions: RequestOptions(path: '/api/onboarding/child'),
        response: Response(
          statusCode: 400,
          data: {
            'detail':
                "Username 'aarav_jee' is already taken. Please choose a different username."
          },
          requestOptions: RequestOptions(path: '/api/onboarding/child'),
        ),
        type: DioExceptionType.badResponse,
      );

      final result = await repository.createChildProfile(
        parentId: 'parent_123',
        request: req,
      );

      expect(result, isA<ApiFailure<ChildProfileResponse>>());
      final err = (result as ApiFailure<ChildProfileResponse>).error;
      expect(err.httpStatus, 400);
      expect(err.message, contains('already taken'));
    });
  });

  group('ChildProfileRepository - getChildProfile (E2)', () {
    test('returns ApiSuccess when profile exists', () async {
      fakeRemote.mockProfile = const ChildProfileResponse(
        childId: 'child_999',
        parentId: 'parent_123',
        name: 'Priya',
        age: 17,
        grade: 12,
        currentLevel: 'advanced',
        username: 'priya_neet',
      );

      final result = await repository.getChildProfile(parentId: 'parent_123');

      expect(result, isA<ApiSuccess<ChildProfileResponse>>());
      final val = (result as ApiSuccess<ChildProfileResponse>).data;
      expect(val.childId, 'child_999');
      expect(val.name, 'Priya');
    });

    test('returns ApiFailure with 404 when no child exists', () async {
      fakeRemote.mockProfile = null;

      final result = await repository.getChildProfile(parentId: 'parent_123');

      expect(result, isA<ApiFailure<ChildProfileResponse>>());
      final err = (result as ApiFailure<ChildProfileResponse>).error;
      expect(err.httpStatus, 404);
      expect(err.message, contains('Child profile not found'));
    });
  });

  group('ChildProfileRepository - updateChildProfile (E3)', () {
    test('returns ApiSuccess with updated profile', () async {
      const update = ChildProfileUpdate(name: 'Aarav Updated', age: 17);

      final result = await repository.updateChildProfile(
        parentId: 'parent_123',
        childId: 'child_123',
        update: update,
      );

      expect(result, isA<ApiSuccess<ChildProfileResponse>>());
      final val = (result as ApiSuccess<ChildProfileResponse>).data;
      expect(val.name, 'Aarav Updated');
      expect(val.age, 17);
    });

    test('maps 403 ownership error to ApiFailure', () async {
      fakeRemote.errorToThrow = DioException(
        requestOptions: RequestOptions(path: '/api/onboarding/child/child_123'),
        response: Response(
          statusCode: 403,
          data: {'detail': 'You do not have permission to update this child profile'},
          requestOptions: RequestOptions(path: '/api/onboarding/child/child_123'),
        ),
        type: DioExceptionType.badResponse,
      );

      final result = await repository.updateChildProfile(
        parentId: 'parent_123',
        childId: 'child_123',
        update: const ChildProfileUpdate(name: 'Hack Name'),
      );

      expect(result, isA<ApiFailure<ChildProfileResponse>>());
      final err = (result as ApiFailure<ChildProfileResponse>).error;
      expect(err.httpStatus, 403);
    });
  });

  group('ChildProfileRepository - deleteChildProfile (E4)', () {
    test('returns ApiSuccess with delete confirmation message', () async {
      final result = await repository.deleteChildProfile(
        parentId: 'parent_123',
        childId: 'child_123',
      );

      expect(result, isA<ApiSuccess<ChildProfileDeleteResponse>>());
      final val = (result as ApiSuccess<ChildProfileDeleteResponse>).data;
      expect(val.message, 'Child profile deleted successfully');
    });

    test('maps 404 not found to ApiFailure', () async {
      fakeRemote.errorToThrow = DioException(
        requestOptions: RequestOptions(path: '/api/onboarding/child/child_123'),
        response: Response(
          statusCode: 404,
          data: {'detail': 'Child profile not found: child_123'},
          requestOptions: RequestOptions(path: '/api/onboarding/child/child_123'),
        ),
        type: DioExceptionType.badResponse,
      );

      final result = await repository.deleteChildProfile(
        parentId: 'parent_123',
        childId: 'child_123',
      );

      expect(result, isA<ApiFailure<ChildProfileDeleteResponse>>());
      final err = (result as ApiFailure<ChildProfileDeleteResponse>).error;
      expect(err.httpStatus, 404);
    });
  });

  group('ChildProfileRepository - getOnboardingStatus (E5)', () {
    test('returns ApiSuccess with onboarding checklist flags', () async {
      final result = await repository.getOnboardingStatus(parentId: 'parent_123');

      expect(result, isA<ApiSuccess<OnboardingStatusResponse>>());
      final val = (result as ApiSuccess<OnboardingStatusResponse>).data;
      expect(val.preferencesCompleted, isTrue);
      expect(val.childProfileCompleted, isTrue);
      expect(val.examSelected, isFalse);
    });
  });
}
