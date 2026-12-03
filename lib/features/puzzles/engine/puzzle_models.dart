/// Specification of a single puzzle parsed from level JSON (`content-schema.md` §2–3).
class PuzzleSpec {
  const PuzzleSpec({
    required this.type,
    required this.params,
  });

  final String type; // 'path' | 'assembly' | 'scenario' | 'connect' | 'phrase'
  final Map<String, dynamic> params;

  factory PuzzleSpec.fromJson(Map<String, dynamic> json) {
    return PuzzleSpec(
      type: json['type'] as String,
      params: Map<String, dynamic>.from(
        json['params'] as Map<String, dynamic>? ?? const {},
      ),
    );
  }
}

/// Outcome reported when a puzzle finishes (`flutter-architecture.md` §6).
class PuzzleResult {
  const PuzzleResult({
    required this.correct,
    required this.hintsUsed,
    required this.durationMs,
    this.curiosityTaps = 0,
    this.skipped = false,
  });

  final bool correct;
  final int hintsUsed;
  final int durationMs;
  final int curiosityTaps;
  final bool skipped;
}
