import 'dart:async';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../services/backend/cleaning_payment_repository.dart';
import '../services/backend/supabase_booking_repository.dart';
import '../services/user_session.dart';

/// Stored DEMO outcomes. Never completes a booking or confirms real funds.
class CleaningPaymentCard extends StatefulWidget {
  const CleaningPaymentCard({
    super.key,
    required this.repository,
    required this.bookingId,
    required this.bookingStatus,
    required this.role,
  });
  final CleaningPaymentRepository repository;
  final String bookingId, bookingStatus;
  final UserRole role;
  @override
  State<CleaningPaymentCard> createState() => _CleaningPaymentCardState();
}

class _CleaningPaymentCardState extends State<CleaningPaymentCard>
    with WidgetsBindingObserver {
  StreamSubscription<AuthState>? _auth;
  Timer? _poll;
  CleaningPayment? _payment;
  String? _actor, _error, _requestId, _sessionToken;
  CleaningPaymentMethod? _requestMethod;
  bool _busy = false,
      _sessionEnded = false,
      _foreground = true,
      _sheetOpen = false;
  int _generation = 0;
  bool get _eligible => widget.bookingStatus == 'Completed';
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _bind();
  }

  void _bind() {
    _generation++;
    unawaited(_auth?.cancel());
    _poll?.cancel();
    _actor = widget.repository.currentUserId;
    _sessionToken = widget.repository.client.auth.currentSession?.accessToken;
    _payment = null;
    _error = null;
    _requestId = null;
    _requestMethod = null;
    _busy = false;
    _sessionEnded = false;
    if (!_eligible) return;
    _auth = widget.repository.authChanges.listen(
      (state) {
        if (state.event == AuthChangeEvent.signedOut ||
            state.event == AuthChangeEvent.signedIn &&
                state.session?.accessToken != _sessionToken ||
            state.session?.user.id != _actor) {
          _endSession();
        }
      },
      onError: (Object _) => _endSession(),
      onDone: _endSession,
    );
    unawaited(_refresh());
    _poll = Timer.periodic(const Duration(seconds: 10), (_) {
      if (mounted &&
          _foreground &&
          !_sheetOpen &&
          !_busy &&
          !_sessionEnded &&
          _payment?.status != CleaningPaymentStatus.paid &&
          ModalRoute.of(context)?.isCurrent == true) {
        unawaited(_refresh(quiet: true));
      }
    });
  }

  void _endSession() {
    if (!mounted) return;
    _poll?.cancel();
    setState(() {
      _generation++;
      _sessionEnded = true;
      _payment = null;
      _busy = false;
      _error = cleaningPaymentSessionError.message;
      _requestId = null;
      _requestMethod = null;
    });
  }

  @override
  void didUpdateWidget(CleaningPaymentCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.repository != widget.repository ||
        oldWidget.bookingId != widget.bookingId ||
        oldWidget.bookingStatus != widget.bookingStatus ||
        oldWidget.role != widget.role) {
      _bind();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (_foreground && _eligible && !_busy && !_sessionEnded && !_sheetOpen) {
      unawaited(_refresh());
    }
  }

  bool _current(int generation) =>
      mounted && generation == _generation && !_sessionEnded;
  void _checkSession() {
    if (_sessionEnded ||
        _actor == null ||
        widget.repository.currentUserId != _actor) {
      throw cleaningPaymentSessionError;
    }
  }

  Future<void> _refresh({bool quiet = false}) =>
      _run(() => widget.repository.refresh(widget.bookingId), quiet: quiet);
  Future<void> _pay() async {
    if (_busy || _sheetOpen || _sessionEnded || _payment == null) return;
    final generation = _generation, payment = _payment!;
    var method = payment.status == CleaningPaymentStatus.pending
        ? payment.method!
        : (_requestMethod ?? CleaningPaymentMethod.card);
    var result = CleaningPaymentStatus.paid;
    final lockedMethod =
        payment.status == CleaningPaymentStatus.pending || _requestId != null;
    _sheetOpen = true;
    final choice =
        await showModalBottomSheet<
          ({CleaningPaymentMethod method, CleaningPaymentStatus result})
        >(
          context: context,
          isScrollControlled: true,
          showDragHandle: true,
          builder: (context) => StatefulBuilder(
            builder: (context, change) => SafeArea(
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                  20,
                  4,
                  20,
                  20 + MediaQuery.viewInsetsOf(context).bottom,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Demo payment',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'RM ${(payment.amountMinor / 100).toStringAsFixed(2)}',
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    const SizedBox(height: 4),
                    const Text('Simulation only. No money will be charged.'),
                    const SizedBox(height: 16),
                    DropdownButtonFormField<CleaningPaymentMethod>(
                      initialValue: method,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Payment method',
                      ),
                      items: CleaningPaymentMethod.values
                          .map(
                            (m) => DropdownMenuItem(
                              value: m,
                              child: Text(m.label),
                            ),
                          )
                          .toList(),
                      onChanged: lockedMethod
                          ? null
                          : (value) => change(() => method = value!),
                    ),
                    const SizedBox(height: 12),
                    ExpansionTile(
                      title: const Text('Demo options'),
                      tilePadding: EdgeInsets.zero,
                      children: [
                        DropdownButtonFormField<CleaningPaymentStatus>(
                          initialValue: result,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Simulated result',
                          ),
                          items: const [
                            DropdownMenuItem(
                              value: CleaningPaymentStatus.paid,
                              child: Text('Success'),
                            ),
                            DropdownMenuItem(
                              value: CleaningPaymentStatus.failed,
                              child: Text('Failure'),
                            ),
                            DropdownMenuItem(
                              value: CleaningPaymentStatus.cancelled,
                              child: Text('Cancellation'),
                            ),
                          ],
                          onChanged: (value) => change(() => result = value!),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => Navigator.pop(context),
                            child: const Text('Back'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: FilledButton(
                            onPressed: () => Navigator.pop(context, (
                              method: method,
                              result: result,
                            )),
                            child: Text(
                              result == CleaningPaymentStatus.paid
                                  ? 'Confirm payment'
                                  : 'Simulate result',
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
    _sheetOpen = false;
    if (!_current(generation) || choice == null) return;
    await _run(() async {
      _checkSession();
      _requestId ??= BookingRequestToken.newV4();
      _requestMethod ??= choice.method;
      final pending = await widget.repository.begin(
        widget.bookingId,
        _requestMethod!,
        _requestId!,
      );
      _checkSession();
      if (!_current(generation)) return pending;
      setState(() => _payment = pending);
      return pending.status == CleaningPaymentStatus.pending
          ? widget.repository.finish(
              widget.bookingId,
              pending.attemptId!,
              choice.result,
            )
          : pending;
    });
  }

  Future<void> _cancel() async {
    final attempt = _payment?.attemptId, generation = _generation;
    if (attempt == null || _busy) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Cancel demo payment?'),
        content: const Text('Your cleaning booking will remain completed.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep payment'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Cancel payment'),
          ),
        ],
      ),
    );
    if (confirmed == true && _current(generation)) {
      await _run(
        () => widget.repository.finish(
          widget.bookingId,
          attempt,
          CleaningPaymentStatus.cancelled,
        ),
      );
    }
  }

  Future<void> _run(
    Future<CleaningPayment> Function() action, {
    bool quiet = false,
  }) async {
    if (_busy || !_eligible || _sessionEnded) return;
    final generation = _generation;
    setState(() {
      _busy = true;
      if (!quiet) _error = null;
    });
    try {
      _checkSession();
      final payment = await action();
      _checkSession();
      if (_current(generation)) {
        setState(() {
          _payment = payment;
          _error = null;
          if (payment.status != CleaningPaymentStatus.pending) {
            _requestId = null;
            _requestMethod = null;
          }
        });
      }
    } catch (error) {
      if (_current(generation) && !quiet) {
        setState(
          () => _error = error is CleaningPaymentException
              ? error.message
              : 'Could not update demo payment. Retry.',
        );
      }
    } finally {
      if (_current(generation)) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    _generation++;
    _poll?.cancel();
    unawaited(_auth?.cancel());
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_eligible) return const SizedBox.shrink();
    final payment = _payment, owner = widget.role == UserRole.owner;
    final pending = payment?.status == CleaningPaymentStatus.pending;
    final canPay =
        owner &&
        payment != null &&
        payment.amountMinor > 0 &&
        payment.status != CleaningPaymentStatus.paid;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(17),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Payment',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                const Chip(label: Text('Demo')),
              ],
            ),
            const Text('Simulated payment • No real charge'),
            if (payment != null) ...[
              const SizedBox(height: 8),
              Text(
                'RM ${(payment.amountMinor / 100).toStringAsFixed(2)} · ${switch (payment.status) {
                  CleaningPaymentStatus.unpaid => 'Unpaid',
                  CleaningPaymentStatus.pending => 'Pending',
                  CleaningPaymentStatus.paid => 'Paid (Demo)',
                  CleaningPaymentStatus.failed => 'Failed (Demo)',
                  CleaningPaymentStatus.cancelled => 'Cancelled (Demo)',
                }}',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              if (payment.amountMinor == 0)
                const Text(
                  'Saved price unavailable. Payment cannot be started.',
                ),
              if (payment.method != null) Text(payment.method!.label),
              if (payment.reference != null)
                Text(
                  'Reference: ${payment.reference}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              if (payment.paidAt != null)
                Text(
                  '${DateFormat('d MMM y, h:mm a').format(payment.paidAt!.toUtc().add(const Duration(hours: 8)))} MYT',
                ),
            ],
            if (_busy && payment == null)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: LinearProgressIndicator(),
              ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            Wrap(
              spacing: 8,
              children: [
                if (canPay)
                  FilledButton(
                    onPressed: _busy || _sessionEnded ? null : _pay,
                    child: Text(
                      pending
                          ? 'Resume payment'
                          : payment.status == CleaningPaymentStatus.unpaid
                          ? 'Pay now'
                          : 'Try again',
                    ),
                  ),
                if (owner && pending)
                  TextButton(
                    onPressed: _busy || _sessionEnded ? null : _cancel,
                    child: const Text('Cancel payment'),
                  ),
                TextButton(
                  onPressed: _busy || _sessionEnded ? null : _refresh,
                  child: Text(_error == null ? 'Refresh' : 'Retry'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
