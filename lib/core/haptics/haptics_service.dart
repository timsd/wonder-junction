import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../storage/app_prefs.dart';

/// Light tactile feedback per `audio-spec.md` §5.
///
/// Light impact on `correct` and `join`; none on `gentle`.
class HapticsService {
  HapticsService(this._prefs);

  final AppPrefs _prefs;

  bool get _allowed => _prefs.hapticsEnabled && !_prefs.quietMode;

  Future<void> light() async {
    if (!_allowed) return;
    await HapticFeedback.lightImpact();
  }

  Future<void> selection() async {
    if (!_allowed) return;
    await HapticFeedback.selectionClick();
  }
}

final hapticsServiceProvider = Provider<HapticsService>((ref) {
  return HapticsService(ref.watch(appPrefsProvider));
});
