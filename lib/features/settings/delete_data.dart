import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../core/audio/audio_service.dart';
import '../../core/storage/app_prefs.dart';
import '../../core/storage/local_profile.dart';
import '../../core/sync/account_sync_service.dart';
import '../../core/time/reminder_service.dart';
import '../followup/followup_service.dart';

/// One-tap local & synced data deletion (`design-doc.md` §12.6,
/// `followup-and-consent.md` §7).
class DeleteDataScreen extends ConsumerStatefulWidget {
  const DeleteDataScreen({super.key});

  @override
  ConsumerState<DeleteDataScreen> createState() => _DeleteDataScreenState();
}

class _DeleteDataScreenState extends ConsumerState<DeleteDataScreen> {
  bool _deleting = false;

  Future<void> _performDelete() async {
    if (_deleting) return;
    setState(() => _deleting = true);
    try {
      await ref.read(followupServiceProvider).withdrawAll();
    } catch (_) {}
    await ref.read(accountSyncServiceProvider.notifier).deleteRemoteData();
    await ref.read(reminderServiceProvider.notifier).disable();
    await ref.read(localProfileProvider.notifier).deleteProfile();
    await ref.read(appPrefsProvider).clearAllForDeletion();
    ref.invalidate(localProfileProvider);
    ref.invalidate(accountSyncServiceProvider);
    ref.invalidate(reminderServiceProvider);
    unawaited(ref.read(audioServiceProvider).play(WjSfx.tap));
    if (mounted) {
      context.go('/first-journey');
    }
  }

  @override
  Widget build(BuildContext context) {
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
                          onPressed: _deleting
                              ? null
                              : () => Navigator.of(context).maybePop(),
                          icon: const Icon(
                            Icons.arrow_back_rounded,
                            color: WjColors.path,
                          ),
                        ),
                        Expanded(
                          child: Text(
                            'Delete My Data',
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
                                Icons.delete_sweep_rounded,
                                color: WjColors.inkSoft,
                                size: 40,
                              ),
                              const SizedBox(height: 14),
                              const Text(
                                'Erase your journey from this device',
                                textAlign: TextAlign.center,
                                style: WjTextStyles.title,
                              ),
                              const SizedBox(height: 12),
                              const Text(
                                'This removes your First Journey choices, stage progress, daily streak, and reminder settings from this device right away (and any synced profile once connected).',
                                style: WjTextStyles.body,
                              ),
                              const SizedBox(height: 12),
                              Container(
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: WjColors.gentle,
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: const Text(
                                  'This cannot be undone, and you will return to the start of First Journey.',
                                  style: WjTextStyles.caption,
                                ),
                              ),
                              const SizedBox(height: 22),
                              FilledButton(
                                onPressed: _deleting ? null : _performDelete,
                                style: FilledButton.styleFrom(
                                  backgroundColor: WjColors.ink,
                                  foregroundColor: WjColors.path,
                                ),
                                child: const Text('Delete my data now'),
                              ),
                              const SizedBox(height: 10),
                              OutlinedButton(
                                onPressed: _deleting
                                    ? null
                                    : () => Navigator.of(context).pop(),
                                child: const Text('Keep my journey'),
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
