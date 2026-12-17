import 'package:flutter_test/flutter_test.dart';

import 'package:fitassist/features/auth/data/supabase_auth_repository.dart';
import 'package:fitassist/features/auth/domain/auth_validators.dart';
import 'package:fitassist/features/auth/domain/contact_number.dart';
import 'package:fitassist/features/auth/domain/password_rules.dart';

void main() {
  group('Password rules (8+ characters, 3 of 4 kinds)', () {
    test('7 characters is too short even with 4 kinds', () {
      final c = PasswordCheck('Ab1!xyz');
      expect(c.longEnough, isFalse);
      expect(c.kinds, 4);
      expect(c.isValid, isFalse);
      expect(c.error, 'Use at least 8 characters');
    });

    test('abcdefg1 has only 2 kinds (lowercase, number)', () {
      final c = PasswordCheck('abcdefg1');
      expect(c.kinds, 2);
      expect(c.isValid, isFalse);
      expect(c.error, contains('3 kinds'));
    });

    test('abcdefG1 has 3 kinds and passes', () {
      expect(PasswordCheck('abcdefG1').isValid, isTrue);
      expect(PasswordCheck('abcdefG1').error, isNull);
    });

    test('lowercase + uppercase + special passes without numbers', () {
      expect(PasswordCheck('abcdEFG!').isValid, isTrue);
    });

    test('numbers + uppercase + special passes without lowercase', () {
      expect(PasswordCheck('ABCD123!').isValid, isTrue);
    });

    test('more than 72 characters is refused', () {
      expect(PasswordCheck('Aa1${'x' * 70}').isValid, isFalse);
    });

    test('strength meter counts like the mockup', () {
      expect(PasswordCheck('').strengthLabel, 'Empty');
      expect(PasswordCheck('abc').strength, 0);
      expect(PasswordCheck('abcdefgh').strengthLabel, 'Weak'); // 1
      expect(PasswordCheck('abcdefgH').strengthLabel, 'Fair'); // 2
      expect(PasswordCheck('abcdefH1').strengthLabel, 'Good'); // 3
      expect(PasswordCheck('abcdH1!x').strengthLabel, 'Strong'); // 4
    });
  });

  group('Contact number (11 digits starting with 09)', () {
    test('accepts 0917-123-4567 and saves only digits', () {
      expect(ContactNumber.isValid('0917-123-4567'), isTrue);
      expect(ContactNumber.digits('0917-123-4567'), '09171234567');
    });

    test('refuses wrong numbers', () {
      expect(ContactNumber.isValid('0917123456'), isFalse); // 10 digits
      expect(ContactNumber.isValid('19171234567'), isFalse); // not 09
      expect(ContactNumber.isValid('+639171234567'), isFalse);
      expect(ContactNumber.error(''), 'Enter your mobile number');
    });

    test('adds dashes while typing', () {
      expect(ContactNumber.format('0917'), '0917');
      expect(ContactNumber.format('09171'), '0917-1');
      expect(ContactNumber.format('09171234567'), '0917-123-4567');
      expect(ContactNumber.format('091712345678'), '0917-123-4567');
    });
  });

  group('Form checks', () {
    test('names: first and last required, middle optional, max 50', () {
      expect(AuthValidators.requiredName(' ', 'first name'), isNotNull);
      expect(AuthValidators.requiredName('Juan', 'first name'), isNull);
      expect(AuthValidators.optionalName(''), isNull);
      expect(AuthValidators.requiredName('x' * 51, 'last name'), isNotNull);
    });

    test('email', () {
      expect(AuthValidators.email('you@email.com'), isNull);
      expect(AuthValidators.email('you@email'), isNotNull);
      expect(AuthValidators.email(''), 'Enter your email');
    });

    test('passwords must match', () {
      expect(
        AuthValidators.confirmPassword('abcdefG1', 'abcdefG2'),
        "Passwords don't match",
      );
      expect(AuthValidators.confirmPassword('abcdefG1', 'abcdefG1'), isNull);
    });

    test('code must be 6 digits', () {
      expect(AuthValidators.code('12345'), isNotNull);
      expect(AuthValidators.code('12345a'), isNotNull);
      expect(AuthValidators.code('123456'), isNull);
    });
  });

  group('Server problems in plain words', () {
    test('known codes', () {
      expect(
        SupabaseAuthRepository.messageFor('invalid_credentials', ''),
        'Wrong email or password.',
      );
      expect(
        SupabaseAuthRepository.messageFor('otp_expired', ''),
        contains('code is wrong or has expired'),
      );
      expect(
        SupabaseAuthRepository.messageFor('over_email_send_rate_limit', ''),
        contains('wait a minute'),
      );
    });

    test('unknown problem gets a general message', () {
      expect(
        SupabaseAuthRepository.messageFor('something_new', 'boom'),
        'Something went wrong. Please try again.',
      );
    });
  });
}
