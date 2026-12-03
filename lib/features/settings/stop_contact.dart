import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../core/audio/audio_service.dart';
import '../../core/storage/local_profile.dart';
import '../../core/time/reminder_service.dart';
import '../followup/followup_service.dart';

/// One-tap contact withdrawal (`design-doc.md` §12.6, `followup-and-consent.md` §7).
class StopContactScreen extends ConsumerStatefulWidget {
  const StopContactScreen({super.key});

  @override
  ConsumerState<StopContactScreen> createState() => _StopContactScreenState();
}

class _StopContactScreenState extends ConsumerState<StopContactScreen> {
  bool _withdrawn = false;
  bool _busy = false;

  Future<void> _confirmStop() async {
    if (_busy) return;
    setState(() => _busy = true);
    await ref.read(followupServiceProvider).withdrawAll();
    await ref.read(localProfileProvider.notifier).stopContactingMe();
    await ref.read(reminderServiceProvider.notifier).disable();
    unawaited(ref.read(audioServiceProvider).play(WjSfx.tap));
    if (mounted) {
      setState(() {
        _busy = false;
        _withdrawn = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(localProfileProvider);
    final alreadyWithdrawn =
        _withdrawn || profile?.contactWithdrawnAt != null;

    return Scaffold(
      body: WjBackground(
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 10, 16, 4),
                    child: Row(
                      children: [
                        IconButton(
                          tooltip: 'Back to Settings',
                          onPressed: () => Navigator.of(context).maybePop(),
                          icon: const Icon(
                            Icons.arrow_back_rounded,
                            color: WjColors.path,
                          ),
                        ),
                        Expanded(
                          child: Text(
                            'Stop Contacting Me',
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
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                      child: Card(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              const Icon(
                                Icons.notifications_off_rounded,
                                color: WjColors.bgMid,
                                size: 40,
                              ),
                              const SizedBox(height: 14),
                              Text(
                                alreadyWithdrawn
                                    ? 'Contact has been stopped'
                                    : 'Pause or withdraw contact',
                                textAlign: TextAlign.center,
                                style: WjTextStyles.title,
                              ),
                              const SizedBox(height: 12),
                              Text(
                                alreadyWithdrawn
                                    ? 'We will not reach out by email, phone, or push reminder. You can still keep playing offline whenever you like.'
                                    : 'If you ever shared contact details or turned on reminders, tapping below withdraws contact consent and turns off reminders immediately.',
                                style: WjTextStyles.body,
                              ),
                              const SizedBox(height: 22),
                              if (!alreadyWithdrawn)
                                FilledButton(
                                  onPressed: _busy ? null : _confirmStop,
                                  child: const Text('Stop contacting me'),
                                )
                              else
                                FilledButton(
                                  onPressed: () => Navigator.of(context).pop(),
                                  child: const Text('Done'),
                                ),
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
