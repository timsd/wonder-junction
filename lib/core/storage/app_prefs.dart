import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Local preference keys stored only on device.
abstract final class WjPrefKeys {
  static const hasSeenFullSplash = 'wj.has_seen_full_splash';
  static const hasCompletedFirstJourney = 'wj.has_completed_first_journey';
  static const sfxEnabled = 'wj.sfx_enabled';
  static const musicEnabled = 'wj.music_enabled';
  static const hapticsEnabled = 'wj.haptics_enabled';
  static const quietMode = 'wj.quiet_mode';
  static const reminderEnabled = 'wj.reminder_enabled';
  static const reminderHour = 'wj.reminder_hour';
  static const reminderMinute = 'wj.reminder_minute';
  static const reminderPrePromptShown = 'wj.reminder_pre_prompt_shown';
}

/// Persisted local preferences for M0+ (splash mode, sound, quiet mode).
class AppPrefs {
  AppPrefs(this._prefs);

  final SharedPreferences _prefs;

  bool get hasSeenFullSplash => _prefs.getBool(WjPrefKeys.hasSeenFullSplash) ?? false;
  Future<void> setHasSeenFullSplash(bool v) => _prefs.setBool(WjPrefKeys.hasSeenFullSplash, v);

  bool get hasCompletedFirstJourney =>
      _prefs.getBool(WjPrefKeys.hasCompletedFirstJourney) ?? false;
  Future<void> setHasCompletedFirstJourney(bool v) =>
      _prefs.setBool(WjPrefKeys.hasCompletedFirstJourney, v);

  bool get sfxEnabled => _prefs.getBool(WjPrefKeys.sfxEnabled) ?? true;
  Future<void> setSfxEnabled(bool v) => _prefs.setBool(WjPrefKeys.sfxEnabled, v);

  bool get musicEnabled => _prefs.getBool(WjPrefKeys.musicEnabled) ?? true;
  Future<void> setMusicEnabled(bool v) => _prefs.setBool(WjPrefKeys.musicEnabled, v);

  bool get hapticsEnabled => _prefs.getBool(WjPrefKeys.hapticsEnabled) ?? true;
  Future<void> setHapticsEnabled(bool v) => _prefs.setBool(WjPrefKeys.hapticsEnabled, v);

  bool get quietMode => _prefs.getBool(WjPrefKeys.quietMode) ?? false;
  Future<void> setQuietMode(bool v) => _prefs.setBool(WjPrefKeys.quietMode, v);

  bool get reminderEnabled => _prefs.getBool(WjPrefKeys.reminderEnabled) ?? false;
  Future<void> setReminderEnabled(bool v) =>
      _prefs.setBool(WjPrefKeys.reminderEnabled, v);

  int get reminderHour => _prefs.getInt(WjPrefKeys.reminderHour) ?? 8;
  Future<void> setReminderHour(int v) =>
      _prefs.setInt(WjPrefKeys.reminderHour, v);

  int get reminderMinute => _prefs.getInt(WjPrefKeys.reminderMinute) ?? 0;
  Future<void> setReminderMinute(int v) =>
      _prefs.setInt(WjPrefKeys.reminderMinute, v);

  bool get reminderPrePromptShown =>
      _prefs.getBool(WjPrefKeys.reminderPrePromptShown) ?? false;
  Future<void> setReminderPrePromptShown(bool v) =>
      _prefs.setBool(WjPrefKeys.reminderPrePromptShown, v);

  String? getString(String key) => _prefs.getString(key);
  Future<bool> setString(String key, String value) =>
      _prefs.setString(key, value);
  Future<bool> remove(String key) => _prefs.remove(key);

  Future<void> clearAllForDeletion() async {
    await _prefs.remove(WjPrefKeys.hasCompletedFirstJourney);
    await _prefs.remove(WjPrefKeys.reminderEnabled);
    await _prefs.remove(WjPrefKeys.reminderHour);
    await _prefs.remove(WjPrefKeys.reminderMinute);
    await _prefs.remove(WjPrefKeys.reminderPrePromptShown);
    await _prefs.remove('wj.followup_receipt_v1');
    await _prefs.remove('wj.sync_email');
    await _prefs.remove('wj.sync_user_id');
    await _prefs.remove('wj.last_synced_at');
  }
}

final sharedPreferencesProvider = Provider<SharedPreferences>((ref) {
  throw UnimplementedError('sharedPreferencesProvider must be overridden at startup.');
});

final appPrefsProvider = Provider<AppPrefs>((ref) {
  return AppPrefs(ref.watch(sharedPreferencesProvider));
});
