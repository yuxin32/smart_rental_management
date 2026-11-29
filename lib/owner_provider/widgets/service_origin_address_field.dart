import 'package:flutter/material.dart';
import '../content/malaysia_building_catalog.dart';
import 'building_name_field.dart';

/// Suggestions never assign GPS or change independently selected coverage.
class ServiceOriginAddressField extends StatefulWidget {
  const ServiceOriginAddressField({
    super.key,
    required this.controller,
    this.enabled = true,
  });
  final TextEditingController controller;
  final bool enabled;
  @override
  State<ServiceOriginAddressField> createState() =>
      _ServiceOriginAddressFieldState();
}

class _ServiceOriginAddressFieldState extends State<ServiceOriginAddressField> {
  final _building = TextEditingController(), _details = TextEditingController();
  bool _syncing = false;
  @override
  void initState() {
    super.initState();
    _read();
    widget.controller.addListener(_read);
    _building.addListener(_write);
    _details.addListener(_write);
  }

  void _read() {
    if (_syncing) return;
    _syncing = true;
    final value = widget.controller.text;
    final found = malaysiaBuildingCatalog
        .where((b) => value == b.name || value.startsWith('${b.name}, '))
        .firstOrNull;
    final split = found == null ? value.indexOf(', ') : found.name.length;
    _building.text =
        found?.name ?? (split < 0 ? value : value.substring(0, split));
    _details.text = split < 0 || split >= value.length
        ? ''
        : value.substring(split + 2);
    _syncing = false;
  }

  void _write() {
    if (_syncing) return;
    _syncing = true;
    widget.controller.text = [
      _building.text.trim(),
      _details.text.trim(),
    ].where((s) => s.isNotEmpty).join(', ');
    _syncing = false;
  }

  @override
  void didUpdateWidget(covariant ServiceOriginAddressField old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller.removeListener(_read);
      _read();
      widget.controller.addListener(_read);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_read);
    _building.dispose();
    _details.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Text(
        'Starting point · Private',
        style: TextStyle(fontWeight: FontWeight.w600),
      ),
      const SizedBox(height: 10),
      BuildingNameField(
        controller: _building,
        address: _details,
        enabled: widget.enabled,
        catalogOptions: malaysiaBuildingCatalog
            .map((b) => b.suggestion)
            .toList(),
        labelText: 'Building / location',
        hintText: 'Search or enter a location',
        helperText:
            'Choose a KL / Selangor suggestion, or enter your own location.',
      ),
      TextFormField(
        controller: _details,
        enabled: widget.enabled,
        maxLength: 500,
        decoration: const InputDecoration(
          labelText: 'Address details (optional)',
          hintText: 'e.g. Street name or office address',
          counterText: '',
        ),
        validator: (_) => widget.controller.text.trim().length > 500
            ? 'Keep your full starting address within 500 characters.'
            : null,
      ),
      const SizedBox(height: 6),
      const Text('Your starting address stays private.'),
    ],
  );
}
