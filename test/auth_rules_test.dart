import 'package:flutter_test/flutter_test.dart';

import 'package:fitassist/features/auth/data/supabase_auth_repository.dart';
import 'package:fitassist/features/auth/domain/auth_validators.dart';
import 'package:fitassist/features/auth/domain/contact_number.dart';
import 'package:fitassist/features/auth/domain/password_rules.dart';

void main() {
  group('Password rules (only Strong: all 5 rules)', () {
    test('7 characters is not Strong even with all 4 kinds', () {
      final c = PasswordCheck('Ab1!xyz');
      expect(c.longEnough, isFalse);
      expect(c.rulesMet, 4);
      expect(c.strengthLabel, 'Good');
      expect(c.isValid, isFalse);
    });

    test('abcdefG1 is Good (no special character) and refused', () {
      final c = PasswordCheck('abcdefG1');
      expect(c.strengthLabel, 'Good');
      expect(c.isValid, isFalse);
      expect(c.error, contains('must be Strong'));
    });

    test('FITNESS1! has no lowercase and is refused', () {
      expect(PasswordCheck('FITNESS1!').isValid, isFalse);
    });

    test('abcdEFG! has no number and is refused', () {
      expect(PasswordCheck('abcdEFG!').isValid, isFalse);
    });

    test('Fitness1! meets all 5 rules: Strong and allowed', () {
      final c = PasswordCheck('Fitness1!');
      expect(c.strengthLabel, 'Strong');
      expect(c.isValid, isTrue);
      expect(c.error, isNull);
    });

    test('special characters match the Supabase server list', () {
      for (final s in r'''!@#$%^&*()_+-=[]{};'\:"|<>?,./`~'''.split('')) {
        expect(PasswordCheck('Fitness1$s').isValid, isTrue, reason: s);
      }
      // Not on the server's list, so not counted.
      expect(PasswordCheck('Fitness1ñ').hasSpecial, isFalse);
      expect(PasswordCheck('Fitness1 ').hasSpecial, isFalse);
      expect(PasswordCheck('Fitness1₱').hasSpecial, isFalse);
    });

    test('more than 72 characters is refused', () {
      expect(PasswordCheck('Aa1!${'x' * 70}').isValid, isFalse);
    });

    test('strength meter is Strong only with all 5 rules', () {
      expect(PasswordCheck('').strengthLabel, 'Empty');
      expect(PasswordCheck('').error, 'Enter a password');
      expect(PasswordCheck('abc').strengthLabel, 'Weak'); // 1 rule
      expect(PasswordCheck('abcdefgh').strengthLabel, 'Weak'); // 2 rules
      expect(PasswordCheck('abcdefgH').strengthLabel, 'Fair'); // 3 rules
      expect(PasswordCheck('abcdefH1').strengthLabel, 'Good'); // 4 rules
      expect(PasswordCheck('abcdH1!x').strengthLabel, 'Strong'); // 5 rules
      expect(PasswordCheck('abcdH1!x').strength, 4);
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
        AuthValidators.confirmPassword('abcdeF1!', 'abcdeF2!'),
        "Passwords don't match",
      );
      expect(AuthValidators.confirmPassword('abcdeF1!', 'abcdeF1!'), isNull);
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
