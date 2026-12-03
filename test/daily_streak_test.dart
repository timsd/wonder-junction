import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:wonder_junction/app/theme.dart';
import 'package:wonder_junction/core/audio/audio_service.dart';
import 'package:wonder_junction/core/haptics/haptics_service.dart';
import 'package:wonder_junction/core/storage/app_prefs.dart';
import 'package:wonder_junction/core/storage/local_profile.dart';
import 'package:wonder_junction/core/time/reminder_service.dart';
import 'package:wonder_junction/features/daily/daily_devotional_repository.dart';
import 'package:wonder_junction/features/daily/daily_devotional_screen.dart';
import 'package:wonder_junction/features/daily/streak_service.dart';
import 'package:wonder_junction/features/levels/level_models.dart';
import 'package:wonder_junction/features/onboarding/first_journey/route_lane.dart';
import 'package:wonder_junction/features/reflection/bible_provider.dart';

class _RecordingScheduler implements ReminderScheduler {
  TimeOfDay? scheduledTime;
  NeutralReminderPayload? scheduledPayload;
  bool cancelled = false;

  @override
  Future<bool> requestPermissionAndSchedule({
    required TimeOfDay time,
    required NeutralReminderPayload payload,
  }) async {
    scheduledTime = time;
    scheduledPayload = payload;
    return true;
  }

  @override
  Future<void> cancelAll() async {
    cancelled = true;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<LevelSpec> devotionals;
  late BibleCorpus bibleCorpus;

  setUpAll(() async {
    devotionals = await DailyDevotionalRepository().loadAll();
    bibleCorpus = await BibleCorpus.loadFromAssets();
  });

  group('StreakService grace-day logic', () {
    test('survives a missed day using a grace day without losing streak', () {
      const initial = StreakState(
        count: 4,
        lastDay: '2026-12-01',
        graceDaysLeft: 2,
      );

      // Skipped Dec 2, returned on Dec 3 (1 missed day)
      final status = StreakService.inspectStatus(
        initial,
        now: DateTime(2026, 12, 3, 9, 0),
      );
      expect(status, StreakStatusKind.coveredByGrace);

      final update = StreakService.recordCompletion(
        initial,
        now: DateTime(2026, 12, 3, 9, 0),
      );
      expect(update.kind, StreakAdvanceKind.savedByGrace);
      expect(update.graceUsed, 1);
      expect(update.state.count, 5);
      expect(update.state.graceDaysLeft, 1);
      expect(update.state.lastDay, '2026-12-03');
      expect(update.message.toLowerCase(), isNot(contains('lost')));
    });

    test('repeats on same day leave streak unchanged', () {
      const initial = StreakState(
        count: 3,
        lastDay: '2026-12-02',
        graceDaysLeft: 2,
      );
      final update = StreakService.recordCompletion(
        initial,
        now: DateTime(2026, 12, 2, 20, 0),
      );
      expect(update.kind, StreakAdvanceKind.alreadyCompletedToday);
      expect(update.state.count, 3);
    });

    test('missing more days than grace resets kindly with Welcome back', () {
      const initial = StreakState(
        count: 5,
        lastDay: '2026-12-01',
        graceDaysLeft: 1,
      );
      // Missed Dec 2 and Dec 3 (2 missed days > 1 grace)
      final update = StreakService.recordCompletion(
        initial,
        now: DateTime(2026, 12, 4, 8, 0),
      );
      expect(update.kind, StreakAdvanceKind.welcomeBack);
      expect(update.state.count, 1);
      expect(update.state.graceDaysLeft, StreakState.maxGraceDays);
      expect(update.message, contains('Welcome back'));
      expect(update.message.toLowerCase(), isNot(contains('lost')));
    });

    test('7th consecutive day celebrates and replenishes 1 grace day', () {
      const initial = StreakState(
        count: 6,
        lastDay: '2026-12-06',
        graceDaysLeft: 1,
      );
      final update = StreakService.recordCompletion(
        initial,
        now: DateTime(2026, 12, 7, 8, 0),
      );
      expect(update.kind, StreakAdvanceKind.extended);
      expect(update.state.count, 7);
      expect(update.state.graceDaysLeft, 2);
      expect(update.message, contains('7 Days in the Word!'));
    });
  });

  group('DailyDevotionalRepository & neutral reminders', () {
    test('all 7 daily devotionals resolve NKJV and NIV passages', () async {
      expect(devotionals.length, 7);
      final bible = AssetBibleProvider(preloadedCorpus: bibleCorpus);
      for (final d in devotionals) {
        final v = await bible.resolveTextKey(d.reflection.verse!.textKey);
        expect(v.text, isNotEmpty);
        final niv =
            await bible.getVerse(d.reflection.verse!.ref, translation: 'NIV');
        expect(niv.text, isNotEmpty);
      }
      final dayA = await DailyDevotionalRepository(preloaded: devotionals)
          .forDate(DateTime(2026, 12, 2));
      final dayB = await DailyDevotionalRepository(preloaded: devotionals)
          .forDate(DateTime(2026, 12, 3));
      expect(dayA.id, isNot(dayB.id));
    });

    test('neutral reminder payload never exposes faith/baptism wording',
        () async {
      const payload = ReminderService.neutralPayload;
      final lower = '${payload.title} ${payload.body}'.toLowerCase();
      expect(payload.body, 'Your daily puzzle is ready.');
      expect(lower.contains('baptism'), isFalse);
      expect(lower.contains('bible'), isFalse);
      expect(lower.contains('faith'), isFalse);

      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final scheduler = _RecordingScheduler();
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          reminderSchedulerProvider.overrideWithValue(scheduler),
        ],
      );
      addTearDown(container.dispose);

      final service = container.read(reminderServiceProvider.notifier);
      final ok = await service.enableWithTime(const TimeOfDay(hour: 7, minute: 30));
      expect(ok, isTrue);
      expect(scheduler.scheduledTime, const TimeOfDay(hour: 7, minute: 30));
      expect(scheduler.scheduledPayload?.body, 'Your daily puzzle is ready.');

      await service.disable();
      expect(scheduler.cancelled, isTrue);
      expect(container.read(reminderServiceProvider).enabled, isFalse);
    });
  });

  group('DailyDevotionalScreen flow', () {
    testWidgets(
        'completes daily devotional, advances streak with grace days, and offers reminder pre-prompt',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final appPrefs = AppPrefs(prefs);
      final testAudio = AudioService(
        prefs: appPrefs,
        haptics: HapticsService(appPrefs),
        enablePlatformAudio: false,
      );
      final scheduler = _RecordingScheduler();

      await ProfileRepository(appPrefs).save(
        LocalProfile(
          id: 'daily-player',
          lane: Lane.commonGround,
          confidence: 0.5,
          interests: const {},
          signals: Signals(),
          stageId: 'arrivals',
          unlockedStages: const ['arrivals'],
          levelsPlayed: const {'arrivals': 0},
          recentOutcomes: const {},
          streak: const StreakState(
            count: 2,
            lastDay: '2026-11-30',
            graceDaysLeft: 2,
          ),
          personalizationConsentAt: DateTime(2026, 11, 28),
        ),
      );

      // Use daily-03 (scenario choice) for a clean deterministic UI test
      final daily03 = devotionals.firstWhere((d) => d.id == 'daily-03');
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          audioServiceProvider.overrideWithValue(testAudio),
          preloadedBibleCorpusProvider.overrideWithValue(bibleCorpus),
          reminderSchedulerProvider.overrideWithValue(scheduler),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: WjTheme.light(),
            home: DailyDevotionalScreen(
              devotional: daily03,
              nowOverride: DateTime(2026, 12, 2, 9, 0),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Daily Walk'), findsOneWidget);
      expect(find.text('Daily Devotional'), findsNothing);

      await tester.ensureVisible(
        find.text('Listen to both sides calmly and help them hear each other'),
      );
      await tester.tap(
        find.text('Listen to both sides calmly and help them hear each other'),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Finish'));
      await tester.tap(find.text('Finish'));
      await tester.pumpAndSettle();

      // In Arrivals, Daily Walk hides explicit Bible reference & NKJV credit
      expect(find.textContaining('Matthew 5:9'), findsNothing);
      expect(find.textContaining('NKJV'), findsNothing);
      expect(find.text('Think about it'), findsOneWidget);
      await tester.ensureVisible(find.text('Keep walking'));
      await tester.tap(find.text('Keep walking'));
      await tester.pumpAndSettle();

      // Saved streak via 1 grace day (Nov 30 -> Dec 2 = 1 missed day)
      expect(find.text('3-Day Rhythm'), findsOneWidget);
      expect(find.textContaining('1 grace day left'), findsOneWidget);

      // Enable gentle daily reminder via pre-prompt
      await tester.ensureVisible(find.text('Set a gentle daily reminder'));
      await tester.tap(find.text('Set a gentle daily reminder'));
      await tester.pumpAndSettle();
      expect(find.text(ReminderService.prePromptBody), findsOneWidget);
      await tester.tap(find.text('Turn on reminder'));
      await tester.pumpAndSettle();

      expect(scheduler.scheduledPayload?.body, 'Your daily puzzle is ready.');
      expect(container.read(localProfileProvider)!.streak.count, 3);
      expect(container.read(localProfileProvider)!.streak.graceDaysLeft, 1);
    });
  });
}
