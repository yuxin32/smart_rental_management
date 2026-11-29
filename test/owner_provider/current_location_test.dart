import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:smart_rental_management/owner_provider/services/backend/service_location.dart';
import 'package:smart_rental_management/owner_provider/services/device_location_service.dart';
import 'package:smart_rental_management/owner_provider/widgets/current_location_dialog.dart';
import 'package:smart_rental_management/owner_provider/widgets/rental_location_editor.dart';
import 'package:smart_rental_management/owner_provider/widgets/service_location_fields.dart';

class FakeGps extends GeolocatorPlatform {
  bool enabled = true;
  LocationPermission permission = LocationPermission.whileInUse;
  LocationPermission requested = LocationPermission.whileInUse;
  int requests = 0, reads = 0;
  LocationSettings? settings;
  Object? failure;
  double latitude = 3.185, accuracy = 25;

  @override
  Future<bool> isLocationServiceEnabled() async => enabled;
  @override
  Future<LocationPermission> checkPermission() async => permission;
  @override
  Future<LocationPermission> requestPermission() async {
    requests++;
    return requested;
  }

  @override
  Future<Position> getCurrentPosition({
    LocationSettings? locationSettings,
  }) async {
    reads++;
    settings = locationSettings;
    if (failure != null) throw failure!;
    return Position(
      latitude: latitude,
      longitude: 101.71,
      accuracy: accuracy,
      timestamp: DateTime.now(),
      altitude: 0,
      altitudeAccuracy: 0,
      heading: 0,
      headingAccuracy: 0,
      speed: 0,
      speedAccuracy: 0,
    );
  }
}

const example = DeviceLocation(3.185, 101.71, 25);
const oldPin = 'https://www.google.com/maps?q=3.200000,101.700000';

Future<void> mountFields(
  WidgetTester tester,
  TextEditingController controller, {
  bool provider = false,
  bool enabled = true,
  Future<DeviceLocation> Function()? read,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: ServiceLocationFields(
            loadAreas: () async => const [
              ServiceAreaOption('my-kl', 'Kuala Lumpur'),
            ],
            selected: const {'my-kl'},
            onChanged: (_) {},
            pinController: controller,
            multiple: provider,
            enabled: enabled,
            readLocation: read,
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  late GeolocatorPlatform original;
  late FakeGps gps;
  setUp(() {
    original = GeolocatorPlatform.instance;
    gps = FakeGps();
    GeolocatorPlatform.instance = gps;
  });
  tearDown(() => GeolocatorPlatform.instance = original);

  test(
    'one current reading requests foreground permission and has a deadline',
    () async {
      gps.permission = LocationPermission.denied;
      final result = await const DeviceLocationService().read();
      expect(result.pinLink, example.pinLink);
      expect(validateMapPin(result.pinLink), isNull);
      expect(gps.requests, 1);
      expect(gps.reads, 1);
      expect(gps.settings!.timeLimit, const Duration(seconds: 20));
      expect(gps.settings!.accuracy, LocationAccuracy.high);
    },
  );

  for (final scenario in ['denied', 'blocked', 'off']) {
    test('does not read position when $scenario', () async {
      final expected = switch (scenario) {
        'denied' => LocationFailure.permission,
        'blocked' => LocationFailure.blocked,
        _ => LocationFailure.servicesOff,
      };
      if (scenario == 'denied') {
        gps.permission = gps.requested = LocationPermission.denied;
      } else if (scenario == 'blocked') {
        gps.permission = LocationPermission.deniedForever;
      } else {
        gps.enabled = false;
      }
      await expectLater(
        const DeviceLocationService().read(),
        throwsA(
          isA<DeviceLocationException>().having(
            (e) => e.reason,
            'reason',
            expected,
          ),
        ),
      );
      expect(gps.reads, 0);
    });
  }

  test(
    'timeout and permission changes become actionable safe messages',
    () async {
      for (final entry in <Object, LocationFailure>{
        TimeoutException('GPS raw details'): LocationFailure.timeout,
        const PermissionDeniedException('raw details'):
            LocationFailure.permission,
        const LocationServiceDisabledException(): LocationFailure.servicesOff,
        PlatformException(code: 'unexpected', message: 'private raw details'):
            LocationFailure.unavailable,
      }.entries) {
        gps.failure = entry.key;
        await expectLater(
          const DeviceLocationService().read(),
          throwsA(
            isA<DeviceLocationException>()
                .having((e) => e.reason, 'reason', entry.value)
                .having(
                  (e) => e.message.contains('raw details'),
                  'safe message',
                  false,
                ),
          ),
        );
      }
    },
  );

  test('invalid coordinates and accuracy cannot become a saved pin', () async {
    for (final value in [double.nan, double.infinity, 91.0]) {
      gps.latitude = value;
      await expectLater(
        const DeviceLocationService().read(),
        throwsA(isA<DeviceLocationException>()),
      );
    }
    gps.latitude = 3.185;
    gps.accuracy = -1;
    await expectLater(
      const DeviceLocationService().read(),
      throwsA(isA<DeviceLocationException>()),
    );
  });

  testWidgets(
    'Owner must confirm the rental location; Cancel retains the old pin',
    (tester) async {
      final controller = TextEditingController(text: oldPin);
      addTearDown(controller.dispose);
      await mountFields(tester, controller);
      expect(gps.reads, 0);
      await tester.tap(find.text('Use my current location'));
      await tester.pumpAndSettle();
      expect(
        find.text('Only use this if you are at the rental unit.'),
        findsOneWidget,
      );
      expect(find.text('Estimated accuracy: ±25 m'), findsOneWidget);
      expect(controller.text, oldPin);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(controller.text, oldPin);
      await tester.tap(find.text('Use my current location'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Use this location'));
      await tester.pumpAndSettle();
      expect(controller.text, example.pinLink);
      expect(find.text('Kuala Lumpur'), findsOneWidget);
    },
  );

  testWidgets(
    'Provider confirms the private starting point and can retry a coarse result',
    (tester) async {
      final controller = TextEditingController(text: oldPin);
      addTearDown(controller.dispose);
      gps.accuracy = 1200;
      await mountFields(tester, controller, provider: true);
      await tester.tap(find.text('Use my current location'));
      await tester.pumpAndSettle();
      expect(
        find.text('Confirm this is your service starting point.'),
        findsOneWidget,
      );
      expect(
        find.textContaining('This location is approximate.'),
        findsOneWidget,
      );
      gps.accuracy = 25;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('This location is approximate.'),
        findsNothing,
      );
      await tester.tap(find.text('Use this location'));
      await tester.pumpAndSettle();
      expect(controller.text, example.pinLink);
      expect(gps.reads, 2);
    },
  );

  testWidgets(
    'denied permission can recover; manual pin entry remains available',
    (tester) async {
      final controller = TextEditingController(text: oldPin);
      addTearDown(controller.dispose);
      gps.permission = gps.requested = LocationPermission.denied;
      await mountFields(tester, controller);
      await tester.tap(find.text('Use my current location'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Location access was not allowed.'),
        findsOneWidget,
      );
      expect(find.text('Use this location'), findsNothing);
      expect(controller.text, oldPin);
      gps.requested = LocationPermission.whileInUse;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField), example.pinLink);
      expect(controller.text, example.pinLink);
    },
  );

  testWidgets('cancelled acquisition ignores a late GPS result', (
    tester,
  ) async {
    final controller = TextEditingController(text: oldPin);
    addTearDown(controller.dispose);
    final pending = Completer<DeviceLocation>();
    await mountFields(tester, controller, read: () => pending.future);
    await tester.tap(find.text('Use my current location'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    pending.complete(example);
    await tester.pumpAndSettle();
    expect(controller.text, oldPin);
    expect(tester.takeException(), isNull);
  });

  testWidgets('disabled form cannot request location', (tester) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    await mountFields(tester, controller, enabled: false);
    await tester.tap(find.text('Use my current location'));
    await tester.pumpAndSettle();
    expect(gps.reads, 0);
    expect(find.byType(CurrentLocationDialog), findsNothing);
  });

  testWidgets('location editor writes only on Save and keeps the chosen area', (
    tester,
  ) async {
    int saves = 0;
    String? savedPin, savedArea;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: RentalLocationEditor(
            location: const {'area_id': 'my-kl', 'pin_link': oldPin},
            loadAreas: () async => const [
              ServiceAreaOption('my-kl', 'Kuala Lumpur'),
            ],
            onSave: (area, pin) async {
              saves++;
              savedPin = pin;
              savedArea = area;
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Use my current location'));
    await tester.pumpAndSettle();
    expect(saves, 0);
    await tester.tap(find.text('Use this location'));
    await tester.pumpAndSettle();
    expect(saves, 0);
    await tester.ensureVisible(find.text('Save location'));
    await tester.tap(find.text('Save location'));
    await tester.pumpAndSettle();
    expect(saves, 1);
    expect(savedArea, 'my-kl');
    expect(savedPin, example.pinLink);
  });

  testWidgets('confirmation fits a small screen with large text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(2)),
          child: child!,
        ),
        home: Scaffold(
          body: SingleChildScrollView(
            child: ServiceLocationFields(
              loadAreas: () async => const [
                ServiceAreaOption('my-kl', 'Kuala Lumpur'),
              ],
              selected: const {'my-kl'},
              onChanged: (_) {},
              pinController: controller,
              readLocation: () async =>
                  const DeviceLocation(3.185, 101.71, 1200),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Use my current location'));
    await tester.tap(find.text('Use my current location'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.text('Cancel'));
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(controller.text, isEmpty);
  });
}
