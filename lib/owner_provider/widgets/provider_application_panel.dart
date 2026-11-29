import 'dart:async';
import 'package:flutter/material.dart';
import '../services/backend/provider_application_repository.dart';
import 'connected_route_lifecycle.dart';

/// Review status only. No booking actions and no client-side approval writes.
class ProviderApplicationPanel extends StatefulWidget {
  const ProviderApplicationPanel({
    super.key,
    required this.load,
    required this.resubmit,
    this.onStatusChanged,
    this.showSetup = false,
    this.onEditProfile,
    this.onServices,
  });
  final Future<ProviderApplication> Function() load;
  final Future<ProviderApplication> Function(ProviderApplication) resubmit;
  final VoidCallback? onStatusChanged, onEditProfile, onServices;
  final bool showSetup;
  @override
  State<ProviderApplicationPanel> createState() =>
      _ProviderApplicationPanelState();
}

class _ProviderApplicationPanelState extends State<ProviderApplicationPanel>
    with ConnectedRouteLifecycle<ProviderApplicationPanel> {
  ProviderApplication? _value;
  Timer? _timer;
  bool _loading = false, _busy = false, _uncertain = false;
  String? _error;
  @override
  void onConnectedRouteActivity(bool active) {
    _timer?.cancel();
    if (active) {
      _refresh();
      _timer = Timer.periodic(const Duration(seconds: 30), (_) => _refresh());
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    if (_loading || _busy || !mounted) return;
    setState(() => _loading = true);
    try {
      final value = await widget.load();
      if (!mounted) return;
      final changed = _value != null && _value!.status != value.status;
      setState(() {
        _value = value;
        _error = null;
        _uncertain = false;
      });
      if (changed || value.status == 'approved') widget.onStatusChanged?.call();
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not check approval status. Try again.');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _submit() async {
    final base = _value;
    if (_busy || _uncertain || base == null || !base.ready) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Submit for review?'),
        content: const Text(
          'Admin will review your updated details before you can receive new requests.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Submit'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await widget.resubmit(base);
      if (!mounted) return;
      setState(() => _value = result);
      widget.onStatusChanged?.call();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Application submitted for review.')),
      );
    } catch (_) {
      if (mounted) {
        setState(() {
          _uncertain = true;
          _error =
              'Submission not confirmed. Check status before trying again.';
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final value = _value;
    final colors = Theme.of(context).colorScheme;
    final returned = value?.status == 'changes_requested';
    final ink = widget.showSetup
        ? colors.onSurface
        : colors.onSecondaryContainer;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          color: widget.showSetup ? colors.surface : colors.secondaryContainer,
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        widget.showSetup && value?.status == 'pending'
                            ? 'Your application is under review'
                            : value?.label ?? 'Checking approval status',
                        style: TextStyle(
                          color: ink,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Icon(
                      returned
                          ? Icons.edit_note
                          : widget.showSetup
                          ? Icons.lock_outline
                          : Icons.schedule,
                      color: ink,
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  value?.status == 'approved'
                      ? 'Your profile is approved. You can receive cleaning requests.'
                      : returned
                      ? value!.reason ??
                            'Update the details requested by Admin.'
                      : value?.status == 'pending'
                      ? widget.showSetup
                            ? 'New requests become available after Admin approves your profile.'
                            : 'Admin is reviewing your application. You can still update your setup.'
                      : value == null
                      ? 'Checking your latest application.'
                      : 'New requests are unavailable. Check your profile status with Admin.',
                  style: TextStyle(color: ink),
                ),
                if (value != null &&
                    value.status != 'approved' &&
                    value.missing.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    childrenPadding: EdgeInsets.zero,
                    title: Text(
                      '${value.missing.length} setup items to finish',
                    ),
                    children: value.missing
                        .map(
                          (text) => ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(
                              Icons.radio_button_unchecked,
                              size: 18,
                            ),
                            title: Text(text),
                          ),
                        )
                        .toList(),
                  ),
                ],
                if (_error != null) ...[
                  const SizedBox(height: 8),
                  Semantics(liveRegion: true, child: Text(_error!)),
                  TextButton(
                    onPressed: _loading || _busy ? null : _refresh,
                    child: const Text('Check status'),
                  ),
                ],
                if (returned) ...[
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    key: const Key('provider-resubmit-application'),
                    onPressed:
                        _busy || _uncertain || !value!.ready || _error != null
                        ? null
                        : _submit,
                    icon: const Icon(Icons.send_outlined),
                    label: Text(_busy ? 'Submitting…' : 'Submit for review'),
                  ),
                ],
              ],
            ),
          ),
        ),
        if (widget.showSetup) ...[
          const SizedBox(height: 20),
          const Text(
            'Your setup',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Card(
            child: Column(
              children: [
                ListTile(
                  title: const Text('Profile details'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: widget.onEditProfile,
                ),
                const Divider(height: 1),
                ListTile(
                  title: const Text('Services & working hours'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: widget.onServices,
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
