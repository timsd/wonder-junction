import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:wonder_junction/app/theme.dart';
import 'package:wonder_junction/core/audio/audio_service.dart';
import 'package:wonder_junction/core/haptics/haptics_service.dart';
import 'package:wonder_junction/core/storage/app_prefs.dart';
import 'package:wonder_junction/core/storage/local_profile.dart';
import 'package:wonder_junction/core/sync/account_sync_service.dart';
import 'package:wonder_junction/features/followup/consent_sheet.dart';
import 'package:wonder_junction/features/followup/followup_flow.dart';
import 'package:wonder_junction/features/followup/followup_models.dart';
import 'package:wonder_junction/features/followup/followup_service.dart';
import 'package:wonder_junction/features/onboarding/first_journey/route_lane.dart';
import 'package:wonder_junction/features/settings/account_sync_screen.dart';
import 'package:wonder_junction/features/settings/stop_contact.dart';

class _SpyFollowupService implements FollowupService {
  final List<FollowupRequest> submitted = [];
  bool withdrawn = false;
  FollowupReceipt? _receipt;

  @override
  FollowupReceipt? get currentReceipt => _receipt;

  @override
  Future<FollowupReceipt> submit(FollowupRequest request) async {
    if (!request.isValid) {
      throw StateError('Consent required');
    }
    submitted.add(request);
    _receipt = FollowupReceipt(
      requestId: 'req-${submitted.length}',
      option: request.option,
      status: FollowupStatus.newRequest,
      submittedAt: DateTime.now().toUtc(),
    );
    return _receipt!;
  }

  @override
  Future<void> withdrawAll() async {
    withdrawn = true;
    if (_receipt != null) {
      _receipt = FollowupReceipt(
        requestId: _receipt!.requestId,
        option: _receipt!.option,
        status: FollowupStatus.withdrawn,
        submittedAt: _receipt!.submittedAt,
      );
    }
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('FollowupService & FollowupRequest privacy checks', () {
    test('rejects submit without consent and omits lane from payload',
        () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final service = AppwriteFollowupService(prefs: AppPrefs(prefs));

      final unconsented = FollowupRequest(
        email: 'friend@example.com',
        country: 'Nigeria',
        language: 'English',
        preferredContact: 'email',
        option: FollowupOption.talkFirst,
        consentAccepted: false,
        consentAt: DateTime.now().toUtc(),
        stageId: 'home',
      );
      expect(() => service.submit(unconsented), throwsStateError);

      final consented = FollowupRequest(
        firstName: 'Tunde',
        email: 'friend@example.com',
        country: 'Nigeria',
        city: 'Lagos',
        language: 'English',
        preferredContact: 'email',
        option: FollowupOption.baptism,
        consentAccepted: true,
        consentAt: DateTime(2026, 12, 2),
        stageId: 'home',
      );
      final payload = consented.toPayload();
      expect(payload.containsKey('lane'), isFalse);
      expect(payload['status'], 'new');
      expect(payload['consentTextVersion'], 'v1.0');

      final receipt = await service.submit(consented);
      expect(receipt.option, FollowupOption.baptism);
      expect(service.currentReceipt?.requestId, receipt.requestId);
    });
  });

  group('ConsentSheet & FollowupFlowCard UI', () {
    testWidgets('ConsentSheet blocks submit until checkbox is ticked',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final appPrefs = AppPrefs(prefs);
      final spy = _SpyFollowupService();
      final testAudio = AudioService(
        prefs: appPrefs,
        haptics: HapticsService(appPrefs),
        enablePlatformAudio: false,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            audioServiceProvider.overrideWithValue(testAudio),
            followupServiceProvider.overrideWithValue(spy),
          ],
          child: MaterialApp(
            theme: WjTheme.light(),
            home: Scaffold(
              body: ConsentSheet(
                option: FollowupOption.talkFirst,
                stageId: 'home',
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Would you like someone to reach out?'),
        findsOneWidget,
      );

      // Fill email without ticking consent -> submit button disabled
      await tester.enterText(
        find.widgetWithText(TextField, 'Email (email or phone required)'),
        'grace@example.com',
      );
      await tester.pump();

      final submitBtn = find.widgetWithText(FilledButton, 'Send my request');
      await tester.ensureVisible(submitBtn);
      await tester.tap(submitBtn);
      await tester.pump();
      expect(spy.submitted, isEmpty);

      // Tick consent box -> submit works
      final consentCheckbox = find.byType(CheckboxListTile);
      await tester.ensureVisible(consentCheckbox);
      await tester.tap(consentCheckbox);
      await tester.pump();
      await tester.ensureVisible(submitBtn);
      await tester.tap(submitBtn);
      await tester.pumpAndSettle();

      expect(spy.submitted.length, 1);
      expect(spy.submitted.first.consentAccepted, isTrue);
      expect(
        find.textContaining(
          'Someone from ALIVE-NG will contact you within 10 minutes',
        ),
        findsOneWidget,
      );
    });

    testWidgets(
        'Not yet and Questions open ConsentSheet and only submit when consented',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final appPrefs = AppPrefs(prefs);
      final spy = _SpyFollowupService();
      final testAudio = AudioService(
        prefs: appPrefs,
        haptics: HapticsService(appPrefs),
        enablePlatformAudio: false,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            audioServiceProvider.overrideWithValue(testAudio),
            followupServiceProvider.overrideWithValue(spy),
          ],
          child: MaterialApp(
            theme: WjTheme.light(),
            home: const Scaffold(
              body: SingleChildScrollView(
                child: FollowupFlowCard(stageId: 'home'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. "Not yet, keep walking with me" opens ConsentSheet; dismissing sends nothing.
      await tester.tap(find.text('Not yet, keep walking with me'));
      await tester.pumpAndSettle();
      expect(find.text('Would you like someone to reach out?'), findsOneWidget);
      expect(
        find.widgetWithText(
          TextField,
          'Share your question or reason (optional)',
        ),
        findsOneWidget,
      );

      // Dismiss bottom sheet by tapping outside (barrier)
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(spy.submitted, isEmpty);
      expect(find.textContaining('Nothing was sent'), findsOneWidget);

      // 2. "I have questions" opens ConsentSheet; only sends after email + consent checkbox.
      await tester.tap(find.text('I have questions'));
      await tester.pumpAndSettle();
      expect(find.text('Would you like someone to reach out?'), findsOneWidget);

      await tester.enterText(
        find.widgetWithText(TextField, 'Email (email or phone required)'),
        'curious@example.com',
      );
      await tester.enterText(
        find.widgetWithText(
          TextField,
          'Share your question or reason (optional)',
        ),
        'Where should I start reading?',
      );
      await tester.pump();

      final submitBtn = find.widgetWithText(FilledButton, 'Send my request');
      await tester.ensureVisible(submitBtn);
      await tester.tap(submitBtn);
      await tester.pump();
      expect(spy.submitted, isEmpty);

      final consentBox = find.byType(CheckboxListTile);
      await tester.ensureVisible(consentBox);
      await tester.tap(consentBox);
      await tester.pump();

      await tester.ensureVisible(submitBtn);
      await tester.tap(submitBtn);
      await tester.pumpAndSettle();

      expect(spy.submitted.length, 1);
      expect(spy.submitted.first.option, FollowupOption.questions);
      expect(spy.submitted.first.note, 'Where should I start reading?');
      expect(
        find.textContaining(
          'Someone from ALIVE-NG will contact you within 10 minutes',
        ),
        findsOneWidget,
      );
    });

    testWidgets('StopContactScreen withdraws follow-up request', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final appPrefs = AppPrefs(prefs);
      final spy = _SpyFollowupService();
      final testAudio = AudioService(
        prefs: appPrefs,
        haptics: HapticsService(appPrefs),
        enablePlatformAudio: false,
      );

      await ProfileRepository(appPrefs).save(
        LocalProfile(
          id: 'u1',
          lane: Lane.commonGround,
          confidence: 0.5,
          interests: const {},
          signals: Signals(),
          stageId: 'home',
          unlockedStages: const ['arrivals', 'home'],
          levelsPlayed: const {'arrivals': 12},
          recentOutcomes: const {},
          personalizationConsentAt: DateTime(2026, 12, 2),
          contactConsent: true,
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            audioServiceProvider.overrideWithValue(testAudio),
            followupServiceProvider.overrideWithValue(spy),
          ],
          child: MaterialApp(
            theme: WjTheme.light(),
            home: const StopContactScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(FilledButton, 'Stop contacting me'));
      await tester.pumpAndSettle();
      expect(spy.withdrawn, isTrue);
      expect(find.text('Contact has been stopped'), findsOneWidget);
    });
  });

  group('AccountSyncService & Screen', () {
    testWidgets('requires explicit consent before saving sync account',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final appPrefs = AppPrefs(prefs);
      final testAudio = AudioService(
        prefs: appPrefs,
        haptics: HapticsService(appPrefs),
        enablePlatformAudio: false,
      );

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          audioServiceProvider.overrideWithValue(testAudio),
        ],
      );
      addTearDown(container.dispose);

      // Direct service call without consent throws
      expect(
        () => container.read(accountSyncServiceProvider.notifier).enableSyncAndPush(
              email: 'a@b.com',
              password: 'password123',
              consentAccepted: false,
            ),
        throwsStateError,
      );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: WjTheme.light(),
            home: const AccountSyncScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextField, 'Email address'),
        'walker@example.com',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Password (8+ characters)'),
        'peacefulpath1',
      );
      await tester.ensureVisible(
        find.text(
          'I agree to back up my journey progress to my ALIVE-NG Wonder Junction account.',
        ),
      );
      await tester.tap(
        find.text(
          'I agree to back up my journey progress to my ALIVE-NG Wonder Junction account.',
        ),
      );
      await tester.pump();

      await tester.ensureVisible(
        find.widgetWithText(FilledButton, 'Save & sync progress'),
      );
      await tester.tap(
        find.widgetWithText(FilledButton, 'Save & sync progress'),
      );
      await tester.pumpAndSettle();

      expect(container.read(accountSyncServiceProvider).syncEnabled, isTrue);
      expect(
        container.read(accountSyncServiceProvider).email,
        'walker@example.com',
      );
    });
  });
}
