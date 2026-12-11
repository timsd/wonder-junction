import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/audio/audio_service.dart';
import '../../../core/storage/local_profile.dart';
import 'journey_result_screen.dart';
import 'onboarding_models.dart';
import 'route_lane.dart';

final preloadedOnboardingScriptProvider = Provider<OnboardingScript?>((ref) => null);

final onboardingScriptProvider = FutureProvider<OnboardingScript>((ref) async {
  final preloaded = ref.watch(preloadedOnboardingScriptProvider);
  if (preloaded != null) return preloaded;
  return OnboardingScript.loadFromAssets();
});

class FirstJourneyScreen extends ConsumerStatefulWidget {
  const FirstJourneyScreen({super.key});

  @override
  ConsumerState<FirstJourneyScreen> createState() => _FirstJourneyScreenState();
}

class _FirstJourneyScreenState extends ConsumerState<FirstJourneyScreen> {
  int _index = 0;

  // Per-scene selections keyed by scene.id
  final Map<String, String> _choiceSelections = {};
  final Map<String, String> _lanternAssignments = {}; // itemId -> basketId
  String? _activeLanternId;
  final List<String> _pickedStones = [];
  String? _gentleNudge;

  bool _saving = false;
  RouteResult? _completedResult;
  String? _completedTeaser;

  void _showPrivacySheet(BuildContext context, OnboardingScript script) {
    unawaited(ref.read(audioServiceProvider).play(WjSfx.tap));
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: WjColors.path,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(script.privacyTitle, style: WjTextStyles.title),
              const SizedBox(height: 12),
              Text(script.privacyBody, style: WjTextStyles.body),
              const SizedBox(height: 20),
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('Got it'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  bool _canContinue(OnboardingScene scene) {
    return switch (scene.type) {
      OnboardingSceneType.choice => _choiceSelections.containsKey(scene.id),
      OnboardingSceneType.sortBaskets =>
        _lanternAssignments.length == scene.items.length,
      OnboardingSceneType.pickStones => _pickedStones.isNotEmpty,
    };
  }

  Future<void> _next(OnboardingScript script) async {
    final scene = script.scenes[_index];
    if (!_canContinue(scene) || _saving) return;

    unawaited(ref.read(audioServiceProvider).play(WjSfx.correct));
    setState(() => _gentleNudge = null);

    if (_index < script.scenes.length - 1) {
      setState(() {
        _index++;
      });
      return;
    }

    await _finishOnboarding(script);
  }

  Future<void> _finishOnboarding(OnboardingScript script) async {
    setState(() => _saving = true);
    final signals = Signals();

    for (final scene in script.scenes) {
      switch (scene.type) {
        case OnboardingSceneType.choice:
          final optId = _choiceSelections[scene.id];
          final opt = scene.options.where((o) => o.id == optId).firstOrNull;
          if (opt != null) signals.apply(opt.deltas);
        case OnboardingSceneType.sortBaskets:
          final counts = <String, int>{};
          for (final basketId in _lanternAssignments.values) {
            counts[basketId] = (counts[basketId] ?? 0) + 1;
          }
          for (final basket in scene.baskets) {
            final rawCount = counts[basket.id] ?? 0;
            final capped = basket.maxCount != null
                ? rawCount.clamp(0, basket.maxCount!)
                : rawCount;
            for (var i = 0; i < capped; i++) {
              signals.apply(basket.deltas);
            }
          }
        case OnboardingSceneType.pickStones:
          for (final itemId in _pickedStones) {
            final item = scene.items.where((i) => i.id == itemId).firstOrNull;
            if (item != null) signals.apply(item.deltas);
          }
      }
    }

    final result = routeLane(signals);
    await ref
        .read(localProfileProvider.notifier)
        .saveOnboardingResult(signals: signals, result: result);

    unawaited(ref.read(audioServiceProvider).play(WjSfx.levelComplete));
    if (!mounted) return;
    setState(() {
      _saving = false;
      _completedResult = result;
      _completedTeaser = script.teaserFor(result.topInterests);
    });
  }

  void _assignLantern(String lanternId, String basketId) {
    unawaited(ref.read(audioServiceProvider).play(WjSfx.join));
    setState(() {
      _lanternAssignments[lanternId] = basketId;
      _activeLanternId = null;
      _gentleNudge = null;
    });
  }

  void _toggleStone(OnboardingScene scene, String stoneId) {
    setState(() {
      _gentleNudge = null;
      if (_pickedStones.contains(stoneId)) {
        _pickedStones.remove(stoneId);
        unawaited(ref.read(audioServiceProvider).play(WjSfx.tap));
      } else if (_pickedStones.length < scene.maxSelect) {
        _pickedStones.add(stoneId);
        unawaited(ref.read(audioServiceProvider).play(WjSfx.pick));
      } else {
        unawaited(ref.read(audioServiceProvider).play(WjSfx.gentle));
        _gentleNudge =
            'You can carry up to ${scene.maxSelect} stones — tap a chosen stone to swap it.';
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_completedResult != null) {
      return JourneyResultScreen(
        teaser: _completedTeaser ??
            'Your first stops begin on common ground with calm puzzles.',
        onStart: () {
          unawaited(ref.read(audioServiceProvider).play(WjSfx.tap));
          context.go('/junction');
        },
      );
    }

    final asyncScript = ref.watch(onboardingScriptProvider);
    final reduceMotion = MediaQuery.of(context).disableAnimations;

    return Scaffold(
      body: WjBackground(
        child: SafeArea(
          child: asyncScript.when(
            loading: () => const SizedBox.shrink(),
            error: (err, _) => Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      'Could not load First Journey scenes: $err',
                      style: WjTextStyles.body,
                    ),
                  ),
                ),
              ),
            ),
            data: (script) {
              final scene = script.scenes[_index];
              final canNext = _canContinue(scene);

              return Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 520),
                  child: Column(
                    children: [
                      _HeaderBar(
                        current: _index,
                        total: script.scenes.length,
                        canGoBack: _index > 0 && !_saving,
                        onBack: () {
                          unawaited(
                              ref.read(audioServiceProvider).play(WjSfx.tap));
                          setState(() {
                            _gentleNudge = null;
                            _index--;
                          });
                        },
                      ),
                      Expanded(
                        child: AnimatedSwitcher(
                          duration: reduceMotion
                              ? Duration.zero
                              : WjMotion.medium,
                          switchInCurve: WjMotion.defaultCurve,
                          switchOutCurve: WjMotion.defaultCurve,
                          child: SingleChildScrollView(
                            key: ValueKey(scene.id),
                            padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                _SceneCard(
                                  scene: scene,
                                  selectedChoice: _choiceSelections[scene.id],
                                  onSelectChoice: (optId) {
                                    unawaited(ref
                                        .read(audioServiceProvider)
                                        .play(WjSfx.pick));
                                    setState(() {
                                      _choiceSelections[scene.id] = optId;
                                      _gentleNudge = null;
                                    });
                                  },
                                  lanternAssignments: _lanternAssignments,
                                  activeLanternId: _activeLanternId,
                                  onTapLantern: (id) {
                                    unawaited(ref
                                        .read(audioServiceProvider)
                                        .play(WjSfx.pick));
                                    setState(() {
                                      _activeLanternId =
                                          _activeLanternId == id ? null : id;
                                    });
                                  },
                                  onAssignLantern: _assignLantern,
                                  onClearLantern: (id) {
                                    unawaited(ref
                                        .read(audioServiceProvider)
                                        .play(WjSfx.tap));
                                    setState(() {
                                      _lanternAssignments.remove(id);
                                      _activeLanternId = id;
                                    });
                                  },
                                  pickedStones: _pickedStones,
                                  onToggleStone: (id) =>
                                      _toggleStone(scene, id),
                                  gentleNudge: _gentleNudge,
                                ),
                                if (_index == 0) ...[
                                  const SizedBox(height: 14),
                                  _DisclosureNotice(
                                    notice: script.notice,
                                    onPrivacyTap: () =>
                                        _showPrivacySheet(context, script),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                        child: SizedBox(
                          width: double.infinity,
                          child: FilledButton(
                            onPressed:
                                canNext && !_saving ? () => _next(script) : null,
                            style: FilledButton.styleFrom(
                              backgroundColor: WjColors.figureLight,
                              foregroundColor: WjColors.ink,
                              disabledBackgroundColor:
                                  WjColors.path.withValues(alpha: 0.35),
                              disabledForegroundColor:
                                  WjColors.path.withValues(alpha: 0.7),
                            ),
                            child: Text(
                              _index == script.scenes.length - 1
                                  ? 'See my journey'
                                  : 'Continue',
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _HeaderBar extends StatelessWidget {
  const _HeaderBar({
    required this.current,
    required this.total,
    required this.canGoBack,
    required this.onBack,
  });

  final int current;
  final int total;
  final bool canGoBack;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 16, 4),
      child: Row(
        children: [
          SizedBox(
            width: 48,
            height: 48,
            child: canGoBack
                ? IconButton(
                    onPressed: onBack,
                    icon: const Icon(Icons.arrow_back_rounded),
                    color: WjColors.path,
                    tooltip: 'Previous moment',
                  )
                : null,
          ),
          Expanded(
            child: Semantics(
              label: 'Moment ${current + 1} of $total',
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(total, (i) {
                  final active = i == current;
                  final passed = i < current;
                  return AnimatedContainer(
                    duration: WjMotion.fast,
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    width: active ? 24 : 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: active || passed
                          ? WjColors.figureLight
                          : WjColors.path.withValues(alpha: 0.35),
                      borderRadius: BorderRadius.circular(999),
                    ),
                  );
                }),
              ),
            ),
          ),
          const SizedBox(width: 48),
        ],
      ),
    );
  }
}

class _SceneCard extends StatelessWidget {
  const _SceneCard({
    required this.scene,
    required this.selectedChoice,
    required this.onSelectChoice,
    required this.lanternAssignments,
    required this.activeLanternId,
    required this.onTapLantern,
    required this.onAssignLantern,
    required this.onClearLantern,
    required this.pickedStones,
    required this.onToggleStone,
    required this.gentleNudge,
  });

  final OnboardingScene scene;
  final String? selectedChoice;
  final ValueChanged<String> onSelectChoice;
  final Map<String, String> lanternAssignments;
  final String? activeLanternId;
  final ValueChanged<String> onTapLantern;
  final void Function(String lanternId, String basketId) onAssignLantern;
  final ValueChanged<String> onClearLantern;
  final List<String> pickedStones;
  final ValueChanged<String> onToggleStone;
  final String? gentleNudge;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'First Journey · ${scene.number} of 6',
              style: WjTextStyles.caption,
            ),
            const SizedBox(height: 6),
            Text(scene.title, style: WjTextStyles.display),
            const SizedBox(height: 12),
            Text(scene.prompt, style: WjTextStyles.verse),
            const SizedBox(height: 20),
            switch (scene.type) {
              OnboardingSceneType.choice => _ChoiceBody(
                  options: scene.options,
                  selectedId: selectedChoice,
                  onSelect: onSelectChoice,
                ),
              OnboardingSceneType.sortBaskets => _SortLanternsBody(
                  scene: scene,
                  assignments: lanternAssignments,
                  activeLanternId: activeLanternId,
                  onTapLantern: onTapLantern,
                  onAssignLantern: onAssignLantern,
                  onClearLantern: onClearLantern,
                ),
              OnboardingSceneType.pickStones => _PickStonesBody(
                  scene: scene,
                  picked: pickedStones,
                  onToggle: onToggleStone,
                ),
            },
            if (gentleNudge != null) ...[
              const SizedBox(height: 16),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: WjColors.gentle,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(gentleNudge!, style: WjTextStyles.body),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ChoiceBody extends StatelessWidget {
  const _ChoiceBody({
    required this.options,
    required this.selectedId,
    required this.onSelect,
  });

  final List<OnboardingOption> options;
  final String? selectedId;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final opt in options) ...[
          _OptionTile(
            label: opt.text,
            selected: selectedId == opt.id,
            onTap: () => onSelect(opt.id),
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}

class _OptionTile extends StatelessWidget {
  const _OptionTile({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: AnimatedContainer(
          duration: WjMotion.fast,
          curve: WjMotion.defaultCurve,
          constraints: const BoxConstraints(minHeight: 52),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            color: selected ? WjColors.gentle : Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: selected ? WjColors.bgMid : WjColors.pathDot.withValues(alpha: 0.45),
              width: selected ? 2.0 : 1.2,
            ),
          ),
          child: Row(
            children: [
              Icon(
                selected
                    ? Icons.check_circle_rounded
                    : Icons.radio_button_unchecked_rounded,
                color: selected ? WjColors.bgMid : WjColors.inkSoft,
                size: 22,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  label,
                  style: WjTextStyles.body.copyWith(
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SortLanternsBody extends StatelessWidget {
  const _SortLanternsBody({
    required this.scene,
    required this.assignments,
    required this.activeLanternId,
    required this.onTapLantern,
    required this.onAssignLantern,
    required this.onClearLantern,
  });

  final OnboardingScene scene;
  final Map<String, String> assignments;
  final String? activeLanternId;
  final ValueChanged<String> onTapLantern;
  final void Function(String lanternId, String basketId) onAssignLantern;
  final ValueChanged<String> onClearLantern;

  @override
  Widget build(BuildContext context) {
    final unplaced = scene.items
        .where((item) => !assignments.containsKey(item.id))
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          unplaced.isEmpty
              ? 'All lanterns placed. Tap any lantern in a basket to move it.'
              : activeLanternId != null
                  ? 'Now tap a basket below to place your lantern.'
                  : 'Drag a lantern into a basket, or tap one to choose its basket.',
          style: WjTextStyles.caption,
        ),
        const SizedBox(height: 12),
        if (unplaced.isNotEmpty) ...[
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final item in unplaced)
                Draggable<String>(
                  data: item.id,
                  feedback: Material(
                    color: Colors.transparent,
                    child: _LanternChip(
                      label: item.label,
                      selected: true,
                    ),
                  ),
                  childWhenDragging: Opacity(
                    opacity: 0.35,
                    child: _LanternChip(label: item.label, selected: false),
                  ),
                  child: InkWell(
                    onTap: () => onTapLantern(item.id),
                    borderRadius: BorderRadius.circular(999),
                    child: _LanternChip(
                      label: item.label,
                      selected: activeLanternId == item.id,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 18),
        ],
        for (final basket in scene.baskets) ...[
          DragTarget<String>(
            onAcceptWithDetails: (details) =>
                onAssignLantern(details.data, basket.id),
            builder: (context, candidates, rejected) {
              final hovering = candidates.isNotEmpty;
              final itemsInBasket = scene.items
                  .where((item) => assignments[item.id] == basket.id)
                  .toList();
              final tapToPlace = activeLanternId != null;

              return InkWell(
                onTap: tapToPlace
                    ? () => onAssignLantern(activeLanternId!, basket.id)
                    : null,
                borderRadius: BorderRadius.circular(16),
                child: AnimatedContainer(
                  duration: WjMotion.fast,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: hovering || tapToPlace
                        ? WjColors.gentle
                        : Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: hovering || tapToPlace
                          ? WjColors.bgMid
                          : WjColors.pathDot.withValues(alpha: 0.5),
                      width: hovering ? 2.0 : 1.3,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(
                            Icons.shopping_basket_rounded,
                            color: WjColors.bgMid,
                            size: 22,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            basket.label,
                            style: WjTextStyles.title.copyWith(fontSize: 17),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              basket.hint,
                              style: WjTextStyles.caption,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                      if (itemsInBasket.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final item in itemsInBasket)
                              ActionChip(
                                label: Text(item.label),
                                avatar: const Icon(
                                  Icons.close_rounded,
                                  size: 16,
                                  color: WjColors.inkSoft,
                                ),
                                backgroundColor: WjColors.gentle,
                                side: const BorderSide(color: WjColors.pathDot),
                                onPressed: () => onClearLantern(item.id),
                              ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}

class _LanternChip extends StatelessWidget {
  const _LanternChip({
    required this.label,
    required this.selected,
  });

  final String label;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 48),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: selected ? WjColors.accentWarm.withValues(alpha: 0.45) : WjColors.gentle,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: selected ? WjColors.bgMid : WjColors.pathDot,
          width: selected ? 2.0 : 1.2,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const _LanternGlyph(size: 20),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              label,
              style: WjTextStyles.body.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

class _LanternGlyph extends StatelessWidget {
  const _LanternGlyph({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _LanternGlyphPainter(),
    );
  }
}

class _LanternGlyphPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final stroke = Paint()
      ..color = WjColors.ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;

    // Handle loop at top
    canvas.drawArc(
      Rect.fromCenter(center: Offset(w * 0.5, h * 0.18), width: w * 0.34, height: h * 0.24),
      3.1416,
      3.1416,
      false,
      stroke,
    );
    // Cap and base
    final body = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.24, h * 0.26, w * 0.52, h * 0.56),
      const Radius.circular(4),
    );
    canvas.drawRRect(body, Paint()..color = WjColors.accentWarm);
    canvas.drawRRect(body, stroke);
    // Inner warm glow dot
    canvas.drawCircle(
      Offset(w * 0.5, h * 0.54),
      w * 0.11,
      Paint()..color = Colors.white.withValues(alpha: 0.9),
    );
    // Bottom base line
    canvas.drawLine(
      Offset(w * 0.18, h * 0.86),
      Offset(w * 0.82, h * 0.86),
      stroke,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _PickStonesBody extends StatelessWidget {
  const _PickStonesBody({
    required this.scene,
    required this.picked,
    required this.onToggle,
  });

  final OnboardingScene scene;
  final List<String> picked;
  final ValueChanged<String> onToggle;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '${picked.length} of ${scene.maxSelect} chosen',
          style: WjTextStyles.caption,
        ),
        const SizedBox(height: 12),
        for (final item in scene.items) ...[
          _OptionTile(
            label: item.label,
            selected: picked.contains(item.id),
            onTap: () => onToggle(item.id),
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}

class _DisclosureNotice extends StatelessWidget {
  const _DisclosureNotice({
    required this.notice,
    required this.onPrivacyTap,
  });

  final String notice;
  final VoidCallback onPrivacyTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: WjColors.path.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              notice,
              style: WjTextStyles.caption.copyWith(
                color: WjColors.path.withValues(alpha: 0.95),
              ),
            ),
          ),
          TextButton(
            onPressed: onPrivacyTap,
            style: TextButton.styleFrom(
              foregroundColor: WjColors.bgGlow,
              minimumSize: const Size(48, 48),
            ),
            child: const Text('Privacy'),
          ),
        ],
      ),
    );
  }
}
