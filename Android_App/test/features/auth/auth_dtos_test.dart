import 'package:flutter_test/flutter_test.dart';
import 'package:eklavya_app/features/auth/data/dto/auth_dtos.dart';

void main() {
  group('Auth DTOs Serialization & Deserialization', () {
    test('EmailLoginRequest toJson and fromJson exact wire names', () {
      const req = EmailLoginRequest(email: 'test@example.com', password: 'Passw0rd123');
      final json = req.toJson();

      expect(json, equals({'email': 'test@example.com', 'password': 'Passw0rd123'}));

      final decoded = EmailLoginRequest.fromJson(json);
      expect(decoded.email, equals(req.email));
      expect(decoded.password, equals(req.password));
    });

    test('PhoneLoginRequest toJson exact wire names', () {
      const req = PhoneLoginRequest(phone: '+919876543210', otp: '123456');
      final json = req.toJson();

      expect(json, equals({'phone': '+919876543210', 'otp': '123456'}));

      final decoded = PhoneLoginRequest.fromJson(json);
      expect(decoded.phone, equals(req.phone));
      expect(decoded.otp, equals(req.otp));
    });

    test('GoogleLoginRequest toJson has id_token', () {
      const req = GoogleLoginRequest(idToken: 'sample_google_jwt_token_1234567890');
      final json = req.toJson();

      expect(json, equals({'id_token': 'sample_google_jwt_token_1234567890'}));

      final decoded = GoogleLoginRequest.fromJson(json);
      expect(decoded.idToken, equals(req.idToken));
    });

    test('ChildLoginRequest toJson exact wire names', () {
      const req = ChildLoginRequest(username: 'aarav_12', password: 'Passw0rd123');
      final json = req.toJson();

      expect(json, equals({'username': 'aarav_12', 'password': 'Passw0rd123'}));

      final decoded = ChildLoginRequest.fromJson(json);
      expect(decoded.username, equals(req.username));
      expect(decoded.password, equals(req.password));
    });

    test('TokenRefreshRequest toJson has refresh_token', () {
      const req = TokenRefreshRequest(refreshToken: 'sample_refresh_token_jwt');
      final json = req.toJson();

      expect(json, equals({'refresh_token': 'sample_refresh_token_jwt'}));

      final decoded = TokenRefreshRequest.fromJson(json);
      expect(decoded.refreshToken, equals(req.refreshToken));
    });

    test('LoginResponse decodes canonical parent response and ignores unknown keys', () {
      final json = {
        'token': 'jwt_access_token_123',
        'refresh_token': 'jwt_refresh_token_456',
        'parent_id': 'firebase_uid_789',
        'email': 'rajesh@example.com',
        'phone': null,
        'expires_in': 86400,
        'student_id': null,
        'child_id': null,
        'username': null,
        'name': 'Rajesh Sharma',
        'is_student': false,
        'message': null,
        'unknown_backend_feature_flag': true,
      };

      final response = LoginResponse.fromJson(json);

      expect(response.token, equals('jwt_access_token_123'));
      expect(response.refreshToken, equals('jwt_refresh_token_456'));
      expect(response.parentId, equals('firebase_uid_789'));
      expect(response.email, equals('rajesh@example.com'));
      expect(response.expiresIn, equals(86400));
      expect(response.isStudent, isFalse);
      expect(response.effectiveActorId, equals('firebase_uid_789'));
      expect(response.effectiveDisplayName, equals('Rajesh Sharma'));
    });

    test('LoginResponse decodes child login response with student_id and child_id', () {
      final json = {
        'token': 'child_jwt_token_123',
        'refresh_token': 'child_jwt_refresh_456',
        'parent_id': null,
        'email': 'aarav@student.local',
        'phone': null,
        'expires_in': 86400,
        'student_id': 'child_doc_999',
        'child_id': 'child_doc_999',
        'username': 'aarav_12',
        'name': 'Aarav',
        'is_student': true,
        'message': 'Child login successful',
      };

      final response = LoginResponse.fromJson(json);

      expect(response.token, equals('child_jwt_token_123'));
      expect(response.refreshToken, equals('child_jwt_refresh_456'));
      expect(response.isStudent, isTrue);
      expect(response.childId, equals('child_doc_999'));
      expect(response.effectiveActorId, equals('child_doc_999'));
      expect(response.effectiveDisplayName, equals('Aarav'));
    });

    test('TokenResponse decodes token rotation payload', () {
      final json = {
        'token': 'new_rotated_access_jwt',
        'refresh_token': 'new_rotated_refresh_jwt',
        'expires_in': 86400,
      };

      final response = TokenResponse.fromJson(json);

      expect(response.token, equals('new_rotated_access_jwt'));
      expect(response.refreshToken, equals('new_rotated_refresh_jwt'));
      expect(response.expiresIn, equals(86400));
    });

    test('LogoutResponse decodes message', () {
      final json = {'message': 'Logout successful'};
      final response = LogoutResponse.fromJson(json);
      expect(response.message, equals('Logout successful'));
    });

    test('ParentProfileResponse handles simple, email, phone, and google variations', () {
      // Shape 1: simple registration
      final simpleJson = {
        'parent_id': 'p_123',
        'name': 'Pooja',
        'mobile_number': '+919876543210',
        'email_address': 'pooja@example.com',
        'language': 'en',
        'role': 'parent',
        'created_at': '2026-11-01T12:00:00Z',
        'email_verified': true,
        'registration_method': 'simple',
      };
      final simpleProfile = ParentProfileResponse.fromJson(simpleJson);
      expect(simpleProfile.parentId, equals('p_123'));
      expect(simpleProfile.name, equals('Pooja'));
      expect(simpleProfile.effectiveEmail, equals('pooja@example.com'));
      expect(simpleProfile.effectivePhone, equals('+919876543210'));

      // Shape 2: phone registration
      final phoneJson = {
        'parent_id': 'p_456',
        'phone': '+919123456789',
        'language': 'en',
        'role': 'parent',
        'created_at': '2026-11-01T12:00:00Z',
        'phone_verified': true,
        'registration_method': 'phone',
      };
      final phoneProfile = ParentProfileResponse.fromJson(phoneJson);
      expect(phoneProfile.parentId, equals('p_456'));
      expect(phoneProfile.effectivePhone, equals('+919123456789'));
      expect(phoneProfile.effectiveEmail, isNull);
    });

    test('ChildProfileResponse decodes child document without password', () {
      final json = {
        'child_id': 'ch_001',
        'student_id': 'ch_001',
        'parent_id': 'p_123',
        'name': 'Vihaan',
        'username': 'vihaan_math',
        'grade': '11th',
        'target_exam': 'JEE_MAIN',
        'created_at': '2026-11-01T10:00:00Z',
        'is_active': true,
        'is_student': true,
      };

      final response = ChildProfileResponse.fromJson(json);

      expect(response.effectiveChildId, equals('ch_001'));
      expect(response.name, equals('Vihaan'));
      expect(response.username, equals('vihaan_math'));
      expect(response.targetExam, equals('JEE_MAIN'));
      expect(response.isStudent, isTrue);
    });
  });
}

