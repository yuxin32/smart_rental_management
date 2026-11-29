import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_rental_management/owner_provider/content/malaysia_building_catalog.dart';
import 'package:smart_rental_management/owner_provider/widgets/building_name_field.dart';
import 'package:smart_rental_management/owner_provider/widgets/service_location_fields.dart';
import 'package:smart_rental_management/owner_provider/screens/connected_property_form_screen.dart';
import 'package:smart_rental_management/owner_provider/services/backend/service_location.dart';
import 'support/owner_uat_steps.dart';

const areas = [
  ServiceAreaOption('my-kl', 'Kuala Lumpur'),
  ServiceAreaOption('my-selangor', 'Selangor'),
  ServiceAreaOption(
    'my-kl-setapak',
    'Setapak, Kuala Lumpur',
    parentId: 'my-kl',
  ),
  ServiceAreaOption('my-kl-cheras', 'Cheras, Kuala Lumpur', parentId: 'my-kl'),
  ServiceAreaOption('my-kl-sentul', 'Sentul, Kuala Lumpur', parentId: 'my-kl'),
  ServiceAreaOption(
    'my-kl-wangsa-maju',
    'Wangsa Maju, Kuala Lumpur',
    parentId: 'my-kl',
  ),
  ServiceAreaOption(
    'my-sgr-pj',
    'Petaling Jaya, Selangor',
    parentId: 'my-selangor',
  ),
  ServiceAreaOption(
    'my-sgr-subang',
    'Subang Jaya, Selangor',
    parentId: 'my-selangor',
  ),
];

void main() {
  test(
    'curated suggestions identify source and existing matching region without unit data',
    () {
      expect(malaysiaBuildingCatalog, hasLength(21));
      expect(
        malaysiaBuildingCatalog.map((b) => b.name.toLowerCase()).toSet(),
        hasLength(21),
      );
      expect(malaysiaBuildingCatalog.map((b) => b.state).toSet(), {
        'Kuala Lumpur',
        'Selangor',
      });
      for (final building in malaysiaBuildingCatalog) {
        expect(areas.any((area) => area.id == building.areaId), isTrue);
        expect(Uri.parse(building.sourceUrl).scheme, 'https');
        expect(building.suggestion.keys, isNot(contains('address')));
        expect(building.suggestion.keys, isNot(contains('bedrooms')));
        expect(building.suggestion.keys, isNot(contains('property_id')));
      }
    },
  );

  Future<void> mountField(
    WidgetTester tester,
    TextEditingController name,
    TextEditingController address, {
    List<Map<String, dynamic>> saved = const [],
    Future<List<Map<String, dynamic>>> Function()? load,
    ValueChanged<Map<String, dynamic>>? select,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: BuildingNameField(
              controller: name,
              address: address,
              options: saved,
              loadOptions: load,
              onSelected: select,
              catalogOptions: malaysiaBuildingCatalog
                  .map((b) => b.suggestion)
                  .toList(),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('search accepts locality/state and full building name', (
    tester,
  ) async {
    final name = TextEditingController(), address = TextEditingController();
    addTearDown(name.dispose);
    addTearDown(address.dispose);
    await mountField(tester, name, address);
    await tester.tap(find.byTooltip('Show buildings'));
    await tester.enterText(find.byType(TextFormField), 'Selangor Cantara');
    await tester.pumpAndSettle();
    expect(find.text('Cantara Residences'), findsOneWidget);
    expect(find.text('M Adora'), findsNothing);
    await tester.enterText(find.byType(TextFormField), 'KL Vertica');
    await tester.pumpAndSettle();
    expect(find.text('M Vertica'), findsOneWidget);
    expect(find.text('Cheras, Kuala Lumpur'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'catalog selection preserves typed address and leaves custom buildings editable',
    (tester) async {
      final name = TextEditingController(),
          address = TextEditingController(
            text: 'Owner confirmed street address',
          );
      addTearDown(name.dispose);
      addTearDown(address.dispose);
      Map<String, dynamic>? selected;
      await mountField(tester, name, address, select: (row) => selected = row);
      await tester.tap(find.byTooltip('Show buildings'));
      await tester.enterText(find.byType(TextFormField), 'M Vertica');
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ListTile, 'M Vertica'));
      await tester.pumpAndSettle();
      expect(name.text, 'M Vertica');
      expect(address.text, 'Owner confirmed street address');
      expect(selected?['area_id'], 'my-kl-cheras');
      await tester.enterText(
        find.byType(TextFormField),
        'My Other Apartment, Block C',
      );
      expect(name.text, 'My Other Apartment, Block C');
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'long building and locality suggestions fit a narrow phone at large text',
    (tester) async {
      tester.view.physicalSize = const Size(320, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final name = TextEditingController(text: 'SouthPlace');
      final address = TextEditingController();
      addTearDown(name.dispose);
      addTearDown(address.dispose);
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(2)),
            child: child!,
          ),
          home: Scaffold(
            body: SingleChildScrollView(
              child: BuildingNameField(
                controller: name,
                address: address,
                catalogOptions: malaysiaBuildingCatalog
                    .map((b) => b.suggestion)
                    .toList(),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.byTooltip('Show buildings'));
      await tester.pumpAndSettle();
      expect(
        find.text('SouthPlace Residences, Tropicana Metropark'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'saved building overrides matching public name and only uses own saved address',
    (tester) async {
      final name = TextEditingController(), address = TextEditingController();
      addTearDown(name.dispose);
      addTearDown(address.dispose);
      Map<String, dynamic>? selected;
      await mountField(
        tester,
        name,
        address,
        select: (row) => selected = row,
        saved: [
          {
            'building_name': 'M Vertica',
            'address': 'Own saved address',
            'location': {'area_id': 'my-kl-cheras'},
          },
        ],
      );
      await tester.enterText(find.byType(TextFormField), 'M Vertica');
      await tester.tap(find.byType(TextFormField));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(ListTile, 'M Vertica'), findsOneWidget);
      await tester.tap(find.widgetWithText(ListTile, 'M Vertica'));
      expect(address.text, 'Own saved address');
      expect(selected?['catalog'], isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'public suggestions stay usable when private saved buildings fail to load',
    (tester) async {
      final name = TextEditingController(), address = TextEditingController();
      addTearDown(name.dispose);
      addTearDown(address.dispose);
      await mountField(
        tester,
        name,
        address,
        load: () async => throw StateError('network unavailable'),
      );
      await tester.enterText(find.byType(TextFormField), 'Cantara');
      await tester.tap(find.byType(TextFormField));
      await tester.pumpAndSettle();
      expect(find.text('Cantara Residences'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'choosing KL then Selangor building updates service area and persists Owner input',
    (tester) async {
      ConnectedPropertyInput? saved;
      await tester.pumpWidget(
        MaterialApp(
          home: ConnectedPropertyFormScreen(
            onSave: (input) async => saved = input,
            loadServiceAreas: () async => areas,
          ),
        ),
      );
      await tester.pumpAndSettle();
      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), 'A-12-05');
      final building = find.descendant(
        of: find.byType(BuildingNameField),
        matching: find.byType(TextFormField),
      );
      for (final name in ['M Vertica', 'Cantara Residences']) {
        await tester.ensureVisible(building);
        await tester.pumpAndSettle();
        await tester.enterText(building, name);
        await tester.ensureVisible(find.byTooltip('Show buildings'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Show buildings'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.widgetWithText(ListTile, name));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(ListTile, name));
        await tester.pumpAndSettle();
        final dropdown = tester.state<FormFieldState<String>>(
          find.descendant(
            of: find.byType(ServiceLocationFields),
            matching: find.byType(DropdownButtonFormField<String>),
          ),
        );
        expect(
          dropdown.value,
          name == 'M Vertica' ? 'my-kl-cheras' : 'my-sgr-pj',
        );
      }
      expect(
        tester.widget<TextFormField>(fields.at(2)).controller!.text,
        isEmpty,
      );
      await tester.enterText(
        fields.at(2),
        'Owner confirmed address, Ara Damansara, Petaling Jaya',
      );
      await chooseBedrooms(tester, 3);
      final size = find.widgetWithText(TextFormField, 'Size (sqft)');
      await tester.ensureVisible(size);
      await tester.enterText(size, '980');
      await tester.ensureVisible(find.text('Add property'));
      await tester.tap(find.text('Add property'));
      await tester.pumpAndSettle();
      expect(saved, isNotNull);
      expect(saved!.buildingName, 'Cantara Residences');
      expect(saved!.areaId, 'my-sgr-pj');
      expect(saved!.unitName, 'A-12-05');
      expect(saved!.bedrooms, 3);
      expect(saved!.address, startsWith('Owner confirmed address'));
      await tester.pumpWidget(const SizedBox());
    },
  );
}
