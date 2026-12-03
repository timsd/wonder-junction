import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Resolved verse model (`references/flutter-architecture.md` §4).
class Verse {
  const Verse({
    required this.ref,
    required this.text,
    required this.translation,
    required this.attribution,
  });

  final String ref;
  final String text;
  final String translation;
  final String attribution;
}

/// All verse text in the app resolves through this interface.
abstract class BibleProvider {
  Future<Verse> getVerse(String reference, {String translation = 'NKJV'});

  /// Parses `{{NKJV:Philippians 4:6-7}}` placeholders and resolves them.
  Future<Verse> resolveTextKey(String textKey, {String fallbackTranslation = 'NKJV'}) {
    final match = RegExp(r'^\{\{([A-Za-z0-9]+):(.+)\}\}$').firstMatch(textKey.trim());
    if (match != null) {
      return getVerse(match.group(2)!.trim(), translation: match.group(1)!.trim());
    }
    return getVerse(textKey.trim(), translation: fallbackTranslation);
  }
}

class BibleCorpus {
  const BibleCorpus({
    required this.attributions,
    required this.verses,
  });

  final Map<String, String> attributions;
  final Map<String, Map<String, String>> verses;

  factory BibleCorpus.fromJson(Map<String, dynamic> json) {
    final rawAttr = json['attributions'] as Map<String, dynamic>? ?? const {};
    final rawVerses = json['verses'] as Map<String, dynamic>? ?? const {};
    return BibleCorpus(
      attributions: rawAttr.map((k, v) => MapEntry(k, v as String)),
      verses: rawVerses.map(
        (ref, map) => MapEntry(
          ref,
          (map as Map<String, dynamic>).map((t, txt) => MapEntry(t, txt as String)),
        ),
      ),
    );
  }

  static Future<BibleCorpus> loadFromAssets([AssetBundle? bundle]) async {
    final raw =
        await (bundle ?? rootBundle).loadString('assets/content/bible_verses.json');
    return BibleCorpus.fromJson(jsonDecode(raw) as Map<String, dynamic>);
  }
}

class AssetBibleProvider extends BibleProvider {
  AssetBibleProvider({
    AssetBundle? bundle,
    BibleCorpus? preloadedCorpus,
  })  : _bundle = bundle ?? rootBundle,
        _corpus = preloadedCorpus;

  final AssetBundle _bundle;
  BibleCorpus? _corpus;

  Future<BibleCorpus> _ensureCorpus() async {
    return _corpus ??= await BibleCorpus.loadFromAssets(_bundle);
  }

  @override
  Future<Verse> getVerse(String reference, {String translation = 'NKJV'}) async {
    final corpus = await _ensureCorpus();
    final translations = corpus.verses[reference];
    if (translations == null) {
      return Verse(
        ref: reference,
        text: '',
        translation: translation,
        attribution: corpus.attributions[translation] ?? '',
      );
    }
    final chosenTranslation =
        translations.containsKey(translation) ? translation : translations.keys.first;
    return Verse(
      ref: reference,
      text: translations[chosenTranslation] ?? '',
      translation: chosenTranslation,
      attribution: corpus.attributions[chosenTranslation] ?? '',
    );
  }
}

final preloadedBibleCorpusProvider = Provider<BibleCorpus?>((ref) => null);

final bibleProvider = Provider<BibleProvider>((ref) {
  return AssetBibleProvider(
    preloadedCorpus: ref.watch(preloadedBibleCorpusProvider),
  );
});
