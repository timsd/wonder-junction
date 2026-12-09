import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/daily/streak_service.dart';
import '../../features/junction/stage_progress/progression_service.dart';
import '../../features/junction/stage_progress/stage_config.dart';
import '../../features/onboarding/first_journey/route_lane.dart';
import 'app_prefs.dart';

/// Local-only player profile per `references/flutter-architecture.md` §5.
///
/// Inferred `lane` and `interests` stay strictly on device by default and are
/// never surfaced in the UI or transmitted without explicit consent.
class LocalProfile {
  const LocalProfile({
    required this.id,
    required this.lane,
    required this.confidence,
    required this.interests,
    required this.signals,
    required this.stageId,
    required this.unlockedStages,
    required this.levelsPlayed,
    required this.recentOutcomes,
    required this.personalizationConsentAt,
    this.streak = const StreakState(),
    this.newlyOpenedStageId,
    this.syncConsent = false,
    this.contactConsent = false,
    this.contactWithdrawnAt,
    this.surrenderedAt,
  });

  final String id;
  final Lane lane;
  final double confidence;
  final Map<String, double> interests;
  final Signals signals;
  final String stageId;
  final List<String> unlockedStages;
  final Map<String, int> levelsPlayed;
  final Map<String, List<LevelOutcomeRecord>> recentOutcomes;
  final DateTime personalizationConsentAt;
  final StreakState streak;
  final String? newlyOpenedStageId;
  final bool syncConsent;
  final bool contactConsent;
  final DateTime? contactWithdrawnAt;
  final DateTime? surrenderedAt;

  int get totalLevelsCompleted =>
      levelsPlayed.values.fold<int>(0, (sum, n) => sum + n);

  bool isStageUnlocked(String id) => unlockedStages.contains(id);

  LocalProfile copyWith({
    Lane? lane,
    double? confidence,
    Map<String, double>? interests,
    Signals? signals,
    String? stageId,
    List<String>? unlockedStages,
    Map<String, int>? levelsPlayed,
    Map<String, List<LevelOutcomeRecord>>? recentOutcomes,
    StreakState? streak,
    String? newlyOpenedStageId,
    bool clearNewlyOpened = false,
    bool? syncConsent,
    bool? contactConsent,
    DateTime? contactWithdrawnAt,
    DateTime? surrenderedAt,
  }) {
    return LocalProfile(
      id: id,
      lane: lane ?? this.lane,
      confidence: confidence ?? this.confidence,
      interests: interests ?? this.interests,
      signals: signals ?? this.signals,
      stageId: stageId ?? this.stageId,
      unlockedStages: unlockedStages ?? this.unlockedStages,
      levelsPlayed: levelsPlayed ?? this.levelsPlayed,
      recentOutcomes: recentOutcomes ?? this.recentOutcomes,
      personalizationConsentAt: personalizationConsentAt,
      streak: streak ?? this.streak,
      newlyOpenedStageId: clearNewlyOpened
          ? null
          : (newlyOpenedStageId ?? this.newlyOpenedStageId),
      syncConsent: syncConsent ?? this.syncConsent,
      contactConsent: contactConsent ?? this.contactConsent,
      contactWithdrawnAt: contactWithdrawnAt ?? this.contactWithdrawnAt,
      surrenderedAt: surrenderedAt ?? this.surrenderedAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'lane': lane.id,
        'confidence': confidence,
        'interests': interests,
        'signals': signals.toJson(),
        'stageId': stageId,
        'unlockedStages': unlockedStages,
        'levelsPlayed': levelsPlayed,
        'recentOutcomes': recentOutcomes.map(
          (k, list) => MapEntry(k, list.map((e) => e.toJson()).toList()),
        ),
        'personalizationConsentAt': personalizationConsentAt.toIso8601String(),
        'streak': streak.toJson(),
        'newlyOpenedStageId': newlyOpenedStageId,
        'syncConsent': syncConsent,
        'contactConsent': contactConsent,
        'contactWithdrawnAt': contactWithdrawnAt?.toIso8601String(),
        'surrenderedAt': surrenderedAt?.toIso8601String(),
      };

  factory LocalProfile.fromJson(Map<String, dynamic> json) {
    final rawLevels =
        json['levelsPlayed'] as Map<String, dynamic>? ?? const {};
    final rawInterests = json['interests'] as Map<String, dynamic>? ?? const {};
    final rawUnlocked =
        (json['unlockedStages'] as List<dynamic>?)?.cast<String>() ??
            const ['arrivals'];
    final rawOutcomes =
        json['recentOutcomes'] as Map<String, dynamic>? ?? const {};

    return LocalProfile(
      id: json['id'] as String,
      lane: Lane.fromId(json['lane'] as String?),
      confidence: (json['confidence'] as num?)?.toDouble() ?? 0.0,
      interests: rawInterests.map((k, v) => MapEntry(k, (v as num).toDouble())),
      signals: Signals.fromJson(json['signals'] as Map<String, dynamic>?),
      stageId: json['stageId'] as String? ?? 'arrivals',
      unlockedStages: rawUnlocked.isEmpty ? const ['arrivals'] : rawUnlocked,
      levelsPlayed: rawLevels.map((k, v) => MapEntry(k, (v as num).toInt())),
      recentOutcomes: rawOutcomes.map(
        (k, v) => MapEntry(
          k,
          (v as List<dynamic>)
              .map((e) =>
                  LevelOutcomeRecord.fromJson(e as Map<String, dynamic>))
              .toList(),
        ),
      ),
      personalizationConsentAt:
          DateTime.tryParse(json['personalizationConsentAt'] as String? ?? '') ??
              DateTime.now().toUtc(),
      streak: StreakState.fromJson(json['streak'] as Map<String, dynamic>?),
      newlyOpenedStageId: json['newlyOpenedStageId'] as String?,
      syncConsent: json['syncConsent'] as bool? ?? false,
      contactConsent: json['contactConsent'] as bool? ?? false,
      contactWithdrawnAt:
          DateTime.tryParse(json['contactWithdrawnAt'] as String? ?? ''),
      surrenderedAt:
          DateTime.tryParse(json['surrenderedAt'] as String? ?? ''),
    );
  }
}

class ProfileRepository {
  ProfileRepository(this._prefs);

  static const String _profileKey = 'wj.local_profile_v1';
  final AppPrefs _prefs;

  LocalProfile? load() {
    final raw = _prefs.getString(_profileKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      return LocalProfile.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  Future<void> save(LocalProfile profile) async {
    await _prefs.setString(_profileKey, jsonEncode(profile.toJson()));
  }

  Future<void> clear() async {
    await _prefs.remove(_profileKey);
  }

  static String generateLocalId() {
    final rng = math.Random.secure();
    final bytes = List<int>.generate(16, (_) => rng.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    String hex(int i) => bytes[i].toRadixString(16).padLeft(2, '0');
    return '${hex(0)}${hex(1)}${hex(2)}${hex(3)}-${hex(4)}${hex(5)}-'
        '${hex(6)}${hex(7)}-${hex(8)}${hex(9)}-'
        '${hex(10)}${hex(11)}${hex(12)}${hex(13)}${hex(14)}${hex(15)}';
  }
}

final profileRepositoryProvider = Provider<ProfileRepository>((ref) {
  return ProfileRepository(ref.watch(appPrefsProvider));
});

class LocalProfileNotifier extends Notifier<LocalProfile?> {
  @override
  LocalProfile? build() {
    return ref.watch(profileRepositoryProvider).load();
  }

  Future<LocalProfile> saveOnboardingResult({
    required Signals signals,
    required RouteResult result,
  }) async {
    final profile = LocalProfile(
      id: state?.id ?? ProfileRepository.generateLocalId(),
      lane: result.lane,
      confidence: result.confidence,
      interests: Map<String, double>.from(signals.interests),
      signals: signals,
      stageId: state?.stageId ?? 'arrivals',
      unlockedStages: state?.unlockedStages ?? const ['arrivals'],
      levelsPlayed: state?.levelsPlayed ?? const {'arrivals': 0},
      recentOutcomes: state?.recentOutcomes ?? const {},
      streak: state?.streak ?? const StreakState(),
      personalizationConsentAt: DateTime.now().toUtc(),
    );
    await ref.read(profileRepositoryProvider).save(profile);
    await ref.read(appPrefsProvider).setHasCompletedFirstJourney(true);
    state = profile;
    return profile;
  }

  Future<void> selectStage(String stageId) async {
    final current = state;
    if (current == null || !current.isStageUnlocked(stageId)) return;
    final next = current.copyWith(stageId: stageId);
    await ref.read(profileRepositoryProvider).save(next);
    state = next;
  }

  Future<void> dismissNewLineBanner() async {
    final current = state;
    if (current == null || current.newlyOpenedStageId == null) return;
    final next = current.copyWith(clearNewlyOpened: true);
    await ref.read(profileRepositoryProvider).save(next);
    state = next;
  }

  /// Records a played level, updates EMA interests, evaluates stage readiness,
  /// and unlocks the next stage line if thresholds are met.
  Future<StageReadiness?> recordLevelOutcome({
    required LevelOutcomeRecord outcome,
    required List<StageConfig> stages,
  }) async {
    final current = state;
    if (current == null) return null;

    final stageIndex = stages.indexWhere((s) => s.id == outcome.stageId);
    if (stageIndex < 0) return null;
    final stage = stages[stageIndex];

    final nextPlayed = Map<String, int>.from(current.levelsPlayed);
    if (outcome.completed) {
      nextPlayed[stage.id] = (nextPlayed[stage.id] ?? 0) + 1;
    }

    final nextOutcomes = Map<String, List<LevelOutcomeRecord>>.from(
      current.recentOutcomes.map((k, v) => MapEntry(k, List.of(v))),
    );
    final stageList = nextOutcomes.putIfAbsent(stage.id, () => []);
    stageList.add(outcome);
    if (stageList.length > 20) {
      stageList.removeRange(0, stageList.length - 20);
    }

    final nextInterests = ProgressionService.updateInterestsEma(
      current: current.interests,
      tags: outcome.interestTags,
      curiosityTapped: outcome.curiosityTapped,
    );

    final readiness = ProgressionService.evaluateStage(
      stage: stage,
      levelsPlayedInStage: nextPlayed[stage.id] ?? 0,
      recentOutcomes: stageList,
    );

    final nextUnlocked = List<String>.from(current.unlockedStages);
    String? newlyOpened;
    Lane nextLane = current.lane;
    double nextConfidence = current.confidence;

    if (readiness.shouldOpenNext && stageIndex + 1 < stages.length) {
      final candidate = stages[stageIndex + 1];
      if (!nextUnlocked.contains(candidate.id)) {
        nextUnlocked.add(candidate.id);
        newlyOpened = candidate.id;
        final flatOutcomes =
            nextOutcomes.values.expand((e) => e).toList(growable: false);
        final adapted = ProgressionService.adaptLaneFromHistory(
          baseSignals: current.signals,
          allOutcomes: flatOutcomes,
        );
        nextLane = adapted.lane;
        nextConfidence = adapted.confidence;
      }
    }

    final updated = current.copyWith(
      lane: nextLane,
      confidence: nextConfidence,
      interests: nextInterests,
      unlockedStages: nextUnlocked,
      levelsPlayed: nextPlayed,
      recentOutcomes: nextOutcomes,
      newlyOpenedStageId: newlyOpened,
    );
    await ref.read(profileRepositoryProvider).save(updated);
    state = updated;
    return readiness;
  }

  Future<StreakUpdate?> recordDailyCompletion({DateTime? now}) async {
    final current = state;
    if (current == null) return null;
    final earlyStage =
        current.stageId == 'arrivals' || current.stageId == 'crossroads';
    final update = StreakService.recordCompletion(
      current.streak,
      now: now,
      neutralWording: earlyStage,
    );
    final next = current.copyWith(streak: update.state);
    await ref.read(profileRepositoryProvider).save(next);
    state = next;
    return update;
  }

  Future<void> changePath({
    Lane? lane,
    String? stageId,
  }) async {
    final current = state;
    if (current == null) return;
    final nextStage =
        (stageId != null && current.isStageUnlocked(stageId))
            ? stageId
            : current.stageId;
    final next = current.copyWith(
      lane: lane ?? current.lane,
      confidence: lane != null ? 1.0 : current.confidence,
      stageId: nextStage,
    );
    await ref.read(profileRepositoryProvider).save(next);
    state = next;
  }

  Future<void> recordPersonalSurrender({DateTime? now}) async {
    final current = state;
    if (current == null) return;
    final next = current.copyWith(
      surrenderedAt: (now ?? DateTime.now()).toUtc(),
    );
    await ref.read(profileRepositoryProvider).save(next);
    state = next;
  }

  Future<void> stopContactingMe() async {
    final current = state;
    if (current == null) return;
    final next = current.copyWith(
      contactConsent: false,
      syncConsent: false,
      contactWithdrawnAt: DateTime.now().toUtc(),
    );
    await ref.read(profileRepositoryProvider).save(next);
    state = next;
  }

  Future<void> deleteProfile() async {
    await ref.read(profileRepositoryProvider).clear();
    await ref.read(appPrefsProvider).clearAllForDeletion();
    state = null;
  }
}

final localProfileProvider =
    NotifierProvider<LocalProfileNotifier, LocalProfile?>(
  LocalProfileNotifier.new,
);
