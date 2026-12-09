import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/theme.dart';
import '../../core/audio/audio_service.dart';
import '../../core/config/appwrite_config.dart';
import '../../core/storage/local_profile.dart';
import '../decision/open_the_door_screen.dart';
import '../followup/followup_flow.dart';
import '../followup/followup_models.dart';
import '../followup/followup_service.dart';
import '../junction/stage_progress/stage_config.dart';
import '../support/support_project_screen.dart';

/// Home Station celebration, baptism/talk follow-up, Keepers of the Kingdom
/// hand-off, and quiet support (`design-doc.md` §1, §5, §9).
class HomeStationScreen extends ConsumerStatefulWidget {
  const HomeStationScreen({
    super.key,
    required this.stage,
  });

  final StageConfig stage;

  @override
  ConsumerState<HomeStationScreen> createState() => _HomeStationScreenState();
}

class _HomeStationScreenState extends ConsumerState<HomeStationScreen> {
  Future<void> _openKeepersHandoff(StageHandoff handoff) async {
    final audio = ref.read(audioServiceProvider);
    unawaited(audio.play(WjSfx.tap));

    final envUrl = AppwriteConfig.keepersOfKingdomUrl.trim();
    final url = envUrl.isNotEmpty ? envUrl : handoff.storeUrl.trim();
    if (url.isEmpty || url.toUpperCase() == 'TBD') {
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: WjColors.path,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(WjRadii.card),
          ),
          title: Text(handoff.app, style: WjTextStyles.title),
          content: Text(
            '${handoff.app} is our upcoming discipleship app for Scripture memory, mentoring, and deeper study. It will open right from here once published.',
            style: WjTextStyles.body,
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Okay'),
            ),
          ],
        ),
      );
      return;
    }

    final uri = Uri.tryParse(url);
    if (uri != null) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final audio = ref.read(audioServiceProvider);
    final profile = ref.watch(localProfileProvider);
    final surrenderedAt = profile?.surrenderedAt;
    final receipt = ref.watch(followupServiceProvider).currentReceipt;
    final handoff = widget.stage.handoff ??
        const StageHandoff(app: 'Keepers of the Kingdom', storeUrl: 'TBD');
    final unlockedByDecision = receipt != null &&
        receipt.option == FollowupOption.baptism &&
        receipt.status != FollowupStatus.withdrawn;

    return Scaffold(
      body: WjBackground(
        glowColor: widget.stage.palette.glowColor,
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
                          tooltip: 'Back to Junction',
                          onPressed: () => Navigator.of(context).maybePop(),
                          icon: const Icon(
                            Icons.arrow_back_rounded,
                            color: WjColors.path,
                          ),
                        ),
                        Expanded(
                          child: Text(
                            widget.stage.name,
                            style: WjTextStyles.title.copyWith(
                              color: WjColors.path,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Support this project',
                          onPressed: () {
                            unawaited(audio.play(WjSfx.tap));
                            Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => const SupportProjectScreen(),
                              ),
                            );
                          },
                          icon: const Icon(
                            Icons.volunteer_activism_rounded,
                            color: WjColors.accentWarm,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Card(
                            child: Padding(
                              padding: const EdgeInsets.all(22),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.all(10),
                                        decoration: BoxDecoration(
                                          color: WjColors.accentWarm
                                              .withValues(alpha: 0.45),
                                          borderRadius:
                                              BorderRadius.circular(14),
                                        ),
                                        child: const Icon(
                                          Icons.home_rounded,
                                          color: WjColors.ink,
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Text(
                                          'Welcome to ${widget.stage.name}',
                                          style: WjTextStyles.title,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 12),
                                  const Text(
                                    'You have walked every line of Wonder Junction. Your daily devotional and every puzzle stay open whenever you want a quiet moment.',
                                    style: WjTextStyles.body,
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 14),
                          Card(
                            child: Padding(
                              padding: const EdgeInsets.all(20),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Row(
                                    children: [
                                      Icon(
                                        surrenderedAt != null
                                            ? Icons.favorite_rounded
                                            : Icons.wb_twilight_rounded,
                                        color: WjColors.bgMid,
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Text(
                                          surrenderedAt != null
                                              ? 'You chose to follow Jesus'
                                              : 'Open the Door — A Quiet Prayer',
                                          style: WjTextStyles.title,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    surrenderedAt != null
                                        ? 'You prayed to open your heart to Jesus. Whenever you feel ready, baptism below is a joyful next step to celebrate your new life.'
                                        : 'Before deciding on baptism, take a quiet private moment to confess your sin honestly and invite Jesus to lead your life.',
                                    style: WjTextStyles.body,
                                  ),
                                  const SizedBox(height: 14),
                                  OutlinedButton.icon(
                                    onPressed: () {
                                      unawaited(audio.play(WjSfx.tap));
                                      Navigator.of(context).push(
                                        MaterialPageRoute<void>(
                                          builder: (_) =>
                                              const OpenTheDoorScreen(),
                                        ),
                                      );
                                    },
                                    icon: const Icon(
                                      Icons.wb_twilight_rounded,
                                      color: WjColors.bgMid,
                                    ),
                                    label: Text(
                                      surrenderedAt != null
                                          ? 'Revisit the prayer'
                                          : 'Pause & pray with God first',
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 14),
                          FollowupFlowCard(
                            stageId: widget.stage.id,
                            onCompleted: () => setState(() {}),
                          ),
                          const SizedBox(height: 14),
                          Card(
                            child: Padding(
                              padding: const EdgeInsets.all(22),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Row(
                                    children: [
                                      const Icon(
                                        Icons.auto_stories_rounded,
                                        color: WjColors.bgMid,
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Text(
                                          handoff.app,
                                          style: WjTextStyles.title,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    unlockedByDecision
                                        ? 'Your next chapter is ready: deeper Scripture memory, mentoring, and growing in community.'
                                        : 'Our sibling discipleship app for Scripture memory, mentoring, and serving — ready whenever you decide to follow Christ.',
                                    style: WjTextStyles.body,
                                  ),
                                  const SizedBox(height: 16),
                                  FilledButton.icon(
                                    onPressed: () =>
                                        _openKeepersHandoff(handoff),
                                    icon: const Icon(Icons.open_in_new_rounded),
                                    label: Text('Explore ${handoff.app}'),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 14),
                          Card(
                            child: Padding(
                              padding: const EdgeInsets.all(20),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  const Text(
                                    'Support this project',
                                    style: WjTextStyles.title,
                                  ),
                                  const SizedBox(height: 6),
                                  const Text(
                                    'Every puzzle stays free for everyone. If Wonder Junction brought peace to your day, you can offer a small voluntary gift to keep it going.',
                                    style: WjTextStyles.body,
                                  ),
                                  const SizedBox(height: 14),
                                  OutlinedButton.icon(
                                    onPressed: () {
                                      unawaited(audio.play(WjSfx.tap));
                                      Navigator.of(context).push(
                                        MaterialPageRoute<void>(
                                          builder: (_) =>
                                              const SupportProjectScreen(),
                                        ),
                                      );
                                    },
                                    icon: const Icon(
                                      Icons.volunteer_activism_outlined,
                                      color: WjColors.bgMid,
                                    ),
                                    label: const Text(
                                      'Support this project',
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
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
