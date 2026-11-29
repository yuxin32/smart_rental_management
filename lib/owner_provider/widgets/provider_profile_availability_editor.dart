import 'package:flutter/material.dart';
import '../features/availability/domain/provider_setup.dart';
import 'provider_working_hours_dialogs.dart'
    show providerWeekdays, workingRangeLabel;
import 'provider_working_hours_summary.dart';
import 'time_slot_picker.dart';

/// Local form draft only. The profile's Save commits all sections atomically.
class ProviderProfileAvailabilityEditor extends StatefulWidget {
  const ProviderProfileAvailabilityEditor({
    super.key,
    required this.base,
    required this.changes,
    required this.dates,
    required this.confirmedDates,
    required this.onChanges,
    required this.onDates,
    this.enabled = true,
    this.now,
  });
  final ProviderWeeklyState base;
  final Map<int, List<ProviderWorkingRange>> changes;
  final Set<String> dates, confirmedDates;
  final ValueChanged<Map<int, List<ProviderWorkingRange>>> onChanges;
  final ValueChanged<Set<String>> onDates;
  final bool enabled;
  final DateTime Function()? now;
  @override
  State<ProviderProfileAvailabilityEditor> createState() =>
      _ProviderProfileAvailabilityEditorState();
}

class _ProviderProfileAvailabilityEditorState
    extends State<ProviderProfileAvailabilityEditor> {
  bool _expanded = false;
  final _editing = <int>{}, _more = <int>{};
  List<ProviderWorkingRange> _ranges(int day) =>
      widget.changes[day] ?? widget.base.rangesFor(day);
  void _change(int day, List<ProviderWorkingRange> ranges) {
    if (!widget.enabled) return;
    final error = widget.base.validateDay(day, ranges);
    if (error != null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error)));
      return;
    }
    final sorted = [...ranges]..sort((a, b) => a.start.compareTo(b.start));
    final original = widget.base.rangesFor(day);
    final equal =
        sorted.length == original.length &&
        List.generate(
          sorted.length,
          (i) =>
              sorted[i].start == original[i].start &&
              sorted[i].end == original[i].end,
        ).every((v) => v);
    final next = {...widget.changes};
    if (equal) {
      next.remove(day);
    } else {
      next[day] = sorted;
    }
    widget.onChanges(next);
  }

  Future<void> _time(int day, int index, bool start) async {
    final ranges = _ranges(day);
    final range = ranges[index];
    ProviderWorkingRange candidate(int value) => ProviderWorkingRange(
      start ? value : range.start,
      start ? range.end : value,
    );
    List<ProviderWorkingRange> withValue(int value) => [
      for (var i = 0; i < ranges.length; i++)
        i == index ? candidate(value) : ranges[i],
    ];
    final value = await showMinuteTimeSlotPicker(
      context: context,
      initialMinute: start ? range.start : range.end,
      title: start ? 'Working slot starts' : 'Working slot ends',
      description: 'Malaysia time (MYT)',
      firstMinute: start ? 0 : range.start + 120,
      lastMinute: start ? range.end - 120 : 1439,
      isSelectable: (v) => widget.base.validateDay(day, withValue(v)) == null,
    );
    if (!mounted || !widget.enabled || value == null) return;
    _change(day, withValue(value));
  }

  void _add(int day) {
    final ranges = _ranges(day);
    for (final minute in [
      ...List.generate(28, (i) => 480 + i * 30),
      ...List.generate(16, (i) => i * 30),
    ]) {
      final candidate = ProviderWorkingRange(minute, minute + 120);
      if (widget.base.validateDay(day, [...ranges, candidate]) == null) {
        setState(() => _editing.add(day));
        _change(day, [...ranges, candidate]);
        return;
      }
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'No room for another 2-hour slot. Review the existing hours.',
        ),
      ),
    );
  }

  DateTime get _today {
    final local = (widget.now?.call() ?? DateTime.now()).toUtc().add(
      const Duration(hours: 8),
    );
    return DateTime(local.year, local.month, local.day);
  }

  Future<void> _addDate() async {
    final first = _today, last = first.add(const Duration(days: 730));
    bool selectable(DateTime d) {
      final key = ProviderDayOffConstraints.dateKey(d);
      return !widget.confirmedDates.contains(key) &&
          !widget.dates.contains(key);
    }

    DateTime? initial;
    for (var d = first; !d.isAfter(last); d = d.add(const Duration(days: 1))) {
      if (selectable(d)) {
        initial = d;
        break;
      }
    }
    if (initial == null) return;
    final selected = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: first,
      lastDate: last,
      selectableDayPredicate: selectable,
      helpText: 'Add unavailable date',
    );
    if (mounted && widget.enabled && selected != null) {
      widget.onDates({
        ...widget.dates,
        ProviderDayOffConstraints.dateKey(selected),
      });
    }
  }

  Widget _day(int day) {
    final ranges = _ranges(day),
        edit = _editing.contains(day),
        more = _more.contains(day);
    return Column(
      key: ValueKey('profile-working-day-$day'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          children: [
            Text(
              providerWeekdays[day - 1],
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (edit)
                  Tooltip(
                    message: widget.base.countFor(day) > 0
                        ? 'Keep hours for confirmed jobs'
                        : 'Working day',
                    child: Switch(
                      value: ranges.isNotEmpty,
                      onChanged:
                          widget.enabled && widget.base.countFor(day) == 0
                          ? (v) => v ? _add(day) : _change(day, [])
                          : null,
                    ),
                  ),
                TextButton(
                  key: ValueKey('profile-edit-day-$day'),
                  onPressed: widget.enabled
                      ? () => setState(
                          () => edit ? _editing.remove(day) : _editing.add(day),
                        )
                      : null,
                  child: Text(edit ? 'Done' : 'Edit'),
                ),
              ],
            ),
          ],
        ),
        if (ranges.isEmpty) const Text('Off'),
        for (final indexed in (more ? ranges : ranges.take(2)).indexed)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: edit
                ? Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: widget.enabled
                              ? () => _time(day, indexed.$1, true)
                              : null,
                          child: Text(
                            ProviderSlotRules.databaseTime(indexed.$2.start),
                          ),
                        ),
                      ),
                      const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 5),
                        child: Text('–'),
                      ),
                      Expanded(
                        child: OutlinedButton(
                          onPressed: widget.enabled
                              ? () => _time(day, indexed.$1, false)
                              : null,
                          child: Text(
                            ProviderSlotRules.databaseTime(indexed.$2.end),
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Remove time slot',
                        onPressed:
                            widget.enabled &&
                                widget.base.validateDay(day, [
                                      for (var i = 0; i < ranges.length; i++)
                                        if (i != indexed.$1) ranges[i],
                                    ]) ==
                                    null
                            ? () => _change(day, [
                                for (var i = 0; i < ranges.length; i++)
                                  if (i != indexed.$1) ranges[i],
                              ])
                            : null,
                        icon: const Icon(Icons.delete_outline, size: 18),
                      ),
                    ],
                  )
                : Text(workingRangeLabel(indexed.$2)),
          ),
        if (ranges.length > 2)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              key: ValueKey('profile-more-day-$day'),
              onPressed: () =>
                  setState(() => more ? _more.remove(day) : _more.add(day)),
              child: Text(more ? 'Show less' : '+${ranges.length - 2} more'),
            ),
          ),
        if (widget.base.countFor(day) > 0)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              'Confirmed jobs need ${widget.base.required.where((r) => r.weekday == day).map((r) => workingRangeLabel(ProviderWorkingRange(r.start, r.end))).join(', ')}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        if (edit)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: widget.enabled && ranges.length < 12
                  ? () => _add(day)
                  : null,
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Add working slot'),
            ),
          ),
        const Divider(),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      OutlinedButton.icon(
        key: const Key('profile-edit-availability'),
        onPressed: widget.enabled
            ? () => setState(() => _expanded = !_expanded)
            : null,
        icon: Icon(_expanded ? Icons.expand_less : Icons.expand_more),
        label: Text(_expanded ? 'Collapse availability' : 'Edit availability'),
      ),
      const SizedBox(height: 8),
      if (!_expanded)
        ProviderWorkingHoursSummary(
          slots: [
            for (var day = 1; day <= 7; day++)
              for (final range in _ranges(day))
                {
                  'weekday': day,
                  'start_time': ProviderSlotRules.databaseTime(range.start),
                  'end_time': ProviderSlotRules.databaseTime(range.end),
                },
          ],
        ),
      if (_expanded) ...[
        for (var day = 1; day <= 7; day++) _day(day),
        Material(
          color: Colors.transparent,
          child: ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: const Text('Unavailable dates'),
            children: [
              for (final date in widget.dates.toList()..sort())
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(date),
                  trailing: IconButton(
                    tooltip: 'Remove unavailable date',
                    onPressed: widget.enabled
                        ? () => widget.onDates({...widget.dates}..remove(date))
                        : null,
                    icon: const Icon(Icons.close),
                  ),
                ),
              if (widget.dates.isEmpty)
                const Align(
                  alignment: Alignment.centerLeft,
                  child: Text('No blocked dates.'),
                ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: widget.enabled ? _addDate : null,
                  icon: const Icon(Icons.add),
                  label: const Text('Add unavailable date'),
                ),
              ),
            ],
          ),
        ),
        const Text('Changes are kept when you press Save changes.'),
      ],
    ],
  );
}
