import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../core/audio/audio_service.dart';
import '../../core/storage/local_profile.dart';
import '../junction/stage_progress/stage_config.dart';
import '../onboarding/first_journey/route_lane.dart';

class _PathChoiceOption {
  const _PathChoiceOption({
    required this.lane,
    required this.title,
    required this.subtitle,
    required this.icon,
  });

  final Lane lane;
  final String title;
  final String subtitle;
  final IconData icon;
}

const _pathOptions = <_PathChoiceOption>[
  _PathChoiceOption(
    lane: Lane.commonGround,
    title: 'Everyday Common Ground',
    subtitle: 'A balanced mix of peace, kindness, and quiet reflection',
    icon: Icons.explore_rounded,
  ),
  _PathChoiceOption(
    lane: Lane.meaning,
    title: 'Questions, Reason & Hope',
    subtitle: 'Exploring purpose, suffering, and testing ideas honestly',
    icon: Icons.psychology_alt_rounded,
  ),
  _PathChoiceOption(
    lane: Lane.godCurious,
    title: 'Shared Values & Prayer',
    subtitle: 'Honesty, mercy, trusting God, and walking with care',
    icon: Icons.wb_twilight_rounded,
  ),
  _PathChoiceOption(
    lane: Lane.churchFamiliar,
    title: 'The Why Behind Familiar Words',
    subtitle: 'Grace, rest, and everyday meaning behind old traditions',
    icon: Icons.lightbulb_outline_rounded,
  ),
  _PathChoiceOption(
    lane: Lane.practicing,
    title: 'Deeper Connections',
    subtitle: 'Fresh angles linking wisdom across Scripture',
    icon: Icons.auto_stories_rounded,
  ),
];

/// Lets the player change their journey focus or active opened line anytime.
///
/// Never exposes internal lane ids or religion labels.
class ChangePathScreen extends ConsumerStatefulWidget {
  const ChangePathScreen({super.key});

  @override
  ConsumerState<ChangePathScreen> createState() => _ChangePathScreenState();
}

class _ChangePathScreenState extends ConsumerState<ChangePathScreen> {
  Lane? _selectedLane;
  String? _selectedStageId;
  bool _saving = false;

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(localProfileProvider);
    final stagesAsync = ref.watch(stagesCatalogProvider);
    final audio = ref.read(audioServiceProvider);
    final currentLane = _selectedLane ?? profile?.lane ?? Lane.commonGround;
    final currentStage = _selectedStageId ?? profile?.stageId ?? 'arrivals';
    final unlocked = (profile?.unlockedStages ?? const ['arrivals']).toSet();

    return Scaffold(
      body: WjBackground(
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 540),
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 10, 16, 4),
                    child: Row(
                      children: [
                        IconButton(
                          tooltip: 'Back to Settings',
                          onPressed: () => Navigator.of(context).maybePop(),
                          icon: const Icon(
                            Icons.arrow_back_rounded,
                            color: WjColors.path,
                          ),
                        ),
                        Expanded(
                          child: Text(
                            'Change My Path',
                            style: WjTextStyles.title.copyWith(
                              color: WjColors.path,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                      child: Card(
                        child: Padding(
                          padding: const EdgeInsets.all(22),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              const Text(
                                'Choose what fits this season',
                                style: WjTextStyles.title,
                              ),
                              const SizedBox(height: 6),
                              const Text(
                                'This simply adjusts the tone and order of early walks. You can switch again anytime.',
                                style: WjTextStyles.body,
                              ),
                              const SizedBox(height: 16),
                              for (final opt in _pathOptions) ...[
                                _PathOptionTile(
                                  option: opt,
                                  selected: currentLane == opt.lane,
                                  onTap: () {
                                    unawaited(audio.play(WjSfx.pick));
                                    setState(() => _selectedLane = opt.lane);
                                  },
                                ),
                                const SizedBox(height: 10),
                              ],
                              stagesAsync.when(
                                loading: () => const SizedBox.shrink(),
                                error: (_, _) => const SizedBox.shrink(),
                                data: (stages) {
                                  final openStages = stages
                                      .where((s) => unlocked.contains(s.id))
                                      .toList();
                                  if (openStages.length <= 1) {
                                    return const SizedBox.shrink();
                                  }
                                  return Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      const Divider(height: 28),
                                      const Text(
                                        'Opened lines',
                                        style: WjTextStyles.title,
                                      ),
                                      const SizedBox(height: 10),
                                      Wrap(
                                        spacing: 8,
                                        runSpacing: 8,
                                        children: [
                                          for (final s in openStages)
                                            ChoiceChip(
                                              label: Text(s.name),
                                              selected: currentStage == s.id,
                                              selectedColor:
                                                  WjColors.figureLight,
                                              onSelected: (_) {
                                                unawaited(
                                                    audio.play(WjSfx.tap));
                                                setState(
                                                  () => _selectedStageId = s.id,
                                                );
                                              },
                                            ),
                                        ],
                                      ),
                                    ],
                                  );
                                },
                              ),
                              const SizedBox(height: 20),
                              FilledButton(
                                onPressed: _saving
                                    ? null
                                    : () async {
                                        setState(() => _saving = true);
                                        await ref
                                            .read(localProfileProvider.notifier)
                                            .changePath(
                                              lane: currentLane,
                                              stageId: currentStage,
                                            );
                                        unawaited(audio.play(WjSfx.join));
                                        if (context.mounted) {
                                          Navigator.of(context).pop();
                                        }
                                      },
                                child: const Text('Save path'),
                              ),
                              const SizedBox(height: 10),
                              OutlinedButton.icon(
                                onPressed: () {
                                  unawaited(audio.play(WjSfx.tap));
                                  context.go('/first-journey');
                                },
                                icon: const Icon(Icons.replay_rounded),
                                label: const Text('Walk First Journey again'),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PathOptionTile extends StatelessWidget {
  const _PathOptionTile({
    required this.option,
    required this.selected,
    required this.onTap,
  });

  final _PathChoiceOption option;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        constraints: const BoxConstraints(minHeight: 56),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: selected ? WjColors.gentle : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected
                ? WjColors.bgMid
                : WjColors.pathDot.withValues(alpha: 0.45),
            width: selected ? 2.0 : 1.2,
          ),
        ),
        child: Row(
          children: [
            Icon(
              option.icon,
              color: selected ? WjColors.bgMid : WjColors.inkSoft,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    option.title,
                    style: WjTextStyles.body
                        .copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 2),
                  Text(option.subtitle, style: WjTextStyles.caption),
                ],
              ),
            ),
            Icon(
              selected
                  ? Icons.check_circle_rounded
                  : Icons.radio_button_unchecked_rounded,
              color: selected ? WjColors.bgMid : WjColors.inkSoft,
            ),
          ],
        ),
      ),
    );
  }
}
