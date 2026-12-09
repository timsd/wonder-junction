import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:wonder_junction/app/theme.dart';
import 'package:wonder_junction/core/audio/audio_service.dart';
import 'package:wonder_junction/core/haptics/haptics_service.dart';
import 'package:wonder_junction/core/storage/app_prefs.dart';
import 'package:wonder_junction/core/storage/local_profile.dart';
import 'package:wonder_junction/features/junction/stage_progress/stage_config.dart';
import 'package:wonder_junction/features/levels/level_models.dart';
import 'package:wonder_junction/features/levels/level_play_screen.dart';
import 'package:wonder_junction/features/onboarding/first_journey/route_lane.dart';
import 'package:wonder_junction/features/reflection/bible_provider.dart';
import 'package:wonder_junction/features/reflection/reflection_card.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<StageConfig> stages;
  late List<LevelSpec> arrivalsLevels;
  late BibleCorpus bibleCorpus;
  late AssetBibleProvider assetBible;

  setUpAll(() async {
    final repo = AssetContentRepository();
    stages = await repo.allStages();
    arrivalsLevels = await repo.levels('arrivals');
    bibleCorpus = await BibleCorpus.loadFromAssets();
    assetBible = AssetBibleProvider(preloadedCorpus: bibleCorpus);
  });

  group('Arrivals 20-level schema & BibleProvider validation', () {
    test('loads exactly 20 Arrivals levels with unique ids & valid durations',
        () async {
      expect(arrivalsLevels.length, 20);
      final ids = arrivalsLevels.map((l) => l.id).toSet();
      expect(ids.length, 20);

      final typesUsed = <String>{};
      for (final lvl in arrivalsLevels) {
        expect(lvl.stage, 'arrivals');
        expect(lvl.durationSec, inInclusiveRange(90, 180));
        expect(
          ['wise_saying', 'good_book'].contains(lvl.reflection.attribution),
          isTrue,
          reason: 'Arrivals level ${lvl.id} must use wise_saying or good_book',
        );
        expect(
          ['path', 'assembly', 'scenario', 'sort'].contains(lvl.puzzle.type),
          isTrue,
        );
        typesUsed.add(lvl.puzzle.type);

        final vSpec = lvl.reflection.verse;
        expect(vSpec, isNotNull);
        expect(vSpec!.textKey.startsWith('{{NKJV:'), isTrue);

        // Verify every level's textKey resolves to real NKJV text & NIV exists too
        final nkjv = await assetBible.resolveTextKey(vSpec.textKey);
        expect(nkjv.text, isNotEmpty, reason: 'Missing NKJV for ${vSpec.ref}');
        expect(nkjv.translation, 'NKJV');
        expect(nkjv.attribution, contains('New King James Version'));

        final niv = await assetBible.getVerse(vSpec.ref, translation: 'NIV');
        expect(niv.text, isNotEmpty, reason: 'Missing NIV for ${vSpec.ref}');
        expect(niv.translation, 'NIV');
      }

      expect(typesUsed, containsAll(['path', 'assembly', 'scenario']));
    });

    test('ContentRepository prioritizes interest tags & resolves lane variants',
        () async {
      final repo = AssetContentRepository(
        preloadedStages: stages,
        preloadedLevels: {'arrivals': arrivalsLevels},
      );
      final ordered = await repo.levels(
        'arrivals',
        lane: Lane.meaning,
        topInterests: ['truth'],
      );
      expect(ordered.first.interestTags, contains('truth'));

      final arr001 = arrivalsLevels.firstWhere((l) => l.id == 'arr-001');
      expect(arr001.introFor(Lane.meaning), contains('thoughts spin'));
      expect(arr001.wisdomFor(Lane.godCurious), contains('One who holds it'));
    });
  });

  group('ReflectionCard & full LevelPlayScreen loop', () {
    testWidgets(
        'ReflectionCard displays wisdom, NKJV verse, Think about it, and tracks Tell me more curiosity',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final appPrefs = AppPrefs(prefs);
      final testAudio = AudioService(
        prefs: appPrefs,
        haptics: HapticsService(appPrefs),
        enablePlatformAudio: false,
      );

      bool? gotCuriosity;
      bool? gotBibleExpand;
      bool? gotCompleted;

      final lvl = arrivalsLevels.first;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            audioServiceProvider.overrideWithValue(testAudio),
            preloadedBibleCorpusProvider.overrideWithValue(bibleCorpus),
          ],
          child: MaterialApp(
            theme: WjTheme.light(),
            home: Scaffold(
              body: SingleChildScrollView(
                child: ReflectionCard(
                  stageId: 'arrivals',
                  wisdomLine: lvl.reflection.wisdomLine,
                  reflection: lvl.reflection,
                  onDone: ({
                    required curiosityTapped,
                    required bibleContextExpanded,
                    required reflectionCompleted,
                  }) {
                    gotCuriosity = curiosityTapped;
                    gotBibleExpand = bibleContextExpanded;
                    gotCompleted = reflectionCompleted;
                  },
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('The Good Book says'), findsOneWidget);
      expect(find.textContaining('Philippians 4:6-7'), findsNothing);
      expect(find.textContaining('NKJV'), findsNothing);
      expect(find.textContaining('New King James Version'), findsNothing);
      expect(find.text('Think about it'), findsOneWidget);

      await tester.ensureVisible(find.text(lvl.reflection.tellMeMore!.title));
      await tester.tap(find.text(lvl.reflection.tellMeMore!.title));
      await tester.pumpAndSettle();
      expect(find.text(lvl.reflection.tellMeMore!.body), findsOneWidget);

      await tester.ensureVisible(find.text('Keep walking'));
      await tester.tap(find.text('Keep walking'));
      await tester.pump();

      expect(gotCuriosity, isTrue);
      expect(gotBibleExpand, isTrue);
      expect(gotCompleted, isTrue);
    });

    testWidgets(
        'ReflectionCard reveals Scripture reference in Lantern Line and beyond',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final appPrefs = AppPrefs(prefs);
      final testAudio = AudioService(
        prefs: appPrefs,
        haptics: HapticsService(appPrefs),
        enablePlatformAudio: false,
      );

      final lvl = arrivalsLevels.first;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            audioServiceProvider.overrideWithValue(testAudio),
            preloadedBibleCorpusProvider.overrideWithValue(bibleCorpus),
          ],
          child: MaterialApp(
            theme: WjTheme.light(),
            home: Scaffold(
              body: SingleChildScrollView(
                child: ReflectionCard(
                  stageId: 'lantern',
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
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('Philippians 4:6-7 (NKJV)'), findsOneWidget);
      expect(find.textContaining('New King James Version'), findsOneWidget);
    });

    testWidgets(
        'Full LevelPlayScreen transitions from puzzle to ReflectionCard and records outcome',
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
          id: 'p1',
          lane: Lane.commonGround,
          confidence: 0.5,
          interests: const {'growth': 1.0},
          signals: Signals(o: 2),
          stageId: 'arrivals',
          unlockedStages: const ['arrivals'],
          levelsPlayed: const {'arrivals': 0},
          recentOutcomes: const {},
          personalizationConsentAt: DateTime(2026, 12, 2),
        ),
      );

      final arr003 = arrivalsLevels.firstWhere((l) => l.id == 'arr-003');
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          audioServiceProvider.overrideWithValue(testAudio),
          preloadedBibleCorpusProvider.overrideWithValue(bibleCorpus),
          preloadedStagesProvider.overrideWithValue(stages),
          preloadedLevelsProvider.overrideWithValue({'arrivals': arrivalsLevels}),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: WjTheme.light(),
            home: Builder(
              builder: (ctx) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () {
                      Navigator.of(ctx).push(
                        MaterialPageRoute<void>(
                          builder: (_) => LevelPlayScreen(
                            level: arr003,
                            stage: stages.first,
                            allStages: stages,
                            lane: Lane.commonGround,
                          ),
                        ),
                      );
                    },
                    child: const Text('Start'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Start'));
      await tester.pumpAndSettle();

      // Complete scenario puzzle in arr-003
      await tester.ensureVisible(
        find.text('Breathe once and reply in a calm, steady voice'),
      );
      await tester.tap(
        find.text('Breathe once and reply in a calm, steady voice'),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Finish'));
      await tester.tap(find.text('Finish'));
      await tester.pumpAndSettle();

      // Now on ReflectionCard in Arrivals -> hides explicit reference/NKJV credit
      expect(find.text('A wise saying'), findsOneWidget);
      expect(find.textContaining('Proverbs 15:1'), findsNothing);
      await tester.ensureVisible(find.text('Keep walking'));
      await tester.tap(find.text('Keep walking'));
      await tester.pumpAndSettle();

      final updated = container.read(localProfileProvider)!;
      expect(updated.levelsPlayed['arrivals'], 1);
      expect(updated.recentOutcomes['arrivals']!.last.levelId, 'arr-003');
      expect(
        updated.recentOutcomes['arrivals']!.last.reflectionCompleted,
        isTrue,
      );
    });
  });
}
