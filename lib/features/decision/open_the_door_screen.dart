import 'dart:async';
import 'dart:convert';

import 'package:appwrite/appwrite.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../core/audio/audio_service.dart';
import '../../core/config/appwrite_config.dart';
import '../../core/storage/local_profile.dart';
import '../followup/followup_service.dart';
import '../reflection/bible_provider.dart';

/// Quiet, private "Open the Door" personal surrender and confession moment.
///
/// Reached at the climax of Bridge Line (right after *A Gentle Knock*,
/// Revelation 3:20) and from Home Station before the baptism step.
///
/// When the player prays and chooses to follow Jesus:
/// 1. Saves `surrenderedAt` locally on the device.
/// 2. Sends an anonymous, zero-PII celebration push to the ALIVE-NG / AMTC
///    team via `followup_alert` so they can pray for the new believer right away.
/// 3. Welcomes the player with heartfelt assurance that God hears their prayer
///    and verified Scripture promises (`Luke 15:7`, `John 6:37`, `2 Corinthians 5:17`).
class OpenTheDoorScreen extends ConsumerStatefulWidget {
  const OpenTheDoorScreen({
    super.key,
    this.onContinueWalking,
  });

  final VoidCallback? onContinueWalking;

  @override
  ConsumerState<OpenTheDoorScreen> createState() => _OpenTheDoorScreenState();
}

class _OpenTheDoorScreenState extends ConsumerState<OpenTheDoorScreen> {
  Verse? _revVerse;
  List<({String heading, Verse verse})> _welcomePromises = const [];
  bool _prayedNow = false;
  bool _stillThinking = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    unawaited(_loadVerses());
  }

  Future<void> _loadVerses() async {
    final bible = ref.read(bibleProvider);
    final rev = await bible.getVerse('Revelation 3:20');
    final luke11 = await bible.getVerse('Luke 11:13');
    final firstJohn5 = await bible.getVerse('1 John 5:14-15');
    final luke15 = await bible.getVerse('Luke 15:7');
    final john6 = await bible.getVerse('John 6:37');
    final cor = await bible.getVerse('2 Corinthians 5:17');
    if (!mounted) return;
    setState(() {
      _revVerse = rev;
      _welcomePromises = [
        if (luke11.text.isNotEmpty)
          (
            heading: 'Your Heavenly Father gladly gives His Holy Spirit when you ask',
            verse: luke11,
          ),
        if (firstJohn5.text.isNotEmpty)
          (
            heading: 'Confidence that God hears your prayer right now',
            verse: firstJohn5,
          ),
        if (luke15.text.isNotEmpty)
          (heading: 'Heaven rejoices over you today', verse: luke15),
        if (john6.text.isNotEmpty)
          (heading: 'Jesus welcomes you with open arms', verse: john6),
        if (cor.text.isNotEmpty)
          (heading: 'A brand-new beginning in Christ', verse: cor),
      ];
    });
  }

  /// Sends a strictly anonymous, zero-PII celebration push to the AMTC team
  /// so they can immediately pray for this new believer.
  Future<void> _notifyAmtcTeamAnonymously() async {
    final client = ref.read(appwriteClientProvider);
    if (!AppwriteConfig.isConfigured || client == null) return;
    try {
      final account = Account(client);
      try {
        await account.get();
      } catch (_) {
        await account.createAnonymousSession();
      }
      final functions = Functions(client);
      await functions.createExecution(
        functionId: AppwriteConfig.followupAlertFunctionId,
        body: jsonEncode({'type': 'open_the_door_prayer'}),
        xasync: true,
      );
    } catch (e) {
      debugPrint('Open-the-door AMTC prayer ping notice: $e');
    }
  }

  Future<void> _chooseToFollow() async {
    if (_saving) return;
    setState(() => _saving = true);
    await ref.read(localProfileProvider.notifier).recordPersonalSurrender();
    unawaited(_notifyAmtcTeamAnonymously());
    unawaited(ref.read(audioServiceProvider).play(WjSfx.unlock));
    if (!mounted) return;
    setState(() {
      _saving = false;
      _prayedNow = true;
      _stillThinking = false;
    });
  }

  void _chooseKeepThinking() {
    unawaited(ref.read(audioServiceProvider).play(WjSfx.tap));
    setState(() {
      _stillThinking = true;
      _prayedNow = false;
    });
  }

  void _exitCleanly() {
    if (widget.onContinueWalking != null) {
      Navigator.of(context).pop();
      widget.onContinueWalking!();
    } else {
      Navigator.of(context).maybePop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final existingSurrender = ref.watch(localProfileProvider)?.surrenderedAt;
    final hasCommitted = _prayedNow || existingSurrender != null;

    return Scaffold(
      body: WjBackground(
        glowColor: WjColors.stageGold,
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 540),
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 10, 16, 4),
                    child: Row(
                      children: [
                        IconButton(
                          tooltip: 'Back',
                          onPressed: () => Navigator.of(context).maybePop(),
                          icon: const Icon(
                            Icons.arrow_back_rounded,
                            color: WjColors.path,
                          ),
                        ),
                        Expanded(
                          child: Text(
                            'Open the Door',
                            style: WjTextStyles.title.copyWith(
                              color: WjColors.path,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
                      child: Card(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Icon(
                                hasCommitted
                                    ? Icons.celebration_rounded
                                    : Icons.wb_twilight_rounded,
                                color: WjColors.bgMid,
                                size: 42,
                              ),
                              const SizedBox(height: 12),
                              Text(
                                hasCommitted
                                    ? 'Welcome Home — God Heard Your Prayer!'
                                    : 'A Quiet Moment Between You and God',
                                textAlign: TextAlign.center,
                                style: WjTextStyles.title,
                              ),
                              const SizedBox(height: 10),
                              if (!hasCommitted) ...[
                                const Text(
                                  'Before any public step or baptism, faith begins privately in the heart — admitting our sin honestly, trusting Jesus’ forgiveness, and inviting Him to lead our life.',
                                  style: WjTextStyles.body,
                                ),
                                if (_revVerse != null &&
                                    _revVerse!.text.isNotEmpty) ...[
                                  const SizedBox(height: 16),
                                  _PromiseQuoteBox(verse: _revVerse!),
                                ],
                                const SizedBox(height: 18),
                                Container(
                                  padding: const EdgeInsets.all(18),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(
                                      color:
                                          WjColors.bgMid.withValues(alpha: 0.35),
                                      width: 1.4,
                                    ),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'A simple prayer you can pray right where you are:',
                                        style: WjTextStyles.caption.copyWith(
                                          fontWeight: FontWeight.w800,
                                          color: WjColors.bgMid,
                                        ),
                                      ),
                                      const SizedBox(height: 10),
                                      const Text(
                                        '“Lord Jesus, thank You for loving me and knocking gently at the door of my heart.\n\n'
                                        'I confess that I have sinned and tried to walk my own way. I am sorry, and I ask You to forgive me and wash my heart clean.\n\n'
                                        'I believe You gave Your life for me and rose again. Today I open the door — come into my life as my Savior and Lord. Fill me with Your Holy Spirit and teach me to follow You, one step at a time. Amen.”',
                                        style: WjTextStyles.verse,
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 18),
                              ],
                              if (hasCommitted) ...[
                                Container(
                                  padding: const EdgeInsets.all(18),
                                  decoration: BoxDecoration(
                                    color: WjColors.gentle,
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(
                                      color: WjColors.bgMid,
                                      width: 1.4,
                                    ),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Welcome home.',
                                        style: WjTextStyles.title.copyWith(
                                          color: WjColors.bgMid,
                                        ),
                                      ),
                                      const SizedBox(height: 6),
                                      const Text(
                                        'God hears a sincere prayer the very moment you speak it — not because our words are perfect, but because His love and promise are completely faithful. The ALIVE-NG prayer team is rejoicing and lifting you up anonymously in prayer right now.\n\n'
                                        'Hold close to these promises welcoming you into God’s family:',
                                        style: WjTextStyles.body,
                                      ),
                                    ],
                                  ),
                                ),
                                if (_welcomePromises.isNotEmpty) ...[
                                  const SizedBox(height: 14),
                                  for (final item in _welcomePromises) ...[
                                    _PromiseQuoteBox(
                                      heading: item.heading,
                                      verse: item.verse,
                                    ),
                                    const SizedBox(height: 10),
                                  ],
                                ],
                                const SizedBox(height: 6),
                                const Text(
                                  'Whenever you feel ready, baptism at Home Station is a joyful next step to celebrate your new life in Christ — and your identity stays completely private unless you choose to reach out.',
                                  style: WjTextStyles.caption,
                                ),
                                const SizedBox(height: 16),
                                FilledButton(
                                  onPressed: _exitCleanly,
                                  child: Text(
                                    widget.onContinueWalking != null
                                        ? 'Continue walking'
                                        : 'Return to Home Station',
                                  ),
                                ),
                              ] else if (_stillThinking) ...[
                                Container(
                                  padding: const EdgeInsets.all(16),
                                  decoration: BoxDecoration(
                                    color: WjColors.gentle,
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                  child: const Text(
                                    'Take all the time you need. Jesus never hurries a sincere heart — you can return to this quiet prayer anytime from Home Station.',
                                    style: WjTextStyles.body,
                                  ),
                                ),
                                const SizedBox(height: 14),
                                FilledButton(
                                  onPressed: _exitCleanly,
                                  child: const Text('Keep walking'),
                                ),
                              ] else ...[
                                FilledButton.icon(
                                  onPressed: _saving ? null : _chooseToFollow,
                                  icon: const Icon(Icons.favorite_rounded),
                                  label: const Text(
                                    'I prayed this today — I choose to follow Jesus',
                                  ),
                                ),
                                const SizedBox(height: 10),
                                OutlinedButton(
                                  onPressed:
                                      _saving ? null : _chooseKeepThinking,
                                  child: const Text(
                                    "I'm still thinking — keep walking with me",
                                  ),
                                ),
                                const SizedBox(height: 10),
                                const Text(
                                  'Your name and personal details are never shared — only an anonymous prayer alert lets the ALIVE-NG team rejoice and pray for you.',
                                  textAlign: TextAlign.center,
                                  style: WjTextStyles.caption,
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PromiseQuoteBox extends StatelessWidget {
  const _PromiseQuoteBox({
    required this.verse,
    this.heading,
  });

  final String? heading;
  final Verse verse;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: WjColors.gentle,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: WjColors.pathDot.withValues(alpha: 0.45),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (heading != null) ...[
            Text(
              heading!,
              style: WjTextStyles.caption.copyWith(
                fontWeight: FontWeight.w800,
                color: WjColors.bgMid,
              ),
            ),
            const SizedBox(height: 6),
          ],
          Text(
            '"${verse.text}"',
            style: WjTextStyles.verse,
          ),
          const SizedBox(height: 8),
          Text(
            '${verse.ref} (${verse.translation})',
            style: WjTextStyles.caption.copyWith(
              fontWeight: FontWeight.w800,
              color: WjColors.ink,
            ),
          ),
        ],
      ),
    );
  }
}
