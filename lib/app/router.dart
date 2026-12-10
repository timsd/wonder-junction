import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/junction/map_view/junction_screen.dart';
import '../features/onboarding/first_journey/first_journey_screen.dart';
import '../features/settings/settings_screen.dart';
import '../features/splash/splash_screen.dart';
import '../features/support/support_project_screen.dart';

final appRouterProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: '/',
    redirect: (context, state) {
      // Handle post-Paystack deep link (`wonderjunction://payment/callback?status=success&reference=WJ-...`)
      final isPaymentDeepLink =
          (state.uri.scheme == 'wonderjunction' && state.uri.host == 'payment') ||
          state.uri.path == '/payment/callback' ||
          state.uri.path == '/callback';
      if (isPaymentDeepLink) {
        final refCode = (state.uri.queryParameters['reference'] ??
                state.uri.queryParameters['trxref'] ??
                '')
            .trim();
        if (refCode.isNotEmpty) {
          return '/support?reference=${Uri.encodeQueryComponent(refCode)}';
        }
        return '/support';
      }
      return null;
    },
    routes: [
      GoRoute(
        path: '/',
        builder: (context, state) => const SplashScreen(),
      ),
      GoRoute(
        path: '/splash-replay',
        builder: (context, state) {
          final quick = state.uri.queryParameters['quick'] == 'true';
          return SplashScreen(overrideQuick: quick, isReplay: true);
        },
      ),
      GoRoute(
        path: '/first-journey',
        builder: (context, state) => const FirstJourneyScreen(),
      ),
      GoRoute(
        path: '/junction',
        builder: (context, state) => const JunctionScreen(),
      ),
      GoRoute(
        path: '/settings',
        builder: (context, state) => const SettingsScreen(),
      ),
      GoRoute(
        path: '/support',
        builder: (context, state) {
          final refCode = state.uri.queryParameters['reference']?.trim();
          return SupportProjectScreen(initialReference: refCode);
        },
      ),
    ],
  );
});
