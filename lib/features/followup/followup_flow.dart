import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../core/audio/audio_service.dart';
import 'consent_sheet.dart';
import 'followup_models.dart';

/// Story-moment next-step check (`design-doc.md` §5, `followup-and-consent.md` §1).
///
/// All four choices can open [ConsentSheet] so the player may optionally share
/// a question or reason, while nothing is ever sent unless the player enters
/// contact details, ticks consent, and submits.
class FollowupFlowCard extends ConsumerStatefulWidget {
  const FollowupFlowCard({
    super.key,
    required this.stageId,
    this.onCompleted,
  });

  final String stageId;
  final VoidCallback? onCompleted;

  @override
  ConsumerState<FollowupFlowCard> createState() => _FollowupFlowCardState();
}

class _FollowupFlowCardState extends ConsumerState<FollowupFlowCard> {
  String? _gentleMessage;

  Future<void> _openConsent(
    FollowupOption option, {
    String? dismissedMessage,
  }) async {
    unawaited(ref.read(audioServiceProvider).play(WjSfx.tap));
    final receipt = await showConsentSheet(
      context,
      option: option,
      stageId: widget.stageId,
    );
    if (!mounted) return;
    if (receipt != null) {
      setState(() {
        _gentleMessage =
            'Your request has been saved. Someone from ALIVE-NG will respond within 10 minutes — or manage contact anytime in Settings.';
      });
      widget.onCompleted?.call();
    } else if (dismissedMessage != null) {
      setState(() {
        _gentleMessage = dismissedMessage;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Is there a next step you feel ready for?',
              style: WjTextStyles.title,
            ),
            const SizedBox(height: 8),
            const Text(
              'Only you choose your pace. Nothing is shared unless you ask.',
              style: WjTextStyles.body,
            ),
            const SizedBox(height: 16),
            _NextStepTile(
              icon: Icons.water_drop_outlined,
              label: FollowupOption.baptism.label,
              onTap: () => _openConsent(FollowupOption.baptism),
            ),
            const SizedBox(height: 10),
            _NextStepTile(
              icon: Icons.forum_outlined,
              label: FollowupOption.talkFirst.label,
              onTap: () => _openConsent(FollowupOption.talkFirst),
            ),
            const SizedBox(height: 10),
            _NextStepTile(
              icon: Icons.directions_walk_rounded,
              label: FollowupOption.notYet.label,
              onTap: () => _openConsent(
                FollowupOption.notYet,
                dismissedMessage:
                    'There is no rush at all. Nothing was sent — keep walking at your own pace.',
              ),
            ),
            const SizedBox(height: 10),
            _NextStepTile(
              icon: Icons.help_outline_rounded,
              label: FollowupOption.questions.label,
              onTap: () => _openConsent(
                FollowupOption.questions,
                dismissedMessage:
                    'Honest questions are always welcome. Nothing was sent unless you choose to submit.',
              ),
            ),
            if (_gentleMessage != null) ...[
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: WjColors.gentle,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(_gentleMessage!, style: WjTextStyles.body),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _NextStepTile extends StatelessWidget {
  const _NextStepTile({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        constraints: const BoxConstraints(minHeight: 52),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: WjColors.pathDot.withValues(alpha: 0.5),
          ),
        ),
        child: Row(
          children: [
            Icon(icon, color: WjColors.bgMid),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                style: WjTextStyles.body.copyWith(fontWeight: FontWeight.w600),
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: WjColors.inkSoft),
          ],
        ),
      ),
    );
  }
}
