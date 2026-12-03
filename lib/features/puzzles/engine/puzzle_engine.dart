import 'package:flutter/widgets.dart';

import 'puzzle_controller.dart';
import 'puzzle_models.dart';

/// Contract implemented by every puzzle type (`flutter-architecture.md` §4).
abstract class PuzzleEngine {
  String get type; // 'path' | 'assembly' | 'scenario' | 'connect' | 'phrase'
  Widget build(BuildContext context, PuzzleSpec spec, PuzzleController ctrl);
}
