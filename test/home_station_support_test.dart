import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:wonder_junction/app/theme.dart';
import 'package:wonder_junction/core/audio/audio_service.dart';
import 'package:wonder_junction/core/haptics/haptics_service.dart';
import 'package:wonder_junction/core/storage/app_prefs.dart';
import 'package:wonder_junction/features/home_station/home_station_screen.dart';
import 'package:wonder_junction/features/junction/stage_progress/stage_config.dart';
import 'package:wonder_junction/features/support/donation_service.dart';
import 'package:wonder_junction/features/support/support_project_screen.dart';

class _RecordingCheckoutLauncher implements SupportCheckoutLauncher {
  SupportGiftTier? lastTier;
  String? lastEmail;
  String? lastReference;

  @override
  Future<bool> startSupportGift({
    required SupportGiftTier tier,
    String? email,
    String? reference,
  }) async {
    lastTier = tier;
    lastEmail = email;
    lastReference = reference;
    return true;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<StageConfig> stages;

  setUpAll(() async {
    stages = await AssetContentRepository().allStages();
  });

  testWidgets(
      'HomeStationScreen renders Keepers of the Kingdom handoff and support button',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final appPrefs = AppPrefs(prefs);
    final testAudio = AudioService(
      prefs: appPrefs,
      haptics: HapticsService(appPrefs),
      enablePlatformAudio: false,
    );

    final homeStage = stages.firstWhere((s) => s.id == 'home');
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          audioServiceProvider.overrideWithValue(testAudio),
        ],
        child: MaterialApp(
          theme: WjTheme.light(),
          home: HomeStationScreen(stage: homeStage),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Welcome to Home Station'), findsOneWidget);
    expect(find.text('Is there a next step you feel ready for?'), findsOneWidget);
    expect(find.text('Keepers of the Kingdom'), findsOneWidget);
    expect(find.text('Support this project'), findsWidgets);

    await tester.ensureVisible(find.text('Explore Keepers of the Kingdom'));
    await tester.tap(find.text('Explore Keepers of the Kingdom'));
    await tester.pumpAndSettle();
    expect(find.textContaining('upcoming discipleship app'), findsOneWidget);
  });

  testWidgets(
      'SupportProjectScreen lets player choose support tier and records gift',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final appPrefs = AppPrefs(prefs);
    final testAudio = AudioService(
      prefs: appPrefs,
      haptics: HapticsService(appPrefs),
      enablePlatformAudio: false,
    );
    final launcher = _RecordingCheckoutLauncher();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          audioServiceProvider.overrideWithValue(testAudio),
          supportCheckoutLauncherProvider.overrideWithValue(launcher),
        ],
        child: MaterialApp(
          theme: WjTheme.light(),
          home: const SupportProjectScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Fellow Explorer Gift'));
    await tester.tap(find.text('Fellow Explorer Gift'));
    await tester.pump();

    await tester.enterText(
      find.widgetWithText(TextField, 'Email for receipt (optional)'),
      'supporter@example.com',
    );
    await tester.pump();

    await tester.ensureVisible(find.text('Give Fellow Explorer Gift (₦1000)'));
    await tester.tap(find.text('Give Fellow Explorer Gift (₦1000)'));
    await tester.pumpAndSettle();

    expect(launcher.lastTier?.id, 'support_fellow');
    expect(launcher.lastEmail, 'supporter@example.com');
    expect(launcher.lastReference, isNotNull);
    expect(launcher.lastReference, startsWith('wj_'));
    expect(find.textContaining('Paystack checkout'), findsOneWidget);
    expect(find.text('Recent gifts'), findsOneWidget);

    final donationRepo = AppwriteDonationService(prefs: appPrefs, client: null);
    expect(donationRepo.records.length, 1);
    expect(donationRepo.records.first.tierId, 'support_fellow');
    expect(donationRepo.records.first.status, DonationStatus.initiated);
    expect(donationRepo.records.first.amountNgn, 1000);

    await tester.ensureVisible(find.text('Confirm gift'));
    await tester.tap(find.text('Confirm gift'));
    await tester.pumpAndSettle();

    expect(donationRepo.records.first.status, DonationStatus.verified);
    expect(find.textContaining('Recorded'), findsWidgets);
  });

  testWidgets('SupportProjectScreen supports entering a custom amount',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final appPrefs = AppPrefs(prefs);
    final testAudio = AudioService(
      prefs: appPrefs,
      haptics: HapticsService(appPrefs),
      enablePlatformAudio: false,
    );
    final launcher = _RecordingCheckoutLauncher();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          audioServiceProvider.overrideWithValue(testAudio),
          supportCheckoutLauncherProvider.overrideWithValue(launcher),
        ],
        child: MaterialApp(
          theme: WjTheme.light(),
          home: const SupportProjectScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Custom amount'));
    await tester.tap(find.text('Custom amount'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextField, 'Custom amount (₦)'),
      '2500',
    );
    await tester.pump();

    await tester.ensureVisible(find.text('Give Custom Gift (₦2500)'));
    await tester.tap(find.text('Give Custom Gift (₦2500)'));
    await tester.pumpAndSettle();

    expect(launcher.lastTier?.id, 'support_custom');
    expect(launcher.lastTier?.amountNgn, 2500);
    final donationRepo = AppwriteDonationService(prefs: appPrefs, client: null);
    expect(donationRepo.records.length, 1);
    expect(donationRepo.records.first.tierId, 'support_custom');
    expect(donationRepo.records.first.amountNgn, 2500);
  });
}
