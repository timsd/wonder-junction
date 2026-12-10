import 'package:appwrite/appwrite.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import 'reminder_service.dart';

/// Real OS-level daily local notification scheduler for Wonder Junction.
///
/// Uses `flutter_local_notifications` + device IANA timezone + Android 12–16
/// exact alarms (with automatic safe fallback to `inexactAllowWhileIdle`) so
/// the gentle daily reminder reliably fires at the exact time the user picked,
/// even when the app is closed or after a device reboot.
///
/// Payload strictly stays neutral ("Wonder Junction" / "Your daily puzzle is
/// ready.") per `design-doc.md` §12.10.
class AppwritePushScheduler implements ReminderScheduler {
  AppwritePushScheduler({this.client});

  final Client? client;

  static const int _dailyReminderId = 4101;
  static const String _channelId = 'wj_daily_reminder';
  static const String _channelName = 'Daily Puzzle Reminder';
  static const String _channelDesc =
      'Gentle daily reminder when your Wonder Junction puzzle is ready.';
  static const MethodChannel _nativeChannel =
      MethodChannel('com.alive.wonderjunction/native');

  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  static bool _initialized = false;
  static bool _tzInitialized = false;

  Future<void> _ensureInitialized() async {
    if (kIsWeb) return;

    if (!_tzInitialized) {
      tz_data.initializeTimeZones();
      _tzInitialized = true;
    }
    await _configureLocalTimeZone();

    if (_initialized) return;
    const initSettings = InitializationSettings(
      android: AndroidInitializationSettings('@drawable/ic_notification'),
      iOS: DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      ),
    );
    await _plugin.initialize(settings: initSettings);

    if (defaultTargetPlatform == TargetPlatform.android) {
      final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      await androidPlugin?.createNotificationChannel(
        const AndroidNotificationChannel(
          _channelId,
          _channelName,
          description: _channelDesc,
          importance: Importance.high,
          playSound: true,
        ),
      );
    }
    _initialized = true;
  }

  Future<void> _configureLocalTimeZone() async {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      try {
        final tzId = await _nativeChannel
            .invokeMethod<String>('getLocalTimeZone')
            .timeout(const Duration(seconds: 2));
        if (tzId != null && tzId.trim().isNotEmpty) {
          tz.setLocalLocation(tz.getLocation(tzId.trim()));
          return;
        }
      } catch (_) {}
    }
    try {
      final offset = DateTime.now().timeZoneOffset;
      if (offset == const Duration(hours: 1)) {
        tz.setLocalLocation(tz.getLocation('Africa/Lagos'));
        return;
      }
      for (final loc in tz.timeZoneDatabase.locations.values) {
        if (loc.currentTimeZone.offset == offset) {
          tz.setLocalLocation(loc);
          return;
        }
      }
    } catch (_) {}
  }

  Future<bool> _requestPermissions({bool requestExactAlarms = true}) async {
    if (kIsWeb) return true;
    if (defaultTargetPlatform == TargetPlatform.android) {
      final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      if (androidPlugin == null) return false;
      bool granted = true;
      try {
        final res = await androidPlugin.requestNotificationsPermission();
        if (res != null) {
          granted = res;
        } else {
          granted = (await androidPlugin.areNotificationsEnabled()) ?? true;
        }
      } catch (e) {
        debugPrint('Wonder Junction notification permission note: $e');
      }
      if (granted && requestExactAlarms) {
        try {
          final canExact = await androidPlugin.canScheduleExactNotifications();
          if (canExact == false) {
            await androidPlugin.requestExactAlarmsPermission();
          }
        } catch (e) {
          debugPrint('Wonder Junction exact alarm note: $e');
        }
      }
      return granted;
    }

    final iosPlugin = _plugin.resolvePlatformSpecificImplementation<
        IOSFlutterLocalNotificationsPlugin>();
    if (iosPlugin != null) {
      return (await iosPlugin.requestPermissions(
            alert: true,
            badge: true,
            sound: true,
          )) ??
          false;
    }
    return true;
  }

  Future<AndroidScheduleMode> _resolveScheduleMode() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return AndroidScheduleMode.inexactAllowWhileIdle;
    }
    try {
      final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      if (await androidPlugin?.canScheduleExactNotifications() == true) {
        return AndroidScheduleMode.exactAllowWhileIdle;
      }
    } catch (_) {}
    return AndroidScheduleMode.inexactAllowWhileIdle;
  }

  Future<void> _scheduleDaily(
    TimeOfDay time,
    NeutralReminderPayload payload,
  ) async {
    final now = tz.TZDateTime.now(tz.local);
    var scheduled = tz.TZDateTime(
      tz.local,
      now.year,
      now.month,
      now.day,
      time.hour,
      time.minute,
    );
    if (!scheduled.isAfter(now)) {
      scheduled = scheduled.add(const Duration(days: 1));
    }

    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        _channelId,
        _channelName,
        channelDescription: _channelDesc,
        importance: Importance.high,
        priority: Priority.high,
        icon: '@drawable/ic_notification',
        largeIcon: DrawableResourceAndroidBitmap('ic_notification_large'),
        color: Color(0xFFE5B94D),
        playSound: true,
        enableVibration: true,
        autoCancel: true,
      ),
      iOS: DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
      ),
    );

    await _plugin.cancel(id: _dailyReminderId);
    final mode = await _resolveScheduleMode();
    try {
      await _plugin.zonedSchedule(
        id: _dailyReminderId,
        title: payload.title,
        body: payload.body,
        scheduledDate: scheduled,
        notificationDetails: details,
        androidScheduleMode: mode,
        matchDateTimeComponents: DateTimeComponents.time,
      );
    } on PlatformException catch (e) {
      if (e.code == 'exact_alarms_not_permitted') {
        await _plugin.zonedSchedule(
          id: _dailyReminderId,
          title: payload.title,
          body: payload.body,
          scheduledDate: scheduled,
          notificationDetails: details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          matchDateTimeComponents: DateTimeComponents.time,
        );
      } else {
        rethrow;
      }
    }
  }

  /// Restores the daily alarm silently on app startup if previously enabled.
  Future<void> restoreIfEnabled({
    required bool enabled,
    required TimeOfDay time,
    required NeutralReminderPayload payload,
  }) async {
    if (kIsWeb || !enabled) return;
    try {
      await _ensureInitialized();
      await _scheduleDaily(time, payload);
    } catch (e) {
      debugPrint('Wonder Junction restore reminder note: $e');
    }
  }

  @override
  Future<bool> requestPermissionAndSchedule({
    required TimeOfDay time,
    required NeutralReminderPayload payload,
  }) async {
    if (kIsWeb) return true;
    try {
      await _ensureInitialized();
      final granted = await _requestPermissions(requestExactAlarms: true);
      if (!granted) return false;
      await _scheduleDaily(time, payload);
      return true;
    } catch (e) {
      debugPrint('Wonder Junction schedule reminder error: $e');
      return false;
    }
  }

  @override
  Future<void> cancelAll() async {
    if (kIsWeb) return;
    try {
      await _ensureInitialized();
      await _plugin.cancel(id: _dailyReminderId);
    } catch (e) {
      debugPrint('Wonder Junction cancel reminder note: $e');
    }
  }
}
