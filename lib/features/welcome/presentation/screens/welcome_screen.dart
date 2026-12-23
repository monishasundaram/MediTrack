import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_strings.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/meditrack_logo.dart';
import '../../domain/daily_quote.dart';
import '../widgets/quote_card.dart';

class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key});

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  late DailyQuote _quote;
  Timer? _midnightTimer;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _quote = DailyQuotes.forDate(now);
    _scheduleMidnightRefresh(now);
  }

  /// Quote stays fixed during the day and swaps when the date changes,
  /// even if the screen is left open past midnight.
  void _scheduleMidnightRefresh(DateTime now) {
    final nextMidnight = DateTime(now.year, now.month, now.day + 1);
    _midnightTimer = Timer(
      nextMidnight.difference(now) + const Duration(seconds: 1),
      () {
        if (!mounted) return;
        final current = DateTime.now();
        setState(() => _quote = DailyQuotes.forDate(current));
        _scheduleMidnightRefresh(current);
      },
    );
  }

  @override
  void dispose() {
    _midnightTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;

    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final logoSize = math.min(constraints.maxWidth * 0.42, 170.0);
            return SingleChildScrollView(
              padding: AppSpacing.screenPadding,
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight),
                child: IntrinsicHeight(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 480),
                      child: Column(
                        children: [
                          const Spacer(flex: 2),
                          MediTrackLogo(size: logoSize),
                          const SizedBox(height: AppSpacing.lg),
                          Semantics(
                            header: true,
                            child: Text(
                              AppStrings.appName,
                              style: text.displaySmall,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          Text(
                            AppStrings.welcomeHeading,
                            textAlign: TextAlign.center,
                            style: text.bodyLarge?.copyWith(
                              color: AppColors.secondary,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.xl),
                          QuoteCard(quote: _quote),
                          const Spacer(flex: 3),
                          AppButton(
                            label: AppStrings.getStarted,
                            onPressed: () => context.go(AppRoutes.login),
                          ),
                          const SizedBox(height: AppSpacing.lg),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
