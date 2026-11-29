import 'package:flutter/material.dart';
import 'coach_mark.dart';

/// Illustration is deliberately inert: a tour must never accept a real job.
class RequestReplyIllustration extends StatelessWidget {
  const RequestReplyIllustration({super.key, this.example = false});
  final bool example;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        example ? 'Example · Inside Booking details' : 'Inside Booking details',
        style: Theme.of(context).textTheme.bodySmall,
      ),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          Chip(label: const Text('Decline')),
          Chip(
            label: const Text('Accept request'),
            backgroundColor: Theme.of(context).colorScheme.primaryContainer,
          ),
        ],
      ),
    ],
  );
}

class ProviderRequestResponseActions extends StatefulWidget {
  const ProviderRequestResponseActions({
    super.key,
    required this.busy,
    required this.onAccept,
    required this.onDecline,
    this.showGuide = false,
  });
  final bool busy, showGuide;
  final VoidCallback onAccept, onDecline;
  @override
  State<ProviderRequestResponseActions> createState() =>
      _ProviderRequestResponseActionsState();
}

class _ProviderRequestResponseActionsState
    extends State<ProviderRequestResponseActions> {
  final _target = GlobalKey();
  @override
  Widget build(BuildContext context) {
    final actions = Container(
      key: _target,
      child: LayoutBuilder(
        builder: (context, c) {
          final decline = OutlinedButton(
            onPressed: widget.busy ? null : widget.onDecline,
            child: const Text('Decline'),
          );
          final accept = FilledButton(
            onPressed: widget.busy ? null : widget.onAccept,
            child: const Text('Accept request'),
          );
          return c.maxWidth < 320 ||
                  MediaQuery.textScalerOf(context).scale(1) > 1.4
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [decline, const SizedBox(height: 8), accept],
                )
              : Row(
                  children: [
                    Expanded(child: decline),
                    const SizedBox(width: 10),
                    Expanded(child: accept),
                  ],
                );
        },
      ),
    );
    if (!widget.showGuide) return actions;
    return CoachMarkOverlay(
      setId: 'provider_request_reply_v2',
      marks: [
        CoachMark(
          id: 'reply',
          title: 'Reply to the request',
          body:
              'Check the job details, then choose Accept request or Decline. This guide does not send a reply.',
          icon: Icons.fact_check_outlined,
          accent: Theme.of(context).colorScheme.primary,
          targetKey: _target,
          progressLabel: '4 / 4',
        ),
      ],
      child: actions,
    );
  }
}
