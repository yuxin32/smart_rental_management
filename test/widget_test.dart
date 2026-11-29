import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:smart_rental_management/main.dart';
import 'package:smart_rental_management/core/config/integrated_backend.dart';
import 'package:smart_rental_management/features/auth/presentation/pages/login_page.dart';
import 'package:smart_rental_management/owner_provider/screens/workspace_entry_screen.dart';
import 'package:smart_rental_management/owner_provider/screens/workspace_login_screen.dart';
import 'package:smart_rental_management/owner_provider/services/backend/supabase_backend_provider.dart';
import 'package:smart_rental_management/owner_provider/services/user_session.dart';

void main() {
  setUpAll(() {
    SharedPreferences.setMockInitialValues({});
    IntegratedBackend.instance = SupabaseBackendProvider(
      SupabaseClient(
        'https://entry-test.supabase.co',
        'synthetic-public-key',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
      ),
    );
  });
  tearDownAll(() async {
    IntegratedBackend.instance.emailConfirmation.dispose();
    await IntegratedBackend.instance.client.dispose();
  });

  testWidgets('Role selection opens separate login interfaces', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const SmartRentalApp());
    await tester.pumpAndSettle();

    expect(find.text('Welcome to'), findsOneWidget);
    expect(find.text('Smart Rental Management'), findsOneWidget);
    for (final title in [
      'Tenant',
      'Owner',
      'Service provider',
      'Administrator',
    ]) {
      expect(find.text(title), findsOneWidget);
    }
    expect(find.text('Owner & Cleaning Provider'), findsNothing);

    await tester.ensureVisible(find.text('Tenant'));
    await tester.tap(find.text('Tenant'));
    await tester.pumpAndSettle();

    expect(find.text('Tenant Login'), findsOneWidget);
    expect(find.text('Sign in as tenant'), findsOneWidget);

    await tester.tap(find.byTooltip('Back to role selection'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Administrator'));
    await tester.tap(find.text('Administrator'));
    await tester.pumpAndSettle();

    expect(find.text('Administrator Login'), findsOneWidget);
    expect(find.text('Sign in as administrator'), findsOneWidget);
  });

  for (final role in [UserRole.owner, UserRole.provider]) {
    testWidgets(
      '${role.name} opens direct login, registration and role selection',
      (tester) async {
        await tester.pumpWidget(const SmartRentalApp());
        await tester.pumpAndSettle();
        final title = role == UserRole.owner ? 'Owner' : 'Service provider';
        await tester.ensureVisible(find.text(title));
        await tester.tap(find.text(title));
        await tester.pumpAndSettle();
        final login = tester.widget<WorkspaceLoginScreen>(
          find.byType(WorkspaceLoginScreen),
        );
        expect(login.initialRole, role);
        expect(
          find.text(role == UserRole.owner ? 'Owner login' : 'Provider login'),
          findsOneWidget,
        );
        expect(find.text('Welcome to Smart Rental'), findsNothing);
        expect(find.byKey(const Key('welcome-log-in')), findsNothing);
        expect(find.text('Property Owner'), findsNothing);
        expect(find.text('Service Provider'), findsNothing);
        expect(IntegratedBackend.instance.client.auth.currentSession, isNull);

        final createAccount = find.text(
          role == UserRole.owner
              ? 'Register owner account'
              : 'Register provider account',
        );
        await tester.ensureVisible(createAccount);
        await tester.tap(createAccount);
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('registration-name')), findsOneWidget);
        expect(
          tester
              .widget<WorkspaceLoginScreen>(find.byType(WorkspaceLoginScreen))
              .initialRole,
          role,
        );
        await tester.tap(find.byType(BackButton));
        await tester.pumpAndSettle();
        expect(find.byType(LoginPage), findsOneWidget);
        expect(find.byType(WorkspaceEntryScreen), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final scale in [1.0, 2.0]) {
    testWidgets(
      'four entry cards remain scrollable at 320px text scale $scale',
      (tester) async {
        tester.view.physicalSize = const Size(320, 700);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          MaterialApp(
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: const LoginPage(),
          ),
        );
        await tester.ensureVisible(find.text('Administrator'));
        expect(find.text('Administrator').hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
