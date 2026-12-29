import 'dart:math';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Where the last tap happened, so a reveal can start from it.
Offset? lastTapPosition;

class CircularRevealClipper extends CustomClipper<Path> {
  const CircularRevealClipper(this.progress, this.origin);
  final double progress;
  final Offset? origin;

  @override
  Path getClip(Size size) {
    final center = origin ?? Offset(size.width / 2, size.height);
    // Far enough to reach the farthest corner.
    final radius = Offset(
      max(center.dx, size.width - center.dx),
      max(center.dy, size.height - center.dy),
    ).distance;
    return Path()
      ..addOval(Rect.fromCircle(center: center, radius: radius * progress));
  }

  @override
  bool shouldReclip(CircularRevealClipper old) =>
      old.progress != progress || old.origin != origin;
}

Page<void> circularRevealPage(GoRouterState state, Widget child) {
  final origin = lastTapPosition;
  return CustomTransitionPage<void>(
    key: state.pageKey,
    name: state.name ?? state.path,
    child: child,
    transitionDuration: const Duration(milliseconds: 350),
    reverseTransitionDuration: const Duration(milliseconds: 250),
    transitionsBuilder: (context, animation, _, page) {
      if (MediaQuery.disableAnimationsOf(context)) return page;
      return AnimatedBuilder(
        animation: animation,
        child: page,
        // The tree shape never changes, so the page keeps its state.
        builder: (_, inner) => ClipPath(
          clipBehavior: animation.isCompleted ? Clip.none : Clip.antiAlias,
          clipper: CircularRevealClipper(
            Curves.easeInOutCubic.transform(animation.value),
            origin,
          ),
          child: inner,
        ),
      );
    },
  );
}
