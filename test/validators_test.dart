import 'package:flutter_test/flutter_test.dart';
import 'package:meditrack/core/constants/app_strings.dart';
import 'package:meditrack/core/utils/password_strength.dart';
import 'package:meditrack/core/utils/validators.dart';

void main() {
  group('Validators', () {
    test('full name', () {
      expect(Validators.fullName(''), AppStrings.nameRequired);
      expect(Validators.fullName('1234'), AppStrings.nameInvalid);
      expect(Validators.fullName('Monish Kumar'), isNull);
    });

    test('phone accepts common formatting, rejects short numbers', () {
      expect(Validators.phone(''), AppStrings.phoneRequired);
      expect(Validators.phone('12345'), AppStrings.phoneInvalid);
      expect(Validators.phone('98765 43210'), isNull);
      expect(Validators.phone('+91 98765-43210'), isNull);
    });

    test('new password policy', () {
      expect(Validators.newPassword(''), AppStrings.passwordRequired);
      expect(Validators.newPassword('short1A'), AppStrings.passwordWeak);
      expect(Validators.newPassword('alllowercase1'), AppStrings.passwordWeak);
      expect(Validators.newPassword('NoDigitsHere'), AppStrings.passwordWeak);
      expect(Validators.newPassword('GoodPass123'), isNull);
    });

    test('confirm password', () {
      expect(Validators.confirmPassword('', 'x'), AppStrings.confirmRequired);
      expect(Validators.confirmPassword('a', 'b'), AppStrings.passwordsMismatch);
      expect(Validators.confirmPassword('a', 'a'), isNull);
    });
  });

  group('PasswordStrengthEvaluator', () {
    test('levels', () {
      expect(PasswordStrengthEvaluator.evaluate(''), PasswordStrength.empty);
      expect(PasswordStrengthEvaluator.evaluate('abc'), PasswordStrength.weak);
      expect(PasswordStrengthEvaluator.evaluate('abcdefgh'),
          PasswordStrength.weak);
      expect(PasswordStrengthEvaluator.evaluate('Abcdefg1'),
          PasswordStrength.fair);
      expect(PasswordStrengthEvaluator.evaluate('Abcdefghijk1'),
          PasswordStrength.good);
      expect(PasswordStrengthEvaluator.evaluate('Abcdefghijk1!'),
          PasswordStrength.strong);
    });
  });
}
