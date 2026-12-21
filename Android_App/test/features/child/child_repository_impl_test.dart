import 'package:dio/dio.dart';
import 'package:eklavya_app/core/network/api_error.dart';
import 'package:eklavya_app/core/network/api_result.dart';
import 'package:eklavya_app/features/child/data/datasources/child_remote_data_source.dart';
import 'package:eklavya_app/features/child/data/dto/child_dtos.dart';
import 'package:eklavya_app/features/child/data/repositories/child_repository_impl.dart';
import 'package:eklavya_app/features/child/domain/models/child_profile.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockChildRemoteDataSource extends Mock
    implements ChildRemoteDataSource {}

void main() {
  late _MockChildRemoteDataSource remote;
  late ChildRepositoryImpl repository;

  setUpAll(() {
    registerFallbackValue(
      const StudentAccountCreateDto(
        name: 'Aarav',
        grade: 11,
        targetExam: 'JEE',
        email: 'aarav@example.com',
        password: 'Password1',
        age: 16,
        currentLevel: 'intermediate',
      ),
    );
    registerFallbackValue(const UpdateChildDto());
  });

  setUp(() {
    remote = _MockChildRemoteDataSource();
    repository = ChildRepositoryImpl(remoteDataSource: remote);
  });

  const sampleDto = ChildProfileDto(
    childId: 'child_101',
    parentId: 'parent_1',
    name: 'Aarav Sharma',
    age: 16,
    grade: 11,
    currentLevel: 'intermediate',
    username: 'aarav_sharma',
    email: 'aarav@example.com',
    targetExam: 'JEE',
    createdAt: '2026-12-01T10:00:00Z',
    updatedAt: '2026-12-02T10:00:00Z',
  );

  group('ChildRepositoryImpl CRUD & linking contracts', () {
    test('listChildren maps DTOs to ChildProfile domain models', () async {
      when(() => remote.listChildren(parentId: 'parent_1'))
          .thenAnswer((_) async => [sampleDto]);

      final result = await repository.listChildren(parentId: 'parent_1');

      expect(result, isA<ApiSuccess<List<ChildProfile>>>());
      final list = (result as ApiSuccess<List<ChildProfile>>).data;
      expect(list, hasLength(1));
      expect(list.first.childId, 'child_101');
      expect(list.first.exam, 'JEE');
      expect(list.first.createdAt, DateTime.utc(2026, 12, 1, 10));
    });

    test('createChild enforces GAP-030 non-empty childId and returns credentials',
        () async {
      when(
        () => remote.createChild(
          parentId: 'parent_1',
          request: any(named: 'request'),
        ),
      ).thenAnswer((_) async => sampleDto);

      final successRes = await repository.createChild(
        parentId: 'parent_1',
        name: 'Aarav Sharma',
        age: 16,
        grade: ChildGradeOption.class11,
        level: ChildLevelOption.intermediate,
        exam: ChildExamOption.jee,
        email: 'aarav@example.com',
        password: 'Password1',
      );

      expect(successRes, isA<ApiSuccess<CreateChildResult>>());
      final created = (successRes as ApiSuccess<CreateChildResult>).data;
      expect(created.profile.childId, 'child_101');
      expect(created.username, 'aarav_sharma');
      expect(created.temporaryPassword, 'Password1');

      // GAP-030: Empty child_id from malformed response must return ApiFailure.
      when(
        () => remote.createChild(
          parentId: 'parent_1',
          request: any(named: 'request'),
        ),
      ).thenAnswer(
        (_) async => const ChildProfileDto(
          childId: '',
          name: 'Aarav',
          age: 16,
          grade: 11,
          currentLevel: 'intermediate',
          username: 'aarav',
        ),
      );

      final badRes = await repository.createChild(
        parentId: 'parent_1',
        name: 'Aarav Sharma',
        age: 16,
        grade: ChildGradeOption.class11,
        level: ChildLevelOption.intermediate,
        exam: ChildExamOption.jee,
        email: 'aarav@example.com',
        password: 'Password1',
      );

      expect(badRes, isA<ApiFailure<CreateChildResult>>());
      expect(
        (badRes as ApiFailure<CreateChildResult>).error.code,
        'INVALID_CHILD_RESPONSE',
      );
    });

    test('updateChild & deleteChild propagate server errors honestly',
        () async {
      when(
        () => remote.updateChild(
          parentId: 'parent_1',
          childId: 'child_101',
          update: any(named: 'update'),
        ),
      ).thenAnswer((_) async => sampleDto);

      final updated = await repository.updateChild(
        parentId: 'parent_1',
        childId: 'child_101',
        name: 'Aarav Updated',
      );
      expect(updated, isA<ApiSuccess<ChildProfile>>());

      when(
        () => remote.deleteChild(parentId: 'parent_1', childId: 'child_101'),
      ).thenThrow(
        DioException(
          requestOptions: RequestOptions(path: '/api/onboarding/child/child_101'),
          type: DioExceptionType.badResponse,
          response: Response(
            requestOptions: RequestOptions(path: '/api/onboarding/child/child_101'),
            statusCode: 403,
            data: const {'detail': 'Not allowed'},
          ),
        ),
      );

      final deleted = await repository.deleteChild(
        parentId: 'parent_1',
        childId: 'child_101',
      );
      expect(deleted, isA<ApiFailure<String>>());
      expect((deleted as ApiFailure<String>).error.httpStatus, 403);
    });

    test('requestLinkOtp & verifyLinkOtp handle GAP-006 response without OTP',
        () async {
      when(
        () => remote.requestLinkOtp(
          parentId: 'parent_1',
          studentEmail: 'aarav@example.com',
        ),
      ).thenAnswer(
        (_) async => const LinkStudentOtpResponseDto(
          message: 'Verification OTP sent to aarav@example.com',
          studentEmail: 'aarav@example.com',
          expiresInMinutes: 10,
          deliveryStatus: 'pending_provider',
        ),
      );

      final challenge = await repository.requestLinkOtp(
        parentId: 'parent_1',
        studentEmail: 'AARAV@example.com',
      );
      expect(challenge, isA<ApiSuccess<LinkOtpChallenge>>());
      final cData = (challenge as ApiSuccess<LinkOtpChallenge>).data;
      expect(cData.studentEmail, 'aarav@example.com');
      expect(cData.expiresInMinutes, 10);

      when(
        () => remote.verifyLinkOtp(
          parentId: 'parent_1',
          studentEmail: 'aarav@example.com',
          otp: '123456',
        ),
      ).thenAnswer(
        (_) async => const LinkStudentVerifyResponseDto(
          message: 'Linked',
          childId: 'child_101',
          name: 'Aarav Sharma',
          email: 'aarav@example.com',
        ),
      );

      final outcome = await repository.verifyLinkOtp(
        parentId: 'parent_1',
        studentEmail: 'aarav@example.com',
        otp: ' 123456 ',
      );
      expect(outcome, isA<ApiSuccess<LinkChildOutcome>>());
      expect((outcome as ApiSuccess<LinkChildOutcome>).data.childId, 'child_101');
    });

    test('resetCredentials translates 404 into blocked-by-backend ApiFailure',
        () async {
      when(
        () => remote.resetCredentials(
          parentId: 'parent_1',
          childId: 'child_101',
        ),
      ).thenThrow(
        DioException(
          requestOptions:
              RequestOptions(path: '/api/parent/children/child_101/reset-credentials'),
          type: DioExceptionType.badResponse,
          response: Response(
            requestOptions: RequestOptions(
              path: '/api/parent/children/child_101/reset-credentials',
            ),
            statusCode: 404,
            data: const {'detail': 'Not Found'},
          ),
        ),
      );

      final res = await repository.resetCredentials(
        parentId: 'parent_1',
        childId: 'child_101',
      );
      expect(res, isA<ApiFailure<void>>());
      final err = (res as ApiFailure<void>).error;
      expect(err.code, 'UNSUPPORTED_BY_BACKEND');
      expect(err.type, ApiErrorType.notFound);
    });
  });
}
