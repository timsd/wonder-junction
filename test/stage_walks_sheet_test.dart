import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wonder_junction/features/junction/map_view/junction_screen.dart';
import 'package:wonder_junction/features/junction/stage_progress/stage_config.dart';
import 'package:wonder_junction/features/levels/level_models.dart';
import 'package:wonder_junction/features/puzzles/engine/puzzle_models.dart';
import 'package:wonder_junction/features/settings/privacy_policy_screen.dart';

LevelSpec _level(String id, String title) => LevelSpec(
      id: id,
      stage: 'arrivals',
      title: title,
      theme: 'peace',
      interestTags: const ['peace'],
      lanes: const ['all'],
      puzzle: const PuzzleSpec(type: 'path', params: {}),
      intro: 'Take a breath.',
      reflection: const LevelReflection(
        wisdomLine: 'Still waters run deep.',
        attribution: 'wise_saying',
      ),
      durationSec: 120,
      review: const ReviewStatus(theology: 'approved', culture: 'approved'),
    );

const _arrivalsStage = StageConfig(
  id: 'arrivals',
  internal: 'pre_christian',
  name: 'Arrivals',
  minLevels: 5,
  palette: StagePalette.bright,
);

void main() {
  test('partitionStageLevels puts unfinished walks first and completed behind', () {
    final levels = [
      _level('arr_1', 'Walk One'),
      _level('arr_2', 'Walk Two'),
      _level('arr_3', 'Walk Three'),
      _level('arr_4', 'Walk Four'),
    ];

    final res = partitionStageLevels(levels, {'arr_1', 'arr_3'});
    expect(res.upcoming.map((l) => l.id), ['arr_2', 'arr_4']);
    expect(res.completed.map((l) => l.id), ['arr_1', 'arr_3']);
  });

  testWidgets('StageWalksSheet pins next walk at top and collapses completed walks',
      (tester) async {
    final levels = [
      _level('arr_1', 'First Morning'),
      _level('arr_2', 'Quiet Path'),
      _level('arr_3', 'Steady Ground'),
    ];
    LevelSpec? tapped;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StageWalksSheet(
            stage: _arrivalsStage,
            levels: levels,
            completedIds: const {'arr_1', 'arr_2'},
            onSelectLevel: (l) => tapped = l,
          ),
        ),
      ),
    );

    // Unfinished walk is immediately visible at top with "Up next" badge.
    expect(find.text('Arrivals'), findsOneWidget);
    expect(find.text('Steady Ground'), findsOneWidget);
    expect(find.text('Up next'), findsOneWidget);
    expect(
      find.text('2 walks completed · Take the next step at your own pace.'),
      findsOneWidget,
    );

    // Completed walks are tucked behind a collapsed section by default.
    expect(find.text('Completed (2)'), findsOneWidget);
    expect(find.text('First Morning'), findsNothing);
    expect(find.text('Quiet Path'), findsNothing);

    // Expanding "Completed (2)" reveals finished walks for replay.
    await tester.tap(find.text('Completed (2)'));
    await tester.pumpAndSettle();
    expect(find.text('First Morning'), findsOneWidget);
    expect(find.text('Quiet Path'), findsOneWidget);

    // Tapping "Steady Ground" selects it cleanly.
    await tester.tap(find.text('Steady Ground'));
    expect(tapped?.id, 'arr_3');
  });

  testWidgets('StageWalksSheet auto-expands completed walks when all are done',
      (tester) async {
    final levels = [
      _level('arr_1', 'First Morning'),
      _level('arr_2', 'Quiet Path'),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StageWalksSheet(
            stage: _arrivalsStage,
            levels: levels,
            completedIds: const {'arr_1', 'arr_2'},
            onSelectLevel: (_) {},
          ),
        ),
      ),
    );

    expect(
      find.text('All walks completed · Tap any walk below to revisit.'),
      findsOneWidget,
    );
    expect(find.text('First Morning'), findsOneWidget);
    expect(find.text('Quiet Path'), findsOneWidget);
  });

  testWidgets('PrivacyPolicyScreen identifies ZavTech (Zavolah Limited) & ALIVE-NG',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: PrivacyPolicyScreen()),
    );

    expect(find.textContaining('ZavTech'), findsWidgets);
    expect(find.textContaining('Zavolah Limited'), findsWidgets);
    expect(find.textContaining('ALIVE-NG'), findsWidgets);
    expect(find.text('Read full Privacy Policy'), findsOneWidget);
    expect(find.text('Read Terms of Service'), findsOneWidget);
  });
}
