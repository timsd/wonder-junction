import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:wonder_junction/app/theme.dart';
import 'package:wonder_junction/core/audio/audio_service.dart';
import 'package:wonder_junction/core/haptics/haptics_service.dart';
import 'package:wonder_junction/core/storage/app_prefs.dart';
import 'package:wonder_junction/features/junction/stage_progress/stage_config.dart';
import 'package:wonder_junction/features/puzzles/engine/puzzle_models.dart';
import 'package:wonder_junction/features/puzzles/engine/puzzle_session_shell.dart';
import 'package:wonder_junction/features/reflection/bible_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Full journey (Arrivals -> Bridge) validates all 68 walks & NKJV/NIV verses',
      () async {
    final repo = AssetContentRepository();
    final stages = await repo.allStages();
    final corpus = await BibleCorpus.loadFromAssets();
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
      containsAll(['path', 'assembly', 'scenario', 'connect', 'phrase', 'order']),
    );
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
}
