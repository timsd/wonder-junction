import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:wonder_junction/app/theme.dart';
import 'package:wonder_junction/core/audio/audio_service.dart';
import 'package:wonder_junction/core/haptics/haptics_service.dart';
import 'package:wonder_junction/core/storage/app_prefs.dart';
import 'package:wonder_junction/core/storage/local_profile.dart';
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

  group('routeLane fixtures', () {
    test('T0, K3 routes to meaning', () {
      final s = Signals(t: 0, k: 3);
      final res = routeLane(s);
      expect(res.lane, Lane.meaning);
      expect(res.confidence, greaterThanOrEqualTo(0.34));
    });

    test('T3, P2, B0 routes to godCurious', () {
      final s = Signals(t: 3, p: 2, b: 0);
      final res = routeLane(s);
      expect(res.lane, Lane.godCurious);
      expect(res.confidence, greaterThanOrEqualTo(0.34));
    });

    test('T1, P0, B3 routes to churchFamiliar', () {
      final s = Signals(t: 1, p: 0, b: 3);
      final res = routeLane(s);
      expect(res.lane, Lane.churchFamiliar);
      expect(res.confidence, greaterThanOrEqualTo(0.34));
    });

    test('T2, P3, B3 routes to practicing', () {
      final s = Signals(t: 2, p: 3, b: 3);
      final res = routeLane(s);
      expect(res.lane, Lane.practicing);
      expect(res.confidence, greaterThanOrEqualTo(0.34));
    });

    test('all zeros routes to commonGround', () {
      final s = Signals();
      final res = routeLane(s);
      expect(res.lane, Lane.commonGround);
      expect(res.confidence, 0.0);
    });

    test('low confidence falls back to commonGround and keeps top 2 interests',
        () {
      final s = Signals(t: 0, k: 1);
      s.add(tag: 'truth');
      s.add(tag: 'truth');
      s.add(tag: 'growth');
      s.add(tag: 'suffering');
      final res = routeLane(s);
      expect(res.lane, Lane.commonGround);
      expect(res.topInterests.length, 2);
      expect(res.topInterests.first, 'truth');
    });
  });

  group('onboarding_scenes.json schema', () {
    test('loads 6 valid scenes with no religion or prospect labels', () async {
      final raw = await rootBundle.loadString(
        'assets/content/onboarding_scenes.json',
      );
      final lower = raw.toLowerCase();
      expect(lower.contains('prospect'), isFalse);
      expect(lower.contains('what is your religion'), isFalse);

      final script = OnboardingScript.fromJson(
        jsonDecode(raw) as Map<String, dynamic>,
      );
      expect(script.scenes.length, 6);
      expect(script.scenes.map((s) => s.type).toList(), [
        OnboardingSceneType.choice,
        OnboardingSceneType.sortBaskets,
        OnboardingSceneType.choice,
        OnboardingSceneType.choice,
        OnboardingSceneType.pickStones,
        OnboardingSceneType.choice,
      ]);
      expect(script.scenes[1].items.length, 5);
      expect(script.scenes[1].baskets.length, 3);
      expect(script.scenes[4].maxSelect, 2);
    });
  });

  group('FirstJourneyScreen flow', () {
    testWidgets('completes all 6 scenes offline and saves local profile', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({
        WjPrefKeys.hasSeenFullSplash: true,
      });
      final prefs = await SharedPreferences.getInstance();
      final appPrefs = AppPrefs(prefs);
      final testAudio = AudioService(
        prefs: appPrefs,
        haptics: HapticsService(appPrefs),
        enablePlatformAudio: false,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            preloadedOnboardingScriptProvider
                .overrideWithValue(preloadedScript),
            preloadedStagesProvider.overrideWithValue(preloadedStages),
            audioServiceProvider.overrideWithValue(testAudio),
          ],
          child: const WonderJunctionApp(),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1700));
      await tester.pumpAndSettle();

      Future<void> tapVisible(String text) async {
        final finder = find.text(text);
        await tester.ensureVisible(finder);
        await tester.pump();
        await tester.tap(finder);
        await tester.pump();
      }

      // Scene 1: The Broken Promise + Privacy modal
      expect(find.text('The Broken Promise'), findsOneWidget);
      await tapVisible('Privacy');
      await tester.pumpAndSettle();
      expect(find.text('How your choices are used'), findsOneWidget);
      await tester.tap(find.text('Got it'));
      await tester.pumpAndSettle();

      await tapVisible('Talk it out honestly');
      await tapVisible('Continue');
      await tester.pumpAndSettle();

      // Scene 2: Sort the Lanterns (assign all 5 lanterns via tap-to-place)
      expect(find.text('Sort the Lanterns'), findsOneWidget);
      final lanterns = [
        'A clear conscience',
        'Good friends',
        "Knowing I'm forgiven",
        'A plan for tomorrow',
        'Being loved no matter what',
      ];
      for (final l in lanterns) {
        await tapVisible(l);
        await tapVisible('Beyond us');
      }
      await tapVisible('Continue');
      await tester.pumpAndSettle();

      // Scene 3: The Midnight Hour
      expect(find.text('The Midnight Hour'), findsOneWidget);
      await tapVisible('Say it all out loud to God in my own words');
      await tapVisible('Continue');
      await tester.pumpAndSettle();

      // Scene 4: The Found Wallet
      expect(find.text('The Found Wallet'), findsOneWidget);
      await tapVisible('Return it, because God sees everything');
      await tapVisible('Continue');
      await tester.pumpAndSettle();

      // Scene 5: The Bridge of Questions (max 2 stones + gentle nudge on 3rd)
      expect(find.text('The Bridge of Questions'), findsOneWidget);
      await tapVisible('Why do good people suffer?');
      await tapVisible('How do I know what is true?');
      await tapVisible('What happens after we die?');
      expect(
        find.text(
          'You can carry up to 2 stones — tap a chosen stone to swap it.',
        ),
        findsOneWidget,
      );
      await tapVisible('Continue');
      await tester.pumpAndSettle();

      // Scene 6: The Old Book
      expect(find.text('The Old Book'), findsOneWidget);
      await tapVisible("Say 'I've heard of it but haven't read much'");
      await tapVisible('See my journey');
      await tester.pumpAndSettle();

      // Result screen: never displays lane id or 'prospect'
      expect(find.text('Your journey is ready.'), findsOneWidget);
      expect(find.textContaining('god_curious'), findsNothing);
      expect(find.textContaining('godCurious'), findsNothing);
      expect(find.textContaining('prospect'), findsNothing);

      final savedProfile = ProfileRepository(appPrefs).load();
      expect(savedProfile, isNotNull);
      expect(savedProfile!.lane, Lane.godCurious);
      expect(savedProfile.stageId, 'arrivals');
      expect(appPrefs.hasCompletedFirstJourney, isTrue);

      await tester.scrollUntilVisible(find.text('Step onto Arrivals'), 200);
      await tester.tap(find.text('Step onto Arrivals'));
      await tester.pumpAndSettle();
      expect(find.text('The Junction'), findsOneWidget);
    });

    testWidgets('FirstJourneyScreen loads standalone with reduce motion', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final appPrefs = AppPrefs(prefs);
      final testAudio = AudioService(
        prefs: appPrefs,
        haptics: HapticsService(appPrefs),
        enablePlatformAudio: false,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            preloadedOnboardingScriptProvider
                .overrideWithValue(preloadedScript),
            preloadedStagesProvider.overrideWithValue(preloadedStages),
            audioServiceProvider.overrideWithValue(testAudio),
          ],
          child: MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: MaterialApp(
              theme: WjTheme.light(),
              home: const FirstJourneyScreen(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('The Broken Promise'), findsOneWidget);
    });
  });
}
