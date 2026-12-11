import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../core/audio/audio_service.dart';
import '../../core/time/reminder_service.dart';
import '../../core/update/app_update_service.dart';
import '../support/support_project_screen.dart';
import 'about_screen.dart';
import 'account_sync_screen.dart';
import 'change_path.dart';
import 'delete_data.dart';
import 'privacy_policy_screen.dart';
import 'stop_contact.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final audio = ref.read(audioServiceProvider);
    final audioSettings = ref.watch(audioSettingsProvider);
    final audioNotifier = ref.read(audioSettingsProvider.notifier);
    final reminder = ref.watch(reminderServiceProvider);
    final reminderNotifier = ref.read(reminderServiceProvider.notifier);

    return Scaffold(
      body: WjBackground(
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
                          tooltip: 'Back to Junction',
                          onPressed: () => Navigator.of(context).maybePop(),
                          icon: const Icon(
                            Icons.arrow_back_rounded,
                            color: WjColors.path,
                          ),
                        ),
                        Expanded(
                          child: Text(
                            'Settings',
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
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Card(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 20,
                                vertical: 16,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Sound & Pace',
                                    style: WjTextStyles.title,
                                  ),
                                  const SizedBox(height: 6),
                                  SwitchListTile.adaptive(
                                    contentPadding: EdgeInsets.zero,
                                    secondary: const Icon(
                                      Icons.music_note_rounded,
                                      color: WjColors.bgMid,
                                    ),
                                    title: const Text('Ambient Pad'),
                                    value: audioSettings.musicEnabled &&
                                        !audioSettings.quietMode,
                                    onChanged: (v) => unawaited(
                                      audioNotifier.setMusicEnabled(v),
                                    ),
                                  ),
                                  SwitchListTile.adaptive(
                                    contentPadding: EdgeInsets.zero,
                                    secondary: const Icon(
                                      Icons.volume_up_rounded,
                                      color: WjColors.bgMid,
                                    ),
                                    title: const Text('Sound Effects'),
                                    value: audioSettings.sfxEnabled &&
                                        !audioSettings.quietMode,
                                    onChanged: (v) => unawaited(
                                      audioNotifier.setSfxEnabled(v),
                                    ),
                                  ),
                                  SwitchListTile.adaptive(
                                    contentPadding: EdgeInsets.zero,
                                    secondary: const Icon(
                                      Icons.vibration_rounded,
                                      color: WjColors.bgMid,
                                    ),
                                    title: const Text('Light Haptics'),
                                    value: audioSettings.hapticsEnabled &&
                                        !audioSettings.quietMode,
                                    onChanged: (v) => unawaited(
                                      audioNotifier.setHapticsEnabled(v),
                                    ),
                                  ),
                                  SwitchListTile.adaptive(
                                    contentPadding: EdgeInsets.zero,
                                    secondary: const Icon(
                                      Icons.volume_off_rounded,
                                      color: WjColors.inkSoft,
                                    ),
                                    title: const Text('Quiet Mode'),
                                    subtitle: const Text(
                                      'Mutes music, SFX, and haptics',
                                    ),
                                    value: audioSettings.quietMode,
                                    onChanged: (v) => unawaited(
                                      audioNotifier.setQuietMode(v),
                                    ),
                                  ),
                                  SwitchListTile.adaptive(
                                    contentPadding: EdgeInsets.zero,
                                    secondary: const Icon(
                                      Icons.notifications_none_rounded,
                                      color: WjColors.bgMid,
                                    ),
                                    title: const Text('Daily Reminder'),
                                    subtitle: Text(
                                      reminder.enabled
                                          ? 'Every day at ${reminder.formattedTime}'
                                          : 'Off · Neutral wording only',
                                    ),
                                    value: reminder.enabled,
                                    onChanged: (v) async {
                                      if (v) {
                                        final ok = await showReminderPrePrompt(
                                          context,
                                          initialTime: reminder.time,
                                          onAccept:
                                              reminderNotifier.enableWithTime,
                                          onDecline: reminderNotifier
                                              .markPrePromptDeclined,
                                        );
                                        if (!ok && context.mounted) {
                                          ScaffoldMessenger.of(context)
                                              .showSnackBar(
                                            const SnackBar(
                                              content: Text(
                                                'Reminder not enabled. Allow notifications for Wonder Junction in your phone Settings.',
                                              ),
                                            ),
                                          );
                                        }
                                      } else {
                                        await reminderNotifier.disable();
                                      }
                                    },
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 14),
                          Card(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Padding(
                                    padding: EdgeInsets.fromLTRB(8, 6, 8, 4),
                                    child: Text(
                                      'Your Journey & Privacy',
                                      style: WjTextStyles.title,
                                    ),
                                  ),
                                  ListTile(
                                    leading: const Icon(
                                      Icons.cloud_done_outlined,
                                      color: WjColors.bgMid,
                                    ),
                                    title: const Text('Save your journey'),
                                    subtitle: const Text(
                                      'Optional account backup & sync',
                                    ),
                                    trailing: const Icon(
                                      Icons.chevron_right_rounded,
                                    ),
                                    onTap: () {
                                      unawaited(audio.play(WjSfx.tap));
                                      Navigator.of(context).push(
                                        MaterialPageRoute<void>(
                                          builder: (_) =>
                                              const AccountSyncScreen(),
                                        ),
                                      );
                                    },
                                  ),
                                  ListTile(
                                    leading: const Icon(
                                      Icons.alt_route_rounded,
                                      color: WjColors.bgMid,
                                    ),
                                    title: const Text('Change my path'),
                                    subtitle: const Text(
                                      'Adjust early themes or replay First Journey',
                                    ),
                                    trailing: const Icon(
                                      Icons.chevron_right_rounded,
                                    ),
                                    onTap: () {
                                      unawaited(audio.play(WjSfx.tap));
                                      Navigator.of(context).push(
                                        MaterialPageRoute<void>(
                                          builder: (_) =>
                                              const ChangePathScreen(),
                                        ),
                                      );
                                    },
                                  ),
                                  ListTile(
                                    leading: const Icon(
                                      Icons.notifications_off_rounded,
                                      color: WjColors.bgMid,
                                    ),
                                    title: const Text('Stop contacting me'),
                                    subtitle: const Text(
                                      'Withdraw contact permission & reminders',
                                    ),
                                    trailing: const Icon(
                                      Icons.chevron_right_rounded,
                                    ),
                                    onTap: () {
                                      unawaited(audio.play(WjSfx.tap));
                                      Navigator.of(context).push(
                                        MaterialPageRoute<void>(
                                          builder: (_) =>
                                              const StopContactScreen(),
                                        ),
                                      );
                                    },
                                  ),
                                  ListTile(
                                    leading: const Icon(
                                      Icons.delete_sweep_rounded,
                                      color: WjColors.inkSoft,
                                    ),
                                    title: const Text('Delete my data'),
                                    subtitle: const Text(
                                      'Erase local profile, progress, and streak',
                                    ),
                                    trailing: const Icon(
                                      Icons.chevron_right_rounded,
                                    ),
                                    onTap: () {
                                      unawaited(audio.play(WjSfx.tap));
                                      Navigator.of(context).push(
                                        MaterialPageRoute<void>(
                                          builder: (_) =>
                                              const DeleteDataScreen(),
                                        ),
                                      );
                                    },
                                  ),
                                  const Divider(height: 12),
                                  ListTile(
                                    leading: const Icon(
                                      Icons.privacy_tip_outlined,
                                      color: WjColors.bgMid,
                                    ),
                                    title: const Text('Privacy Policy'),
                                    trailing: const Icon(
                                      Icons.chevron_right_rounded,
                                    ),
                                    onTap: () {
                                      unawaited(audio.play(WjSfx.tap));
                                      Navigator.of(context).push(
                                        MaterialPageRoute<void>(
                                          builder: (_) =>
                                              const PrivacyPolicyScreen(),
                                        ),
                                      );
                                    },
                                  ),
                                  ListTile(
                                    leading: const Icon(
                                      Icons.info_outline_rounded,
                                      color: WjColors.bgMid,
                                    ),
                                    title: const Text('About ALIVE-NG'),
                                    trailing: const Icon(
                                      Icons.chevron_right_rounded,
                                    ),
                                    onTap: () {
                                      unawaited(audio.play(WjSfx.tap));
                                      Navigator.of(context).push(
                                        MaterialPageRoute<void>(
                                          builder: (_) => const AboutScreen(),
                                        ),
                                      );
                                    },
                                  ),
                                  ListTile(
                                    leading: const Icon(
                                      Icons.volunteer_activism_outlined,
                                      color: WjColors.bgMid,
                                    ),
                                    title: const Text('Support this project'),
                                    subtitle: const Text(
                                      'Optional support to keep Wonder Junction free',
                                    ),
                                    trailing: const Icon(
                                      Icons.chevron_right_rounded,
                                    ),
                                    onTap: () {
                                      unawaited(audio.play(WjSfx.tap));
                                      Navigator.of(context).push(
                                        MaterialPageRoute<void>(
                                          builder: (_) =>
                                              const SupportProjectScreen(),
                                        ),
                                      );
                                    },
                                  ),
                                  ListTile(
                                    leading: const Icon(
                                      Icons.system_update_rounded,
                                      color: WjColors.bgMid,
                                    ),
                                    title: const Text('Check for updates'),
                                    subtitle: const Text(
                                      'Install the latest Wonder Junction release',
                                    ),
                                    trailing: const Icon(
                                      Icons.chevron_right_rounded,
                                    ),
                                    onTap: () {
                                      unawaited(audio.play(WjSfx.tap));
                                      unawaited(
                                        WjInAppUpdateService.checkForUpdates(
                                          context,
                                          manual: true,
                                        ),
                                      );
                                    },
                                  ),
                                  ListTile(
                                    leading: const Icon(
                                      Icons.auto_awesome_rounded,
                                      color: WjColors.bgMid,
                                    ),
                                    title: const Text('Replay Opening Splash'),
                                    trailing: const Icon(
                                      Icons.chevron_right_rounded,
                                    ),
                                    onTap: () {
                                      unawaited(audio.play(WjSfx.tap));
                                      context.go('/splash-replay?quick=false');
                                    },
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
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
