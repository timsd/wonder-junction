import 'dart:convert';

import 'package:flutter/services.dart';

enum OnboardingSceneType { choice, sortBaskets, pickStones }

class SignalDelta {
  const SignalDelta({
    this.t = 0,
    this.p = 0,
    this.b = 0,
    this.o = 0,
    this.k = 0,
    this.tag,
  });

  final double t;
  final double p;
  final double b;
  final double o;
  final double k;
  final String? tag;

  factory SignalDelta.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const SignalDelta();
    return SignalDelta(
      t: (json['t'] as num?)?.toDouble() ?? 0,
      p: (json['p'] as num?)?.toDouble() ?? 0,
      b: (json['b'] as num?)?.toDouble() ?? 0,
      o: (json['o'] as num?)?.toDouble() ?? 0,
      k: (json['k'] as num?)?.toDouble() ?? 0,
      tag: json['tag'] as String?,
    );
  }
}

class OnboardingOption {
  const OnboardingOption({
    required this.id,
    required this.text,
    required this.deltas,
  });

  final String id;
  final String text;
  final SignalDelta deltas;

  factory OnboardingOption.fromJson(Map<String, dynamic> json) {
    return OnboardingOption(
      id: json['id'] as String,
      text: json['text'] as String,
      deltas: SignalDelta.fromJson(json['deltas'] as Map<String, dynamic>?),
    );
  }
}

class LanternBasket {
  const LanternBasket({
    required this.id,
    required this.label,
    required this.hint,
    required this.deltas,
    this.maxCount,
  });

  final String id;
  final String label;
  final String hint;
  final SignalDelta deltas;
  final int? maxCount;

  factory LanternBasket.fromJson(Map<String, dynamic> json) {
    return LanternBasket(
      id: json['id'] as String,
      label: json['label'] as String,
      hint: json['hint'] as String? ?? '',
      deltas: SignalDelta.fromJson(json['deltas'] as Map<String, dynamic>?),
      maxCount: json['maxCount'] as int?,
    );
  }
}

class SceneItem {
  const SceneItem({
    required this.id,
    required this.label,
    required this.deltas,
  });

  final String id;
  final String label;
  final SignalDelta deltas;

  factory SceneItem.fromJson(Map<String, dynamic> json) {
    return SceneItem(
      id: json['id'] as String,
      label: json['label'] as String,
      deltas: SignalDelta.fromJson(json['deltas'] as Map<String, dynamic>?),
    );
  }
}

class OnboardingScene {
  const OnboardingScene({
    required this.id,
    required this.number,
    required this.type,
    required this.title,
    required this.prompt,
    this.options = const [],
    this.baskets = const [],
    this.items = const [],
    this.maxSelect = 2,
  });

  final String id;
  final int number;
  final OnboardingSceneType type;
  final String title;
  final String prompt;
  final List<OnboardingOption> options;
  final List<LanternBasket> baskets;
  final List<SceneItem> items;
  final int maxSelect;

  factory OnboardingScene.fromJson(Map<String, dynamic> json) {
    final rawType = json['type'] as String;
    final type = switch (rawType) {
      'choice' => OnboardingSceneType.choice,
      'sort_baskets' => OnboardingSceneType.sortBaskets,
      'pick_stones' => OnboardingSceneType.pickStones,
      _ => throw FormatException('Unknown scene type: $rawType'),
    };
    return OnboardingScene(
      id: json['id'] as String,
      number: json['number'] as int,
      type: type,
      title: json['title'] as String,
      prompt: json['prompt'] as String,
      options: (json['options'] as List<dynamic>? ?? const [])
          .map((e) => OnboardingOption.fromJson(e as Map<String, dynamic>))
          .toList(),
      baskets: (json['baskets'] as List<dynamic>? ?? const [])
          .map((e) => LanternBasket.fromJson(e as Map<String, dynamic>))
          .toList(),
      items: (json['items'] as List<dynamic>? ?? const [])
          .map((e) => SceneItem.fromJson(e as Map<String, dynamic>))
          .toList(),
      maxSelect: json['maxSelect'] as int? ?? 2,
    );
  }
}

class OnboardingScript {
  const OnboardingScript({
    required this.notice,
    required this.privacyTitle,
    required this.privacyBody,
    required this.scenes,
    required this.interestTeasers,
  });

  final String notice;
  final String privacyTitle;
  final String privacyBody;
  final List<OnboardingScene> scenes;
  final Map<String, String> interestTeasers;

  factory OnboardingScript.fromJson(Map<String, dynamic> json) {
    return OnboardingScript(
      notice: json['notice'] as String,
      privacyTitle: json['privacyTitle'] as String,
      privacyBody: json['privacyBody'] as String,
      scenes: (json['scenes'] as List<dynamic>)
          .map((e) => OnboardingScene.fromJson(e as Map<String, dynamic>))
          .toList(),
      interestTeasers: (json['interestTeasers'] as Map<String, dynamic>)
          .map((k, v) => MapEntry(k, v as String)),
    );
  }

  String teaserFor(List<String> topInterests) {
    for (final tag in topInterests) {
      final line = interestTeasers[tag];
      if (line != null && line.isNotEmpty) return line;
    }
    return interestTeasers['default'] ??
        'Your first stops begin on common ground.';
  }

  static Future<OnboardingScript> loadFromAssets([
    AssetBundle? bundle,
  ]) async {
    final raw = await (bundle ?? rootBundle)
        .loadString('assets/content/onboarding_scenes.json');
    return OnboardingScript.fromJson(jsonDecode(raw) as Map<String, dynamic>);
  }
}
