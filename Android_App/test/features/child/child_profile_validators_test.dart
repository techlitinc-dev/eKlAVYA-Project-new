import 'package:flutter_test/flutter_test.dart';
import 'package:eklavya_app/features/child/domain/child_profile_validators.dart';

void main() {
  group('ChildProfileValidators', () {
    test('validateName: enforces 2–100 chars and non-blank', () {
      expect(ChildProfileValidators.validateName(null), isNotNull);
      expect(ChildProfileValidators.validateName(''), isNotNull);
      expect(ChildProfileValidators.validateName('   '), isNotNull);
      expect(ChildProfileValidators.validateName('A'), isNotNull);
      expect(ChildProfileValidators.validateName('Aarav'), isNull);
      expect(ChildProfileValidators.validateName('A' * 100), isNull);
      expect(ChildProfileValidators.validateName('A' * 101), isNotNull);
    });

    test('validateAge: enforces integer 14–19', () {
      expect(ChildProfileValidators.validateAge(null), isNotNull);
      expect(ChildProfileValidators.validateAge(''), isNotNull);
      expect(ChildProfileValidators.validateAge('abc'), isNotNull);
      expect(ChildProfileValidators.validateAge('13'), isNotNull);
      expect(ChildProfileValidators.validateAge('14'), isNull);
      expect(ChildProfileValidators.validateAge('16'), isNull);
      expect(ChildProfileValidators.validateAge('19'), isNull);
      expect(ChildProfileValidators.validateAge('20'), isNotNull);
      expect(ChildProfileValidators.validateAge(16), isNull);
      expect(ChildProfileValidators.validateAge(13), isNotNull);
    });

    test('validateGrade: enforces integer 9–12', () {
      expect(ChildProfileValidators.validateGrade(null), isNotNull);
      expect(ChildProfileValidators.validateGrade(''), isNotNull);
      expect(ChildProfileValidators.validateGrade('8'), isNotNull);
      expect(ChildProfileValidators.validateGrade('9'), isNull);
      expect(ChildProfileValidators.validateGrade('11'), isNull);
      expect(ChildProfileValidators.validateGrade('12'), isNull);
      expect(ChildProfileValidators.validateGrade('13'), isNotNull);
      expect(ChildProfileValidators.validateGrade(11), isNull);
      expect(ChildProfileValidators.validateGrade(8), isNotNull);
    });

    test('validateLevel: enforces beginner/intermediate/advanced', () {
      expect(ChildProfileValidators.validateLevel(null), isNotNull);
      expect(ChildProfileValidators.validateLevel(''), isNotNull);
      expect(ChildProfileValidators.validateLevel('expert'), isNotNull);
      expect(ChildProfileValidators.validateLevel('beginner'), isNull);
      expect(ChildProfileValidators.validateLevel('intermediate'), isNull);
      expect(ChildProfileValidators.validateLevel('advanced'), isNull);
    });

    test(r'validateUsername: enforces 3–30 chars and regex ^[a-zA-Z0-9_@.]+$', () {
      expect(ChildProfileValidators.validateUsername(null), isNotNull);
      expect(ChildProfileValidators.validateUsername(''), isNotNull);
      expect(ChildProfileValidators.validateUsername('ab'), isNotNull); // < 3
      expect(ChildProfileValidators.validateUsername('aarav'), isNull);
      expect(ChildProfileValidators.validateUsername('aarav_jee.2026@test'), isNull);
      expect(ChildProfileValidators.validateUsername('aarav space'), isNotNull); // spaces invalid
      expect(ChildProfileValidators.validateUsername('aarav#special'), isNotNull); // # invalid
      expect(ChildProfileValidators.validateUsername('a' * 30), isNull);
      expect(ChildProfileValidators.validateUsername('a' * 31), isNotNull); // > 30
    });

    test('validatePassword: enforces 8–50 chars with >=1 letter and >=1 digit', () {
      expect(ChildProfileValidators.validatePassword(null), isNotNull);
      expect(ChildProfileValidators.validatePassword(''), isNotNull);
      expect(ChildProfileValidators.validatePassword('Pass1'), isNotNull); // < 8 chars
      expect(ChildProfileValidators.validatePassword('onlyletters'), isNotNull); // no digit
      expect(ChildProfileValidators.validatePassword('1234567890'), isNotNull); // no letter
      expect(ChildProfileValidators.validatePassword('Passw0rd1'), isNull); // valid
      expect(ChildProfileValidators.validatePassword('secret1234'), isNull); // valid
      expect(ChildProfileValidators.validatePassword('A1${'a' * 48}'), isNull); // 50 chars
      expect(ChildProfileValidators.validatePassword('A1${'a' * 49}'), isNotNull); // > 50 chars
    });
  });
}
