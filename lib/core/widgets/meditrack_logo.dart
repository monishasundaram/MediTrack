import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';

/// Displays the supplied MediTrack logo.
///
/// Put your real logo at [assetPath]. Until the file exists a simple
/// placeholder is drawn so the app still runs.
class MediTrackLogo extends StatelessWidget {
  const MediTrackLogo({super.key, this.size = 120});

  static const assetPath = 'assets/images/meditrack_logo.png';

  final double size;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'MediTrack logo',
      image: true,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(size * 0.22),
        child: Image.asset(
          assetPath,
          width: size,
          height: size,
          fit: BoxFit.cover,
          excludeFromSemantics: true,
          errorBuilder: (_, _, _) => SizedBox(
            width: size,
            height: size,
            child: CustomPaint(painter: _PlaceholderLogoPainter()),
          ),
        ),
      ),
    );
  }
}

class _PlaceholderLogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    canvas.drawRect(Offset.zero & s, Paint()..color = AppColors.secondary);
    final stroke = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = s.width * 0.04;
    Offset p(double x, double y) => Offset(s.width * x, s.height * y);

    final heart = Path()
      ..moveTo(s.width * 0.5, s.height * 0.72)
      ..cubicTo(
        p(0.12, 0.55).dx,
        p(0.12, 0.55).dy,
        p(0.2, 0.22).dx,
        p(0.2, 0.22).dy,
        p(0.36, 0.26).dx,
        p(0.36, 0.26).dy,
      )
      ..cubicTo(
        p(0.44, 0.28).dx,
        p(0.44, 0.28).dy,
        p(0.5, 0.34).dx,
        p(0.5, 0.34).dy,
        p(0.5, 0.4).dx,
        p(0.5, 0.4).dy,
      )
      ..cubicTo(
        p(0.5, 0.34).dx,
        p(0.5, 0.34).dy,
        p(0.56, 0.28).dx,
        p(0.56, 0.28).dy,
        p(0.64, 0.26).dx,
        p(0.64, 0.26).dy,
      )
      ..cubicTo(
        p(0.8, 0.22).dx,
        p(0.8, 0.22).dy,
        p(0.88, 0.55).dx,
        p(0.88, 0.55).dy,
        s.width * 0.5,
        s.height * 0.72,
      );
    canvas.drawPath(heart, stroke);
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}
