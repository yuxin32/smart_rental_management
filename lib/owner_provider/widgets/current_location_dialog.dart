import 'package:flutter/material.dart';

import '../services/device_location_service.dart';

class CurrentLocationDialog extends StatefulWidget {
  const CurrentLocationDialog({
    super.key,
    required this.provider,
    required this.readLocation,
  });

  final bool provider;
  final Future<DeviceLocation> Function() readLocation;

  @override
  State<CurrentLocationDialog> createState() => _CurrentLocationDialogState();
}

class _CurrentLocationDialogState extends State<CurrentLocationDialog> {
  DeviceLocation? _location;
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _read();
  }

  Future<void> _read() async {
    setState(() {
      _loading = true;
      _location = null;
      _error = null;
    });
    try {
      final result = await widget.readLocation();
      if (!result.isValid) {
        throw const DeviceLocationException(LocationFailure.unavailable);
      }
      if (mounted) setState(() => _location = result);
    } catch (error) {
      if (mounted) {
        setState(
          () => _error = error is DeviceLocationException
              ? error.message
              : const DeviceLocationException(
                  LocationFailure.unavailable,
                ).message,
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(_location == null ? 'Current location' : 'Use this location?'),
    scrollable: true,
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          widget.provider
              ? 'Confirm this is your service starting point.'
              : 'Only use this if you are at the rental unit.',
        ),
        const SizedBox(height: 16),
        if (_loading) ...[
          const Center(child: CircularProgressIndicator()),
          const SizedBox(height: 12),
          const Text('Finding your location…'),
        ],
        if (_location case final location?) ...[
          Text(
            '${location.latitude.toStringAsFixed(6)}, '
            '${location.longitude.toStringAsFixed(6)}',
          ),
          const SizedBox(height: 8),
          Text('Estimated accuracy: ±${location.accuracyMetres.ceil()} m'),
          if (location.accuracyMetres > 100) ...[
            const SizedBox(height: 8),
            const Text(
              'This location is approximate. Retry for a closer pin, '
              'or enter a map pin instead.',
            ),
          ],
          const SizedBox(height: 12),
          const Text('Your address and service area will stay as entered.'),
        ],
        if (_error != null)
          Text(
            _error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      if (!_loading) TextButton(onPressed: _read, child: const Text('Retry')),
      if (_location != null)
        FilledButton(
          onPressed: () => Navigator.pop(context, _location),
          child: const Text('Use this location'),
        ),
    ],
  );
}
