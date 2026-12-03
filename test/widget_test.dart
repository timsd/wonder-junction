import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:wonder_junction/core/audio/audio_service.dart';
import 'package:wonder_junction/core/haptics/haptics_service.dart';
import 'package:wonder_junction/core/storage/app_prefs.dart';
import 'package:wonder_junction/features/junction/stage_progress/stage_config.dart';
import 'package:wonder_junction/features/onboarding/first_journey/first_journey_screen.dart';
import 'package:wonder_junction/features/onboarding/first_journey/onboarding_models.dart';
import 'package:wonder_junction/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late OnboardingScript preloadedScript;
  late List<StageConfig> preloadedStages;

  setUpAll(() async {
    preloadedScript = await OnboardingScript.loadFromAssets();
    preloadedStages = await AssetContentRepository().allStages();
  });

  Future<ProviderScope> buildTestApp({
    Map<String, Object> initialPrefs = const {},
  }) async {
    SharedPreferences.setMockInitialValues(initialPrefs);
    final prefs = await SharedPreferences.getInstance();
    final appPrefs = AppPrefs(prefs);
    final testAudio = AudioService(
      prefs: appPrefs,
      haptics: HapticsService(appPrefs),
      enablePlatformAudio: false,
    );

    return ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        preloadedOnboardingScriptProvider.overrideWithValue(preloadedScript),
        preloadedStagesProvider.overrideWithValue(preloadedStages),
        audioServiceProvider.overrideWithValue(testAudio),
      ],
      child: const WonderJunctionApp(),
    );
  }

  testWidgets('Full splash plays and routes new player to First Journey', (
    tester,
  ) async {
    await tester.pumpWidget(await buildTestApp());
    await tester.pump();

    expect(
      find.bySemanticsLabel('Wonder Junction, designed by ALIVE-NG'),
      findsOneWidget,
    );

    await tester.pump(const Duration(milliseconds: 6100));
    await tester.pumpAndSettle();

    expect(find.text('The Broken Promise'), findsOneWidget);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool(WjPrefKeys.hasSeenFullSplash), isTrue);
  });

  testWidgets('Returning player gets quick 1.6 s splash and routes to Junction',
      (tester) async {
    await tester.pumpWidget(
      await buildTestApp(
        initialPrefs: {
          WjPrefKeys.hasSeenFullSplash: true,
          WjPrefKeys.hasCompletedFirstJourney: true,
        },
      ),
    );
    await tester.pump();

    await tester.pump(const Duration(milliseconds: 1700));
    await tester.pumpAndSettle();

    expect(find.text('The Junction'), findsOneWidget);
  });

  testWidgets('Skip button routes immediately without error', (tester) async {
    await tester.pumpWidget(await buildTestApp());
    await tester.pump();

    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();

    expect(find.text('The Broken Promise'), findsOneWidget);
  });

  testWidgets('Quiet mode toggle disables music and SFX flags', (tester) async {
    await tester.pumpWidget(
      await buildTestApp(
        initialPrefs: {
          WjPrefKeys.hasSeenFullSplash: true,
          WjPrefKeys.hasCompletedFirstJourney: true,
        },
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1700));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Quiet Mode'));
    await tester.tap(find.text('Quiet Mode'));
    await tester.pump();

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool(WjPrefKeys.quietMode), isTrue);
  });

  test('stages.json asset loads all 5 documented stages', () async {
    final raw = await rootBundle.loadString('assets/content/stages.json');
    final decoded = jsonDecode(raw) as Map<String, dynamic>;
    final stages = decoded['stages'] as List<dynamic>;
    expect(stages.length, 5);
    expect(
      stages.map((e) => (e as Map<String, dynamic>)['id']).toList(),
      ['arrivals', 'crossroads', 'lantern', 'bridge', 'home'],
    );
  });
}
