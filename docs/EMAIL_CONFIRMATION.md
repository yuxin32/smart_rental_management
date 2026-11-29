# Owner / Provider email confirmation

The previous signup omitted `emailRedirectTo`. Hosted Auth therefore sent users
to the shared default `http://localhost:3000`, which has no running confirmation
page. Email confirmation is enabled and must remain enabled.

## Current return flow

1. Owner or Provider registers with their real email address.
2. Both signup and **Resend confirmation email** explicitly request the signup
   destination, rather than the project's shared Site URL.
3. Supabase processes the email verification link, then returns to:
   - Android Staging: `io.smartrental.app://auth-callback` (already registered in
     the Android manifest).
   - Flutter Web: the same running browser origin, at `/auth/confirm`.
4. Cold-start and warm-app callbacks open the existing Owner / Provider login
   form. A callback alone does not grant access or claim that verification
   succeeded. The user signs in with their password; Supabase checks actual
   email confirmation and the application checks role and profile.
5. Expired or malformed links show a concise message and the resend action.

The signup handler does not exchange codes, import access/refresh tokens, log
any URL credentials, change a password or approve a Provider. It ignores signup
callbacks while an account is signed in or password recovery is active. Browser
callback query and fragment data are removed from the address bar before
asynchronous initialization. Password recovery uses its own existing path.

## Hosted settings

`tools/configure_email_confirmation_redirects.py --apply` adds only the missing
signup entries in **Authentication > URL Configuration > Redirect URLs**:

- `io.smartrental.app://auth-callback`
- `http://localhost:*/auth/confirm`
- `http://127.0.0.1:*/auth/confirm`

The loopback port wildcard supports Flutter's development ports. Paths remain
limited to signup confirmation; no wildcard remote website is permitted. The
script preserves existing redirects, the shared Site URL, Tenant invitations,
email confirmation, SMTP and all other declared/remote settings. It previews
and verifies the scoped change and writes private before/after receipts under
the ignored `output/package-hosted-private/email-confirmation-config/` folder.
This is an Auth configuration change, not a database migration.

Deployment status on 29 November 2026: the current CLI account can read Auth
settings, but the scoped update was rejected with HTTP 403 (insufficient
privileges). A read after the attempt confirmed the allow-list is still empty.
The project's Owner/Administrator must add the three entries above and save.
Until then, Supabase may fall back to the old localhost Site URL even though
the updated app requests the correct callback. Do not mark hosted confirmation
or real email delivery as passed before completing this step and device testing.

The normal application `supabase/config.toml` is intentionally unchanged so a
future deployment cannot overwrite teammate-managed Auth configuration.
Non-integrated builds can supply `AUTH_EMAIL_CONFIRMATION_REDIRECT_URL`.
Production needs a deployed, verified HTTPS/app-link destination; this change
does not remove the existing release-build restriction on development schemes.

## Manual verification

- Run the latest integrated project in Android Studio (Android device/emulator)
  or Flutter Web. No APK rebuild was requested for this change.
- Register Owner, then repeat with Provider using an address you can read.
- Open the newest confirmation email on the device running the app. Android
  may ask to open Smart Rental. The app should show its existing sign-in form.
- Enter the same registered email/password and choose the correct role.
- Repeat with the app closed, and with it already on registration/login.
- For an old localhost email, enter that email on the updated login screen and
  select **Resend confirmation email**, then use the newest message. Old email
  URLs and an already-installed older APK are not rewritten by source changes.
- Check expired-link, resend rate-limit, password-reset and existing-session
  behavior separately. Do not use manual admin confirmation as a substitute
  for proving real email delivery.

For Web, the development server must stay running. A localhost email opened on
another phone cannot reach the laptop's server. Cross-device Web testing needs
a deployed HTTPS build with its exact confirmation URL added to the allow-list.

References: [Signup](https://supabase.com/docs/reference/dart/auth-signup),
[Resend](https://supabase.com/docs/reference/dart/auth-resend),
[Redirect URLs](https://supabase.com/docs/guides/auth/redirect-urls).

## Verification on 29 November 2026

- 30 Flutter tests passed across signup callbacks and SDK requests, login/role
  selection, connected Profile and Notifications/Help regressions.
- The actual Dart browser callback scrubber was compiled to JavaScript and
  exercised in headless Chromium on a loopback HTTP origin. Five checks passed:
  signup capture, URL cleanup, one-time capture, expired-link cleanup and
  unchanged password-recovery capture.
- The attempted scoped hosted update returned 403. Remote settings were read
  again and remained unchanged. Real mailbox delivery, phone app switching and
  the final hosted signup-to-login path still require the administrator step
  and manual device validation. No APK was generated.
