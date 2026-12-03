import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/audio/audio_service.dart';
import 'puzzle_models.dart';

/// Coordinates sound, gentle misses, hints, and completion for any [PuzzleEngine].
///
/// Mirrors `references/flutter-architecture.md` §4 & §6:
/// - Wrong moves play `gentle.ogg` and show a kind nudge (no red, no fail state).
/// - After 3 misses (configurable), automatically offers a hint.
class PuzzleController extends ChangeNotifier {
  PuzzleController({
    required this._audio,
    required this._onFinished,
    this.hintAfterMisses = 3,
    this._onHintRequested,
  }) : _startedAt = DateTime.now();

  final AudioService _audio;
  final void Function(PuzzleResult result) _onFinished;
  final int hintAfterMisses;
  VoidCallback? _onHintRequested;

  final DateTime _startedAt;
  int _misses = 0;
  int _hintsUsed = 0;
  int _curiosityTaps = 0;
  bool _completed = false;
  String? _nudgeMessage;
  bool _hintSuggested = false;

  int get misses => _misses;
  int get hintsUsed => _hintsUsed;
  int get curiosityTaps => _curiosityTaps;
  bool get completed => _completed;
  String? get nudgeMessage => _nudgeMessage;
  bool get hintSuggested => _hintSuggested;

  void registerHintHandler(VoidCallback handler) {
    _onHintRequested = handler;
  }

  void playPick() {
    unawaited(_audio.play(WjSfx.pick));
  }

  void playPull() {
    unawaited(_audio.play(WjSfx.pull));
  }

  void playJoin() {
    unawaited(_audio.play(WjSfx.join));
  }

  void clearNudge() {
    if (_nudgeMessage == null) return;
    _nudgeMessage = null;
    notifyListeners();
  }

  void onCorrect({String? message}) {
    unawaited(_audio.play(WjSfx.correct));
    _nudgeMessage = message;
    notifyListeners();
  }

  void onGentleMiss({String? nudge}) {
    unawaited(_audio.play(WjSfx.gentle));
    _misses++;
    _nudgeMessage = nudge ?? 'Not quite there yet — take your time.';
    if (_misses >= hintAfterMisses) {
      _hintSuggested = true;
    }
    notifyListeners();
  }

  void recordCuriosityTap() {
    _curiosityTaps++;
  }

  void hint() {
    if (_completed) return;
    _hintsUsed++;
    _hintSuggested = false;
    _nudgeMessage = null;
    unawaited(_audio.play(WjSfx.tap));
    _onHintRequested?.call();
    notifyListeners();
  }

  void skip() {
    if (_completed) return;
    _completed = true;
    unawaited(_audio.play(WjSfx.tap));
    _onFinished(
      PuzzleResult(
        correct: false,
        hintsUsed: _hintsUsed,
        durationMs: DateTime.now().difference(_startedAt).inMilliseconds,
        curiosityTaps: _curiosityTaps,
        skipped: true,
      ),
    );
  }

  void onComplete({bool correct = true}) {
    if (_completed) return;
    _completed = true;
    unawaited(_audio.play(WjSfx.levelComplete));
    _onFinished(
      PuzzleResult(
        correct: correct,
        hintsUsed: _hintsUsed,
        durationMs: DateTime.now().difference(_startedAt).inMilliseconds,
        curiosityTaps: _curiosityTaps,
      ),
    );
  }
}
