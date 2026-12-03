import '../../onboarding/first_journey/route_lane.dart';
import 'stage_config.dart';

/// Recorded outcome for a single played level, used for stage readiness.
class LevelOutcomeRecord {
  const LevelOutcomeRecord({
    required this.levelId,
    required this.stageId,
    required this.completed,
    this.curiosityTapped = false,
    this.reflectionCompleted = false,
    this.bibleContextExpanded = false,
    this.interestTags = const [],
    required this.recordedAt,
  });

  final String levelId;
  final String stageId;
  final bool completed;
  final bool curiosityTapped;
  final bool reflectionCompleted;
  final bool bibleContextExpanded;
  final List<String> interestTags;
  final DateTime recordedAt;

  Map<String, dynamic> toJson() => {
        'levelId': levelId,
        'stageId': stageId,
        'completed': completed,
        'curiosityTapped': curiosityTapped,
        'reflectionCompleted': reflectionCompleted,
        'bibleContextExpanded': bibleContextExpanded,
        'interestTags': interestTags,
        'recordedAt': recordedAt.toIso8601String(),
      };

  factory LevelOutcomeRecord.fromJson(Map<String, dynamic> json) {
    return LevelOutcomeRecord(
      levelId: json['levelId'] as String? ?? '',
      stageId: json['stageId'] as String? ?? 'arrivals',
      completed: json['completed'] as bool? ?? false,
      curiosityTapped: json['curiosityTapped'] as bool? ?? false,
      reflectionCompleted: json['reflectionCompleted'] as bool? ?? false,
      bibleContextExpanded: json['bibleContextExpanded'] as bool? ?? false,
      interestTags: (json['interestTags'] as List<dynamic>? ?? const [])
          .map((e) => e as String)
          .toList(),
      recordedAt: DateTime.tryParse(json['recordedAt'] as String? ?? '') ??
          DateTime.now().toUtc(),
    );
  }
}

class StageReadiness {
  const StageReadiness({
    required this.stageId,
    required this.levelsPlayed,
    required this.minLevels,
    required this.completionRate,
    required this.curiosityRate,
    required this.reflectionRate,
    required this.readinessScore,
    required this.shouldOpenNext,
  });

  final String stageId;
  final int levelsPlayed;
  final int minLevels;
  final double completionRate;
  final double curiosityRate;
  final double reflectionRate;
  final double readinessScore;
  final bool shouldOpenNext;
}

/// Readiness & continuous lane adaptation per `references/onboarding-routing.md` §5–6.
abstract final class ProgressionService {
  static const double readinessThreshold = 0.65;
  static const int windowSize = 5;
  static const double emaAlpha = 0.3;

  /// Computes stage readiness over the last 5 levels played in [stage].
  static StageReadiness evaluateStage({
    required StageConfig stage,
    required int levelsPlayedInStage,
    required List<LevelOutcomeRecord> recentOutcomes,
  }) {
    if (recentOutcomes.isEmpty) {
      return StageReadiness(
        stageId: stage.id,
        levelsPlayed: levelsPlayedInStage,
        minLevels: stage.minLevels,
        completionRate: 0.0,
        curiosityRate: 0.0,
        reflectionRate: 0.0,
        readinessScore: 0.0,
        shouldOpenNext: false,
      );
    }

    final window = recentOutcomes.length <= windowSize
        ? recentOutcomes
        : recentOutcomes.sublist(recentOutcomes.length - windowSize);
    final n = window.length;

    final completionRate =
        window.where((r) => r.completed).length / n;
    final curiosityRate =
        window.where((r) => r.curiosityTapped).length / n;
    final reflectionRate =
        window.where((r) => r.reflectionCompleted).length / n;

    final score = (0.5 * completionRate) +
        (0.3 * curiosityRate) +
        (0.2 * reflectionRate);

    // Home Station (`minLevels == 0`) is the final stage; no next line to open.
    final canAdvance = stage.minLevels > 0 &&
        score >= readinessThreshold &&
        levelsPlayedInStage >= stage.minLevels;

    return StageReadiness(
      stageId: stage.id,
      levelsPlayed: levelsPlayedInStage,
      minLevels: stage.minLevels,
      completionRate: completionRate,
      curiosityRate: curiosityRate,
      reflectionRate: reflectionRate,
      readinessScore: score,
      shouldOpenNext: canAdvance,
    );
  }

  /// Exponential moving average update (alpha = 0.3) for level interest tags.
  static Map<String, double> updateInterestsEma({
    required Map<String, double> current,
    required List<String> tags,
    required bool curiosityTapped,
  }) {
    final next = Map<String, double>.from(current);
    final signal = curiosityTapped ? 1.0 : 0.25;
    for (final tag in tags) {
      final prev = next[tag] ?? 0.0;
      next[tag] = (1.0 - emaAlpha) * prev + emaAlpha * signal;
    }
    return next;
  }

  /// Behavioral re-routing at stage transitions (`+0.25 B` per Bible expand,
  /// `+0.25 O` per curiosity tap).
  static RouteResult adaptLaneFromHistory({
    required Signals baseSignals,
    required List<LevelOutcomeRecord> allOutcomes,
  }) {
    final adjusted = Signals(
      t: baseSignals.t,
      p: baseSignals.p,
      b: baseSignals.b,
      o: baseSignals.o,
      k: baseSignals.k,
      interests: Map<String, double>.from(baseSignals.interests),
    );

    for (final outcome in allOutcomes) {
      if (outcome.bibleContextExpanded) adjusted.b += 0.25;
      if (outcome.curiosityTapped) adjusted.o += 0.25;
      if (outcome.curiosityTapped && outcome.interestTags.isNotEmpty) {
        final updated = updateInterestsEma(
          current: adjusted.interests,
          tags: outcome.interestTags,
          curiosityTapped: true,
        );
        adjusted.interests
          ..clear()
          ..addAll(updated);
      }
    }

    return routeLane(adjusted);
  }
}
