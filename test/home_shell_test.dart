import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meditrack/core/widgets/meditrack_logo.dart';
import 'package:meditrack/features/dashboard/presentation/screens/home_shell.dart';

void main() {
  for (final size in const [
    Size(320, 568),
    Size(768, 1024),
    Size(1366, 768),
    Size(900, 360),
  ]) {
    testWidgets('navigation fits $size', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final router = GoRouter(
        initialLocation: '/0',
        routes: [
          StatefulShellRoute.indexedStack(
            builder: (_, _, shell) => HomeShell(navigationShell: shell),
            branches: [
              for (var i = 0; i < 5; i++)
                StatefulShellBranch(
                  routes: [
                    GoRoute(path: '/$i', builder: (_, _) => Text('page $i')),
                  ],
                ),
            ],
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.pumpAndSettle();

      final wide = size.width >= 600;
      expect(find.byType(NavigationBar), wide ? findsNothing : findsOneWidget);
      expect(find.byType(MediTrackLogo), wide ? findsOneWidget : findsNothing);

      if (size.width >= 900) {
        final logo = tester.getRect(find.byType(MediTrackLogo));
        final menu = find.byTooltip('Collapse sidebar');
        expect(tester.getRect(menu).top, greaterThanOrEqualTo(logo.bottom));
        await tester.tap(menu);
        await tester.pumpAndSettle();
        expect(tester.getSize(find.byType(MediTrackLogo)).width, 44);
      }
      expect(tester.takeException(), isNull);
    });
  }
}
