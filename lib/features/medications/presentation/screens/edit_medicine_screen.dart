import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/health_strings.dart';
import '../../../../core/network/api_error_message.dart';
import '../../../../core/widgets/state_views.dart';
import '../providers/medication_provider.dart';
import 'medicine_form_screen.dart';

/// Loads the saved medicine from the API, then shows the shared form with
/// its real values filled in.
class EditMedicineScreen extends ConsumerWidget {
  const EditMedicineScreen({super.key, required this.medicineId});
  final String medicineId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final med = ref.watch(medicineDetailsProvider(medicineId));
    return med.when(
      skipLoadingOnReload: true,
      data: (m) => MedicineFormScreen(medication: m),
      loading: () => Scaffold(
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          title: const Text(HealthStrings.editMedicine),
        ),
        body: const Center(child: CircularProgressIndicator()),
      ),
      error: (e, _) => Scaffold(
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          title: const Text(HealthStrings.editMedicine),
        ),
        body: ErrorRetryView(
          message: describeApiError(e),
          onRetry: () => ref.invalidate(medicineDetailsProvider(medicineId)),
        ),
      ),
    );
  }
}
