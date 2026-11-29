import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:smart_rental_management/owner_provider/services/backend/backend_config.dart';
import 'package:smart_rental_management/owner_provider/services/backend/email_confirmation_controller.dart';
import 'package:smart_rental_management/owner_provider/services/backend/supabase_auth_repository.dart';
import 'package:smart_rental_management/owner_provider/services/backend/supabase_backend_provider.dart';
import 'package:smart_rental_management/owner_provider/services/backend/recovery_link_listener.dart';
import 'package:smart_rental_management/owner_provider/screens/workspace_entry_screen.dart';
import 'package:smart_rental_management/owner_provider/screens/workspace_login_screen.dart';
import 'package:smart_rental_management/owner_provider/services/user_session.dart';
import 'support/recovery_sdk_fixture.dart';

const callback = 'io.smartrental.app://auth-callback';
const config = BackendConfig(
  url: 'https://aaaaaaaaaaaaaaaaaaaa.supabase.co',
  publishableKey: 'sb_publishable_synthetic_fixture',
  projectRef: 'aaaaaaaaaaaaaaaaaaaa',
  environmentName: 'staging',
  emailConfirmationRedirectUrl: callback,
);

class _NetworkBinding extends AutomatedTestWidgetsFlutterBinding {
  @override
  bool get overrideHttpClient => false;
}

class _PkceMemory extends GotrueAsyncStorage {
  final _values = <String, String>{};
  @override
  Future<String?> getItem({required String key}) async => _values[key];
  @override
  Future<void> setItem({required String key, required String value}) async {
    _values[key] = value;
  }

  @override
  Future<void> removeItem({required String key}) async {
    _values.remove(key);
  }
}

class _ResendRepository extends SupabaseAuthRepository {
  _ResendRepository(super.client, this.onResend);
  final Future<void> Function(String) onResend;
  @override
  Future<void> resendConfirmationEmail(String email) => onResend(email);
}

class _ResendBackend extends SupabaseBackendProvider {
  _ResendBackend(super.client, this.resendRepository)
    : super(config: config);
  final SupabaseAuthRepository resendRepository;
  @override
  SupabaseAuthRepository get auth => resendRepository;
}

void main() {
  _NetworkBinding();
  test('confirmation URL requires trusted signup path and staging scheme', () {
    expect(config.confirmationRedirect.toString(), callback);
    for (final value in [
      'io.smartrental.app://auth-callback/extra',
      'io.smartrental.app://auth-callback?next=https://evil.invalid',
      'smartrental://auth/recovery',
      'http://untrusted.invalid/auth/confirm',
      'https://app.fixture.invalid/auth/recovery',
    ]) {
      expect(
        () => emailConfirmationRedirect(value, allowDevelopment: true),
        throwsFormatException,
      );
    }
    expect(
      () => emailConfirmationRedirect(callback, allowDevelopment: false),
      throwsFormatException,
    );
    expect(
      emailConfirmationRedirect(
        'http://localhost:7391/auth/confirm',
        allowDevelopment: true,
      )!.path,
      '/auth/confirm',
    );
  });

  test(
    'signup return is only a sign-in notice, with strict callback matching',
    () {
      final controller = EmailConfirmationController(
        redirect: Uri.parse(callback),
        canHandle: () => true,
      );
      addTearDown(controller.dispose);
      expect(
        controller.handleLink(
          Uri.parse('$callback?code=synthetic_signup_code'),
        ),
        isTrue,
      );
      expect(controller.message, contains('Sign in to continue'));
      expect(controller.message, isNot(contains('Email verified')));
      for (final link in [
        'io.smartrental.app://other?code=synthetic_signup_code',
        'https://evil.invalid/auth/confirm?code=synthetic_signup_code',
        'smartrental://auth/recovery?code=synthetic_recovery_code',
        'io.smartrental.app://auth-callback/extra?code=synthetic_signup_code',
      ]) {
        expect(controller.handleLink(Uri.parse(link)), isFalse);
      }
    },
  );

  test(
    'expired, missing, duplicate and implicit-token links cannot claim success',
    () {
      final controller = EmailConfirmationController(
        redirect: Uri.parse(callback),
        canHandle: () => true,
      );
      addTearDown(controller.dispose);
      for (final suffix in [
        '',
        '?error=access_denied&error_code=otp_expired',
        '?code=synthetic_signup_code&code=duplicate',
        '#access_token=SYNTHETIC_PRIVATE_TOKEN&refresh_token=PRIVATE',
        '?code=synthetic_signup_code#type=recovery',
      ]) {
        controller.handleLink(Uri.parse('$callback$suffix'));
        expect(controller.message, contains('invalid or has expired'));
        expect(controller.message, isNot(contains('PRIVATE')));
      }
    },
  );

  test(
    'signed-in and active recovery states are not interrupted by signup links',
    () {
      final controller = EmailConfirmationController(
        redirect: Uri.parse(callback),
        canHandle: () => false,
      );
      addTearDown(controller.dispose);
      var notifications = 0;
      controller.addListener(() => notifications++);
      expect(
        controller.handleLink(
          Uri.parse('$callback?code=synthetic_signup_code'),
        ),
        isTrue,
      );
      expect(controller.hasReturnLink, isFalse);
      expect(notifications, 0);
    },
  );

  group('SDK requests', () {
    late SupabaseClient client;
    late SupabaseAuthRepository repository;
    final requests = <http.Request>[];
    var rateLimited = false;
    setUp(() {
      requests.clear();
      rateLimited = false;
      client = SupabaseClient(
        config.url,
        config.publishableKey,
        authOptions: AuthClientOptions(
          autoRefreshToken: false,
          pkceAsyncStorage: _PkceMemory(),
        ),
        httpClient: MockClient((request) async {
          requests.add(request);
          if (rateLimited) {
            return http.Response(
              jsonEncode({'code': 'over_email_send_rate_limit', 'msg': 'Wait'}),
              429,
              headers: {'x-supabase-api-version': '2024-01-01'},
            );
          }
          if (request.url.path.endsWith('/signup')) {
            return http.Response(
              jsonEncode({
                'id': 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
                'email': 'new-user@fixture.invalid',
                'aud': 'authenticated',
                'app_metadata': {},
                'user_metadata': {},
                'created_at': '2026-11-29T00:00:00Z',
              }),
              200,
            );
          }
          return http.Response('{}', 200);
        }),
      );
      repository = SupabaseAuthRepository(
        client,
        emailConfirmationRedirect: config.confirmationRedirect,
      );
    });
    tearDown(() async => client.dispose());

    test(
      'Owner and Provider signup send explicit confirmation redirect',
      () async {
        for (final role in [UserRole.owner, UserRole.provider]) {
          final result = await repository.register(
            email: 'new-user@fixture.invalid',
            password: 'SYNTHETIC_PASSWORD',
            role: role,
            contactNumber: '012-3456789',
            displayName: 'Fixture User',
            providerDetails: role == UserRole.provider
                ? const ProviderRegistrationDetails(
                    serviceArea: 'Setapak',
                    serviceOriginAddress: 'Fixture address',
                    hourlyRate: 40,
                  )
                : null,
          );
          expect(result.requiresEmailConfirmation, isTrue);
          expect(requests.last.url.queryParameters['redirect_to'], callback);
          expect(
            jsonDecode(requests.last.body)['data']['requested_role'],
            role.name,
          );
          expect(client.auth.currentSession, isNull);
        }
      },
    );

    test('resend uses signup and same redirect without logging in', () async {
      await repository.resendConfirmationEmail(' new-user@fixture.invalid ');
      expect(requests.single.url.path, '/auth/v1/resend');
      expect(requests.single.url.queryParameters['redirect_to'], callback);
      expect(jsonDecode(requests.single.body)['type'], 'signup');
      expect(
        jsonDecode(requests.single.body)['email'],
        'new-user@fixture.invalid',
      );
      expect(client.auth.currentSession, isNull);
    });

    test('resend propagates server rate limit for the UI', () async {
      rateLimited = true;
      await expectLater(
        repository.resendConfirmationEmail('new-user@fixture.invalid'),
        throwsA(
          isA<AuthException>().having(
            (e) => e.code,
            'code',
            'over_email_send_rate_limit',
          ),
        ),
      );
    });
  });

  test(
    'signup callback cannot activate password recovery or exchange a session',
    () async {
      final fixture = RecoverySdkFixture();
      await fixture.start();
      addTearDown(fixture.dispose);
      final confirmation = EmailConfirmationController(
        redirect: Uri.parse(callback),
        canHandle: () => true,
      );
      addTearDown(confirmation.dispose);
      final links = RecoveryLinkListener(
        fixture.recovery,
        emailConfirmation: confirmation,
      );
      await links.handleLink(Uri.parse('$callback?code=synthetic_signup_code'));
      expect(fixture.exchanges, 0);
      expect(fixture.recovery.blocksWorkspace, isFalse);
      expect(confirmation.hasReturnLink, isTrue);
      await fixture.recovery.requestEmail('test-user@fixture.invalid');
      await links.handleLink(fixture.link());
      expect(fixture.exchanges, 1);
      expect(fixture.recovery.blocksWorkspace, isTrue);
    },
  );

  testWidgets(
    'cold and warm signup return opens existing login without automatic authentication',
    (tester) async {
      final client = (await tester.runAsync(
        () async => SupabaseClient(
          config.url,
          config.publishableKey,
          authOptions: const AuthClientOptions(autoRefreshToken: false),
        ),
      ))!;
      final backend = SupabaseBackendProvider(client, config: config);
      addTearDown(() async {
        backend.emailConfirmation.dispose();
        await tester.runAsync(client.dispose);
      });
      await tester.pumpWidget(
        MaterialApp(home: WorkspaceEntryScreen(backend: backend)),
      );
      await tester.ensureVisible(
        find.byKey(const Key('welcome-create-account')),
      );
      await tester.tap(find.byKey(const Key('welcome-create-account')));
      await tester.pumpAndSettle();
      expect(find.text('Step 1 of 2 · Account details'), findsOneWidget);
      backend.emailConfirmation.handleLink(
        Uri.parse('$callback?code=synthetic_signup_code'),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('email-confirmation-notice')),
        findsOneWidget,
      );
      expect(find.text('Welcome back'), findsOneWidget);
      expect(find.text('Step 1 of 2 · Account details'), findsNothing);
      expect(client.auth.currentSession, isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        MaterialApp(home: WorkspaceEntryScreen(backend: backend)),
      );
      await tester.pumpAndSettle();
      expect(find.text('Welcome back'), findsOneWidget);
      expect(
        find.byKey(const Key('email-confirmation-notice')),
        findsOneWidget,
      );
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('resend validates email without requiring a password', (
    tester,
  ) async {
    var resends = 0;
    final client = (await tester.runAsync(
      () async => SupabaseClient(
        config.url,
        config.publishableKey,
        authOptions: AuthClientOptions(
          autoRefreshToken: false,
          pkceAsyncStorage: _PkceMemory(),
        ),
        httpClient: MockClient((request) async {
          return http.Response('{}', 200);
        }),
      ),
    ))!;
    final backend = _ResendBackend(
      client,
      _ResendRepository(client, (email) async {
        expect(email, 'new-user@fixture.invalid');
        resends++;
      }),
    );
    addTearDown(() async {
      backend.emailConfirmation.dispose();
      await tester.runAsync(client.dispose);
    });
    await tester.pumpWidget(
      MaterialApp(home: WorkspaceLoginScreen(backend: backend)),
    );
    final resend = find.byKey(const Key('resend-confirmation-email'));
    await tester.ensureVisible(resend);
    await tester.tap(resend);
    await tester.pumpAndSettle();
    expect(resends, 0);
    await tester.enterText(
      find.byType(TextFormField).first,
      'new-user@fixture.invalid',
    );
    await tester.ensureVisible(resend);
    await tester.tap(resend);
    await tester.pumpAndSettle();
    expect(resends, 1);
    expect(client.auth.currentSession, isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
