import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../levels/level_models.dart';

class DailyDevotionalRepository {
  DailyDevotionalRepository({
    AssetBundle? bundle,
    List<LevelSpec>? preloaded,
  })  : _bundle = bundle ?? rootBundle,
        _cached = preloaded;

  final AssetBundle _bundle;
  List<LevelSpec>? _cached;

  Future<List<LevelSpec>> loadAll() async {
    if (_cached != null) return _cached!;
    final raw = await _bundle.loadString('assets/content/daily_devotionals.json');
    final decoded = jsonDecode(raw) as Map<String, dynamic>;
    final list = (decoded['devotionals'] as List<dynamic>)
        .map((e) => LevelSpec.fromJson(e as Map<String, dynamic>))
        .toList();
    _cached = List<LevelSpec>.unmodifiable(list);
    return _cached!;
  }

  /// Deterministically picks today's devotional for [date].
  Future<LevelSpec> forDate(DateTime date) async {
    final all = await loadAll();
    final local = date.isUtc ? date.toLocal() : date;
    final dayNumber = DateTime(local.year, local.month, local.day)
        .difference(DateTime(local.year, 1, 1))
        .inDays;
    return all[dayNumber % all.length];
  }
}

final preloadedDailyDevotionalsProvider =
    Provider<List<LevelSpec>?>((ref) => null);

final dailyDevotionalRepositoryProvider =
    Provider<DailyDevotionalRepository>((ref) {
  return DailyDevotionalRepository(
    preloaded: ref.watch(preloadedDailyDevotionalsProvider),
  );
});
