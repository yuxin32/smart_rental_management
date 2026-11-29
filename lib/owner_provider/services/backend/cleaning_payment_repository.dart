import 'dart:async';
import 'package:supabase_flutter/supabase_flutter.dart';

enum CleaningPaymentStatus { unpaid, pending, paid, failed, cancelled }

enum CleaningPaymentMethod {
  card('Credit / Debit Card'),
  fpx('FPX Online Banking'),
  ewallet('e-Wallet');

  const CleaningPaymentMethod(this.label);
  final String label;
}

class CleaningPayment {
  const CleaningPayment._({
    required this.bookingId,
    required this.status,
    required this.amountMinor,
    required this.attemptId,
    required this.method,
    required this.reference,
    required this.paidAt,
  });
  final String bookingId;
  final CleaningPaymentStatus status;
  final int amountMinor;
  final String? attemptId, reference;
  final CleaningPaymentMethod? method;
  final DateTime? paidAt;

  factory CleaningPayment.parse(Object? raw, String bookingId) {
    if (raw is! Map ||
        raw['booking_id'] != bookingId ||
        raw['mode'] != 'demo' ||
        raw['simulation'] != true ||
        raw['currency'] != 'MYR' ||
        raw['amount_minor'] is! int ||
        (raw['amount_minor'] as int) < 0) {
      throw const CleaningPaymentException(
        'Could not verify demo payment details.',
      );
    }
    final status = CleaningPaymentStatus.values
        .where((v) => v.name == raw['status'])
        .firstOrNull;
    final method = CleaningPaymentMethod.values
        .where((v) => v.name == raw['payment_method'])
        .firstOrNull;
    final attempt = raw['attempt_id'],
        reference = raw['reference'],
        time = raw['paid_at'];
    final paidAt = time is String ? DateTime.tryParse(time) : null;
    if (status == null ||
        (status == CleaningPaymentStatus.unpaid
            ? attempt != null || method != null || reference != null
            : !_uuid(attempt) ||
                  method == null ||
                  reference != 'DEMO-$attempt' ||
                  raw['amount_minor'] <= 0) ||
        (status == CleaningPaymentStatus.paid) != (paidAt != null) ||
        time != null &&
            (time is! String ||
                paidAt == null ||
                !RegExp(r'(Z|[+-]\d{2}:\d{2})$').hasMatch(time))) {
      throw const CleaningPaymentException(
        'Could not verify demo payment details.',
      );
    }
    return CleaningPayment._(
      bookingId: bookingId,
      status: status,
      amountMinor: raw['amount_minor'] as int,
      attemptId: attempt as String?,
      method: method,
      reference: reference as String?,
      paidAt: paidAt,
    );
  }
}

bool _uuid(Object? value) =>
    value is String &&
    RegExp(
      r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
    ).hasMatch(value);

class CleaningPaymentException implements Exception {
  const CleaningPaymentException(this.message);
  final String message;
  @override
  String toString() => message;
}

const cleaningPaymentSessionError = CleaningPaymentException(
  'Your session changed. Reopen this booking after signing in.',
);

/// Explicit simulation only. No gateway, card details, funds or payout.
class CleaningPaymentRepository {
  const CleaningPaymentRepository(this.client);
  final SupabaseClient client;
  String? get currentUserId => client.auth.currentSession?.user.id;
  Stream<AuthState> get authChanges => client.auth.onAuthStateChange;
  Future<CleaningPayment> status(String id) => _run(
    id,
    (check) =>
        _rpc('cleaning_demo_payment_status', {'p_booking_id': id}, id, check),
  );
  Future<CleaningPayment> refresh(String id) => status(id);
  Future<CleaningPayment> begin(
    String id,
    CleaningPaymentMethod method,
    String requestId,
  ) {
    if (!_uuid(requestId)) {
      throw const CleaningPaymentException(
        'Reopen the demo payment and retry.',
      );
    }
    return _run(
      id,
      (check) => _rpc(
        'begin_cleaning_demo_payment',
        {
          'p_booking_id': id,
          'p_payment_method': method.name,
          'p_client_request_id': requestId,
        },
        id,
        check,
      ),
    );
  }

  Future<CleaningPayment> finish(
    String id,
    String attemptId,
    CleaningPaymentStatus result,
  ) {
    if (!_uuid(attemptId) ||
        ![
          CleaningPaymentStatus.paid,
          CleaningPaymentStatus.failed,
          CleaningPaymentStatus.cancelled,
        ].contains(result)) {
      throw const CleaningPaymentException('Choose a demo payment result.');
    }
    return _run(
      id,
      (check) => _rpc(
        'finish_cleaning_demo_payment',
        {'p_attempt_id': attemptId, 'p_result': result.name},
        id,
        check,
      ),
    );
  }

  Future<CleaningPayment> _rpc(
    String name,
    Map<String, dynamic> params,
    String id,
    void Function() check,
  ) async {
    check();
    final raw = await client
        .rpc(name, params: params)
        .timeout(const Duration(seconds: 20));
    check();
    return CleaningPayment.parse(raw, id);
  }

  Future<CleaningPayment> _run(
    String id,
    Future<CleaningPayment> Function(void Function() check) operation,
  ) async {
    final actor = currentUserId;
    if (actor == null || client.auth.currentUser?.id != actor) {
      throw cleaningPaymentSessionError;
    }
    if (!_uuid(id)) {
      throw const CleaningPaymentException(
        'Refresh this booking before paying.',
      );
    }
    var ended = false;
    final sessionToken = client.auth.currentSession?.accessToken;
    final subscription = authChanges.listen(
      (state) {
        if (state.event == AuthChangeEvent.signedOut ||
            state.event == AuthChangeEvent.signedIn &&
                state.session?.accessToken != sessionToken ||
            state.session?.user.id != actor) {
          ended = true;
        }
      },
      onError: (Object _) => ended = true,
      onDone: () => ended = true,
    );
    void check() {
      if (ended ||
          currentUserId != actor ||
          client.auth.currentUser?.id != actor) {
        throw cleaningPaymentSessionError;
      }
    }

    try {
      check();
      final payment = await operation(check);
      check();
      return payment;
    } catch (error) {
      check();
      if (error is CleaningPaymentException) rethrow;
      if (error is PostgrestException) {
        if (['PGRST202', '42883'].contains(error.code)) {
          throw const CleaningPaymentException(
            'Demo payments are not available yet. Refresh after setup.',
          );
        }
        if (error.code == '42501') {
          throw const CleaningPaymentException(
            'This account cannot update this demo payment.',
          );
        }
        if (error.code == '22023') {
          throw const CleaningPaymentException(
            'Check that cleaning is completed and has a saved price.',
          );
        }
        if (error.code == 'PT409') {
          throw const CleaningPaymentException(
            'Payment details changed. Refresh and retry.',
          );
        }
      }
      throw const CleaningPaymentException(
        'Could not update demo payment. Check your connection and retry.',
      );
    } finally {
      await subscription.cancel();
    }
  }
}
