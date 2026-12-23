enum PasswordStrength { empty, weak, fair, good, strong }

abstract final class PasswordStrengthEvaluator {
  static PasswordStrength evaluate(String p) {
    if (p.isEmpty) return PasswordStrength.empty;
    if (p.length < 8) return PasswordStrength.weak;
    var score = 1; // length >= 8
    if (p.length >= 12) score++;
    if (RegExp(r'[a-z]').hasMatch(p) && RegExp(r'[A-Z]').hasMatch(p)) score++;
    if (RegExp(r'\d').hasMatch(p)) score++;
    if (RegExp(r'[^A-Za-z0-9]').hasMatch(p)) score++;
    if (score <= 2) return PasswordStrength.weak;
    if (score == 3) return PasswordStrength.fair;
    if (score == 4) return PasswordStrength.good;
    return PasswordStrength.strong;
  }
}
