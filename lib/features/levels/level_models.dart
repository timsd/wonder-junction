import '../onboarding/first_journey/route_lane.dart';
import '../puzzles/engine/puzzle_models.dart';

class LevelVerseRef {
  const LevelVerseRef({
    required this.ref,
    required this.translation,
    required this.textKey,
  });

  final String ref;
  final String translation;
  final String textKey;

  factory LevelVerseRef.fromJson(Map<String, dynamic> json) {
    return LevelVerseRef(
      ref: json['ref'] as String,
      translation: json['translation'] as String? ?? 'NKJV',
      textKey: json['textKey'] as String,
    );
  }
}

class TellMeMore {
  const TellMeMore({required this.title, required this.body});

  final String title;
  final String body;

  factory TellMeMore.fromJson(Map<String, dynamic> json) {
    return TellMeMore(
      title: json['title'] as String,
      body: json['body'] as String,
    );
  }
}

class LevelReflection {
  const LevelReflection({
    required this.wisdomLine,
    required this.attribution,
    this.verse,
    this.thinkAboutIt,
    this.tellMeMore,
  });

  final String wisdomLine;
  final String attribution; // 'wise_saying' | 'good_book' | 'scripture'
  final LevelVerseRef? verse;
  final String? thinkAboutIt;
  final TellMeMore? tellMeMore;

  factory LevelReflection.fromJson(Map<String, dynamic> json) {
    final verseJson = json['verse'] as Map<String, dynamic>?;
    final tellJson = json['tellMeMore'] as Map<String, dynamic>?;
    return LevelReflection(
      wisdomLine: json['wisdomLine'] as String,
      attribution: json['attribution'] as String? ?? 'wise_saying',
      verse: verseJson == null ? null : LevelVerseRef.fromJson(verseJson),
      thinkAboutIt: json['thinkAboutIt'] as String?,
      tellMeMore: tellJson == null ? null : TellMeMore.fromJson(tellJson),
    );
  }
}

class LaneVariant {
  const LaneVariant({this.intro, this.wisdomLine});

  final String? intro;
  final String? wisdomLine;

  factory LaneVariant.fromJson(Map<String, dynamic> json) {
    return LaneVariant(
      intro: json['intro'] as String?,
      wisdomLine: json['wisdomLine'] as String?,
    );
  }
}

class ReviewStatus {
  const ReviewStatus({
    required this.theology,
    required this.culture,
    this.by,
    this.date,
  });

  final String theology;
  final String culture;
  final String? by;
  final String? date;

  bool get isApproved => theology == 'approved' && culture == 'approved';

  factory ReviewStatus.fromJson(Map<String, dynamic> json) {
    return ReviewStatus(
      theology: json['theology'] as String? ?? 'pending',
      culture: json['culture'] as String? ?? 'pending',
      by: json['by'] as String?,
      date: json['date'] as String?,
    );
  }
}

class LevelSpec {
  const LevelSpec({
    required this.id,
    required this.stage,
    required this.title,
    required this.theme,
    required this.interestTags,
    required this.lanes,
    required this.puzzle,
    required this.intro,
    required this.reflection,
    required this.durationSec,
    required this.review,
    this.variants = const {},
  });

  final String id;
  final String stage;
  final String title;
  final String theme;
  final List<String> interestTags;
  final List<String> lanes;
  final PuzzleSpec puzzle;
  final String intro;
  final LevelReflection reflection;
  final int durationSec;
  final ReviewStatus review;
  final Map<String, LaneVariant> variants;

  String introFor(Lane? lane) {
    if (lane == null) return intro;
    return variants[lane.id]?.intro ?? intro;
  }

  String wisdomFor(Lane? lane) {
    if (lane == null) return reflection.wisdomLine;
    return variants[lane.id]?.wisdomLine ?? reflection.wisdomLine;
  }

  bool supportsLane(Lane? lane) {
    if (lanes.contains('all') || lane == null) return true;
    return lanes.contains(lane.id);
  }

  factory LevelSpec.fromJson(Map<String, dynamic> json) {
    final rawVariants = json['variants'] as Map<String, dynamic>? ?? const {};
    return LevelSpec(
      id: json['id'] as String,
      stage: json['stage'] as String,
      title: json['title'] as String? ?? json['theme'] as String,
      theme: json['theme'] as String,
      interestTags: (json['interestTags'] as List<dynamic>? ?? const [])
          .map((e) => e as String)
          .toList(),
      lanes: (json['lanes'] as List<dynamic>? ?? const ['all'])
          .map((e) => e as String)
          .toList(),
      puzzle: PuzzleSpec.fromJson(json['puzzle'] as Map<String, dynamic>),
      intro: json['intro'] as String,
      reflection: LevelReflection.fromJson(
        json['reflection'] as Map<String, dynamic>,
      ),
      durationSec: (json['durationSec'] as num?)?.toInt() ?? 150,
      review: ReviewStatus.fromJson(
        json['review'] as Map<String, dynamic>? ?? const {},
      ),
      variants: rawVariants.map(
        (k, v) => MapEntry(k, LaneVariant.fromJson(v as Map<String, dynamic>)),
      ),
    );
  }
}
