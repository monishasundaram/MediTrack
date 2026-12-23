import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/health_strings.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/app_card.dart';

/// Looks like a search bar; opens the medicine search module.
class AiSearchEntry extends StatelessWidget {
  const AiSearchEntry({super.key});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: HealthStrings.searchHint,
      excludeSemantics: true,
      child: AppCard(
        onTap: () => context.push(AppRoutes.medicineSearch),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            const Icon(Icons.search_rounded, color: AppColors.secondary),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                HealthStrings.searchHint,
                style: Theme.of(context)
                    .textTheme
                    .bodyMedium
                    ?.copyWith(color: AppColors.secondary),
              ),
            ),
            const Icon(Icons.auto_awesome_rounded,
                size: 20, color: AppColors.secondary),
          ],
        ),
      ),
    );
  }
}
