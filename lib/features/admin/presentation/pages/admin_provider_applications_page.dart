import 'dart:async';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../core/config/integrated_backend.dart';
import '../../../../owner_provider/services/backend/provider_application_repository.dart';

class ProviderApplicationsShortcut extends StatefulWidget {
  const ProviderApplicationsShortcut({super.key, this.repository});
  final ProviderApplicationApi? repository;
  @override
  State<ProviderApplicationsShortcut> createState() =>
      _ProviderApplicationsShortcutState();
}

class _ProviderApplicationsShortcutState
    extends State<ProviderApplicationsShortcut>
    with WidgetsBindingObserver {
  late final ProviderApplicationApi _repo =
      widget.repository ??
      ProviderApplicationRepository(IntegratedBackend.instance);
  int? _count;
  bool _failed = false;
  Timer? _timer;
  bool _checking = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _startChecking();
    _load();
  }

  void _startChecking() {
    _timer?.cancel();
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    if (lifecycle != null && lifecycle != AppLifecycleState.resumed) return;
    _timer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted && (ModalRoute.of(context)?.isCurrent ?? true)) {
        _load();
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _timer?.cancel();
    if (state == AppLifecycleState.resumed) {
      _startChecking();
      _load();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _load() async {
    if (_checking) return;
    _checking = true;
    try {
      final result = await _repo.summary();
      if (mounted) {
        setState(() {
          _count = result['pending'] as int;
          _failed = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      _checking = false;
    }
  }

  Future<void> _open() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => AdminProviderApplicationsPage(repository: _repo),
      ),
    );
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) => Card(
    child: ListTile(
      contentPadding: const EdgeInsets.all(16),
      leading: const Icon(Icons.person_search_outlined),
      title: const Text(
        'Provider applications',
        style: TextStyle(fontWeight: FontWeight.w700),
      ),
      subtitle: Text(
        _failed
            ? 'Could not load applications'
            : _count == null
            ? 'Checking applications…'
            : '$_count awaiting review',
      ),
      trailing: _failed
          ? IconButton(
              onPressed: _load,
              icon: const Icon(Icons.refresh),
              tooltip: 'Retry applications',
            )
          : const Icon(Icons.chevron_right),
      onTap: _open,
    ),
  );
}

class AdminProviderApplicationsPage extends StatefulWidget {
  const AdminProviderApplicationsPage({super.key, this.repository});
  final ProviderApplicationApi? repository;
  @override
  State<AdminProviderApplicationsPage> createState() =>
      _AdminProviderApplicationsPageState();
}

class _AdminProviderApplicationsPageState
    extends State<AdminProviderApplicationsPage> {
  late final ProviderApplicationApi _repo =
      widget.repository ??
      ProviderApplicationRepository(IntegratedBackend.instance);
  final List<Map<String, dynamic>> _items = [];
  String _status = 'pending';
  bool _loading = true, _failed = false, _more = false;
  int _generation = 0;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool more = false}) async {
    final epoch = ++_generation;
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final result = await _repo.list(
        _status,
        before: more && _items.isNotEmpty ? _items.last : null,
      );
      if (!mounted || epoch != _generation) return;
      final rows = (result['items'] as List).map(
        (e) => Map<String, dynamic>.from(e as Map),
      );
      setState(() {
        if (!more) _items.clear();
        for (final row in rows) {
          if (!_items.any((e) => e['provider_id'] == row['provider_id'])) {
            _items.add(row);
          }
        }
        _more = result['has_more'] == true;
      });
    } catch (_) {
      if (mounted && epoch == _generation) setState(() => _failed = true);
    } finally {
      if (mounted && epoch == _generation) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Provider applications'),
      actions: [
        IconButton(
          onPressed: _loading ? null : _load,
          icon: const Icon(Icons.refresh),
          tooltip: 'Refresh applications',
        ),
      ],
    ),
    body: Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: DropdownButtonFormField<String>(
            initialValue: _status,
            decoration: const InputDecoration(labelText: 'Application status'),
            items: const [
              DropdownMenuItem(
                value: 'pending',
                child: Text('Awaiting approval'),
              ),
              DropdownMenuItem(
                value: 'changes_requested',
                child: Text('Changes requested'),
              ),
              DropdownMenuItem(value: 'approved', child: Text('Approved')),
            ],
            onChanged: (value) {
              if (value != null && value != _status) {
                setState(() {
                  _status = value;
                  _items.clear();
                });
                _load();
              }
            },
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _load,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                if (_loading && _items.isEmpty)
                  const Center(
                    child: Padding(
                      padding: EdgeInsets.all(30),
                      child: CircularProgressIndicator(),
                    ),
                  ),
                if (_failed)
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        const Text(
                          'Could not load applications. Check your connection and access.',
                        ),
                        TextButton(
                          onPressed: _loading ? null : _load,
                          child: const Text('Retry'),
                        ),
                      ],
                    ),
                  ),
                if (!_loading && !_failed && _items.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Text('No applications in this list.'),
                  ),
                ..._items.map(
                  (row) => Card(
                    child: ListTile(
                      leading: const CircleAvatar(
                        child: Icon(Icons.cleaning_services_outlined),
                      ),
                      title: Text(row['name'] as String? ?? 'Provider'),
                      subtitle: Text(row['service_area'] as String? ?? ''),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () async {
                        await Navigator.of(context).push<void>(
                          MaterialPageRoute(
                            builder: (_) => AdminProviderReviewPage(
                              providerId: row['provider_id'] as String,
                              repository: _repo,
                            ),
                          ),
                        );
                        if (mounted) await _load();
                      },
                    ),
                  ),
                ),
                if (_more)
                  TextButton(
                    onPressed: _loading ? null : () => _load(more: true),
                    child: const Text('Load more applications'),
                  ),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}

class AdminProviderReviewPage extends StatefulWidget {
  const AdminProviderReviewPage({
    super.key,
    required this.providerId,
    required this.repository,
  });
  final String providerId;
  final ProviderApplicationApi repository;
  @override
  State<AdminProviderReviewPage> createState() =>
      _AdminProviderReviewPageState();
}

class _AdminProviderReviewPageState extends State<AdminProviderReviewPage> {
  ProviderApplication? _value;
  final Set<String> _checks = {};
  bool _loading = true, _busy = false, _uncertain = false;
  String? _error;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (_busy) return;
    setState(() {
      _loading = true;
      _error = null;
      _checks.clear();
    });
    try {
      final value = await widget.repository.detail(widget.providerId);
      if (mounted) {
        setState(() {
          _value = value;
          _uncertain = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _error =
              'Could not load this application. Check your connection and access.',
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<String?> _reason() async {
    final controller = TextEditingController();
    final form = GlobalKey<FormState>();
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Request changes'),
        content: Form(
          key: form,
          child: TextFormField(
            controller: controller,
            autofocus: true,
            maxLength: 1000,
            minLines: 3,
            maxLines: 6,
            decoration: const InputDecoration(
              labelText: 'What should the provider update?',
              hintText: 'e.g. Add your contact number and working hours.',
            ),
            validator: (value) => (value?.trim().length ?? 0) < 5
                ? 'Enter at least 5 characters'
                : null,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (form.currentState!.validate()) {
                Navigator.pop(ctx, controller.text.trim());
              }
            },
            child: const Text('Send request'),
          ),
        ],
      ),
    );
    // Let the dialog route finish removing its TextField before disposal.
    await Future<void>.delayed(const Duration(milliseconds: 300));
    controller.dispose();
    return result;
  }

  Future<void> _decide(bool approve) async {
    final base = _value;
    if (base == null ||
        _busy ||
        _loading ||
        _uncertain ||
        base.status != 'pending') {
      return;
    }
    String? reason;
    if (approve) {
      if (!base.ready || _checks.length != 4) return;
      final yes = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Approve provider?'),
          content: Text(
            '${base.name} will be able to receive and accept cleaning requests.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Approve'),
            ),
          ],
        ),
      );
      if (yes != true) return;
    } else {
      reason = await _reason();
      if (reason == null) return;
    }
    if (!mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final value = await widget.repository.review(
        base,
        approve: approve,
        checks: _checks,
        reason: reason,
      );
      if (!mounted) return;
      setState(() {
        _value = value;
        _checks.clear();
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            approve
                ? 'Provider approved.'
                : 'Changes requested. The provider can update and resubmit.',
          ),
        ),
      );
    } catch (_) {
      if (mounted) {
        setState(() {
          _uncertain = true;
          _error =
              'Decision not confirmed. Reload the application before trying again.';
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _services(ProviderApplication value) => value
      .rows('packages')
      .map(
        (p) =>
            '${p['cleaner_count']} cleaner(s) · ${(p['duration_minutes'] as num) / 60} hours · RM ${(p['total_price'] as num).toStringAsFixed(2)}',
      )
      .join('\n');
  String _hours(ProviderApplication value) {
    const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    return value
        .rows('weekly_slots')
        .map(
          (s) =>
              '${days[(s['weekday'] as int) - 1]} · ${s['start_time'].toString().substring(0, 5)}–${s['end_time'].toString().substring(0, 5)}',
        )
        .join('\n');
  }

  Widget _check(
    ProviderApplication value,
    String key,
    String title,
    String subtitle,
  ) => CheckboxListTile(
    key: Key('review-check-$key'),
    controlAffinity: ListTileControlAffinity.leading,
    value: value.status == 'approved'
        ? value.checked(key)
        : _checks.contains(key),
    onChanged:
        _busy ||
            _loading ||
            _uncertain ||
            value.status != 'pending' ||
            !value.checked(key)
        ? null
        : (yes) => setState(() {
            if (yes == true) {
              _checks.add(key);
            } else {
              _checks.remove(key);
            }
          }),
    title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
    subtitle: Text(subtitle.isEmpty ? 'Not provided' : subtitle),
    secondary: value.checked(key)
        ? null
        : Icon(Icons.error_outline, color: Theme.of(context).colorScheme.error),
  );
  @override
  Widget build(BuildContext context) {
    final value = _value;
    final actionable =
        value != null &&
        value.status == 'pending' &&
        !_loading &&
        !_busy &&
        !_uncertain &&
        _error == null;
    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Review provider'),
          actions: [
            IconButton(
              onPressed: _busy || _loading ? null : _load,
              icon: const Icon(Icons.refresh),
              tooltip: 'Reload application',
            ),
          ],
        ),
        bottomNavigationBar: value?.status != 'pending'
            ? null
            : SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final request = OutlinedButton(
                        onPressed: actionable ? () => _decide(false) : null,
                        child: const Text('Request changes'),
                      );
                      final approve = FilledButton(
                        key: const Key('approve-provider'),
                        onPressed:
                            actionable && value.ready && _checks.length == 4
                            ? () => _decide(true)
                            : null,
                        child: Text(_busy ? 'Saving…' : 'Approve'),
                      );
                      if (constraints.maxWidth < 300 ||
                          MediaQuery.textScalerOf(context).scale(1) > 1.4) {
                        return Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            request,
                            const SizedBox(height: 8),
                            approve,
                          ],
                        );
                      }
                      return Row(
                        children: [
                          Expanded(child: request),
                          const SizedBox(width: 12),
                          Expanded(child: approve),
                        ],
                      );
                    },
                  ),
                ),
              ),
        body: _loading && value == null
            ? const Center(child: CircularProgressIndicator())
            : Column(
                children: [
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                      child: Semantics(
                        liveRegion: true,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              _error!,
                              style: TextStyle(
                                color: Theme.of(context).colorScheme.error,
                              ),
                            ),
                            TextButton(
                              onPressed: _busy || _loading ? null : _load,
                              child: const Text('Reload application'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.all(20),
                      children: [
                        if (value != null) ...[
                          Text(
                            value.name,
                            style: const TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(value.area),
                          const SizedBox(height: 12),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: Theme.of(
                                  context,
                                ).colorScheme.secondaryContainer,
                                borderRadius: BorderRadius.circular(18),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    value.status == 'approved'
                                        ? Icons.check_circle_outline
                                        : Icons.schedule,
                                  ),
                                  const SizedBox(width: 8),
                                  Flexible(child: Text(value.label)),
                                ],
                              ),
                            ),
                          ),
                          if (value.data['submitted_at'] is String)
                            Text(
                              'Submitted ${DateFormat('d MMM yyyy, h:mm a').format(DateTime.parse(value.data['submitted_at'] as String).toUtc().add(const Duration(hours: 8)))} MYT',
                            ),
                          if (value.reason != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 12),
                              child: Text(value.reason!),
                            ),
                          const SizedBox(height: 24),
                          Wrap(
                            spacing: 16,
                            runSpacing: 8,
                            alignment: WrapAlignment.spaceBetween,
                            children: [
                              Text(
                                value.status == 'pending'
                                    ? 'Review checklist'
                                    : 'Application details',
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              if (value.status == 'pending')
                                Text('${_checks.length}/4 reviewed'),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Card(
                            child: Column(
                              children: [
                                ListTile(
                                  leading: Icon(
                                    value.checked('email')
                                        ? Icons.check_circle_outline
                                        : Icons.error_outline,
                                  ),
                                  title: Text(
                                    value.checked('email')
                                        ? 'Email confirmed'
                                        : 'Email not confirmed',
                                  ),
                                  subtitle: Text(
                                    'System checked · ${value.email}',
                                  ),
                                ),
                                const Divider(height: 1),
                                _check(
                                  value,
                                  'business',
                                  'Business & contact details',
                                  '${value.name}\n${value.contact}',
                                ),
                                const Divider(height: 1),
                                _check(
                                  value,
                                  'location',
                                  'Service area & starting location',
                                  '${value.area}\n${value.origin}',
                                ),
                                const Divider(height: 1),
                                _check(
                                  value,
                                  'services',
                                  'Services & packages',
                                  _services(value),
                                ),
                                const Divider(height: 1),
                                _check(
                                  value,
                                  'hours',
                                  'Working hours',
                                  _hours(value),
                                ),
                              ],
                            ),
                          ),
                          if (value.status == 'pending' && !value.ready)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              child: Text(
                                'Approval is available after all required details are complete.',
                                style: TextStyle(
                                  color: Theme.of(context).colorScheme.error,
                                ),
                              ),
                            ),
                          ExpansionTile(
                            title: const Text('View full application'),
                            tilePadding: EdgeInsets.zero,
                            children: [
                              ListTile(
                                title: const Text('About the provider'),
                                subtitle: Text(
                                  value.data['bio'] as String? ?? '',
                                ),
                              ),
                              ListTile(
                                title: const Text('Services'),
                                subtitle: Text(
                                  value
                                      .rows('services')
                                      .map((s) => s['name'])
                                      .join(', '),
                                ),
                              ),
                              ListTile(
                                title: const Text('Coverage'),
                                subtitle: Text(
                                  value
                                      .rows('coverage')
                                      .map((s) => s['name'])
                                      .join(', '),
                                ),
                              ),
                              ...value
                                  .rows('packages')
                                  .map(
                                    (p) => ListTile(
                                      title: Text(
                                        'RM ${(p['total_price'] as num).toStringAsFixed(2)} · ${(p['duration_minutes'] as num) / 60} hours',
                                      ),
                                      subtitle: Text(
                                        p['package_scope'] as String,
                                      ),
                                    ),
                                  ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}
