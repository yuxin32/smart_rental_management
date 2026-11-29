// Compile this probe with dart compile js and run it on a loopback HTTP origin.
// It exercises the real callback scrubber without a Flutter browser-test runner
// whose own URL management interferes with history.replaceState tests.
import 'dart:convert';
import 'package:web/web.dart' as web;
import 'package:smart_rental_management/owner_provider/services/backend/recovery_web_callback.dart';

void main() {
  final passed = <String>[];
  void check(bool condition, String name) {
    if (!condition) throw StateError(name);
    passed.add(name);
  }

  try {
    web.window.history.replaceState(
      null,
      '',
      '/auth/confirm?code=synthetic_signup_code',
    );
    final signup = takeRecoveryWebCallback();
    check(
      signup?.path == '/auth/confirm' &&
          signup?.queryParameters['code'] == 'synthetic_signup_code',
      'signup captured',
    );
    check(
      web.window.location.pathname == '/' &&
          web.window.location.search.isEmpty &&
          web.window.location.hash.isEmpty,
      'signup URL scrubbed',
    );
    check(takeRecoveryWebCallback() == null, 'signup captured once');
    web.window.history.replaceState(
      null,
      '',
      '/auth/confirm#error=access_denied&error_code=otp_expired',
    );
    final expired = takeRecoveryWebCallback();
    check(
      expired?.fragment.contains('otp_expired') == true &&
          web.window.location.hash.isEmpty,
      'expired link captured and scrubbed',
    );
    web.window.history.replaceState(
      null,
      '',
      '/auth/recovery?code=synthetic_recovery_code',
    );
    check(
      takeRecoveryWebCallback()?.path == '/auth/recovery' &&
          web.window.location.pathname == '/' &&
          web.window.location.search.isEmpty,
      'password recovery preserved',
    );
    web.document.body!.textContent = jsonEncode({'passed': passed});
    web.document.body!.setAttribute('data-probe', 'passed');
  } catch (error) {
    web.document.body!.textContent = jsonEncode({
      'passed': passed,
      'error': error.toString(),
    });
    web.document.body!.setAttribute('data-probe', 'failed');
  }
}
