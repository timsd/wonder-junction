import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:wonder_junction/app/theme.dart';
import 'package:wonder_junction/core/audio/audio_service.dart';
import 'package:wonder_junction/core/haptics/haptics_service.dart';
import 'package:wonder_junction/core/storage/app_prefs.dart';
import 'package:wonder_junction/core/storage/local_profile.dart';
import 'package:wonder_junction/features/junction/map_view/junction_screen.dart';
import 'package:wonder_junction/features/junction/stage_progress/progression_service.dart';
import 'package:wonder_junction/features/junction/stage_progress/stage_config.dart';
import 'package:wonder_junction/features/onboarding/first_journey/route_lane.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<StageConfig> stages;

  setUpAll(() async {
    stages = await AssetContentRepository().allStages();
  });

  group('ProgressionService readiness & adaptation', () {
    test('returns zero readiness when no outcomes exist', () {
      final res = ProgressionService.evaluateStage(
        stage: stages.first,
        levelsPlayedInStage: 0,
        recentOutcomes: const [],
      );
      expect(res.readinessScore, 0.0);
      expect(res.shouldOpenNext, isFalse);
    });

    test('blocks unlock below minLevels even when readiness is 1.0', () {
      final outcomes = List.generate(
        5,
        (i) => LevelOutcomeRecord(
          levelId: 'arr-$i',
          stageId: 'arrivals',
          completed: true,
          curiosityTapped: true,
          reflectionCompleted: true,
          recordedAt: DateTime(2026, 12, 1),
        ),
      );
      final res = ProgressionService.evaluateStage(
        stage: stages.first, // minLevels: 12
        levelsPlayedInStage: 11,
        recentOutcomes: outcomes,
      );
      expect(res.readinessScore, closeTo(1.0, 0.001));
      expect(res.shouldOpenNext, isFalse);
    });

    test('blocks unlock below 0.65 readiness even at minLevels', () {
      // 5 completed (0.5*1.0), 1 curiosity (0.3*0.2=0.06), 1 reflection (0.2*0.2=0.04) => 0.60
      final outcomes = List.generate(
        5,
        (i) => LevelOutcomeRecord(
          levelId: 'arr-$i',
          stageId: 'arrivals',
          completed: true,
          curiosityTapped: i == 0,
          reflectionCompleted: i == 0,
          recordedAt: DateTime(2026, 12, 1),
        ),
      );
      final res = ProgressionService.evaluateStage(
        stage: stages.first,
        levelsPlayedInStage: 12,
        recentOutcomes: outcomes,
      );
      expect(res.readinessScore, closeTo(0.60, 0.001));
      expect(res.shouldOpenNext, isFalse);
    });

    test('opens next line when readiness >= 0.65 and levelsPlayed >= minLevels',
        () {
      // 5 completed (0.50), 2 curiosity (0.12), 1 reflection (0.04) => 0.66
      final outcomes = List.generate(
        5,
        (i) => LevelOutcomeRecord(
          levelId: 'arr-$i',
          stageId: 'arrivals',
          completed: true,
          curiosityTapped: i < 2,
          reflectionCompleted: i == 0,
          recordedAt: DateTime(2026, 12, 1),
        ),
      );
      final res = ProgressionService.evaluateStage(
        stage: stages.first,
        levelsPlayedInStage: 12,
        recentOutcomes: outcomes,
      );
      expect(res.readinessScore, closeTo(0.66, 0.001));
      expect(res.shouldOpenNext, isTrue);
    });

    test('Home Station never triggers a further unlock', () {
      final home = stages.last;
      final outcomes = [
        LevelOutcomeRecord(
          levelId: 'home-1',
          stageId: home.id,
          completed: true,
          curiosityTapped: true,
          reflectionCompleted: true,
          recordedAt: DateTime(2026, 12, 1),
        ),
      ];
      final res = ProgressionService.evaluateStage(
        stage: home,
        levelsPlayedInStage: 5,
        recentOutcomes: outcomes,
      );
      expect(res.shouldOpenNext, isFalse);
    });
  });

  group('LocalProfileNotifier stage progression', () {
    test('playing 12 engaged levels in Arrivals unlocks Crossroads & banner',
        () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          preloadedStagesProvider.overrideWithValue(stages),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(localProfileProvider.notifier);
      await notifier.saveOnboardingResult(
        signals: Signals(t: 3, p: 2, b: 0),
        result: const RouteResult(Lane.godCurious, 0.75, ['growth']),
      );

      for (var i = 1; i <= 12; i++) {
        await notifier.recordLevelOutcome(
          stages: stages,
          outcome: LevelOutcomeRecord(
            levelId: 'arr-$i',
            stageId: 'arrivals',
            completed: true,
            curiosityTapped: i >= 8,
            reflectionCompleted: true,
            bibleContextExpanded: i >= 10,
            interestTags: const ['growth'],
            recordedAt: DateTime(2026, 12, 2),
          ),
        );
      }

      final profile = container.read(localProfileProvider)!;
      expect(profile.unlockedStages, ['arrivals', 'crossroads']);
      expect(profile.newlyOpenedStageId, 'crossroads');
      expect(profile.totalLevelsCompleted, 12);

      // Jumping to an unlocked stage works; locked stage is ignored.
      await notifier.selectStage('lantern');
      expect(container.read(localProfileProvider)!.stageId, 'arrivals');

      await notifier.selectStage('crossroads');
      expect(container.read(localProfileProvider)!.stageId, 'crossroads');

      await notifier.dismissNewLineBanner();
      expect(container.read(localProfileProvider)!.newlyOpenedStageId, isNull);
    });
  });

  group('JunctionScreen UI', () {
    testWidgets(
        'displays stages from config, hides internal names, shows new-line banner',
        (tester) async {
      SharedPreferences.setMockInitialValues({
        WjPrefKeys.hasSeenFullSplash: true,
        WjPrefKeys.hasCompletedFirstJourney: true,
      });
      final prefs = await SharedPreferences.getInstance();
      final appPrefs = AppPrefs(prefs);
      final testAudio = AudioService(
        prefs: appPrefs,
        haptics: HapticsService(appPrefs),
        enablePlatformAudio: false,
      );

      await ProfileRepository(appPrefs).save(
        LocalProfile(
          id: 'test-player',
          lane: Lane.godCurious,
          confidence: 0.75,
          interests: const {'growth': 1.0},
          signals: Signals(t: 3, p: 2, b: 0),
          stageId: 'arrivals',
          unlockedStages: const ['arrivals', 'crossroads'],
          levelsPlayed: const {'arrivals': 12},
          recentOutcomes: const {},
          personalizationConsentAt: DateTime(2026, 12, 2),
          newlyOpenedStageId: 'crossroads',
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            preloadedStagesProvider.overrideWithValue(stages),
            audioServiceProvider.overrideWithValue(testAudio),
          ],
          child: MaterialApp(
            theme: WjTheme.light(),
            home: const JunctionScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Player-facing stage names appear; internal/prospect labels never appear.
      expect(find.text('Arrivals'), findsWidgets);
      expect(find.text('Crossroads'), findsOneWidget);
      expect(find.text('Lantern Line'), findsOneWidget);
      expect(find.text('Bridge Line'), findsOneWidget);
      expect(find.text('Home Station'), findsOneWidget);
      expect(find.textContaining('prospect'), findsNothing);
      expect(find.textContaining('studying'), findsNothing);
      expect(find.textContaining('god_curious'), findsNothing);

      // Non-blocking new line banner appears and dismisses cleanly.
      expect(find.text('A new line is open'), findsOneWidget);
      await tester.tap(find.byTooltip('Dismiss notice'));
      await tester.pumpAndSettle();
      expect(find.text('A new line is open'), findsNothing);

      // Tapping an unopened station shows gentle guidance.
      await tester.ensureVisible(find.text('Lantern Line'));
      await tester.tap(find.text('Lantern Line'));
      await tester.pumpAndSettle();
      expect(
        find.text('Keep walking on Crossroads to light this line.'),
        findsOneWidget,
      );

      // Tapping an opened station allows entering it.
      await tester.ensureVisible(find.text('Crossroads').first);
      await tester.tap(find.text('Crossroads').first);
      await tester.pumpAndSettle();
      expect(find.text('Continue Crossroads'), findsOneWidget);
    });
  });
}
