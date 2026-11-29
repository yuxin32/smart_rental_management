import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:smart_rental_management/owner_provider/screens/provider_edit_profile_screen.dart';
import 'package:smart_rental_management/owner_provider/services/backend/provider_profile_snapshot.dart';
import 'package:smart_rental_management/owner_provider/services/backend/service_location.dart';
import 'package:smart_rental_management/owner_provider/theme/app_theme.dart';
import 'support/profile_fixture.dart';

void main() {
  Future<void> mount(
    WidgetTester tester, {
    bool coverageSelected = true,
    Future<ProviderProfileSnapshot> Function(
      ProviderProfileDraft,
      ProviderProfileSnapshot,
    )?
    save,
  }) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final profile = profileReport(
      overrides: {
        'location': {
          'area_ids': coverageSelected ? ['setapak'] : <String>[],
          'pin_link': '',
        },
      },
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: ProviderEditProfileScreen(
          provider: profile.presentation,
          snapshot: profile,
          canEditConnected: () => true,
          onSaveConnected: save ?? (draft, base) async => base,
          onReloadConnected: () async => profile,
          loadServiceAreas: () async => const [
            ServiceAreaOption('setapak', 'Setapak'),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('profile-Display name')),
      'Updated Provider',
    );
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    await tester.drag(
      find.byType(SingleChildScrollView).first,
      const Offset(0, -5000),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'missing coverage has visible feedback when saving from bottom of form',
    (tester) async {
      var saves = 0;
      await mount(
        tester,
        coverageSelected: false,
        save: (draft, base) async {
          saves++;
          return base;
        },
      );
      await tester.tap(find.text('Save changes'));
      await tester.pumpAndSettle();
      expect(saves, 0);
      expect(find.byType(SnackBar), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(SnackBar),
          matching: find.text('Select at least one service coverage area.'),
        ),
        findsOneWidget,
      );
      expect(
        tester
            .widget<TextFormField>(
              find.byKey(const ValueKey('profile-Display name')),
            )
            .controller!
            .text,
        'Updated Provider',
      );
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'server conflict is visible and offers saved-profile check without dropping draft',
    (tester) async {
      await mount(
        tester,
        save: (draft, base) async => throw const PostgrestException(
          message: 'Synthetic conflict',
          code: '40001',
        ),
      );
      await tester.tap(find.text('Save changes'));
      await tester.pumpAndSettle();
      expect(find.byType(SnackBar), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(SnackBar),
          matching: find.text('Check saved profile'),
        ),
        findsOneWidget,
      );
      expect(
        tester
            .widget<TextFormField>(
              find.byKey(const ValueKey('profile-Display name')),
            )
            .controller!
            .text,
        'Updated Provider',
      );
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Save changes'),
            )
            .onPressed,
        isNull,
      );
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'invalid field is brought into view instead of silently blocking save',
    (tester) async {
      var saves = 0;
      await mount(
        tester,
        save: (draft, base) async {
          saves++;
          return base;
        },
      );
      await tester.enterText(
        find.byKey(const ValueKey('profile-Display name')),
        '',
      );
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await tester.drag(
        find.byType(SingleChildScrollView).first,
        const Offset(0, -5000),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save changes'));
      await tester.pumpAndSettle();
      expect(saves, 0);
      expect(find.byType(SnackBar), findsOneWidget);
      expect(
        find.text('Display name is required').hitTestable(),
        findsOneWidget,
      );
      await tester.pumpWidget(const SizedBox());
    },
  );
}
