import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../core/audio/audio_service.dart';
import '../levels/level_models.dart';
import '../onboarding/first_journey/route_lane.dart';
import 'bible_provider.dart';

/// Post-puzzle reflection card (`references/content-schema.md` §4).
///
/// Order: wisdom line -> optional resolved verse -> optional "Think about it"
/// -> optional "Tell me more" (counts as a curiosity tap).
/// Gently ducks ambient music while displayed (`audio-spec.md` §2).
class ReflectionCard extends ConsumerStatefulWidget {
  const ReflectionCard({
    super.key,
    required this.stageId,
    required this.wisdomLine,
    required this.reflection,
    required this.onDone,
    this.lane,
    this.onPauseToJunction,
  });

  final String stageId;
  final String wisdomLine;
  final LevelReflection reflection;
  final Lane? lane;
  final VoidCallback? onPauseToJunction;
  final void Function({
    required bool curiosityTapped,
    required bool bibleContextExpanded,
    required bool reflectionCompleted,
  }) onDone;

  @override
  ConsumerState<ReflectionCard> createState() => _ReflectionCardState();
}

class _ReflectionCardState extends ConsumerState<ReflectionCard> {
  Verse? _verse;
  bool _showAncientProverb = false;
  bool _showTellMeMore = false;
  bool _curiosityTapped = false;
  bool _bibleContextExpanded = false;
  late final AudioService _audio;

  @override
  void initState() {
    super.initState();
    _audio = ref.read(audioServiceProvider);
    unawaited(_audio.duck(true));
    unawaited(_loadVerse());
  }

  Future<void> _loadVerse() async {
    final vSpec = widget.reflection.verse;
    if (vSpec == null) return;
    final provider = ref.read(bibleProvider);
    final resolved = await provider.resolveTextKey(
      vSpec.textKey,
      fallbackTranslation: vSpec.translation,
    );
    if (mounted) {
      setState(() => _verse = resolved);
    }
  }

  @override
  void dispose() {
    unawaited(_audio.duck(false));
    super.dispose();
  }

  /// For players from non-Christian or questioning backgrounds (`meaning` or
  /// `god_curious`) in Arrivals, lead with universal wisdom and tuck the
  /// underlying passage behind an optional curiosity tap so no walls go up on
  /// Day 1, while church-familiar & practicing players see the full verse right
  /// away.
  bool get _useGentleWisdomOnly =>
      widget.stageId == 'arrivals' &&
      (widget.lane == Lane.meaning || widget.lane == Lane.godCurious);

  bool get _showScriptureReference =>
      widget.reflection.attribution == 'scripture' ||
      (widget.stageId != 'arrivals' && widget.stageId != 'crossroads');

  String _attributionHeading() {
    if (_useGentleWisdomOnly) {
      return 'A wise saying';
    }
    switch (widget.reflection.attribution) {
      case 'wise_saying':
        return 'A wise saying';
      case 'good_book':
        return 'The Good Book says';
      case 'scripture':
        if (widget.stageId == 'lantern') {
          return "Here's what a wise man once said; test it yourself.";
        }
        return 'From Scripture';
      default:
        return 'A quiet thought';
    }
  }

  @override
  Widget build(BuildContext context) {
    final tellMeMore = widget.reflection.tellMeMore;
    final thinkAboutIt = widget.reflection.thinkAboutIt;
    final hasVerse = _verse != null && _verse!.text.isNotEmpty;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.spa_rounded, color: WjColors.bgMid),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _attributionHeading(),
                    style: WjTextStyles.caption,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(widget.wisdomLine, style: WjTextStyles.title),
            if (hasVerse && _useGentleWisdomOnly && !_showAncientProverb) ...[
              const SizedBox(height: 14),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () {
                    unawaited(_audio.play(WjSfx.tap));
                    setState(() {
                      _showAncientProverb = true;
                      _curiosityTapped = true;
                      _bibleContextExpanded = true;
                    });
                  },
                  icon: const Icon(Icons.menu_book_rounded, size: 18),
                  label: const Text('Read the ancient proverb behind this'),
                ),
              ),
            ],
            if (hasVerse && (!_useGentleWisdomOnly || _showAncientProverb)) ...[
              const SizedBox(height: 18),
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: WjColors.gentle,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: WjColors.pathDot.withValues(alpha: 0.45),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '"${_verse!.text}"',
                      style: WjTextStyles.verse,
                    ),
                    if (_showScriptureReference) ...[
                      const SizedBox(height: 10),
                      Text(
                        '${_verse!.ref} (${_verse!.translation})',
                        style: WjTextStyles.caption.copyWith(
                          fontWeight: FontWeight.w800,
                          color: WjColors.ink,
                        ),
                      ),
                      if (_verse!.attribution.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          _verse!.attribution,
                          style: WjTextStyles.caption.copyWith(fontSize: 11.5),
                        ),
                      ],
                    ],
                  ],
                ),
              ),
            ],
            if (thinkAboutIt != null && thinkAboutIt.isNotEmpty) ...[
              const SizedBox(height: 18),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: WjColors.pathDot.withValues(alpha: 0.4),
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.psychology_alt_rounded,
                      color: WjColors.bgMid,
                      size: 20,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Think about it',
                            style: WjTextStyles.caption,
                          ),
                          const SizedBox(height: 4),
                          Text(thinkAboutIt, style: WjTextStyles.body),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (tellMeMore != null) ...[
              const SizedBox(height: 14),
              OutlinedButton.icon(
                onPressed: () {
                  unawaited(_audio.play(WjSfx.tap));
                  setState(() {
                    _showTellMeMore = !_showTellMeMore;
                    _curiosityTapped = true;
                    if (_verse != null) _bibleContextExpanded = true;
                  });
                },
                icon: Icon(
                  _showTellMeMore
                      ? Icons.expand_less_rounded
                      : Icons.auto_stories_rounded,
                ),
                label: Text(
                  _showTellMeMore ? 'Hide note' : tellMeMore.title,
                ),
              ),
              if (_showTellMeMore) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: WjColors.gentle.withValues(alpha: 0.65),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(tellMeMore.body, style: WjTextStyles.body),
                ),
              ],
            ],
            const SizedBox(height: 22),
            FilledButton(
              onPressed: () {
                unawaited(_audio.play(WjSfx.join));
                widget.onDone(
                  curiosityTapped: _curiosityTapped,
                  bibleContextExpanded: _bibleContextExpanded,
                  reflectionCompleted: true,
                );
              },
              child: const Text('Keep walking'),
            ),
            const SizedBox(height: 6),
            if (widget.onPauseToJunction != null)
              TextButton(
                onPressed: () {
                  unawaited(_audio.play(WjSfx.tap));
                  widget.onPauseToJunction!();
                },
                child: const Text('Pause & return to Junction'),
              )
            else
              TextButton(
                onPressed: () {
                  unawaited(_audio.play(WjSfx.tap));
                  widget.onDone(
                    curiosityTapped: _curiosityTapped,
                    bibleContextExpanded: _bibleContextExpanded,
                    reflectionCompleted: false,
                  );
                },
                child: const Text('Save reflection for later'),
              ),
          ],
        ),
      ),
    );
  }
}
