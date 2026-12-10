import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:wonder_junction/app/theme.dart';
import 'package:wonder_junction/core/audio/audio_service.dart';
import 'package:wonder_junction/core/haptics/haptics_service.dart';
import 'package:wonder_junction/core/storage/app_prefs.dart';
import 'package:wonder_junction/core/storage/local_profile.dart';
import 'package:wonder_junction/core/update/app_update_service.dart';
import 'package:wonder_junction/features/decision/open_the_door_screen.dart';
import 'package:wonder_junction/features/junction/stage_progress/stage_config.dart';
import 'package:wonder_junction/features/levels/level_models.dart';
import 'package:wonder_junction/features/levels/level_play_screen.dart';
import 'package:wonder_junction/features/onboarding/first_journey/route_lane.dart';
import 'package:wonder_junction/features/puzzles/engine/puzzle_models.dart';
import 'package:wonder_junction/features/puzzles/engine/puzzle_session_shell.dart';
import 'package:wonder_junction/features/reflection/bible_provider.dart';
import 'package:wonder_junction/features/reflection/reflection_card.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<StageConfig> stages;
  late List<LevelSpec> arrivals;
  late BibleCorpus corpus;

  setUpAll(() async {
    final repo = AssetContentRepository();
    stages = await repo.allStages();
    arrivals = await repo.levels('arrivals');
    corpus = await BibleCorpus.loadFromAssets();
  });

  test('Full journey (Arrivals -> Bridge) validates all 68 walks & 8 puzzle types & NKJV/NIV verses',
      () async {
    final repo = AssetContentRepository();
    final bible = AssetBibleProvider(preloadedCorpus: corpus);

    final container = ProviderContainer();
    addTearDown(container.dispose);
    final registry = container.read(puzzleRegistryProvider);

    final expectedCounts = {
      'arrivals': 20,
      'crossroads': 16,
      'lantern': 18,
      'bridge': 14,
    };

    final allIds = <String>{};
    final allTypesUsed = <String>{};

    for (final stage in stages) {
      if (stage.id == 'home') continue;
      final levels = await repo.levels(stage.id);
      expect(
        levels.length,
        expectedCounts[stage.id],
        reason: 'Unexpected walk count for ${stage.id}',
      );
      expect(
        levels.length,
        greaterThanOrEqualTo(stage.minLevels),
        reason: '${stage.id} must have >= minLevels (${stage.minLevels})',
      );

      for (final lvl in levels) {
        expect(allIds.add(lvl.id), isTrue, reason: 'Duplicate id ${lvl.id}');
        expect(lvl.stage, stage.id);
        expect(lvl.durationSec, inInclusiveRange(90, 180));
        expect(
          registry.containsKey(lvl.puzzle.type),
          isTrue,
          reason: 'Unregistered puzzle type ${lvl.puzzle.type} in ${lvl.id}',
        );
        allTypesUsed.add(lvl.puzzle.type);

        if (stage.id == 'arrivals' || stage.id == 'crossroads') {
          expect(
            ['wise_saying', 'good_book'].contains(lvl.reflection.attribution),
            isTrue,
            reason: '${lvl.id} must use wise_saying or good_book',
          );
        } else {
          expect(
            lvl.reflection.attribution,
            'scripture',
            reason: '${lvl.id} must use scripture attribution',
          );
        }

        final vSpec = lvl.reflection.verse;
        expect(vSpec, isNotNull, reason: 'Missing verse in ${lvl.id}');
        final nkjv = await bible.resolveTextKey(vSpec!.textKey);
        expect(nkjv.text, isNotEmpty, reason: 'Missing NKJV for ${vSpec.ref}');
        final niv = await bible.getVerse(vSpec.ref, translation: 'NIV');
        expect(niv.text, isNotEmpty, reason: 'Missing NIV for ${vSpec.ref}');
      }
    }

    expect(allIds.length, 68);
    expect(
      allTypesUsed,
      containsAll([
        'path',
        'assembly',
        'scenario',
        'sort',
        'connect',
        'phrase',
        'order',
        'stones',
      ]),
    );
  });

  testWidgets('CalmSortEngine sorts cards into Set Down and Carry Forward baskets',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final appPrefs = AppPrefs(prefs);
    final audio = AudioService(
      prefs: appPrefs,
      haptics: HapticsService(appPrefs),
      enablePlatformAudio: false,
    );

    PuzzleResult? result;
    const spec = PuzzleSpec(
      type: 'sort',
      params: {
        'prompt': 'Sort each thought gently.',
        'leftLabel': 'Set Down',
        'rightLabel': 'Carry Forward',
        'cards': [
          {'text': 'Holding a grudge', 'bucket': 'left'},
          {'text': 'Choosing peace', 'bucket': 'right'},
        ],
      },
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          audioServiceProvider.overrideWithValue(audio),
        ],
        child: MaterialApp(
          theme: WjTheme.light(),
          home: PuzzleSessionShell(
            title: 'Sort Test',
            intro: 'Lighten the load.',
            spec: spec,
            onComplete: (r) => result = r,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('sort_bucket_left')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('sort_bucket_right')));
    await tester.pumpAndSettle();

    expect(find.text('Return to Junction'), findsOneWidget);
    await tester.tap(find.text('Return to Junction'));
    await tester.pumpAndSettle();
    expect(result?.correct, isTrue);
  });

  testWidgets('ConnectPairEngine matches pairs and completes cleanly',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final appPrefs = AppPrefs(prefs);
    final audio = AudioService(
      prefs: appPrefs,
      haptics: HapticsService(appPrefs),
      enablePlatformAudio: false,
    );

    PuzzleResult? result;
    const spec = PuzzleSpec(
      type: 'connect',
      params: {
        'prompt': 'Connect each pair',
        'left': ['Lantern', 'Anchor'],
        'right': ['Lights the way', 'Holds steady'],
        'pairs': [
          [0, 0],
          [1, 1],
        ],
      },
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          audioServiceProvider.overrideWithValue(audio),
        ],
        child: MaterialApp(
          theme: WjTheme.light(),
          home: PuzzleSessionShell(
            title: 'Connect Test',
            intro: 'Pair each card.',
            spec: spec,
            onComplete: (r) => result = r,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Lantern'));
    await tester.pump();
    await tester.tap(find.text('Lights the way'));
    await tester.pump();

    await tester.tap(find.text('Anchor'));
    await tester.pump();
    await tester.tap(find.text('Holds steady'));
    await tester.pumpAndSettle();

    expect(find.text('Return to Junction'), findsOneWidget);
    await tester.tap(find.text('Return to Junction'));
    await tester.pumpAndSettle();
    expect(result?.correct, isTrue);
  });

  testWidgets('CompletePhraseEngine fills blanks and completes cleanly',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final appPrefs = AppPrefs(prefs);
    final audio = AudioService(
      prefs: appPrefs,
      haptics: HapticsService(appPrefs),
      enablePlatformAudio: false,
    );

    PuzzleResult? result;
    const spec = PuzzleSpec(
      type: 'phrase',
      params: {
        'text': 'Ask, and it will be ____; seek, and you will ____.',
        'blank': ['given', 'find'],
        'options': ['given', 'find', 'hidden'],
      },
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          audioServiceProvider.overrideWithValue(audio),
        ],
        child: MaterialApp(
          theme: WjTheme.light(),
          home: PuzzleSessionShell(
            title: 'Phrase Test',
            intro: 'Complete the sentence.',
            spec: spec,
            onComplete: (r) => result = r,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('given'));
    await tester.pump();
    await tester.tap(find.text('find'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Return to Junction'));
    await tester.pumpAndSettle();
    expect(result?.correct, isTrue);
  });

  testWidgets('SequenceOrderEngine lights steps in order and completes cleanly',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final appPrefs = AppPrefs(prefs);
    final audio = AudioService(
      prefs: appPrefs,
      haptics: HapticsService(appPrefs),
      enablePlatformAudio: false,
    );

    PuzzleResult? result;
    const spec = PuzzleSpec(
      type: 'order',
      params: {
        'prompt': 'Order the steps',
        'steps': ['Pause gently', 'Ask honestly', 'Step forward'],
      },
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          audioServiceProvider.overrideWithValue(audio),
        ],
        child: MaterialApp(
          theme: WjTheme.light(),
          home: PuzzleSessionShell(
            title: 'Order Test',
            intro: 'Order the journey.',
            spec: spec,
            onComplete: (r) => result = r,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Pause gently'));
    await tester.pump();
    await tester.tap(find.text('Ask honestly'));
    await tester.pump();
    await tester.tap(find.text('Step forward'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Return to Junction'));
    await tester.pumpAndSettle();
    expect(result?.correct, isTrue);
  });

  testWidgets('SteppingStonesEngine traces 4x4 grid, collects virtues, and completes',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final appPrefs = AppPrefs(prefs);
    final audio = AudioService(
      prefs: appPrefs,
      haptics: HapticsService(appPrefs),
      enablePlatformAudio: false,
    );

    PuzzleResult? result;
    const spec = PuzzleSpec(
      type: 'stones',
      params: {
        'prompt': 'Step to Peace',
        'gridSize': 4,
        'start': 0,
        'goal': 6,
        'startLabel': 'Start',
        'goalLabel': 'Peace',
        'blocked': [4],
        'virtues': {'1': 'Plan', '2': 'Trust'},
        'solution': [0, 1, 2, 6],
      },
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          audioServiceProvider.overrideWithValue(audio),
        ],
        child: MaterialApp(
          theme: WjTheme.light(),
          home: PuzzleSessionShell(
            title: 'Stones Test',
            intro: 'Trace the path.',
            spec: spec,
            onComplete: (r) => result = r,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('stone_1')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('stone_2')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('stone_6')));
    await tester.pumpAndSettle();

    expect(find.text('Return to Junction'), findsOneWidget);
    await tester.tap(find.text('Return to Junction'));
    await tester.pumpAndSettle();
    expect(result?.correct, isTrue);
  });

  testWidgets(
      'Arrivals ReflectionCard tucks verse behind curiosity button for meaning lane',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final appPrefs = AppPrefs(prefs);
    final audio = AudioService(
      prefs: appPrefs,
      haptics: HapticsService(appPrefs),
      enablePlatformAudio: false,
    );
    final arr001 = arrivals.firstWhere((l) => l.id == 'arr-001');

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          audioServiceProvider.overrideWithValue(audio),
          preloadedBibleCorpusProvider.overrideWithValue(corpus),
        ],
        child: MaterialApp(
          theme: WjTheme.light(),
          home: Scaffold(
            body: SingleChildScrollView(
              child: ReflectionCard(
                stageId: 'arrivals',
                lane: Lane.meaning,
                wisdomLine: arr001.wisdomFor(Lane.meaning),
                reflection: arr001.reflection,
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
    );
    await tester.pumpAndSettle();

    expect(find.text('A wise saying'), findsOneWidget);
    expect(find.text('The Good Book says'), findsNothing);
    expect(find.text('Read the ancient proverb behind this'), findsOneWidget);

    await tester.tap(find.text('Read the ancient proverb behind this'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Be anxious for nothing'), findsOneWidget);
  });

  testWidgets('Keep walking advances seamlessly into the next walk in LevelPlayScreen',
      (tester) async {
    SharedPreferences.setMockInitialValues({
      WjPrefKeys.hasSeenFullSplash: true,
      WjPrefKeys.hasCompletedFirstJourney: true,
    });
    final prefs = await SharedPreferences.getInstance();
    final appPrefs = AppPrefs(prefs);
    final audio = AudioService(
      prefs: appPrefs,
      haptics: HapticsService(appPrefs),
      enablePlatformAudio: false,
    );
    await ProfileRepository(appPrefs).save(
      LocalProfile(
        id: 'p_flow',
        lane: Lane.commonGround,
        confidence: 0.7,
        interests: const {'honesty': 1.0},
        signals: Signals(o: 2),
        stageId: 'arrivals',
        unlockedStages: const ['arrivals'],
        levelsPlayed: const {'arrivals': 0},
        recentOutcomes: const {},
        personalizationConsentAt: DateTime(2026, 12, 9),
      ),
    );

    final first = arrivals.firstWhere((l) => l.id == 'arr-003');
    final second = arrivals.firstWhere((l) => l.id == 'arr-001');

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          audioServiceProvider.overrideWithValue(audio),
          preloadedBibleCorpusProvider.overrideWithValue(corpus),
        ],
        child: MaterialApp(
          theme: WjTheme.light(),
          home: LevelPlayScreen(
            level: first,
            stage: stages.first,
            allStages: stages,
            stageLevels: [first, second],
            lane: Lane.commonGround,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text(first.title), findsOneWidget);
    await tester.ensureVisible(
      find.text('Breathe once and reply in a calm, steady voice'),
    );
    await tester.tap(find.text('Breathe once and reply in a calm, steady voice'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Finish'));
    await tester.tap(find.text('Finish'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Keep walking'));
    await tester.tap(find.text('Keep walking'));
    await tester.pumpAndSettle();

    expect(find.text(second.title), findsOneWidget);
  });

  testWidgets(
      'OpenTheDoorScreen records personal surrender locally and shows welcoming Bible promises',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final appPrefs = AppPrefs(prefs);
    final audio = AudioService(
      prefs: appPrefs,
      haptics: HapticsService(appPrefs),
      enablePlatformAudio: false,
    );
    await ProfileRepository(appPrefs).save(
      LocalProfile(
        id: 'p_door',
        lane: Lane.meaning,
        confidence: 0.8,
        interests: const {'god': 1.0},
        signals: Signals(o: 3),
        stageId: 'bridge',
        unlockedStages: const ['arrivals', 'crossroads', 'lantern', 'bridge'],
        levelsPlayed: const {'bridge': 12},
        recentOutcomes: const {},
        personalizationConsentAt: DateTime(2026, 12, 9),
      ),
    );
    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        audioServiceProvider.overrideWithValue(audio),
        preloadedBibleCorpusProvider.overrideWithValue(corpus),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: WjTheme.light(),
          home: const OpenTheDoorScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('A Quiet Moment Between You and God'), findsOneWidget);
    await tester.ensureVisible(
      find.text('I prayed this today — I choose to follow Jesus'),
    );
    await tester.tap(
      find.text('I prayed this today — I choose to follow Jesus'),
    );
    await tester.pumpAndSettle();

    // Slide 1: Welcome Home
    expect(find.text('WELCOME HOME'), findsOneWidget);
    expect(find.text('God heard your prayer today.'), findsOneWidget);

    // Slide 2: Promise of the Holy Spirit (Luke 11:13)
    await tester.ensureVisible(find.text('Next: Promise of the Holy Spirit'));
    await tester.tap(find.text('Next: Promise of the Holy Spirit'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Luke 11:13'), findsOneWidget);

    // Slide 3..6: Step through each remaining promise card
    for (final expectedRef in const [
      '1 John 5:14-15',
      'Luke 15:7',
      'John 6:37',
      '2 Corinthians 5:17',
    ]) {
      await tester.ensureVisible(find.text('Next promise'));
      await tester.tap(find.text('Next promise'));
      await tester.pumpAndSettle();
      expect(find.textContaining(expectedRef), findsOneWidget);
    }
    expect(container.read(localProfileProvider)?.surrenderedAt, isNotNull);
  });

  test('isUpdateNewer accurately detects newer Play Store builds and versions', () {
    const newerBuild = AppUpdateInfo(
      latestVersion: '1.0.4',
      latestBuild: 6,
      playStoreUrl: 'https://play.google.com/store/apps/details?id=com.alive.wonderjunction',
    );
    const sameBuild = AppUpdateInfo(
      latestVersion: '1.0.4',
      latestBuild: 5,
      playStoreUrl: 'https://play.google.com/store/apps/details?id=com.alive.wonderjunction',
    );
    const newerSemver = AppUpdateInfo(
      latestVersion: '1.1.0',
      latestBuild: 5,
      playStoreUrl: 'https://play.google.com/store/apps/details?id=com.alive.wonderjunction',
    );

    expect(isUpdateNewer(remote: newerBuild, currentBuild: 5, currentVersion: '1.0.4'), isTrue);
    expect(isUpdateNewer(remote: sameBuild, currentBuild: 5, currentVersion: '1.0.4'), isFalse);
    expect(isUpdateNewer(remote: newerSemver, currentBuild: 5, currentVersion: '1.0.4'), isTrue);
  });
}
