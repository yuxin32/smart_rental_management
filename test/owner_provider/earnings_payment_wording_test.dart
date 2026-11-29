import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_rental_management/owner_provider/screens/earnings_history_screen.dart';
import 'package:smart_rental_management/owner_provider/services/backend/earnings_binding.dart';
import 'package:smart_rental_management/owner_provider/services/backend/cursor_feed.dart';
import 'package:smart_rental_management/owner_provider/theme/app_theme.dart';
import 'support/earnings_fixture.dart';

void main() {
  for (final dark in [false, true]) {
    testWidgets(
      'connected earnings separates demo records from actual settlement dark=$dark',
      (tester) async {
        tester.view.physicalSize = const Size(320, 740);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final binding = EarningsBinding(
          load: (period, {before, asOf}) async =>
              earningsReport(period: period, jobs: 1, count: 1, more: false),
          userId: earningsActor,
          currentUserId: () => earningsActor,
          sessionChanges: const Stream.empty(),
          changes: () => const Stream<PageChange>.empty(),
        );
        binding.setActive(true);
        await tester.pumpWidget(
          MaterialApp(
            theme: dark ? AppTheme.dark() : AppTheme.light(),
            home: EarningsHistoryScreen(
              providerName: '',
              bookings: const [],
              binding: binding,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Completed job value'), findsOneWidget);
        expect(find.text('Before fees · not confirmed paid'), findsOneWidget);
        final item = find.byKey(
          const ValueKey('earning-bbbbbbbb-bbbb-4bbb-8bbb-000000000000'),
        );
        await tester.scrollUntilVisible(
          item,
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(item);
        await tester.pumpAndSettle();
        expect(
          find.textContaining(
            'Demo payment results are saved separately in Booking details.',
          ),
          findsOneWidget,
        );
        expect(
          find.textContaining(
            'No real payment, platform fee or payout is processed.',
          ),
          findsOneWidget,
        );
        expect(
          find.textContaining('Fees and payments are not recorded yet'),
          findsNothing,
        );
        expect(find.text('Net payout'), findsOneWidget);
        expect(find.text('—'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        binding.dispose();
      },
    );
  }
}
