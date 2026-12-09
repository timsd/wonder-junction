import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/junction/map_view/junction_screen.dart';
import '../features/onboarding/first_journey/first_journey_screen.dart';
import '../features/settings/settings_screen.dart';
import '../features/splash/splash_screen.dart';

final appRouterProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: '/',
    redirect: (context, state) {
      // Handle post-Paystack deep link (`wonderjunction://payment/callback?...`)
      if (state.uri.scheme == 'wonderjunction' && state.uri.host == 'payment') {
        return '/junction';
      }
      if (state.uri.path == '/payment/callback' ||
          state.uri.path == '/callback') {
        return '/junction';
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
    ],
  );
});
