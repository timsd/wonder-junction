import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:wonder_junction/app/theme.dart';
import 'package:wonder_junction/core/audio/audio_service.dart';
import 'package:wonder_junction/core/haptics/haptics_service.dart';
import 'package:wonder_junction/core/storage/app_prefs.dart';
import 'package:wonder_junction/features/puzzles/engine/puzzle_models.dart';
import 'package:wonder_junction/features/puzzles/engine/puzzle_session_shell.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<Widget> wrapPuzzle({
    required String title,
    required String intro,
    required PuzzleSpec spec,
    required void Function(PuzzleResult) onComplete,
    bool disableAnimations = true,
  }) async {
    SharedPreferences.setMockInitialValues({});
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
        audioServiceProvider.overrideWithValue(testAudio),
      ],
      child: MediaQuery(
        data: MediaQueryData(disableAnimations: disableAnimations),
        child: MaterialApp(
          theme: WjTheme.light(),
          home: PuzzleSessionShell(
            title: title,
            intro: intro,
            spec: spec,
            onComplete: onComplete,
          ),
        ),
      ),
    );
  }

  group('PathPuzzleEngine', () {
    const pathSpec = PuzzleSpec(
      type: 'path',
      params: {
        'order': 'free',
        'figures': [
          {'label': 'Worry', 'matchSlot': 'calm'},
          {'label': 'Tired', 'matchSlot': 'rest'},
        ],
        'slots': [
          {'id': 'calm', 'label': 'Calm'},
          {'id': 'rest', 'label': 'Rest'},
        ],
      },
    );

    testWidgets('wrong placement shows gentle nudge, 3 misses offers hint, matching completes',
        (tester) async {
      PuzzleResult? result;
      await tester.pumpWidget(
        await wrapPuzzle(
          title: 'Path Test',
          intro: 'Guide each traveller onto the road.',
          spec: pathSpec,
          onComplete: (r) => result = r,
        ),
      );
      await tester.pumpAndSettle();

      Future<void> tapVisible(String label) async {
        final f = find.text(label);
        await tester.ensureVisible(f);
        await tester.pump();
        await tester.tap(f);
        await tester.pumpAndSettle();
      }

      // Select Worry and tap wrong slot 3 times to trigger hint suggestion
      await tapVisible('Worry');
      for (var i = 0; i < 3; i++) {
        await tapVisible('Place at Rest');
      }
      expect(find.text('Show hint'), findsOneWidget);
      expect(
        find.text('Worry is looking for a different resting spot along the path.'),
        findsOneWidget,
      );

      // Now place Worry at Calm and Tired at Rest
      await tapVisible('Place at Calm');
      await tapVisible('Tired');
      await tapVisible('Place at Rest');

      expect(find.text('Path joined'), findsOneWidget);
      await tester.tap(find.text('Return to Junction'));
      await tester.pump();

      expect(result, isNotNull);
      expect(result!.correct, isTrue);
      expect(result!.skipped, isFalse);
    });

    testWidgets('sequential order gently nudges out-of-order placement',
        (tester) async {
      const seqSpec = PuzzleSpec(
        type: 'path',
        params: {
          'order': 'sequence',
          'figures': [
            {'label': 'First', 'matchSlot': 's1'},
            {'label': 'Second', 'matchSlot': 's2'},
          ],
          'slots': [
            {'id': 's1', 'label': 'One'},
            {'id': 's2', 'label': 'Two'},
          ],
        },
      );

      await tester.pumpWidget(
        await wrapPuzzle(
          title: 'Seq Test',
          intro: 'Welcome them in order.',
          spec: seqSpec,
          onComplete: (_) {},
        ),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Second'));
      await tester.tap(find.text('Second'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Place at Two'));
      await tester.tap(find.text('Place at Two'));
      await tester.pumpAndSettle();

      expect(
        find.text('Let us invite the next waiting traveller along the path first.'),
        findsOneWidget,
      );
    });
  });

  group('WordAssemblyEngine', () {
    const assemblySpec = PuzzleSpec(
      type: 'assembly',
      params: {
        'words': ['Peace', 'grows', 'here'],
        'shuffle': true,
        'seed': 42,
        'hintAfterMisses': 3,
      },
    );

    testWidgets('assembles words in order, handles gentle misses & hints',
        (tester) async {
      PuzzleResult? result;
      await tester.pumpWidget(
        await wrapPuzzle(
          title: 'Assembly Test',
          intro: 'Build the phrase.',
          spec: assemblySpec,
          onComplete: (r) => result = r,
        ),
      );
      await tester.pumpAndSettle();

      // Tap wrong word first -> gentle nudge
      await tester.tap(find.text('here'));
      await tester.pumpAndSettle();
      expect(
        find.text('Almost — look for the word that flows next in the phrase.'),
        findsOneWidget,
      );

      // Use Hint button for 'Peace', then tap remaining words in order
      await tester.tap(find.text('Hint'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('grows'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('here'));
      await tester.pumpAndSettle();

      expect(find.text('Path joined'), findsOneWidget);
      await tester.tap(find.text('Return to Junction'));
      await tester.pump();

      expect(result, isNotNull);
      expect(result!.correct, isTrue);
      expect(result!.hintsUsed, 1);
    });
  });

  group('ScenarioChoiceEngine', () {
    const scenarioSpec = PuzzleSpec(
      type: 'scenario',
      params: {
        'prompt': 'A friend is having a hard day.',
        'choices': [
          {
            'text': 'Listen kindly without rushing',
            'outcome': 'They breathe easier knowing someone cares.',
            'wise': true,
          },
          {
            'text': 'Send a quick wave from across the street',
            'outcome': 'A wave still lets them know they were seen.',
            'wise': false,
          },
        ],
      },
    );

    testWidgets('shows kind outcome for any choice and completes on wise choice',
        (tester) async {
      PuzzleResult? result;
      await tester.pumpWidget(
        await wrapPuzzle(
          title: 'Scenario Test',
          intro: 'Choose calmly.',
          spec: scenarioSpec,
          onComplete: (r) => result = r,
        ),
      );
      await tester.pumpAndSettle();

      // Tap non-wise choice -> shows kind outcome, no shame
      await tester.ensureVisible(
        find.text('Send a quick wave from across the street'),
      );
      await tester.tap(find.text('Send a quick wave from across the street'));
      await tester.pumpAndSettle();
      expect(
        find.text('A wave still lets them know they were seen.'),
        findsOneWidget,
      );

      // Explore wise choice -> completes
      await tester.ensureVisible(find.text('Listen kindly without rushing'));
      await tester.tap(find.text('Listen kindly without rushing'));
      await tester.pumpAndSettle();
      expect(
        find.text('They breathe easier knowing someone cares.'),
        findsOneWidget,
      );
      await tester.ensureVisible(find.text('Finish'));
      await tester.tap(find.text('Finish'));
      await tester.pumpAndSettle();

      expect(find.text('Path joined'), findsOneWidget);
      await tester.tap(find.text('Return to Junction'));
      await tester.pump();

      expect(result, isNotNull);
      expect(result!.correct, isTrue);
    });

    testWidgets('Skip completes calmly with skipped flag', (tester) async {
      PuzzleResult? result;
      await tester.pumpWidget(
        await wrapPuzzle(
          title: 'Skip Test',
          intro: 'Choose calmly.',
          spec: scenarioSpec,
          onComplete: (r) => result = r,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Skip'));
      await tester.pumpAndSettle();
      expect(find.text('Step set aside calmly'), findsOneWidget);
      await tester.tap(find.text('Return to Junction'));
      await tester.pump();

      expect(result?.skipped, isTrue);
      expect(result?.correct, isFalse);
    });
  });
}
