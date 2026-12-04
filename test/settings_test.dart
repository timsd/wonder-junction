import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:wonder_junction/core/audio/audio_service.dart';
import 'package:wonder_junction/core/haptics/haptics_service.dart';
import 'package:wonder_junction/core/storage/app_prefs.dart';
import 'package:wonder_junction/core/storage/local_profile.dart';
import 'package:wonder_junction/core/time/reminder_service.dart';
import 'package:wonder_junction/features/junction/stage_progress/stage_config.dart';
import 'package:wonder_junction/features/onboarding/first_journey/first_journey_screen.dart';
import 'package:wonder_junction/features/onboarding/first_journey/onboarding_models.dart';
import 'package:wonder_junction/features/onboarding/first_journey/route_lane.dart';
import 'package:wonder_junction/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late OnboardingScript preloadedScript;
  late List<StageConfig> preloadedStages;

  setUpAll(() async {
    preloadedScript = await OnboardingScript.loadFromAssets();
    preloadedStages = await AssetContentRepository().allStages();
  });

  Future<ProviderContainer> buildTestContainer({
    LocalProfile? seedProfile,
    bool reminderEnabled = false,
  }) async {
    SharedPreferences.setMockInitialValues({
      WjPrefKeys.hasSeenFullSplash: true,
      WjPrefKeys.hasCompletedFirstJourney: true,
      WjPrefKeys.reminderEnabled: reminderEnabled,
    });
    final prefs = await SharedPreferences.getInstance();
    final appPrefs = AppPrefs(prefs);
    if (seedProfile != null) {
      await ProfileRepository(appPrefs).save(seedProfile);
    }
    final testAudio = AudioService(
      prefs: appPrefs,
      haptics: HapticsService(appPrefs),
      enablePlatformAudio: false,
    );

    return ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        preloadedOnboardingScriptProvider.overrideWithValue(preloadedScript),
        preloadedStagesProvider.overrideWithValue(preloadedStages),
        audioServiceProvider.overrideWithValue(testAudio),
      ],
    );
  }

  LocalProfile sampleProfile() => LocalProfile(
        id: 'settings-user',
        lane: Lane.commonGround,
        confidence: 0.5,
        interests: const {'growth': 1.0},
        signals: Signals(o: 2),
        stageId: 'arrivals',
        unlockedStages: const ['arrivals', 'crossroads'],
        levelsPlayed: const {'arrivals': 12},
        recentOutcomes: const {},
        personalizationConsentAt: DateTime(2026, 12, 1),
        syncConsent: true,
        contactConsent: true,
      );

  testWidgets('Change my path updates lane locally without showing lane ids',
      (tester) async {
    final container = await buildTestContainer(seedProfile: sampleProfile());
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const WonderJunctionApp(),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1700));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Change my path'));
    await tester.tap(find.text('Change my path'));
    await tester.pumpAndSettle();

    // Never expose raw lane ids or 'prospect'
    expect(find.text('meaning'), findsNothing);
    expect(find.textContaining('god_curious'), findsNothing);
    expect(find.textContaining('church_familiar'), findsNothing);
    expect(find.text('practicing'), findsNothing);
    expect(find.textContaining('prospect'), findsNothing);

    await tester.ensureVisible(find.text('Questions, Reason & Hope'));
    await tester.tap(find.text('Questions, Reason & Hope'));
    await tester.pump();
    await tester.ensureVisible(find.text('Crossroads'));
    await tester.tap(find.text('Crossroads'));
    await tester.pump();
    await tester.ensureVisible(find.text('Save path'));
    await tester.tap(find.text('Save path'));
    await tester.pumpAndSettle();

    final updated = container.read(localProfileProvider)!;
    expect(updated.lane, Lane.meaning);
    expect(updated.stageId, 'crossroads');
  });

  testWidgets('Stop contacting me withdraws consent and disables reminders',
      (tester) async {
    final container = await buildTestContainer(
      seedProfile: sampleProfile(),
      reminderEnabled: true,
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const WonderJunctionApp(),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1700));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Stop contacting me'));
    await tester.tap(find.text('Stop contacting me'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Stop contacting me').last);
    await tester.pumpAndSettle();

    expect(find.text('Contact has been stopped'), findsOneWidget);
    final updated = container.read(localProfileProvider)!;
    expect(updated.contactConsent, isFalse);
    expect(updated.syncConsent, isFalse);
    expect(updated.contactWithdrawnAt, isNotNull);
    expect(container.read(reminderServiceProvider).enabled, isFalse);
  });

  testWidgets('Delete my data erases profile and routes to First Journey',
      (tester) async {
    final container = await buildTestContainer(
      seedProfile: sampleProfile(),
      reminderEnabled: true,
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const WonderJunctionApp(),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1700));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Delete my data'));
    await tester.tap(find.text('Delete my data'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Delete my data now'));
    await tester.tap(find.text('Delete my data now'));
    await tester.pumpAndSettle();

    expect(find.text('The Broken Promise'), findsOneWidget);
    expect(container.read(localProfileProvider), isNull);
    expect(
      container.read(appPrefsProvider).hasCompletedFirstJourney,
      isFalse,
    );
    expect(container.read(reminderServiceProvider).enabled, isFalse);
  });

  testWidgets('About and Privacy Policy display ALIVE identity & rights',
      (tester) async {
    final container = await buildTestContainer(seedProfile: sampleProfile());
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const WonderJunctionApp(),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1700));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('About ALIVE-NG'));
    await tester.tap(find.text('About ALIVE-NG'));
    await tester.pumpAndSettle();
    expect(find.text('DESIGNED BY ALIVE-NG'), findsOneWidget);
    expect(find.textContaining('youth-led organization'), findsOneWidget);
    expect(find.textContaining('ZavTech'), findsOneWidget);

    await tester.tap(find.byTooltip('Back to Settings'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Privacy Policy'));
    await tester.tap(find.text('Privacy Policy'));
    await tester.pumpAndSettle();
    expect(find.textContaining('GDPR & NDPA'), findsOneWidget);
    expect(find.textContaining('Your daily puzzle is ready.'), findsOneWidget);
  });
}
