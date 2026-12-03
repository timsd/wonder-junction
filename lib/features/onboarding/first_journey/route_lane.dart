import 'onboarding_models.dart';

/// Internal content-need routing lane. Never displayed to the player.
enum Lane {
  meaning('meaning'),
  godCurious('god_curious'),
  churchFamiliar('church_familiar'),
  practicing('practicing'),
  commonGround('common_ground');

  const Lane(this.id);
  final String id;

  static Lane fromId(String? id) {
    return Lane.values.firstWhere(
      (l) => l.id == id,
      orElse: () => Lane.commonGround,
    );
  }
}

class Signals {
  Signals({
    this.t = 0,
    this.p = 0,
    this.b = 0,
    this.o = 0,
    this.k = 0,
    Map<String, double>? interests,
  }) : interests = interests ?? {};

  double t;
  double p;
  double b;
  double o;
  double k;
  final Map<String, double> interests;

  void add({
    double t = 0,
    double p = 0,
    double b = 0,
    double o = 0,
    double k = 0,
    String? tag,
  }) {
    this.t += t;
    this.p += p;
    this.b += b;
    this.o += o;
    this.k += k;
    if (tag != null && tag.isNotEmpty) {
      interests[tag] = (interests[tag] ?? 0) + 1;
    }
  }

  void apply(SignalDelta delta) {
    add(
      t: delta.t,
      p: delta.p,
      b: delta.b,
      o: delta.o,
      k: delta.k,
      tag: delta.tag,
    );
  }

  bool get isAllZero =>
      t == 0 && p == 0 && b == 0 && o == 0 && k == 0 && interests.isEmpty;

  Map<String, dynamic> toJson() => {
        't': t,
        'p': p,
        'b': b,
        'o': o,
        'k': k,
        'interests': interests,
      };

  factory Signals.fromJson(Map<String, dynamic>? json) {
    if (json == null) return Signals();
    final rawInterests = json['interests'] as Map<String, dynamic>? ?? const {};
    return Signals(
      t: (json['t'] as num?)?.toDouble() ?? 0,
      p: (json['p'] as num?)?.toDouble() ?? 0,
      b: (json['b'] as num?)?.toDouble() ?? 0,
      o: (json['o'] as num?)?.toDouble() ?? 0,
      k: (json['k'] as num?)?.toDouble() ?? 0,
      interests: rawInterests.map((k, v) => MapEntry(k, (v as num).toDouble())),
    );
  }
}

class RouteResult {
  const RouteResult(this.lane, this.confidence, this.topInterests);

  final Lane lane;
  final double confidence;
  final List<String> topInterests;
}

/// Routes a player by content need from onboarding/engagement signals.
///
/// Matches `references/onboarding-routing.md` §3–4 and all documented fixtures.
RouteResult routeLane(Signals s) {
  final top = (s.interests.entries.toList()
        ..sort((a, b) => b.value.compareTo(a.value)))
      .take(2)
      .map((e) => e.key)
      .toList();

  if (s.isAllZero) {
    return RouteResult(Lane.commonGround, 0.0, top);
  }

  Lane lane;
  double conf;

  if (s.b >= 2 && s.p <= 1 && s.k < 3) {
    lane = Lane.churchFamiliar;
    conf = (s.b - 1.5 + (1.5 - s.p)) / 4;
  } else if (s.b >= 2 && s.p >= 2 && s.k < 3) {
    lane = Lane.practicing;
    conf = (s.b - 1.5 + s.p - 1.5) / 4;
  } else if (s.k >= 3 || (s.t <= 1 && s.b < 2)) {
    lane = Lane.meaning;
    conf = (s.k - 1.5 + (1.5 - s.t)) / 4;
  } else if (s.t >= 2 && s.b <= 1) {
    lane = Lane.godCurious;
    conf = (s.t - 1.5 + (1.5 - s.b)) / 4;
  } else {
    lane = Lane.commonGround;
    conf = 0.0;
  }

  conf = conf.clamp(0.0, 1.0);
  if (conf < 0.34) {
    lane = Lane.commonGround;
  }

  return RouteResult(lane, conf, top);
}
