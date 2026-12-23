import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

/// Position of "Medicines" in the bottom navigation (see HomeShell):
/// Home 0, Medicines 1, Appointments 2, Profile 3.
const int medicinesTabIndex = 1;

/// Switches to the Medicines tab. Does nothing when the widget is shown
/// outside the shell (for example in a widget test).
void openMedicinesTab(BuildContext context) =>
    StatefulNavigationShell.maybeOf(context)?.goBranch(medicinesTabIndex);
