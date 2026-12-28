import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/router/app_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/app_card.dart';

/// The dashboard's single way into Emergency Assistance.
class SosEntry extends StatelessWidget {
  const SosEntry({super.key});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    const white = AppColors.surface;
    return Semantics(
      button: true,
      label: 'SOS Emergency. Get emergency assistance quickly.',
      excludeSemantics: true,
      child: AppCard(
        color: AppColors.error,
        onTap: () => context.push(AppRoutes.emergency),
        child: Row(
          children: [
            const Icon(Icons.sos_rounded, color: white, size: 36),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'SOS Emergency',
                    style: text.titleMedium?.copyWith(
                      color: white,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    'Get emergency assistance quickly',
                    style: text.bodySmall?.copyWith(color: white),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: white),
          ],
        ),
      ),
    );
  }
}
