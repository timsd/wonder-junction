import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:wonder_junction/app/theme.dart';
import 'package:wonder_junction/core/audio/audio_service.dart';
import 'package:wonder_junction/core/haptics/haptics_service.dart';
import 'package:wonder_junction/core/storage/app_prefs.dart';
import 'package:wonder_junction/core/storage/local_profile.dart';
import 'package:wonder_junction/features/daily/daily_devotional_repository.dart';
import 'package:wonder_junction/features/daily/streak_service.dart';
import 'package:wonder_junction/features/junction/map_view/junction_screen.dart';
import 'package:wonder_junction/features/junction/stage_progress/progression_service.dart';
import 'package:wonder_junction/features/junction/stage_progress/stage_config.dart';
import 'package:wonder_junction/features/levels/level_models.dart';
import 'package:wonder_junction/features/levels/level_play_screen.dart';
import 'package:wonder_junction/features/onboarding/first_journey/first_journey_screen.dart';
import 'package:wonder_junction/features/onboarding/first_journey/route_lane.dart';
import 'package:wonder_junction/features/reflection/bible_provider.dart';
import 'package:wonder_junction/features/reflection/reflection_card.dart';

Future<void> _loadRealFonts() async {
  final nunitoFile = File('assets/fonts/Nunito-Variable.ttf');
  if (nunitoFile.existsSync()) {
    final bytes = await nunitoFile.readAsBytes();
    final loader = FontLoader('Nunito')
      ..addFont(Future.value(ByteData.view(bytes.buffer)));
    await loader.load();
  }

  final iconPaths = [
    r'C:\flutter\bin\cache\artifacts\material_fonts\materialicons-regular.otf',
    '${Platform.environment['FLUTTER_ROOT'] ?? ''}/bin/cache/artifacts/material_fonts/materialicons-regular.otf',
  ];
  for (final p in iconPaths) {
    final f = File(p);
    if (f.existsSync()) {
      final bytes = await f.readAsBytes();
      final loader = FontLoader('MaterialIcons')
        ..addFont(Future.value(ByteData.view(bytes.buffer)));
      await loader.load();
      break;
    }
  }
}

Future<void> _captureToFile(
  WidgetTester tester,
  GlobalKey boundaryKey,
  String outPath, {
  required double pixelRatio,
}) async {
  await tester.runAsync(() async {
    final boundary =
        boundaryKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: pixelRatio);
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    final bytes = byteData!.buffer.asUint8List();
    final outFile = File(outPath);
    outFile.parent.createSync(recursive: true);
    await outFile.writeAsBytes(bytes);
    image.dispose();
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<StageConfig> stages;
  late List<LevelSpec> arrivalsLevels;
  late BibleCorpus bibleCorpus;
  late List<LevelSpec> devotionals;

  setUpAll(() async {
    await _loadRealFonts();
    final repo = AssetContentRepository();
    stages = await repo.allStages();
    arrivalsLevels = await repo.levels('arrivals');
    bibleCorpus = await BibleCorpus.loadFromAssets();
    devotionals = await DailyDevotionalRepository().loadAll();
  });

  Future<ProviderContainer> makeContainer({
    LocalProfile? profile,
  }) async {
    // ignore: invalid_use_of_visible_for_testing_member
    SharedPreferences.setMockInitialValues({
      WjPrefKeys.hasSeenFullSplash: true,
      WjPrefKeys.hasCompletedFirstJourney: profile != null,
    });
    final prefs = await SharedPreferences.getInstance();
    final appPrefs = AppPrefs(prefs);
    final testAudio = AudioService(
      prefs: appPrefs,
      haptics: HapticsService(appPrefs),
      enablePlatformAudio: false,
    );
    if (profile != null) {
      await ProfileRepository(appPrefs).save(profile);
    }
    return ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        audioServiceProvider.overrideWithValue(testAudio),
        preloadedBibleCorpusProvider.overrideWithValue(bibleCorpus),
        preloadedStagesProvider.overrideWithValue(stages),
        preloadedLevelsProvider.overrideWithValue({'arrivals': arrivalsLevels}),
      ],
    );
  }

  testWidgets('Generate real in-app Google Play Store screenshots & assets',
      (tester) async {
    // 432x768 logical @ 2.5x = exact 1080x1920 (9:16 Google Play standard)
    const phoneLogical = Size(432, 768);
    const dpr = 2.5;
    tester.view.devicePixelRatio = dpr;
    tester.view.physicalSize = phoneLogical * dpr;
    addTearDown(tester.view.reset);

    final sampleProfile = LocalProfile(
      id: 'store-preview',
      lane: Lane.commonGround,
      confidence: 0.72,
      interests: const {'growth': 1.0, 'peace': 0.9},
      signals: Signals(o: 3, k: 2),
      stageId: 'arrivals',
      unlockedStages: const ['arrivals', 'crossroads'],
      levelsPlayed: const {'arrivals': 7, 'crossroads': 1},
      recentOutcomes: {
        'arrivals': [
          LevelOutcomeRecord(
            levelId: 'arr-001',
            stageId: 'arrivals',
            completed: true,
            curiosityTapped: true,
            reflectionCompleted: true,
            interestTags: const ['growth'],
            recordedAt: DateTime(2026, 12, 1),
          ),
          LevelOutcomeRecord(
            levelId: 'arr-002',
            stageId: 'arrivals',
            completed: true,
            curiosityTapped: false,
            reflectionCompleted: true,
            interestTags: const ['peace'],
            recordedAt: DateTime(2026, 12, 2),
          ),
          LevelOutcomeRecord(
            levelId: 'arr-003',
            stageId: 'arrivals',
            completed: true,
            curiosityTapped: true,
            reflectionCompleted: true,
            interestTags: const ['growth'],
            recordedAt: DateTime(2026, 12, 3),
          ),
        ],
      },
      personalizationConsentAt: DateTime(2026, 12, 1),
      streak: const StreakState(
        count: 5,
        lastDay: '2026-12-03',
        graceDaysLeft: 2,
      ),
    );

    // Copy 512x512 icon into store_assets
    await tester.runAsync(() async {
      Directory('store_assets').createSync(recursive: true);
      final srcIcon = File('assets/brand/icon/android_playstore_512.png');
      if (srcIcon.existsSync()) {
        await srcIcon.copy('store_assets/app_icon_512.png');
      }
    });

    // 1. Junction Map (Main Hub)
    {
      final key = GlobalKey();
      final container = await makeContainer(profile: sampleProfile);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: RepaintBoundary(
            key: key,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: WjTheme.light(),
              home: const JunctionScreen(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await _captureToFile(
        tester,
        key,
        'store_assets/01_junction_map.png',
        pixelRatio: dpr,
      );
      container.dispose();
    }

    // 2. Path Matching Puzzle (Arrivals Level 1)
    {
      final key = GlobalKey();
      final container = await makeContainer(profile: sampleProfile);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: RepaintBoundary(
            key: key,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: WjTheme.light(),
              home: LevelPlayScreen(
                level: arrivalsLevels[0],
                stage: stages.first,
                allStages: stages,
                lane: Lane.commonGround,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      // Match one pair to show live interactive progress!
      final worry = find.textContaining('Worry');
      if (worry.evaluate().isNotEmpty) {
        await tester.tap(worry.first);
        await tester.pump();
      }
      final calm = find.textContaining('Calm');
      if (calm.evaluate().isNotEmpty) {
        await tester.tap(calm.first);
        await tester.pumpAndSettle();
      }
      await _captureToFile(
        tester,
        key,
        'store_assets/02_path_puzzle.png',
        pixelRatio: dpr,
      );
      container.dispose();
    }

    // 3. Word Assembly Puzzle (Arrivals Level 2)
    {
      final key = GlobalKey();
      final container = await makeContainer(profile: sampleProfile);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: RepaintBoundary(
            key: key,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: WjTheme.light(),
              home: LevelPlayScreen(
                level: arrivalsLevels[1],
                stage: stages.first,
                allStages: stages,
                lane: Lane.commonGround,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      // Place first 3 words cleanly so screenshot shows active assembly
      for (final word in const ['Come', 'and', 'find']) {
        final f = find.text(word);
        if (f.evaluate().isNotEmpty) {
          await tester.tap(f.first);
          await tester.pump();
        }
      }
      await tester.pumpAndSettle();
      await _captureToFile(
        tester,
        key,
        'store_assets/03_word_assembly.png',
        pixelRatio: dpr,
      );
      container.dispose();
    }

    // 4. Everyday Choice Scenario Puzzle (Arrivals Level 3)
    {
      final key = GlobalKey();
      final container = await makeContainer(profile: sampleProfile);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: RepaintBoundary(
            key: key,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: WjTheme.light(),
              home: LevelPlayScreen(
                level: arrivalsLevels[2],
                stage: stages.first,
                allStages: stages,
                lane: Lane.commonGround,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await _captureToFile(
        tester,
        key,
        'store_assets/04_scenario_choice.png',
        pixelRatio: dpr,
      );
      container.dispose();
    }

    // 5. Calm Reflection Card in Arrivals (no explicit Bible ref/NKJV label)
    {
      final key = GlobalKey();
      final container = await makeContainer(profile: sampleProfile);
      final lvl = arrivalsLevels[2]; // Proverbs 15:1 wise saying reflection
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: RepaintBoundary(
            key: key,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: WjTheme.light(),
              home: Scaffold(
                body: WjBackground(
                  child: SafeArea(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
                      child: ReflectionCard(
                        stageId: 'arrivals',
                        wisdomLine: lvl.reflection.wisdomLine,
                        reflection: lvl.reflection,
                        onDone: ({
                          required curiosityTapped,
                          required bibleContextExpanded,
                          required reflectionCompleted,
                        }) {},
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await _captureToFile(
        tester,
        key,
        'store_assets/05_reflection_card.png',
        pixelRatio: dpr,
      );
      container.dispose();
    }

    // 6. First Journey Onboarding (Scene 1)
    {
      final key = GlobalKey();
      final container = await makeContainer(profile: null);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: RepaintBoundary(
            key: key,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: WjTheme.light(),
              home: const FirstJourneyScreen(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final talkChoice = find.text('Talk it out honestly');
      if (talkChoice.evaluate().isNotEmpty) {
        await tester.tap(talkChoice);
        await tester.pumpAndSettle();
      }
      await _captureToFile(
        tester,
        key,
        'store_assets/06_first_journey.png',
        pixelRatio: dpr,
      );
      container.dispose();
    }

    // 7. Feature Graphic (exact 1024x500 PNG)
    {
      const featureSize = Size(1024, 500);
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = featureSize;
      final key = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: WjTheme.light(),
            home: Scaffold(
              body: WjBackground(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 56),
                  child: Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(36),
                        child: Image.asset(
                          'assets/brand/icon/android_playstore_512.png',
                          width: 220,
                          height: 220,
                          fit: BoxFit.cover,
                        ),
                      ),
                      const SizedBox(width: 48),
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Wonder Junction',
                              style: WjTextStyles.display.copyWith(
                                fontSize: 54,
                                height: 1.1,
                                color: WjColors.path,
                              ),
                            ),
                            const SizedBox(height: 16),
                            Text(
                              'Where everyday struggles meet wisdom.\nCalm puzzles to pause & find your way.',
                              style: WjTextStyles.title.copyWith(
                                fontSize: 25,
                                height: 1.35,
                                fontWeight: FontWeight.w600,
                                color: WjColors.path.withValues(alpha: 0.92),
                              ),
                            ),
                            const SizedBox(height: 24),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 18,
                                vertical: 9,
                              ),
                              decoration: BoxDecoration(
                                color: WjColors.path.withValues(alpha: 0.16),
                                borderRadius: BorderRadius.circular(99),
                                border: Border.all(
                                  color: WjColors.path.withValues(alpha: 0.35),
                                ),
                              ),
                              child: Text(
                                'DESIGNED BY ALIVE-NG',
                                style: WjTextStyles.caption.copyWith(
                                  fontSize: 15,
                                  letterSpacing: 1.6,
                                  fontWeight: FontWeight.w800,
                                  color: WjColors.path,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.runAsync(() async {
        final ctx = key.currentContext!;
        await precacheImage(
          const AssetImage('assets/brand/icon/android_playstore_512.png'),
          ctx,
        );
      });
      await tester.pumpAndSettle();
      await _captureToFile(
        tester,
        key,
        'store_assets/feature_graphic_1024x500.png',
        pixelRatio: 1.0,
      );
    }

    expect(devotionals, isNotEmpty);
    for (final name in const [
      'app_icon_512.png',
      'feature_graphic_1024x500.png',
      '01_junction_map.png',
      '02_path_puzzle.png',
      '03_word_assembly.png',
      '04_scenario_choice.png',
      '05_reflection_card.png',
      '06_first_journey.png',
    ]) {
      final f = File('store_assets/$name');
      expect(f.existsSync(), isTrue, reason: 'Missing $name');
      expect(f.lengthSync(), greaterThan(5000), reason: 'Empty $name');
    }
  });
}
