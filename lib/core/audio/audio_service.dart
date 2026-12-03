import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../haptics/haptics_service.dart';
import '../storage/app_prefs.dart';

enum WjSfx {
  tap('tap'),
  pick('pick'),
  correct('correct'),
  gentle('gentle'),
  pull('pull'),
  join('join'),
  levelComplete('level_complete'),
  streak('streak'),
  unlock('unlock');

  const WjSfx(this.fileStem);
  final String fileStem;

  String get assetPath => 'audio/$fileStem.${AudioService.preferredExtension}';
}

/// Calm C-major pentatonic audio service per `references/audio-spec.md`.
///
/// Plays looping ambient pad (`ambient_junction`) and pre-cached SFX
/// (`.ogg` on Android/Linux/Web, `.m4a` on Windows/iOS/macOS), ducks during
/// reflections, and pauses cleanly on app background.
class AudioService {
  static String get preferredExtension {
    if (kIsWeb) return 'ogg';
    switch (defaultTargetPlatform) {
      case TargetPlatform.windows:
      case TargetPlatform.iOS:
      case TargetPlatform.macOS:
        return 'm4a';
      case TargetPlatform.android:
      case TargetPlatform.linux:
      case TargetPlatform.fuchsia:
        return 'ogg';
    }
  }
  AudioService({
    required this._prefs,
    required this._haptics,
    this._enablePlatformAudio = true,
  });

  static const double _normalMusicVolume = 0.35;
  static const double _duckedMusicVolume = 0.15;

  final AppPrefs _prefs;
  final HapticsService _haptics;
  final bool _enablePlatformAudio;

  AudioPlayer? _music;
  final Map<WjSfx, AudioPlayer> _sfxPlayers = {};
  bool _initialized = false;
  bool _musicPlaying = false;
  bool _ducked = false;
  Timer? _fadeTimer;

  bool get sfxOn => _prefs.sfxEnabled && !_prefs.quietMode;
  bool get musicOn => _prefs.musicEnabled && !_prefs.quietMode;
  bool get quietMode => _prefs.quietMode;

  Future<void> init() async {
    if (_initialized || !_enablePlatformAudio) {
      _initialized = true;
      return;
    }
    _initialized = true;

    try {
      await AudioPlayer.global.setAudioContext(
        AudioContext(
          android: const AudioContextAndroid(
            isSpeakerphoneOn: false,
            stayAwake: false,
            contentType: AndroidContentType.music,
            usageType: AndroidUsageType.game,
            audioFocus: AndroidAudioFocus.gainTransientMayDuck,
          ),
          iOS: AudioContextIOS(
            category: AVAudioSessionCategory.ambient,
          ),
        ),
      );

      final music = AudioPlayer(playerId: 'wj_ambient');
      await music.setReleaseMode(ReleaseMode.loop);
      await music.setSource(
        AssetSource('audio/ambient_junction.${AudioService.preferredExtension}'),
      );
      await music.setVolume(_normalMusicVolume);
      _music = music;

      for (final sfx in WjSfx.values) {
        final player = AudioPlayer(playerId: 'wj_sfx_${sfx.fileStem}');
        await player.setReleaseMode(ReleaseMode.stop);
        await player.setSource(AssetSource(sfx.assetPath));
        _sfxPlayers[sfx] = player;
      }
    } catch (e) {
      debugPrint('AudioService init skipped/degraded: $e');
    }
  }

  Future<void> startMusic() async {
    if (!musicOn || _music == null) return;
    try {
      await _music!.setVolume(0.0);
      await _music!.resume();
      _musicPlaying = true;
      _fadeMusicTo(_targetMusicVolume, durationMs: 1000);
    } catch (e) {
      debugPrint('AudioService startMusic error: $e');
    }
  }

  Future<void> pauseMusic() async {
    _fadeTimer?.cancel();
    if (_music == null || !_musicPlaying) return;
    try {
      await _music!.pause();
      _musicPlaying = false;
    } catch (e) {
      debugPrint('AudioService pauseMusic error: $e');
    }
  }

  Future<void> resumeMusic() async {
    if (!musicOn || _music == null || _musicPlaying) return;
    await startMusic();
  }

  Future<void> duck(bool on) async {
    _ducked = on;
    if (_music == null || !musicOn) return;
    _fadeMusicTo(_targetMusicVolume, durationMs: 400);
  }

  Future<void> play(WjSfx sfx) async {
    if (sfx == WjSfx.correct || sfx == WjSfx.join) {
      unawaited(_haptics.light());
    }
    if (!sfxOn) return;
    final player = _sfxPlayers[sfx];
    if (player == null) return;
    try {
      await player.stop();
      await player.play(AssetSource(sfx.assetPath));
    } catch (e) {
      debugPrint('AudioService play($sfx) error: $e');
    }
  }

  Future<void> syncWithPrefs() async {
    if (musicOn) {
      if (!_musicPlaying) {
        await startMusic();
      } else {
        _fadeMusicTo(_targetMusicVolume, durationMs: 300);
      }
    } else {
      await pauseMusic();
    }
  }

  double get _targetMusicVolume =>
      _ducked ? _duckedMusicVolume : _normalMusicVolume;

  void _fadeMusicTo(double target, {required int durationMs}) {
    _fadeTimer?.cancel();
    final music = _music;
    if (music == null) return;
    const steps = 10;
    final interval = Duration(milliseconds: (durationMs / steps).round());
    var step = 0;
    _fadeTimer = Timer.periodic(interval, (timer) {
      step++;
      final t = (step / steps).clamp(0.0, 1.0);
      unawaited(music.setVolume(target * t));
      if (step >= steps) {
        timer.cancel();
      }
    });
  }

  Future<void> dispose() async {
    _fadeTimer?.cancel();
    await _music?.dispose();
    for (final p in _sfxPlayers.values) {
      await p.dispose();
    }
    _sfxPlayers.clear();
  }
}

@immutable
class AudioSettingsState {
  const AudioSettingsState({
    required this.sfxEnabled,
    required this.musicEnabled,
    required this.hapticsEnabled,
    required this.quietMode,
  });

  final bool sfxEnabled;
  final bool musicEnabled;
  final bool hapticsEnabled;
  final bool quietMode;

  AudioSettingsState copyWith({
    bool? sfxEnabled,
    bool? musicEnabled,
    bool? hapticsEnabled,
    bool? quietMode,
  }) {
    return AudioSettingsState(
      sfxEnabled: sfxEnabled ?? this.sfxEnabled,
      musicEnabled: musicEnabled ?? this.musicEnabled,
      hapticsEnabled: hapticsEnabled ?? this.hapticsEnabled,
      quietMode: quietMode ?? this.quietMode,
    );
  }
}

class AudioSettingsNotifier extends Notifier<AudioSettingsState> {
  @override
  AudioSettingsState build() {
    final prefs = ref.watch(appPrefsProvider);
    return AudioSettingsState(
      sfxEnabled: prefs.sfxEnabled,
      musicEnabled: prefs.musicEnabled,
      hapticsEnabled: prefs.hapticsEnabled,
      quietMode: prefs.quietMode,
    );
  }

  Future<void> setSfxEnabled(bool value) async {
    await ref.read(appPrefsProvider).setSfxEnabled(value);
    state = state.copyWith(sfxEnabled: value);
  }

  Future<void> setMusicEnabled(bool value) async {
    await ref.read(appPrefsProvider).setMusicEnabled(value);
    state = state.copyWith(musicEnabled: value);
    await ref.read(audioServiceProvider).syncWithPrefs();
  }

  Future<void> setHapticsEnabled(bool value) async {
    await ref.read(appPrefsProvider).setHapticsEnabled(value);
    state = state.copyWith(hapticsEnabled: value);
  }

  Future<void> setQuietMode(bool value) async {
    await ref.read(appPrefsProvider).setQuietMode(value);
    state = state.copyWith(quietMode: value);
    await ref.read(audioServiceProvider).syncWithPrefs();
  }
}

final audioServiceProvider = Provider<AudioService>((ref) {
  final service = AudioService(
    prefs: ref.watch(appPrefsProvider),
    haptics: ref.watch(hapticsServiceProvider),
  );
  ref.onDispose(service.dispose);
  return service;
});

final audioSettingsProvider =
    NotifierProvider<AudioSettingsNotifier, AudioSettingsState>(
  AudioSettingsNotifier.new,
);
