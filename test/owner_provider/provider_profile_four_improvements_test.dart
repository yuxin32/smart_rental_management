import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smart_rental_management/owner_provider/services/backend/provider_profile_snapshot.dart';
import 'package:smart_rental_management/owner_provider/services/backend/provider_avatar_repository.dart';
import 'package:smart_rental_management/owner_provider/services/backend/service_location.dart';
import 'package:smart_rental_management/owner_provider/screens/provider_edit_profile_screen.dart';
import 'package:smart_rental_management/owner_provider/widgets/service_origin_address_field.dart';
import 'package:smart_rental_management/owner_provider/widgets/provider_profile_availability_editor.dart';
import 'package:smart_rental_management/owner_provider/widgets/provider_photo_avatar.dart';
import 'package:smart_rental_management/owner_provider/widgets/coach_mark.dart';
import 'package:smart_rental_management/owner_provider/widgets/provider_request_response_actions.dart';
import 'package:smart_rental_management/owner_provider/theme/app_theme.dart';
import 'support/profile_fixture.dart';

Map<String, dynamic> editorState() => {
  'provider_id': profileActor,
  'revision': '0123456789abcdef0123456789abcdef',
  'slots': [
    for (var i = 0; i < 3; i++)
      {
        'slot_id': '65000000-0000-4000-8000-00000000000${i + 1}',
        'weekday': 1,
        'start_minute': 480 + i * 180,
        'end_minute': 600 + i * 180,
      },
  ],
  'required_intervals': [
    {'weekday': 1, 'start_minute': 480, 'end_minute': 600, 'booking_count': 1},
  ],
  'required_service_ids': [profileService],
};
ProviderProfileSnapshot report() => profileReport(
  overrides: {
    'weekly_state': editorState(),
    'unavailable_dates': <String>[],
    'confirmed_dates': ['2030-01-02'],
    'location': {
      'area_ids': ['my-kl'],
      'pin_link': '',
    },
  },
);

Future<void> reveal(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'origin suggestions retain manual addresses, details and external reload',
    (tester) async {
      final controller = TextEditingController(
        text: 'My office, Jalan Example',
      );
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: ServiceOriginAddressField(controller: controller),
            ),
          ),
        ),
      );
      expect(controller.text, 'My office, Jalan Example');
      final fields = find.byType(TextFormField);
      await tester.enterText(fields.first, 'PV18');
      await tester.tap(fields.first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('PV18 Residences').last);
      await tester.pumpAndSettle();
      await tester.enterText(fields.last, 'Setapak, Kuala Lumpur');
      expect(controller.text, 'PV18 Residences, Setapak, Kuala Lumpur');
      controller.text = 'Another location, Shah Alam';
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextFormField>(fields.first).controller!.text,
        'Another location',
      );
      expect(
        tester.widget<TextFormField>(fields.last).controller!.text,
        'Shah Alam',
      );
    },
  );

  test('avatar preparation crops, limits size and removes source metadata', () {
    final image = img.Image(width: 900, height: 600, numChannels: 3);
    img.fill(image, color: img.ColorRgb8(30, 60, 90));
    image.exif.imageIfd.orientation = 6;
    final bytes = prepareProviderAvatar(
      Uint8List.fromList(img.encodeJpg(image)),
    );
    final decoded = img.decodeJpg(bytes)!;
    expect([decoded.width, decoded.height], [512, 512]);
    expect(String.fromCharCodes(bytes).contains('Exif'), isFalse);
    expect(bytes.length, lessThanOrEqualTo(1048576));
    final panorama = prepareProviderAvatar(
      Uint8List.fromList(img.encodePng(img.Image(width: 10000, height: 1))),
    );
    expect(img.decodeJpg(panorama)!.width, 512);
    expect(
      () => prepareProviderAvatar(Uint8List(6 * 1024 * 1024)),
      throwsFormatException,
    );
    expect(
      () => prepareProviderAvatar(Uint8List.fromList([1, 2, 3])),
      throwsFormatException,
    );
  });

  Future<void> mountEditor(
    WidgetTester tester, {
    double scale = 1,
    bool dark = false,
    Future<ProviderProfileSnapshot> Function(
      ProviderProfileDraft,
      ProviderProfileSnapshot,
    )?
    save,
    Future<XFile?> Function()? pick,
  }) async {
    tester.view.physicalSize = Size(scale == 1 ? 390 : 320, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final snapshot = report();
    await tester.pumpWidget(
      MaterialApp(
        theme: dark ? AppTheme.dark() : AppTheme.light(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => ProviderEditProfileScreen(
                    provider: snapshot.presentation,
                    snapshot: snapshot,
                    canEditConnected: () => true,
                    onSaveConnected: save ?? (d, b) async => b,
                    onReloadConnected: () async => snapshot,
                    pickAvatar: pick,
                    loadServiceAreas: () async => const [
                      ServiceAreaOption('my-kl', 'Kuala Lumpur'),
                    ],
                  ),
                ),
              ),
              child: const Text('Open editor'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open editor'));
    await tester.pumpAndSettle();
  }

  testWidgets(
    'availability drafts stay on the same route and share the final Save',
    (tester) async {
      ProviderProfileDraft? saved;
      await mountEditor(
        tester,
        save: (d, b) async {
          saved = d;
          return b;
        },
      );
      final editor = find.byType(ProviderProfileAvailabilityEditor);
      await reveal(tester, editor);
      await tester.tap(find.byKey(const Key('profile-edit-availability')));
      await tester.pumpAndSettle();
      await reveal(tester, find.byKey(const ValueKey('profile-edit-day-2')));
      await tester.tap(find.byKey(const ValueKey('profile-edit-day-2')));
      await tester.pumpAndSettle();
      final day = find.byKey(const ValueKey('profile-working-day-2'));
      await reveal(
        tester,
        find.descendant(of: day, matching: find.text('Add working slot')),
      );
      await tester.tap(
        find.descendant(of: day, matching: find.text('Add working slot')),
      );
      await tester.pumpAndSettle();
      expect(saved, isNull);
      expect(find.text('Edit profile'), findsOneWidget);
      expect(find.text('Services & availability'), findsNothing);
      await tester.tap(find.text('Save changes'));
      await tester.pumpAndSettle();
      expect(saved!.weeklyChanges[2]!.single.start, 480);
      expect(saved!.unavailableDates, isEmpty);
      expect(find.text('Open editor'), findsOneWidget);
    },
  );
  testWidgets(
    'confirmed hours cannot be disabled and more times expand and collapse',
    (tester) async {
      await mountEditor(tester);
      await reveal(tester, find.byType(ProviderProfileAvailabilityEditor));
      await tester.tap(find.byKey(const Key('profile-edit-availability')));
      await tester.pumpAndSettle();
      final more = find.byKey(const ValueKey('profile-more-day-1'));
      await reveal(tester, more);
      await tester.tap(more);
      await tester.pumpAndSettle();
      expect(find.text('14:00 – 16:00'), findsOneWidget);
      await tester.tap(more);
      await tester.pumpAndSettle();
      expect(find.text('14:00 – 16:00'), findsNothing);
      final edit = find.byKey(const ValueKey('profile-edit-day-1'));
      await reveal(tester, edit);
      await tester.tap(edit);
      await tester.pumpAndSettle();
      final day = find.byKey(const ValueKey('profile-working-day-1'));
      expect(
        tester
            .widget<Switch>(
              find.descendant(of: day, matching: find.byType(Switch)),
            )
            .onChanged,
        isNull,
      );
      final removals = find.descendant(
        of: day,
        matching: find.byWidgetPredicate(
          (w) => w is IconButton && w.tooltip == 'Remove time slot',
        ),
      );
      expect(tester.widget<IconButton>(removals.first).onPressed, isNull);
    },
  );
  for (final dark in [false, true]) {
    testWidgets(
      'expanded inline hours and photo controls fit 320px at 200%, dark=$dark',
      (tester) async {
        await mountEditor(tester, scale: 2, dark: dark);
        expect(tester.takeException(), isNull);
        await reveal(tester, find.byType(ProviderProfileAvailabilityEditor));
        await tester.tap(find.byKey(const Key('profile-edit-availability')));
        await tester.pumpAndSettle();
        final edit = find.byKey(const ValueKey('profile-edit-day-1'));
        await reveal(tester, edit);
        await tester.tap(edit);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );
  }
  testWidgets('photo selection can be removed and only uploads on final Save', (
    tester,
  ) async {
    var saves = 0;
    final source = Uint8List.fromList(
      img.encodePng(img.Image(width: 20, height: 30)),
    );
    await mountEditor(
      tester,
      pick: () async =>
          XFile.fromData(source, mimeType: 'image/png', name: 'avatar.png'),
      save: (d, b) async {
        saves++;
        expect(d.avatarBytes, isNotNull);
        return b;
      },
    );
    await tester.runAsync(() async {
      await tester.tap(find.text('Choose photo'));
      for (
        var i = 0;
        i < 50 && find.text('Remove photo').evaluate().isEmpty;
        i++
      ) {
        await Future<void>.delayed(const Duration(milliseconds: 40));
        await tester.pump();
      }
    });
    await tester.pumpAndSettle();
    expect(find.text('Remove photo'), findsOneWidget);
    expect(saves, 0);
    expect(
      tester
          .widget<ProviderPhotoAvatar>(find.byType(ProviderPhotoAvatar).first)
          .bytes,
      isNotNull,
    );
    await tester.tap(find.text('Remove photo'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<ProviderPhotoAvatar>(find.byType(ProviderPhotoAvatar).first)
          .bytes,
      isNull,
    );
    expect(saves, 0);
  });

  testWidgets(
    'failed photo upload keeps selection and permits a deliberate save retry',
    (tester) async {
      var saves = 0;
      final source = Uint8List.fromList(
        img.encodePng(img.Image(width: 20, height: 30)),
      );
      await mountEditor(
        tester,
        pick: () async =>
            XFile.fromData(source, mimeType: 'image/png', name: 'avatar.png'),
        save: (d, b) async {
          saves++;
          expect(d.avatarBytes, isNotNull);
          if (saves == 1) throw const ProviderAvatarUploadException();
          return b;
        },
      );
      await tester.runAsync(() async {
        await tester.tap(find.text('Choose photo'));
        for (
          var i = 0;
          i < 50 && find.text('Remove photo').evaluate().isEmpty;
          i++
        ) {
          await Future<void>.delayed(const Duration(milliseconds: 40));
          await tester.pump();
        }
      });
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save changes'));
      await tester.pumpAndSettle();
      expect(saves, 1);
      expect(find.text('Remove photo'), findsOneWidget);
      expect(find.textContaining('Photo upload failed.'), findsWidgets);
      await tester.tap(find.text('Save changes'));
      await tester.pumpAndSettle();
      expect(saves, 2);
    },
  );
  testWidgets(
    'guide Next advances to the details action cue; Skip never responds',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      var opened = 0, accepted = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => CoachMarkOverlay(
                setId: 'new-request-integration-test',
                marks: [
                  CoachMark(
                    id: 'request',
                    title: 'Open a new request',
                    body: 'Review details first.',
                    icon: Icons.inbox,
                    accent: AppColors.primary,
                    illustration: const RequestReplyIllustration(),
                    progressLabel: '3 / 4',
                    onNext: () async {
                      opened++;
                      await Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => Scaffold(
                            body: ProviderRequestResponseActions(
                              busy: false,
                              showGuide: true,
                              onAccept: () => accepted++,
                              onDecline: () => accepted++,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ],
                child: const Text('Request card'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(2, 200));
      await tester.pumpAndSettle();
      expect(opened, 0);
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      expect(opened, 1);
      expect(accepted, 0);
      expect(find.text('Reply to the request'), findsOneWidget);
      await tester.tap(find.text('Skip'));
      await tester.pumpAndSettle();
      expect(accepted, 0);
    },
  );
}
