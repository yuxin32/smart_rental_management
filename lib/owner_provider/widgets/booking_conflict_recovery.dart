import 'package:flutter/material.dart';

const providerTimeUnavailableReason = 'Time unavailable';

Future<bool?> showBookingTimeConflict(
  BuildContext context,
) => showModalBottomSheet<bool>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (ctx) => SafeArea(
    top: false,
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Icon(Icons.event_busy_outlined, size: 32),
          const SizedBox(height: 12),
          const Text(
            'This time is no longer available',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 10),
          const Text(
            'The request was not accepted. Decline it so the Owner can choose another time or provider.',
          ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Decline & notify Owner'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Back to details'),
          ),
        ],
      ),
    ),
  ),
);

Future<String?> showProviderDeclineReason(BuildContext context) =>
    showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const _ProviderDeclineReasonSheet(),
    );

class _ProviderDeclineReasonSheet extends StatefulWidget {
  const _ProviderDeclineReasonSheet();
  @override
  State<_ProviderDeclineReasonSheet> createState() =>
      _ProviderDeclineReasonSheetState();
}

class _ProviderDeclineReasonSheetState
    extends State<_ProviderDeclineReasonSheet> {
  String? _reason;
  final _comment = TextEditingController();
  String? _error;
  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  void _confirm() {
    final reason = _reason;
    final extra = _comment.text.trim();
    if (reason == null || (reason == 'Other' && extra.length < 3)) {
      setState(
        () => _error = 'Choose a reason. For Other, add a short explanation.',
      );
      return;
    }
    Navigator.pop(context, [reason, if (extra.isNotEmpty) extra].join(' · '));
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        20,
        4,
        20,
        MediaQuery.viewInsetsOf(context).bottom + 24,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Decline request',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          const Text(
            'The Owner will see this reason and can request another time or provider.',
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<String>(
            initialValue: _reason,
            decoration: const InputDecoration(labelText: 'Reason'),
            items: [
              providerTimeUnavailableReason,
              'Service not suitable',
              'Other',
            ].map((r) => DropdownMenuItem(value: r, child: Text(r))).toList(),
            onChanged: (value) => setState(() {
              _reason = value;
              _error = null;
            }),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _comment,
            minLines: 2,
            maxLines: 4,
            maxLength: 240,
            decoration: const InputDecoration(
              labelText: 'Comment (optional)',
              hintText: 'Add details for the Owner',
            ),
          ),
          if (_error != null)
            Semantics(
              liveRegion: true,
              child: Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: _confirm,
            child: const Text('Decline & notify Owner'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Keep request'),
          ),
        ],
      ),
    ),
  );
}
