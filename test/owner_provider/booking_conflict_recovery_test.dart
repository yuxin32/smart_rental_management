import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_rental_management/owner_provider/widgets/booking_conflict_recovery.dart';
import 'package:smart_rental_management/owner_provider/widgets/connected_workspace_components.dart';
import 'package:smart_rental_management/owner_provider/services/backend/supabase_owner_repository.dart';
import 'package:smart_rental_management/owner_provider/services/backend/notification_binding.dart';
import 'package:smart_rental_management/owner_provider/services/backend/notification_snapshot.dart';
import 'package:smart_rental_management/owner_provider/screens/notifications_screen.dart';
import 'package:smart_rental_management/owner_provider/theme/app_theme.dart';
import 'compact_owner_packages_test.dart' as packages;
import 'support/notification_fixture.dart';

Map<String, dynamic> declinedRow() => {
  'booking_id': 'original-booking',
  'owner_id': 'owner',
  'provider_id': 'provider',
  'property_id': 'unit',
  'service_type_id': 'standard',
  'current_status': 'Declined',
  'service_name': 'Standard cleaning',
  'requested_start_at': '2026-11-27T01:00:00Z',
  'requested_end_at': '2026-11-27T04:00:00Z',
  'cleaner_count': 2,
  'duration_minutes': 180,
  'quote_basis': 'package',
  'quoted_amount': 100,
  'package_scope': 'Original scope',
  'instructions': 'Please clean the bedroom first.',
  'decline_reason': 'Time unavailable',
};
EligibleProviderItem otherPackage({num amount = 150}) => EligibleProviderItem(
  providerId: 'other-provider',
  displayName: 'Wangsa Home Care',
  serviceArea: 'Setapak',
  completedJobCount: 5,
  quoteBasis: 'package',
  quotedAmount: amount,
  packageId: 'fresh-package',
  cleanerCount: 2,
  durationMinutes: 180,
  packageScope: 'Current package scope',
);

void main() {
  testWidgets(
    'Provider can leave a conflict without declining, or explicitly notify Owner',
    (tester) async {
      bool? decision;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () async {
                  decision = await showBookingTimeConflict(context);
                },
                child: const Text('Open conflict'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open conflict'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Back to details'));
      await tester.pumpAndSettle();
      expect(decision, false);
      await tester.tap(find.text('Open conflict'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Decline & notify Owner'));
      await tester.pumpAndSettle();
      expect(decision, true);
    },
  );
  testWidgets(
    'Manual decline requires a reason and keeps comments in the saved value',
    (tester) async {
      String? reason;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () async {
                  reason = await showProviderDeclineReason(context);
                },
                child: const Text('Decline'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Decline'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Decline & notify Owner'));
      await tester.pumpAndSettle();
      expect(reason, isNull);
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text(providerTimeUnavailableReason).last);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextField),
        'I cannot cover this time.',
      );
      await tester.tap(find.text('Decline & notify Owner'));
      await tester.pumpAndSettle();
      expect(reason, 'Time unavailable · I cannot cover this time.');
    },
  );
  testWidgets(
    'Declined Owner detail exposes recovery actions and saved reason, not edit',
    (tester) async {
      var changedTime = 0, other = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: SingleChildScrollView(
              child: ConnectedBookingCard(
                row: declinedRow(),
                propertyName: 'C-301, Lakeview',
                isProvider: false,
                busy: false,
                onAction: (_) {},
                onHistory: () {},
                onMessages: () {},
                onEvidence: () {},
                onReview: () {},
                onCancel: () {},
                onEdit: () => fail('Declined booking must remain immutable'),
                onRetryTime: () => changedTime++,
                onFindAnotherProvider: () => other++,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Declined · Time unavailable'), findsOneWidget);
      expect(find.text('Edit request'), findsNothing);
      await tester.ensureVisible(find.text('Choose another time'));
      await tester.tap(find.text('Choose another time'));
      await tester.ensureVisible(find.text('Find another provider'));
      await tester.tap(find.text('Find another provider'));
      expect(changedTime, 1);
      expect(other, 1);
    },
  );
  testWidgets(
    'Retry keeps unit, service, crew, duration and notes; reviews a fresh quote and token',
    (tester) async {
      final source = declinedRow();
      final harness = packages.Harness()
        ..retryBooking = source
        ..sameProvider = false
        ..showAsSheet = true
        ..search = (_, __, ___, ____) async => ProviderSearchResult(
          current: [packages.package(crew: 2, minutes: 180), otherPackage()],
        );
      await harness.mount(tester);
      expect(find.text('Step 1 of 4'), findsNothing);
      expect(find.text('Choose unit'), findsNothing);
      expect(
        find.text('Standard cleaning · 2 cleaners · 3 hrs'),
        findsOneWidget,
      );
      await packages.tap(
        tester,
        find.byKey(const Key('request-check-packages')),
      );
      expect(harness.searches.single['service'], 'standard');
      expect(harness.searches.single['property'], 'unit');
      expect(harness.searches.single['crew'], 2);
      expect(harness.searches.single['start'], DateTime.utc(2026, 11, 27, 1));
      expect(harness.searches.single['end'], DateTime.utc(2026, 11, 27, 4));
      expect(find.text('Setapak Cleaning'), findsNothing);
      await packages.tap(tester, find.text('Select and review'));
      expect(find.text('Review new request'), findsOneWidget);
      expect(find.textContaining('150.00'), findsWidgets);
      // Use the real form's submit label, without bypassing its review screen.
      await packages.tap(
        tester,
        find.widgetWithText(FilledButton, 'Submit Pending request'),
      );
      expect(harness.submissions.single['provider'], 'other-provider');
      expect(harness.submissions.single['amount'], 150);
      expect(
        harness.submissions.single['instructions'],
        source['instructions'],
      );
      expect(harness.submissions.single['token'], isNot(source['booking_id']));
      expect(source['current_status'], 'Declined');
    },
  );
  testWidgets(
    'New-time retry clears the old date and can search other providers when none match',
    (tester) async {
      final harness = packages.Harness()
        ..retryBooking = declinedRow()
        ..sameProvider = true
        ..showAsSheet = true
        ..search = (_, __, ___, ____) async =>
            ProviderSearchResult(current: [otherPackage()]);
      await harness.mount(tester);
      expect(find.text('Select date'), findsOneWidget);
      await packages.chooseDate(tester);
      await packages.chooseStart(tester, 9 * 60);
      await packages.tap(
        tester,
        find.byKey(const Key('request-check-packages')),
      );
      expect(find.text('No suitable provider for this time'), findsOneWidget);
      await packages.tap(tester, find.text('Check other providers'));
      expect(harness.searches.length, 2);
      expect(find.text('No suitable provider for this time'), findsNothing);
    },
  );
  testWidgets(
    'Owner decline notification shows the conflict reason and stays linked to booking',
    (tester) async {
      final row = notificationJson(status: 'Declined');
      final item = (row['items'] as List).single as Map<String, dynamic>;
      item['change_reason'] = 'Time unavailable';
      item['actionable'] = true;
      row['action_count'] = 1;
      final sessions = StreamController<String?>();
      final binding = NotificationBinding(
        load: (filter, {before, asOf}) async => NotificationSnapshot.parse(
          {...row, 'filter': filter.name},
          notificationActor,
          filter,
        ),
        mark: ({ids, throughAt}) async {},
        userId: notificationActor,
        currentUserId: () => notificationActor,
        sessions: sessions.stream,
        changes: () => const Stream.empty(),
      );
      addTearDown(binding.dispose);
      addTearDown(sessions.close);
      String? opened;
      binding.setActive(true);
      await tester.pumpWidget(
        MaterialApp(
          home: NotificationsScreen(
            binding: binding,
            onOpenBooking: (id) async {
              opened = id;
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Provider unavailable for this time'), findsOneWidget);
      expect(find.textContaining('Time unavailable'), findsWidgets);
      await tester.tap(find.text('Provider unavailable for this time'));
      await tester.pumpAndSettle();
      expect(opened, notificationBooking);
    },
  );
  for (final dark in [false, true]) {
    testWidgets('Recovery form fits 320px and 200% text, dark=$dark', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final harness = packages.Harness()
        ..retryBooking = declinedRow()
        ..sameProvider = false
        ..showAsSheet = true;
      await harness.mount(tester, scale: 2, dark: dark);
      await packages.reveal(
        tester,
        find.byKey(const Key('request-check-packages')),
      );
      expect(tester.takeException(), isNull);
    });
  }
}
