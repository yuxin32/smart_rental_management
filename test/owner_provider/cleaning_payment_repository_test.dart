import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:smart_rental_management/owner_provider/services/backend/cleaning_payment_repository.dart';
import 'support/cleaning_payment_fixture.dart';

void main() {
  late PaymentFixture fixture;
  setUp(() => fixture = PaymentFixture());
  tearDown(() => fixture.dispose());
  test('reads stored demo status with exact booking identity', () async {
    final value = await fixture.repository.status(paymentBooking);
    expect(value.status, CleaningPaymentStatus.unpaid);
    expect(value.amountMinor, 12550);
    expect(
      fixture.calls.single.url.path,
      '/rest/v1/rpc/cleaning_demo_payment_status',
    );
    expect(jsonDecode(fixture.calls.single.body), {
      'p_booking_id': paymentBooking,
    });
  });
  test('begin sends method and retry token, never a client price', () async {
    fixture.handler = (_) => jsonResponse(paymentJson(status: 'pending'));
    final value = await fixture.repository.begin(
      paymentBooking,
      CleaningPaymentMethod.card,
      paymentAttempt,
    );
    expect(value.attemptId, paymentAttempt);
    expect(jsonDecode(fixture.calls.single.body), {
      'p_booking_id': paymentBooking,
      'p_payment_method': 'card',
      'p_client_request_id': paymentAttempt,
    });
  });
  for (final state in [
    CleaningPaymentStatus.paid,
    CleaningPaymentStatus.failed,
    CleaningPaymentStatus.cancelled,
  ]) {
    test(
      'finishes explicit demo ${state.name} and rereads stored result',
      () async {
        fixture.handler = (_) => jsonResponse(paymentJson(status: state.name));
        final value = await fixture.repository.finish(
          paymentBooking,
          paymentAttempt,
          state,
        );
        expect(value.status, state);
        expect(jsonDecode(fixture.calls.single.body), {
          'p_attempt_id': paymentAttempt,
          'p_result': state.name,
        });
        expect(value.paidAt != null, state == CleaningPaymentStatus.paid);
      },
    );
  }
  test('rejects invalid IDs and unfinished results without network', () async {
    await expectLater(
      fixture.repository.status('bad'),
      throwsA(isA<CleaningPaymentException>()),
    );
    expect(
      () => fixture.repository.begin(
        paymentBooking,
        CleaningPaymentMethod.card,
        'bad',
      ),
      throwsA(isA<CleaningPaymentException>()),
    );
    expect(
      () => fixture.repository.finish(
        paymentBooking,
        paymentAttempt,
        CleaningPaymentStatus.pending,
      ),
      throwsA(isA<CleaningPaymentException>()),
    );
    expect(fixture.calls, isEmpty);
  });
  for (final operation in ['status', 'begin', 'finish']) {
    for (final change in [
      'different user',
      'same user new session',
      'session lost',
    ]) {
      test('$operation discards response after $change', () async {
        fixture.handler = (_) {
          switch (change) {
            case 'different user':
              fixture.auth.identity = otherPaymentActor;
            case 'same user new session':
              fixture.auth.signOutAndBackIn();
            case 'session lost':
              fixture.auth.hasSession = false;
          }
          return jsonResponse(paymentJson(status: 'pending'));
        };
        final request = switch (operation) {
          'begin' => fixture.repository.begin(
            paymentBooking,
            CleaningPaymentMethod.card,
            paymentAttempt,
          ),
          'finish' => fixture.repository.finish(
            paymentBooking,
            paymentAttempt,
            CleaningPaymentStatus.paid,
          ),
          _ => fixture.repository.status(paymentBooking),
        };
        await expectLater(
          request,
          throwsA(
            isA<CleaningPaymentException>().having(
              (e) => e.message,
              'message',
              contains('session changed'),
            ),
          ),
        );
      });
    }
  }
  test('no session fails before calling backend', () async {
    fixture.auth.hasSession = false;
    await expectLater(
      fixture.repository.status(paymentBooking),
      throwsA(isA<CleaningPaymentException>()),
    );
    expect(fixture.calls, isEmpty);
  });
  test('delayed sign-in event for the same current session is not a session change', () async {
    fixture.handler = (_) {
      fixture.auth.events.add(AuthState(AuthChangeEvent.signedIn, fixture.auth.currentSession));
      return jsonResponse(paymentJson());
    };
    expect((await fixture.repository.status(paymentBooking)).status, CleaningPaymentStatus.unpaid);
  });
  for (final code in ['PGRST202', '42501', '22023', 'PT409']) {
    test(
      'server $code is concise and does not expose backend error details',
      () async {
        fixture.handler = (_) => jsonResponse({
          'code': code,
          'message': 'PRIVATE BACKEND TEXT',
          'details': null,
          'hint': null,
        }, status: code == '42501' ? 403 : 400);
        await expectLater(
          fixture.repository.status(paymentBooking),
          throwsA(
            isA<CleaningPaymentException>().having(
              (e) => e.message,
              'message',
              isNot(contains('PRIVATE')),
            ),
          ),
        );
      },
    );
  }
  test('network failure is retryable and never becomes successful', () async {
    fixture.handler = (_) => throw http.ClientException('PRIVATE');
    await expectLater(
      fixture.repository.finish(
        paymentBooking,
        paymentAttempt,
        CleaningPaymentStatus.paid,
      ),
      throwsA(
        isA<CleaningPaymentException>().having(
          (e) => e.message,
          'message',
          contains('connection'),
        ),
      ),
    );
  });
  test('rejects real-payment-shaped, mismatched and malformed data', () {
    final valid = paymentJson(status: 'paid');
    for (final change in [
      {'simulation': false},
      {'mode': 'stripe'},
      {'currency': 'USD'},
      {'booking_id': otherPaymentActor},
      {'amount_minor': -1},
      {'paid_at': null},
      {'attempt_id': null},
      {'reference': 'REAL-123'},
      {'payment_method': 'unknown'},
    ]) {
      expect(
        () => CleaningPayment.parse({...valid, ...change}, paymentBooking),
        throwsA(isA<CleaningPaymentException>()),
      );
    }
    expect(
      () => CleaningPayment.parse({
        ...paymentJson(),
        'paid_at': '2030-01-01T12:00:00Z',
      }, paymentBooking),
      throwsA(isA<CleaningPaymentException>()),
    );
  });
}
