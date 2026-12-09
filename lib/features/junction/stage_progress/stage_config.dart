import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme.dart';
import '../../levels/level_models.dart';
import '../../onboarding/first_journey/route_lane.dart';

enum StagePalette {
  bright('bright'),
  sunrise('sunrise'),
  lantern('lantern'),
  water('water'),
  gold('gold');

  const StagePalette(this.id);
  final String id;

  static StagePalette fromId(String? id) {
    return StagePalette.values.firstWhere(
      (p) => p.id == id,
      orElse: () => StagePalette.bright,
    );
  }

  /// Glow accent color per `references/visual-style.md` §3.
  Color get glowColor => switch (this) {
        StagePalette.bright => WjColors.bgGlow,
        StagePalette.sunrise => WjColors.stageSunrise,
        StagePalette.lantern => const Color(0xFFFFE58A),
        StagePalette.water => WjColors.stageWater,
        StagePalette.gold => WjColors.stageGold,
      };

  Color get nodeAccent => switch (this) {
        StagePalette.bright => WjColors.figureLight,
        StagePalette.sunrise => WjColors.stageSunrise,
        StagePalette.lantern => WjColors.accentWarm,
        StagePalette.water => WjColors.stageWater,
        StagePalette.gold => WjColors.stageGold,
      };
}

class StageHandoff {
  const StageHandoff({required this.app, required this.storeUrl});

  final String app;
  final String storeUrl;

  factory StageHandoff.fromJson(Map<String, dynamic> json) {
    return StageHandoff(
      app: json['app'] as String? ?? 'Keepers of the Kingdom',
      storeUrl: json['storeUrl'] as String? ?? 'TBD',
    );
  }
}

/// Stage metadata loaded from `assets/content/stages.json`.
///
/// Never expose [internal] in player-facing UI.
class StageConfig {
  const StageConfig({
    required this.id,
    required this.internal,
    required this.name,
    required this.minLevels,
    required this.palette,
    this.handoff,
  });

  final String id;
  final String internal;
  final String name;
  final int minLevels;
  final StagePalette palette;
  final StageHandoff? handoff;

  factory StageConfig.fromJson(Map<String, dynamic> json) {
    final handoffJson = json['handoff'] as Map<String, dynamic>?;
    return StageConfig(
      id: json['id'] as String,
      internal: json['internal'] as String? ?? '',
      name: json['name'] as String,
      minLevels: (json['minLevels'] as num?)?.toInt() ?? 0,
      palette: StagePalette.fromId(json['palette'] as String?),
      handoff: handoffJson == null ? null : StageHandoff.fromJson(handoffJson),
    );
  }
}

/// Abstract repository contract from `references/flutter-architecture.md` §4.
abstract class ContentRepository {
  Future<List<StageConfig>> allStages();
  Future<StageConfig> stage(String id);
  Future<List<LevelSpec>> levels(
    String stageId, {
    Lane? lane,
    List<String> topInterests = const [],
  });
}

class AssetContentRepository implements ContentRepository {
  AssetContentRepository({
    AssetBundle? bundle,
    List<StageConfig>? preloadedStages,
    Map<String, List<LevelSpec>>? preloadedLevels,
  })  : _bundle = bundle ?? rootBundle,
        _cachedStages = preloadedStages,
        _cachedLevels = preloadedLevels != null
            ? Map<String, List<LevelSpec>>.from(preloadedLevels)
            : {};

  final AssetBundle _bundle;
  List<StageConfig>? _cachedStages;
  final Map<String, List<LevelSpec>> _cachedLevels;

  @override
  Future<List<StageConfig>> allStages() async {
    if (_cachedStages != null) return _cachedStages!;
    final raw = await _bundle.loadString('assets/content/stages.json');
    final decoded = jsonDecode(raw) as Map<String, dynamic>;
    final list = (decoded['stages'] as List<dynamic>)
        .map((e) => StageConfig.fromJson(e as Map<String, dynamic>))
        .toList();
    _cachedStages = List<StageConfig>.unmodifiable(list);
    return _cachedStages!;
  }

  @override
  Future<StageConfig> stage(String id) async {
    final stages = await allStages();
    return stages.firstWhere(
      (s) => s.id == id,
      orElse: () => stages.first,
    );
  }

  @override
  Future<List<LevelSpec>> levels(
    String stageId, {
    Lane? lane,
    List<String> topInterests = const [],
  }) async {
    var rawLevels = _cachedLevels[stageId];
    if (rawLevels == null) {
      final manifest = await AssetManifest.loadFromAssetBundle(_bundle);
      final paths = manifest
          .listAssets()
          .where(
            (p) =>
                p.startsWith('assets/content/levels/${stageId}_') &&
                p.endsWith('.json'),
          )
          .toList()
        ..sort();

      final loaded = <LevelSpec>[];
      for (final assetPath in paths) {
        final str = await _bundle.loadString(assetPath);
        loaded.add(
          LevelSpec.fromJson(jsonDecode(str) as Map<String, dynamic>),
        );
      }
      rawLevels = List<LevelSpec>.unmodifiable(loaded);
      _cachedLevels[stageId] = rawLevels;
    }

    final filtered = rawLevels.where((l) => l.supportsLane(lane)).toList();
    if (topInterests.isEmpty && lane == null) return filtered;

    // Score each walk by First Journey interests + lane affinity while keeping
    // stable order for ties so every player starts with walks that fit them.
    int scoreFor(LevelSpec lvl) {
      var score = 0;
      for (var i = 0; i < topInterests.length; i++) {
        if (lvl.interestTags.contains(topInterests[i])) {
          score += (topInterests.length - i) * 10;
        }
      }
      if (lane != null && (stageId == 'arrivals' || stageId == 'crossroads')) {
        final ref = lvl.reflection.verse?.ref ?? '';
        final isWisdomBook = ref.startsWith('Proverbs') ||
            ref.startsWith('Ecclesiastes') ||
            ref.startsWith('James');
        switch (lane) {
          case Lane.meaning:
            if (lvl.reflection.attribution == 'wise_saying') score += 4;
            if (isWisdomBook) score += 3;
            if (lvl.interestTags.contains('truth') ||
                lvl.interestTags.contains('growth') ||
                lvl.interestTags.contains('suffering')) {
              score += 2;
            }
            if (lvl.interestTags.contains('god') &&
                !topInterests.contains('god')) {
              score -= 2;
            }
          case Lane.godCurious:
            if (lvl.interestTags.contains('honesty') ||
                lvl.interestTags.contains('forgiveness') ||
                lvl.interestTags.contains('god')) {
              score += 3;
            }
            if (lvl.variants.containsKey('god_curious')) score += 2;
          case Lane.churchFamiliar:
          case Lane.practicing:
            if (lvl.reflection.attribution == 'good_book' ||
                lvl.reflection.attribution == 'scripture') {
              score += 3;
            }
            if (lvl.interestTags.contains('forgiveness') ||
                lvl.interestTags.contains('truth') ||
                lvl.interestTags.contains('afterlife')) {
              score += 2;
            }
          case Lane.commonGround:
            break;
        }
      }
      return score;
    }

    final indexed = filtered.asMap().entries.toList()
      ..sort((a, b) {
        final diff = scoreFor(b.value).compareTo(scoreFor(a.value));
        return diff != 0 ? diff : a.key.compareTo(b.key);
      });
    return indexed.map((e) => e.value).toList(growable: false);
  }
}

final preloadedStagesProvider = Provider<List<StageConfig>?>((ref) => null);
final preloadedLevelsProvider =
    Provider<Map<String, List<LevelSpec>>?>((ref) => null);

final contentRepositoryProvider = Provider<ContentRepository>((ref) {
  return AssetContentRepository(
    preloadedStages: ref.watch(preloadedStagesProvider),
    preloadedLevels: ref.watch(preloadedLevelsProvider),
  );
});

final stagesCatalogProvider = FutureProvider<List<StageConfig>>((ref) {
  return ref.watch(contentRepositoryProvider).allStages();
});
