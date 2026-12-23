/// 30.0 -> "30", 2.50 -> "2.5".
String formatQty(num value) =>
    value.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');

/// A stock figure typed by the user: 0 to 100000 with at most 2 decimals.
num? parseQty(String? text) {
  final t = (text ?? '').trim();
  if (!RegExp(r'^\d{1,6}(\.\d{1,2})?$').hasMatch(t)) return null;
  final value = num.parse(t);
  return value > 100000 ? null : value;
}
