import '../constants/app_strings.dart';

abstract final class Validators {
  static final RegExp _email = RegExp(r'^[\w.+\-]+@([\w\-]+\.)+[A-Za-z]{2,}$');
  static final RegExp _name = RegExp(
    r"^\p{L}[\p{L}\s.'\-]{1,59}$",
    unicode: true,
  );
  static final RegExp _phone = RegExp(r'^\+?\d{10,15}$');

  static String? email(String? value) {
    final v = value?.trim() ?? '';
    if (v.isEmpty) return AppStrings.emailRequired;
    if (!_email.hasMatch(v)) return AppStrings.emailInvalid;
    return null;
  }

  static String? requiredPassword(String? value) {
    if (value == null || value.isEmpty) return AppStrings.passwordRequired;
    return null;
  }

  static String? fullName(String? value) {
    final v = value?.trim() ?? '';
    if (v.isEmpty) return AppStrings.nameRequired;
    if (!_name.hasMatch(v)) return AppStrings.nameInvalid;
    return null;
  }

  /// Removes spaces, dashes, dots and brackets users commonly type.
  static String normalizePhone(String value) =>
      value.replaceAll(RegExp(r'[\s\-().]'), '');

  static String? phone(String? value) {
    final n = normalizePhone(value ?? '');
    if (n.isEmpty) return AppStrings.phoneRequired;
    if (!_phone.hasMatch(n)) return AppStrings.phoneInvalid;
    return null;
  }

  /// Policy for NEW passwords (register / reset). Login only checks non-empty.
  static String? newPassword(String? value) {
    final p = value ?? '';
    if (p.isEmpty) return AppStrings.passwordRequired;
    final ok =
        p.length >= 8 &&
        p.length <= 128 &&
        RegExp(r'[a-z]').hasMatch(p) &&
        RegExp(r'[A-Z]').hasMatch(p) &&
        RegExp(r'\d').hasMatch(p);
    return ok ? null : AppStrings.passwordWeak;
  }

  static String? confirmPassword(String? value, String original) {
    if (value == null || value.isEmpty) return AppStrings.confirmRequired;
    if (value != original) return AppStrings.passwordsMismatch;
    return null;
  }
}
