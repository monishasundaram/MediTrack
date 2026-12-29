import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/health_strings.dart';
import '../../../../core/router/circular_reveal.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/meditrack_logo.dart';

/// Adaptive navigation (bar, rail or sidebar) shared by the five signed-in tabs. Each tab keeps its own
/// state (indexed stack), so switching tabs never rebuilds or refetches.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key, required this.navigationShell});
  final StatefulNavigationShell navigationShell;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell>
    with SingleTickerProviderStateMixin {
  late final _reveal = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 350),
    value: 1,
  );
  Offset? _origin;
  bool _collapsed = false;

  @override
  void didUpdateWidget(HomeShell old) {
    super.didUpdateWidget(old);
    if (old.navigationShell.currentIndex !=
            widget.navigationShell.currentIndex &&
        !MediaQuery.disableAnimationsOf(context)) {
      // The tab body starts at the top left, so screen and body offsets match.
      _origin = lastTapPosition;
      _reveal.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _reveal.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final wide = width >= 600;
    final desktop = width >= 900;
    final extended = desktop && !_collapsed;
    final index = widget.navigationShell.currentIndex;
    void select(int i) => widget.navigationShell.goBranch(
      i,
      initialLocation: i == widget.navigationShell.currentIndex,
    );
    final content = AnimatedBuilder(
        animation: _reveal,
        child: widget.navigationShell,
        builder: (_, child) => ClipPath(
          clipBehavior: _reveal.isCompleted ? Clip.none : Clip.antiAlias,
          clipper: CircularRevealClipper(
            Curves.easeInOutCubic.transform(_reveal.value),
            _origin,
          ),
          child: child,
        ),
      );
    return Scaffold(
      // The same Row at every width, so tab state survives a resize.
      body: Row(
        children: [
          if (wide)
            SafeArea(
              child: LayoutBuilder(
                builder: (_, box) => SingleChildScrollView(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: box.maxHeight),
                    child: IntrinsicHeight(
                      child: NavigationRail(
                        backgroundColor: AppColors.surface,
                        indicatorColor: AppColors.accent,
                        extended: extended,
                        labelType: extended
                            ? NavigationRailLabelType.none
                            : NavigationRailLabelType.all,
                        leading: Padding(
                          padding: const EdgeInsets.fromLTRB(8, 12, 8, 8),
                          child: Column(
                            children: [
                              MediTrackLogo(size: extended ? 96 : 44),
                              if (desktop) ...[
                                const SizedBox(height: 12),
                                IconButton(
                                  tooltip: _collapsed
                                      ? 'Expand sidebar'
                                      : 'Collapse sidebar',
                                  icon: const Icon(Icons.menu_rounded),
                                  onPressed: () => setState(
                                    () => _collapsed = !_collapsed,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        selectedIndex: index,
                        onDestinationSelected: select,
                        destinations: [
                          for (final d in _destinations)
                            NavigationRailDestination(
                              icon: d.icon,
                              selectedIcon: d.selectedIcon,
                              label: Text(d.label),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          Expanded(
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1200),
                child: content,
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: wide
          ? null
          : NavigationBar(
              backgroundColor: AppColors.surface,
              indicatorColor: AppColors.accent,
              selectedIndex: index,
              onDestinationSelected: select,
              destinations: _destinations,
            ),
    );
  }
}

const _destinations = [
  NavigationDestination(
    icon: Icon(Icons.home_outlined),
    selectedIcon: Icon(Icons.home_rounded),
    label: HealthStrings.navHome,
  ),
  NavigationDestination(
    icon: Icon(Icons.medication_outlined),
    selectedIcon: Icon(Icons.medication_rounded),
    label: HealthStrings.navMedicines,
  ),
  NavigationDestination(
    icon: Icon(Icons.event_outlined),
    selectedIcon: Icon(Icons.event_rounded),
    label: HealthStrings.navAppointments,
  ),
  NavigationDestination(
    icon: Icon(Icons.family_restroom_outlined),
    selectedIcon: Icon(Icons.family_restroom_rounded),
    label: 'Family',
  ),
  NavigationDestination(
    icon: Icon(Icons.person_outline_rounded),
    selectedIcon: Icon(Icons.person_rounded),
    label: HealthStrings.navProfile,
  ),
];
