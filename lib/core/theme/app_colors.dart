import 'package:material_ui/material_ui.dart';

/// MediTrack colour palette. Use ONLY these colours in the UI.
abstract final class AppColors {
  static const Color primary = Color(0xFF2F4156);
  static const Color secondary = Color(0xFF567C8D);
  static const Color background = Color(0xFFF5EFEB);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color accent = Color(0xFFC8D9E6);

  /// Semantic colour needed only so validation / auth errors are
  /// distinguishable. It is not part of the brand palette.
  static const Color error = Color(0xFFB3423A);
}
