import 'package:flutter/foundation.dart';

/// A signup callback only returns to sign-in. It never imports a URL session,
/// exchanges a code, confirms an account locally, or enables password recovery.
class EmailConfirmationController extends ChangeNotifier {
  EmailConfirmationController({
    required this.redirect,
    required this.canHandle,
  });

  final Uri? redirect;
  final bool Function() canHandle;
  String? message;
  bool get hasReturnLink => message != null;

  bool handleLink(Uri incoming) {
    final target = redirect;
    if (target == null ||
        incoming.scheme != target.scheme ||
        incoming.host != target.host ||
        incoming.port != target.port ||
        incoming.path != target.path ||
        incoming.userInfo.isNotEmpty) {
      return false;
    }
    if (!canHandle()) return true;

    // A callback is not proof of confirmation. The next password sign-in
    // checks the account's real confirmation status with Supabase.
    var valid = false;
    try {
      final parameters = incoming.queryParametersAll;
      final code = parameters['code'];
      valid =
          !incoming.hasFragment &&
          incoming.query.length <= 4096 &&
          parameters.length == 1 &&
          code?.length == 1 &&
          RegExp(r'^[a-zA-Z0-9_-]{8,2048}$').hasMatch(code!.single);
    } on FormatException {
      valid = false;
    }
    message = valid
        ? 'Email confirmation link opened. Sign in to continue.'
        : 'This confirmation link is invalid or has expired. Request a new email below.';
    notifyListeners();
    return true;
  }
}

Uri? emailConfirmationRedirect(String value, {required bool allowDevelopment}) {
  if (value.isEmpty) return null;
  final uri = Uri.parse(value);
  final native =
      allowDevelopment &&
      uri.scheme == 'io.smartrental.app' &&
      uri.host == 'auth-callback' &&
      uri.path.isEmpty &&
      !uri.hasPort;
  final web =
      uri.path == '/auth/confirm' &&
      ((uri.scheme == 'https' && !uri.hasPort) ||
          (allowDevelopment &&
              uri.scheme == 'http' &&
              ['localhost', '127.0.0.1', '[::1]'].contains(uri.host)));
  if ((!native && !web) ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty ||
      uri.hasQuery ||
      uri.hasFragment) {
    throw const FormatException('Configure a trusted email confirmation URL.');
  }
  return uri;
}
