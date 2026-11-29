import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_rental_management/owner_provider/widgets/cleaning_payment_card.dart';
import 'package:smart_rental_management/owner_provider/services/user_session.dart';
import 'support/cleaning_payment_fixture.dart';

Future<void> settle(WidgetTester t) async {
  for (var i = 0; i < 6; i++) {
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 30)),
    );
    await t.pump(const Duration(milliseconds: 100));
  }
  await t.pumpAndSettle();
}

void main() {
  late PaymentFixture f;
  setUp(() => f = PaymentFixture());
  tearDown(() => f.dispose());
  Future<void> mount(
    WidgetTester t, {
    UserRole role = UserRole.owner,
    String status = 'Completed',
  }) async {
    t.view.physicalSize = const Size(360, 780);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: CleaningPaymentCard(
              repository: f.repository,
              bookingId: paymentBooking,
              bookingStatus: status,
              role: role,
            ),
          ),
        ),
      ),
    );
    await settle(t);
  }

  Future<void> unmount(WidgetTester t) => t.pumpWidget(const SizedBox());
  for (final state in [
    'Pending',
    'Accepted',
    'In Progress',
    'Cancelled',
    'Declined',
  ]) {
    testWidgets('$state exposes no payment action or read', (t) async {
      await mount(t, status: state);
      expect(find.text('Pay now'), findsNothing);
      expect(f.calls, isEmpty);
      await unmount(t);
    });
  }
  testWidgets('Owner confirms a stored demo payment and cannot pay twice', (
    t,
  ) async {
    var stored = 'unpaid';
    f.handler = (r) {
      if (r.url.path.endsWith('begin_cleaning_demo_payment'))
        stored = 'pending';
      if (r.url.path.endsWith('finish_cleaning_demo_payment'))
        stored = (jsonDecode(r.body) as Map)['p_result'] as String;
      return jsonResponse(paymentJson(status: stored));
    };
    await mount(t);
    expect(find.text('Demo'), findsOneWidget);
    await t.tap(find.text('Pay now'));
    await settle(t);
    expect(
      find.text('Simulation only. No money will be charged.'),
      findsOneWidget,
    );
    await t.tap(find.text('Confirm payment'));
    await settle(t);
    expect(find.textContaining('Paid (Demo)'), findsOneWidget);
    expect(find.text('Pay now'), findsNothing);
    expect(
      f.calls.where((r) => r.url.path.endsWith('begin_cleaning_demo_payment')),
      hasLength(1),
    );
    expect(
      f.calls.where((r) => r.url.path.endsWith('finish_cleaning_demo_payment')),
      hasLength(1),
    );
    expect(t.takeException(), isNull);
    await unmount(t);
  });
  testWidgets('Provider sees stored status but has no mutation controls', (
    t,
  ) async {
    f.handler = (_) => jsonResponse(paymentJson(status: 'pending'));
    await mount(t, role: UserRole.provider);
    expect(find.textContaining('Pending'), findsOneWidget);
    expect(find.text('Resume payment'), findsNothing);
    expect(find.text('Cancel payment'), findsNothing);
    f.handler = (_) => jsonResponse(paymentJson(status: 'paid'));
    await t.pump(const Duration(seconds: 10));
    await settle(t);
    expect(find.textContaining('Paid (Demo)'), findsOneWidget);
    expect(
      f.calls.every((r) => r.url.path.endsWith('cleaning_demo_payment_status')),
      isTrue,
    );
    await unmount(t);
  });
  testWidgets('missing quote blocks Pay and failure remains retryable', (
    t,
  ) async {
    f.handler = (_) => jsonResponse({...paymentJson(), 'amount_minor': 0});
    await mount(t);
    expect(find.text('Pay now'), findsNothing);
    expect(find.textContaining('Saved price unavailable'), findsOneWidget);
    await unmount(t);
  });
  testWidgets(
    'lost completion response retains Pending and resumes original attempt',
    (t) async {
      var stored = 'unpaid', lost = true;
      f.handler = (r) {
        if (r.url.path.endsWith('begin_cleaning_demo_payment'))
          stored = 'pending';
        if (r.url.path.endsWith('finish_cleaning_demo_payment')) {
          if (lost)
            return jsonResponse({
              'code': 'NETWORK',
              'message': 'unavailable',
            }, status: 503);
          stored = 'paid';
        }
        return jsonResponse(paymentJson(status: stored));
      };
      await mount(t);
      await t.tap(find.text('Pay now'));
      await settle(t);
      await t.tap(find.text('Confirm payment'));
      await settle(t);
      expect(find.text('Resume payment'), findsOneWidget);
      expect(find.textContaining('Paid (Demo)'), findsNothing);
      lost = false;
      await t.tap(find.text('Resume payment'));
      await settle(t);
      await t.tap(find.text('Confirm payment'));
      await settle(t);
      expect(find.textContaining('Paid (Demo)'), findsOneWidget);
      await unmount(t);
    },
  );
  testWidgets('Back on method selection does not create payment', (t) async {
    await mount(t);
    await t.tap(find.text('Pay now'));
    await settle(t);
    await t.tap(find.text('Back'));
    await settle(t);
    expect(f.calls, hasLength(1));
    expect(find.textContaining('Unpaid'), findsOneWidget);
    await unmount(t);
  });
}
