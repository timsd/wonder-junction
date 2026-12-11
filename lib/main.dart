import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app/router.dart';
import 'app/theme.dart';
import 'core/audio/audio_service.dart';
import 'core/storage/app_prefs.dart';
import 'core/sync/account_sync_service.dart';
import 'core/time/appwrite_push_scheduler.dart';
import 'core/time/reminder_service.dart';
import 'core/update/app_update_service.dart';
import 'features/daily/daily_devotional_repository.dart';
import 'features/followup/followup_service.dart';
import 'features/junction/stage_progress/stage_config.dart';
import 'features/onboarding/first_journey/first_journey_screen.dart';
import 'features/onboarding/first_journey/onboarding_models.dart';
import 'features/reflection/bible_provider.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarIconBrightness: Brightness.light,
      systemNavigationBarContrastEnforced: false,
    ),
  );
  final prefs = await SharedPreferences.getInstance();
  final onboardingScript = await OnboardingScript.loadFromAssets();
  final contentRepo = AssetContentRepository();
  final stages = await contentRepo.allStages();
  final arrivalsLevels = await contentRepo.levels('arrivals');
  final dailyDevotionals = await DailyDevotionalRepository().loadAll();
  final bibleCorpus = await BibleCorpus.loadFromAssets();

  runApp(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        preloadedOnboardingScriptProvider.overrideWithValue(onboardingScript),
        preloadedStagesProvider.overrideWithValue(stages),
        preloadedLevelsProvider.overrideWithValue({'arrivals': arrivalsLevels}),
        preloadedDailyDevotionalsProvider.overrideWithValue(dailyDevotionals),
        preloadedBibleCorpusProvider.overrideWithValue(bibleCorpus),
        reminderSchedulerProvider.overrideWith(
          (ref) => AppwritePushScheduler(
            client: ref.watch(appwriteClientProvider),
          ),
        ),
      ],
      child: const WonderJunctionApp(),
    ),
  );
}

class WonderJunctionApp extends ConsumerStatefulWidget {
  const WonderJunctionApp({super.key});

  @override
  ConsumerState<WonderJunctionApp> createState() => _WonderJunctionAppState();
}

class _WonderJunctionAppState extends ConsumerState<WonderJunctionApp>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // Restore previously enabled daily OS reminder on launch & verify sync session
      final reminder = ref.read(reminderServiceProvider);
      final scheduler = ref.read(reminderSchedulerProvider);
      if (scheduler is AppwritePushScheduler && reminder.enabled) {
        unawaited(
          scheduler.restoreIfEnabled(
            enabled: reminder.enabled,
            time: reminder.time,
            payload: ReminderService.neutralPayload,
          ),
        );
      }
      unawaited(ref.read(accountSyncServiceProvider.notifier).validateSession());
      unawaited(WjInAppUpdateService.checkForUpdates(context));
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final audio = ref.read(audioServiceProvider);
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden) {
      unawaited(audio.pauseMusic());
    } else if (state == AppLifecycleState.resumed) {
      unawaited(audio.resumeMusic());
      unawaited(ref.read(accountSyncServiceProvider.notifier).validateSession());
      unawaited(WjInAppUpdateService.checkForUpdates(context));
    }
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(appRouterProvider);

    return MaterialApp.router(
      title: 'Wonder Junction',
      debugShowCheckedModeBanner: false,
      theme: WjTheme.light(),
      routerConfig: router,
    );
  }
}
