import 'package:flutter_test/flutter_test.dart';
import 'package:eklavya_app/features/child/data/dto/child_profile_dtos.dart';

void main() {
  group('ChildProfileRequest', () {
    test('serializes and deserializes correctly with exact wire keys', () {
      const req = ChildProfileRequest(
        name: 'Aarav Sharma',
        age: 16,
        grade: 11,
        currentLevel: 'intermediate',
        username: 'aarav_jee2026',
        password: 'Passw0rd1',
      );

      final json = req.toJson();
      expect(json['name'], 'Aarav Sharma');
      expect(json['age'], 16);
      expect(json['grade'], 11);
      expect(json['current_level'], 'intermediate');
      expect(json['username'], 'aarav_jee2026');
      expect(json['password'], 'Passw0rd1');

      final fromJson = ChildProfileRequest.fromJson(json);
      expect(fromJson.name, req.name);
      expect(fromJson.age, req.age);
      expect(fromJson.grade, req.grade);
      expect(fromJson.currentLevel, req.currentLevel);
      expect(fromJson.username, req.username);
      expect(fromJson.password, req.password);
    });

    test('coerces string age and grade to integer', () {
      final json = {
        'name': 'Priya Patel',
        'age': '17',
        'grade': '12',
        'current_level': 'advanced',
        'username': 'priya_neet',
        'password': 'Password99',
      };

      final req = ChildProfileRequest.fromJson(json);
      expect(req.age, 17);
      expect(req.grade, 12);
    });
  });

  group('ChildProfileResponse', () {
    test('deserializes E1/E2/E3 server JSON correctly and has no password', () {
      final json = {
        'child_id': 'child_abc123def456',
        'parent_id': 'parent_xyz789',
        'name': 'Aarav Sharma',
        'age': 16,
        'grade': 11,
        'current_level': 'intermediate',
        'username': 'aarav_jee2026',
        'created_at': '2026-11-02T10:30:00Z',
        'updated_at': '2026-11-02T10:30:00Z',
      };

      final res = ChildProfileResponse.fromJson(json);
      expect(res.childId, 'child_abc123def456');
      expect(res.parentId, 'parent_xyz789');
      expect(res.name, 'Aarav Sharma');
      expect(res.age, 16);
      expect(res.grade, 11);
      expect(res.currentLevel, 'intermediate');
      expect(res.username, 'aarav_jee2026');
      expect(res.createdAt, '2026-11-02T10:30:00Z');
      expect(res.updatedAt, '2026-11-02T10:30:00Z');

      // Verify toJson contains exact wire keys and NO password
      final outJson = res.toJson();
      expect(outJson.containsKey('password'), isFalse);
      expect(outJson['child_id'], 'child_abc123def456');
      expect(outJson['parent_id'], 'parent_xyz789');
      expect(outJson['current_level'], 'intermediate');
    });

    test('ignores extra unknown fields in payload', () {
      final json = {
        'child_id': 'child_123',
        'parent_id': 'parent_456',
        'name': 'Rohan Gupta',
        'age': 15,
        'grade': 10,
        'current_level': 'beginner',
        'username': 'rohan_g',
        'created_at': '2026-11-01T08:00:00Z',
        'updated_at': '2026-11-01T08:00:00Z',
        'extra_debug_field': true,
        'internal_server_flag': 12345,
      };

      final res = ChildProfileResponse.fromJson(json);
      expect(res.childId, 'child_123');
      expect(res.name, 'Rohan Gupta');
    });
  });

  group('ChildProfileUpdate', () {
    test('omits null values when serializing to json', () {
      const update = ChildProfileUpdate(
        name: 'Aarav S.',
        age: 17,
      );

      final json = update.toJson();
      expect(json, {'name': 'Aarav S.', 'age': 17});
      expect(json.containsKey('grade'), isFalse);
      expect(json.containsKey('current_level'), isFalse);
      expect(json.containsKey('username'), isFalse);
      expect(json.containsKey('password'), isFalse);
    });

    test('serializes all provided fields', () {
      const update = ChildProfileUpdate(
        name: 'Aarav S.',
        age: 17,
        grade: 12,
        currentLevel: 'advanced',
      );

      final json = update.toJson();
      expect(json['name'], 'Aarav S.');
      expect(json['age'], 17);
      expect(json['grade'], 12);
      expect(json['current_level'], 'advanced');
    });
  });

  group('ChildProfileDeleteResponse', () {
    test('parses delete success response contract', () {
      final json = {'message': 'Child profile deleted successfully'};
      final res = ChildProfileDeleteResponse.fromJson(json);
      expect(res.message, 'Child profile deleted successfully');
    });
  });

  group('OnboardingStatusResponse', () {
    test('parses onboarding status flags correctly', () {
      final json = {
        'preferences_completed': true,
        'child_profile_completed': true,
        'exam_selected': false,
        'onboarding_complete': false,
      };

      final res = OnboardingStatusResponse.fromJson(json);
      expect(res.preferencesCompleted, isTrue);
      expect(res.childProfileCompleted, isTrue);
      expect(res.examSelected, isFalse);
      expect(res.onboardingComplete, isFalse);
    });
  });
}
