import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../storage/app_prefs.dart';

/// Strictly neutral notification payload (`design-doc.md` §12.10,
/// `followup-and-consent.md` §4 & §6).
@immutable
class NeutralReminderPayload {
  const NeutralReminderPayload({
    this.title = 'Wonder Junction',
    this.body = 'Your daily puzzle is ready.',
  });

  final String title;
  final String body;
}

/// Pluggable OS scheduler interface (local notifications wired on mobile in M7).
abstract class ReminderScheduler {
  Future<bool> requestPermissionAndSchedule({
    required TimeOfDay time,
    required NeutralReminderPayload payload,
  });

  Future<void> cancelAll();
}

class LocalOnlyReminderScheduler implements ReminderScheduler {
  @override
  Future<bool> requestPermissionAndSchedule({
    required TimeOfDay time,
    required NeutralReminderPayload payload,
  }) async {
    return true;
  }

  @override
  Future<void> cancelAll() async {}
}

@immutable
class ReminderSettings {
  const ReminderSettings({
    required this.enabled,
    required this.time,
    required this.prePromptShown,
  });

  final bool enabled;
  final TimeOfDay time;
  final bool prePromptShown;

  String get formattedTime {
    final h = time.hourOfPeriod == 0 ? 12 : time.hourOfPeriod;
    final m = time.minute.toString().padLeft(2, '0');
    final period = time.period == DayPeriod.am ? 'AM' : 'PM';
    return '$h:$m $period';
  }
}

class ReminderService extends Notifier<ReminderSettings> {
  static const String prePromptBody =
      "Want a gentle daily reminder? We'll never share your information, and the message will only say your puzzle is ready.";

  static const NeutralReminderPayload neutralPayload = NeutralReminderPayload();

  @override
  ReminderSettings build() {
    final prefs = ref.watch(appPrefsProvider);
    return ReminderSettings(
      enabled: prefs.reminderEnabled,
      time: TimeOfDay(
        hour: prefs.reminderHour,
        minute: prefs.reminderMinute,
      ),
      prePromptShown: prefs.reminderPrePromptShown,
    );
  }

  Future<bool> enableWithTime(TimeOfDay time) async {
    final prefs = ref.read(appPrefsProvider);
    final scheduler = ref.read(reminderSchedulerProvider);
    final granted = await scheduler.requestPermissionAndSchedule(
      time: time,
      payload: neutralPayload,
    );
    await prefs.setReminderPrePromptShown(true);
    await prefs.setReminderHour(time.hour);
    await prefs.setReminderMinute(time.minute);
    await prefs.setReminderEnabled(granted);

    state = ReminderSettings(
      enabled: granted,
      time: time,
      prePromptShown: true,
    );
    return granted;
  }

  Future<void> markPrePromptDeclined() async {
    final prefs = ref.read(appPrefsProvider);
    await prefs.setReminderPrePromptShown(true);
    await prefs.setReminderEnabled(false);
    state = ReminderSettings(
      enabled: false,
      time: state.time,
      prePromptShown: true,
    );
  }

  Future<void> disable() async {
    final prefs = ref.read(appPrefsProvider);
    await ref.read(reminderSchedulerProvider).cancelAll();
    await prefs.setReminderEnabled(false);
    state = ReminderSettings(
      enabled: false,
      time: state.time,
      prePromptShown: state.prePromptShown,
    );
  }
}

final reminderSchedulerProvider = Provider<ReminderScheduler>((ref) {
  return LocalOnlyReminderScheduler();
});

final reminderServiceProvider =
    NotifierProvider<ReminderService, ReminderSettings>(ReminderService.new);

/// Plain-language pre-prompt (`followup-and-consent.md` §2) shown before
/// requesting OS notification permission.
Future<bool> showReminderPrePrompt(
  BuildContext context, {
  required TimeOfDay initialTime,
  required Future<bool> Function(TimeOfDay chosen) onAccept,
  required Future<void> Function() onDecline,
}) async {
  var chosen = initialTime;

  final accepted = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDialogState) => AlertDialog(
        backgroundColor: WjColors.path,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(WjRadii.card),
        ),
        title: const Row(
          children: [
            Icon(Icons.notifications_none_rounded, color: WjColors.bgMid),
            SizedBox(width: 10),
            Expanded(
              child: Text('Gentle Daily Reminder', style: WjTextStyles.title),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(ReminderService.prePromptBody, style: WjTextStyles.body),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: WjColors.gentle,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.schedule_rounded,
                    color: WjColors.bgMid,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Time: ${chosen.format(ctx)}',
                      style: WjTextStyles.body
                          .copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                  TextButton(
                    onPressed: () async {
                      final picked = await showTimePicker(
                        context: ctx,
                        initialTime: chosen,
                      );
                      if (picked != null) {
                        setDialogState(() => chosen = picked);
                      }
                    },
                    child: const Text('Change'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'Preview: "${ReminderService.neutralPayload.body}"',
              style: WjTextStyles.caption,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Not now'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Turn on reminder'),
          ),
        ],
      ),
    ),
  );

  if (accepted == true) {
    return onAccept(chosen);
  }
  await onDecline();
  return false;
}
