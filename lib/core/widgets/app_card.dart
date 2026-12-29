import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';

/// White surface with a soft accent border and a light lift. Tappable cards
/// shrink slightly while pressed.
class AppCard extends StatefulWidget {
  const AppCard({
    super.key,
    required this.child,
    this.onTap,
    this.color = AppColors.surface,
    this.padding = const EdgeInsets.all(16),
  });

  final Widget child;
  final VoidCallback? onTap;
  final Color color;
  final EdgeInsetsGeometry padding;

  @override
  State<AppCard> createState() => _AppCardState();
}

class _AppCardState extends State<AppCard> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(20);
    final still = MediaQuery.disableAnimationsOf(context);
    return AnimatedScale(
      scale: _pressed && !still ? 0.98 : 1,
      duration: const Duration(milliseconds: 100),
      child: Material(
        color: widget.color,
        borderRadius: radius,
        elevation: 1.5,
        shadowColor: AppColors.primary.withValues(alpha: 0.25),
        child: InkWell(
          borderRadius: radius,
          onTap: widget.onTap,
          onHighlightChanged: widget.onTap == null
              ? null
              : (down) => setState(() => _pressed = down),
          child: Container(
            padding: widget.padding,
            decoration: BoxDecoration(
              borderRadius: radius,
              border: Border.all(
                color: widget.color == AppColors.surface
                    ? AppColors.accent
                    : Colors.transparent,
              ),
            ),
            child: widget.child,
          ),
        ),
      ),
    );
  }
}
