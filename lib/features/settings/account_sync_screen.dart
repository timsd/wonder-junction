import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../core/audio/audio_service.dart';
import '../../core/config/appwrite_config.dart';
import '../../core/sync/account_sync_service.dart';

/// Optional "Save your journey" account & sync screen (`design-doc.md` §12.4).
class AccountSyncScreen extends ConsumerStatefulWidget {
  const AccountSyncScreen({super.key});

  @override
  ConsumerState<AccountSyncScreen> createState() => _AccountSyncScreenState();
}

class _AccountSyncScreenState extends ConsumerState<AccountSyncScreen> {
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  bool _consentAccepted = false;
  bool _busy = false;
  String? _statusMessage;

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  bool get _canSubmit =>
      _consentAccepted &&
      _emailCtrl.text.trim().contains('@') &&
      _passwordCtrl.text.length >= 8 &&
      !_busy;

  Future<void> _saveSync() async {
    if (!_canSubmit) return;
    setState(() {
      _busy = true;
      _statusMessage = null;
    });

    try {
      await ref.read(accountSyncServiceProvider.notifier).enableSyncAndPush(
            email: _emailCtrl.text,
            password: _passwordCtrl.text,
            consentAccepted: _consentAccepted,
          );
      unawaited(ref.read(audioServiceProvider).play(WjSfx.join));
      if (mounted) {
        setState(() {
          _busy = false;
          _statusMessage = AppwriteConfig.isConfigured
              ? 'Your journey progress is now synced to your account.'
              : 'Sync preference saved locally. Connect your Appwrite project ID to sync with api.alivenigeria.org.';
        });
      }
    } catch (e) {
      unawaited(ref.read(audioServiceProvider).play(WjSfx.gentle));
      if (mounted) {
        setState(() {
          _busy = false;
          _statusMessage =
              'Could not reach the sync server right now. Your progress remains safe on this device.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final syncState = ref.watch(accountSyncServiceProvider);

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
                            'Save Your Journey',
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
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                      child: Card(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              const Text(
                                'Optional cloud backup',
                                style: WjTextStyles.title,
                              ),
                              const SizedBox(height: 8),
                              const Text(
                                'You can keep playing completely offline without an account. If you want to save your progress across devices, enter an email and password below.',
                                style: WjTextStyles.body,
                              ),
                              if (syncState.syncEnabled) ...[
                                const SizedBox(height: 14),
                                Container(
                                  padding: const EdgeInsets.all(14),
                                  decoration: BoxDecoration(
                                    color: WjColors.gentle,
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: Text(
                                    'Sync active for ${syncState.email ?? 'your account'}.',
                                    style: WjTextStyles.body.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                              const SizedBox(height: 16),
                              TextField(
                                controller: _emailCtrl,
                                keyboardType: TextInputType.emailAddress,
                                onChanged: (_) => setState(() {}),
                                decoration: const InputDecoration(
                                  labelText: 'Email address',
                                  border: OutlineInputBorder(),
                                ),
                              ),
                              const SizedBox(height: 12),
                              TextField(
                                controller: _passwordCtrl,
                                obscureText: true,
                                onChanged: (_) => setState(() {}),
                                decoration: const InputDecoration(
                                  labelText: 'Password (8+ characters)',
                                  border: OutlineInputBorder(),
                                ),
                              ),
                              const SizedBox(height: 12),
                              CheckboxListTile(
                                contentPadding: EdgeInsets.zero,
                                controlAffinity:
                                    ListTileControlAffinity.leading,
                                value: _consentAccepted,
                                onChanged: (v) => setState(
                                    () => _consentAccepted = v ?? false),
                                title: const Text(
                                  'I agree to back up my journey progress to my ALIVE-NG Wonder Junction account.',
                                  style: WjTextStyles.body,
                                ),
                              ),
                              if (_statusMessage != null) ...[
                                const SizedBox(height: 10),
                                Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: WjColors.gentle,
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: Text(
                                    _statusMessage!,
                                    style: WjTextStyles.body,
                                  ),
                                ),
                              ],
                              const SizedBox(height: 18),
                              FilledButton(
                                onPressed: _canSubmit ? _saveSync : null,
                                child: const Text('Save & sync progress'),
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
