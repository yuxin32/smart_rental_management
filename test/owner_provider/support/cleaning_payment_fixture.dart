import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:smart_rental_management/owner_provider/services/backend/cleaning_payment_repository.dart';

const paymentActor = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
const paymentBooking = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
const otherPaymentActor = 'cccccccc-cccc-4ccc-8ccc-cccccccccccc';
const paymentAttempt = 'dddddddd-dddd-4ddd-8ddd-dddddddddddd';

Map<String, dynamic> paymentJson({String status = 'unpaid'}) => {
  'booking_id': paymentBooking,
  'status': status,
  'amount_minor': 12550,
  'currency': 'MYR',
  'mode': 'demo',
  'simulation': true,
  'attempt_id': status == 'unpaid' ? null : paymentAttempt,
  'payment_method': status == 'unpaid' ? null : 'card',
  'reference': status == 'unpaid' ? null : 'DEMO-$paymentAttempt',
  'paid_at': status == 'paid' ? '2030-01-01T12:00:00Z' : null,
};

class PaymentAuthFixture extends GoTrueClient {
  PaymentAuthFixture()
    : super(url: 'https://fixture.invalid/auth/v1', autoRefreshToken: false);

  String? identity = paymentActor;
  bool hasSession = true;
  final events = StreamController<AuthState>.broadcast(sync: true);

  @override
  Stream<AuthState> get onAuthStateChange => events.stream;
  @override
  User? get currentUser => identity == null
      ? null
      : User(
          id: identity!,
          appMetadata: {},
          userMetadata: {},
          aud: 'authenticated',
          createdAt: '2030-01-01',
        );
  @override
  Session? get currentSession => !hasSession || currentUser == null
      ? null
      : Session(
          accessToken: 'synthetic-payment-access-token',
          refreshToken: 'synthetic-refresh-token',
          tokenType: 'bearer',
          user: currentUser!,
        );

  void signOutAndBackIn() {
    identity = null;
    events.add(AuthState(AuthChangeEvent.signedOut, null));
    identity = paymentActor;
    events.add(AuthState(AuthChangeEvent.signedIn, currentSession));
  }
}

class PaymentClientFixture extends SupabaseClient {
  PaymentClientFixture(this.fixture, http.Client transport)
    : super(
        'https://fixture.invalid',
        'sb_publishable_synthetic_fixture',
        httpClient: transport,
        authOptions: const AuthClientOptions(autoRefreshToken: false),
      );
  final PaymentAuthFixture fixture;
  @override
  GoTrueClient get auth => fixture;
}

class PaymentFixture {
  PaymentFixture() {
    transport = MockClient((request) async {
      calls.add(request);
      final response = await handler(request);
      return http.Response(
        response.body,
        response.statusCode,
        headers: response.headers,
        request: request,
      );
    });
    client = PaymentClientFixture(auth, transport);
    repository = CleaningPaymentRepository(client);
  }

  final auth = PaymentAuthFixture();
  final calls = <http.Request>[];
  late final MockClient transport;
  late final PaymentClientFixture client;
  late final CleaningPaymentRepository repository;
  FutureOr<http.Response> Function(http.Request) handler = (_) =>
      jsonResponse(paymentJson());

  List<String> get edgeActions => calls
      .where((r) => r.url.path == '/functions/v1/cleaning-checkout')
      .map((r) => (jsonDecode(r.body) as Map)['action'] as String)
      .toList();

  Future<void> dispose() async {
    await client.dispose();
    await auth.events.close();
    auth.dispose();
    transport.close();
  }
}

http.Response jsonResponse(Object? data, {int status = 200}) => http.Response(
  jsonEncode(data),
  status,
  headers: {'content-type': 'application/json'},
);
