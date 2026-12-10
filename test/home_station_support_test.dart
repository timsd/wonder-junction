import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
  Uri? lastOpenedUrl;

  @override
  Future<bool> openCheckoutUrl(Uri authorizationUrl) async {
    lastOpenedUrl = authorizationUrl;
    return true;
  }
}

class _FakeDonationGateway implements DonationGateway {
  _FakeDonationGateway({
    this.verifyState = DonationVerifyState.verified,
  });

  final DonationVerifyState verifyState;
  SupportGiftTier? lastTier;
  String? lastEmail;
  String? lastReference;
  SupportCurrency lastCurrency = SupportCurrency.ngn;

  @override
  Future<double> fetchRateToNgn(SupportCurrency currency) async =>
      currency.fallbackRateToNgn;

  @override
  Future<CheckoutInitResult> initializeCheckout({
    required SupportGiftTier tier,
    required String email,
    required String reference,
    SupportCurrency currency = SupportCurrency.ngn,
    double? exchangeRateToNgn,
  }) async {
    lastTier = tier;
    lastEmail = email;
    lastReference = reference;
    lastCurrency = currency;
    return CheckoutInitResult(
      ok: true,
      authorizationUrl: 'https://checkout.paystack.com/test-$reference',
      reference: reference,
    );
  }

  @override
  Future<DonationVerifyResult> verifyTransaction(String reference) async {
    return DonationVerifyResult(
      state: verifyState,
      amountNgn: lastTier?.amountNgn,
      currency: lastCurrency.code,
      message: verifyState == DonationVerifyState.failed
          ? 'Transaction failed on Paystack — nothing was recorded.'
          : 'Verified',
    );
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

    expect(find.text('1. Pray'), findsOneWidget);
    expect(find.text('2. Next Step'), findsOneWidget);
    expect(find.text('3. Grow'), findsOneWidget);
    expect(find.text('Open the Door — A Quiet Prayer'), findsOneWidget);
    expect(find.text('Support'), findsOneWidget);

    // Jump straight to Step 2 even without praying
    await tester.tap(find.text('2. Next Step'));
    await tester.pumpAndSettle();
    expect(find.text('Is there a next step you feel ready for?'), findsOneWidget);

    // Jump to Step 3 Keepers of the Kingdom handoff
    await tester.tap(find.text('3. Grow'));
    await tester.pumpAndSettle();
    expect(find.text('Keepers of the Kingdom'), findsOneWidget);

    String? launchedUrl;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/url_launcher'),
      (call) async {
        final args = call.arguments;
        if (args is Map && args['url'] is String) {
          launchedUrl = args['url'] as String;
        }
        return true;
      },
    );
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/url_launcher'),
        null,
      );
    });

    await tester.ensureVisible(find.text('Explore Keepers of the Kingdom'));
    await tester.tap(find.text('Explore Keepers of the Kingdom'));
    await tester.pumpAndSettle();
    expect(
      launchedUrl,
      'https://play.google.com/store/apps/details?id=com.aliveng.keepersofthekingdom',
    );
  });

  testWidgets(
      'SupportProjectScreen records gift ONLY after Paystack verification succeeds',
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
    final gateway = _FakeDonationGateway(verifyState: DonationVerifyState.verified);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          audioServiceProvider.overrideWithValue(testAudio),
          supportCheckoutLauncherProvider.overrideWithValue(launcher),
          donationGatewayProvider.overrideWithValue(gateway),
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
      find.widgetWithText(TextField, 'Email for Paystack receipt'),
      'supporter@example.com',
    );
    await tester.pump();

    await tester.ensureVisible(find.text('Give Fellow Explorer Gift (₦1000)'));
    await tester.tap(find.text('Give Fellow Explorer Gift (₦1000)'));
    await tester.pumpAndSettle();

    expect(gateway.lastTier?.id, 'support_fellow');
    expect(gateway.lastEmail, 'supporter@example.com');
    expect(gateway.lastReference, startsWith('WJ-'));
    expect(
      launcher.lastOpenedUrl.toString(),
      startsWith('https://checkout.paystack.com/test-WJ-'),
    );

    // Nothing is recorded yet until Paystack verifies!
    final donationRepo = AppwriteDonationService(prefs: appPrefs, client: null);
    expect(donationRepo.records, isEmpty);

    await tester.ensureVisible(find.text('Verify payment'));
    await tester.tap(find.text('Verify payment'));
    await tester.pumpAndSettle();

    expect(donationRepo.records.length, 1);
    expect(donationRepo.records.first.tierId, 'support_fellow');
    expect(donationRepo.records.first.status, DonationStatus.verified);
    expect(donationRepo.records.first.amountNgn, 1000);
    expect(find.text('Verified gifts'), findsOneWidget);
  });

  testWidgets(
      'SupportProjectScreen NEVER records failed or cancelled Paystack transactions',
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
    final gateway = _FakeDonationGateway(verifyState: DonationVerifyState.failed);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          audioServiceProvider.overrideWithValue(testAudio),
          supportCheckoutLauncherProvider.overrideWithValue(launcher),
          donationGatewayProvider.overrideWithValue(gateway),
        ],
        child: MaterialApp(
          theme: WjTheme.light(),
          home: const SupportProjectScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextField, 'Email for Paystack receipt'),
      'donor@example.com',
    );
    await tester.pump();

    await tester.ensureVisible(find.text('Give Small Support Gift (₦500)'));
    await tester.tap(find.text('Give Small Support Gift (₦500)'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Verify payment'));
    await tester.tap(find.text('Verify payment'));
    await tester.pumpAndSettle();

    final donationRepo = AppwriteDonationService(prefs: appPrefs, client: null);
    expect(donationRepo.records, isEmpty);
    expect(find.text('Verified gifts'), findsNothing);
    expect(find.textContaining('nothing was recorded'), findsOneWidget);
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
    final gateway = _FakeDonationGateway(verifyState: DonationVerifyState.verified);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          audioServiceProvider.overrideWithValue(testAudio),
          supportCheckoutLauncherProvider.overrideWithValue(launcher),
          donationGatewayProvider.overrideWithValue(gateway),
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
    await tester.enterText(
      find.widgetWithText(TextField, 'Email for Paystack receipt'),
      'custom@example.com',
    );
    await tester.pump();

    await tester.ensureVisible(find.text('Give Custom Gift (₦2500)'));
    await tester.tap(find.text('Give Custom Gift (₦2500)'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Verify payment'));
    await tester.tap(find.text('Verify payment'));
    await tester.pumpAndSettle();

    expect(gateway.lastTier?.id, 'support_custom');
    expect(gateway.lastTier?.amountNgn, 2500);
    final donationRepo = AppwriteDonationService(prefs: appPrefs, client: null);
    expect(donationRepo.records.length, 1);
    expect(donationRepo.records.first.tierId, 'support_custom');
    expect(donationRepo.records.first.amountNgn, 2500);
  });
}
