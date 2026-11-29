import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_rental_management/features/admin/presentation/pages/admin_provider_applications_page.dart';
import 'package:smart_rental_management/owner_provider/services/backend/provider_application_repository.dart';
import 'package:smart_rental_management/owner_provider/widgets/provider_application_panel.dart';
import 'package:smart_rental_management/owner_provider/theme/app_theme.dart';

ProviderApplication application({
  String status = 'pending',
  bool ready = true,
  String token = 'revision-a',
}) => ProviderApplication.parse({
  'provider_id': 'provider-a',
  'token': token,
  'status': status,
  'ready': ready,
  'checks': {
    'email': ready,
    'business': true,
    'location': true,
    'services': true,
    'hours': true,
  },
  'email_confirmed': ready,
  'name': 'Setapak Cleaning',
  'email': 'review@example.invalid',
  'contact_number': '012-345 6789',
  'service_area': 'Setapak, Kuala Lumpur',
  'service_origin_address': 'PV18 Residences, Setapak',
  'submitted_at': '2026-11-30T01:00:00Z',
  'change_reason': status == 'changes_requested'
      ? 'Please clarify the package scope.'
      : null,
  'services': [
    {'id': 'standard', 'name': 'Standard cleaning'},
  ],
  'packages': [
    {
      'cleaner_count': 1,
      'duration_minutes': 180,
      'total_price': 120,
      'package_scope': 'Bedrooms and living area',
    },
  ],
  'weekly_slots': [
    {'weekday': 1, 'start_time': '08:00:00', 'end_time': '18:00:00'},
  ],
  'coverage': [
    {'id': 'my-kl', 'name': 'Kuala Lumpur'},
  ],
});

class ReviewFixture implements ProviderApplicationApi {
  ProviderApplication value = application();
  bool fail = false;
  int decisions = 0, submissions = 0;
  int pendingCount = 1;
  Set<String> submittedChecks = {};
  String? reason;
  @override
  Future<ProviderApplication> mine() async => value;
  @override
  Future<ProviderApplication> detail(String id) async => value;
  @override
  Future<Map<String, dynamic>> summary() async => {'pending': pendingCount};
  @override
  Future<Map<String, dynamic>> list(
    String status, {
    Map<String, dynamic>? before,
  }) async => {
    'items': [
      {
        'provider_id': 'provider-a',
        'name': value.name,
        'service_area': value.area,
        'status': value.status,
        'submitted_at': value.data['submitted_at'],
      },
    ],
    'has_more': false,
  };
  @override
  Future<ProviderApplication> resubmit(ProviderApplication base) async {
    submissions++;
    if (fail) throw StateError('Unknown network result');
    value = application(token: 'resubmitted');
    return value;
  }

  @override
  Future<ProviderApplication> review(
    ProviderApplication base, {
    required bool approve,
    Set<String> checks = const {},
    String? reason,
  }) async {
    decisions++;
    submittedChecks = {...checks};
    this.reason = reason;
    if (fail) throw StateError('Unknown network result');
    value = application(
      status: approve ? 'approved' : 'changes_requested',
      token: 'reviewed',
    );
    return value;
  }
}

Future<void> mountReview(WidgetTester tester, ReviewFixture fixture) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      home: AdminProviderReviewPage(
        providerId: 'provider-a',
        repository: fixture,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> selectChecks(WidgetTester tester) async {
  for (final key in ['business', 'location', 'services', 'hours']) {
    final target = find.byKey(Key('review-check-$key'));
    await tester.ensureVisible(target);
    await tester.tap(target);
    await tester.pumpAndSettle();
  }
}

void main() {
  testWidgets(
    'Admin review count refreshes while foreground and pauses in background',
    (tester) async {
      final fixture = ReviewFixture();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ProviderApplicationsShortcut(repository: fixture),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('1 awaiting review'), findsOneWidget);
      fixture.pendingCount = 2;
      await tester.pump(const Duration(seconds: 30));
      await tester.pumpAndSettle();
      expect(find.text('2 awaiting review'), findsOneWidget);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      fixture.pendingCount = 3;
      await tester.pump(const Duration(seconds: 30));
      expect(find.text('2 awaiting review'), findsOneWidget);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text('3 awaiting review'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );
  test(
    'application rejects malformed readiness rather than inventing approval',
    () {
      expect(
        () => ProviderApplication.parse({...application().data, 'checks': {}}),
        throwsFormatException,
      );
      expect(application(status: 'changes_requested').missing, isEmpty);
    },
  );
  testWidgets(
    'Admin must review four items and confirm; Cancel never approves',
    (tester) async {
      final fixture = ReviewFixture();
      await mountReview(tester, fixture);
      final approve = find.byKey(const Key('approve-provider'));
      expect(tester.widget<FilledButton>(approve).onPressed, isNull);
      await selectChecks(tester);
      await tester.tap(approve);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(fixture.decisions, 0);
      await tester.tap(approve);
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Approve'),
        ),
      );
      await tester.pumpAndSettle();
      expect(fixture.decisions, 1);
      expect(fixture.submittedChecks, {
        'business',
        'location',
        'services',
        'hours',
      });
      expect(find.text('Approved'), findsOneWidget);
      expect(find.byKey(const Key('approve-provider')), findsNothing);
    },
  );
  testWidgets(
    'Unconfirmed email blocks approval even with four manual checks',
    (tester) async {
      final fixture = ReviewFixture()..value = application(ready: false);
      await mountReview(tester, fixture);
      await selectChecks(tester);
      expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('approve-provider')))
            .onPressed,
        isNull,
      );
      expect(fixture.decisions, 0);
    },
  );
  testWidgets(
    'Request changes requires a visible reason and returns the application',
    (tester) async {
      final fixture = ReviewFixture();
      await mountReview(tester, fixture);
      await tester.tap(find.text('Request changes'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Send request'));
      await tester.pumpAndSettle();
      expect(find.text('Enter at least 5 characters'), findsOneWidget);
      expect(fixture.decisions, 0);
      await tester.enterText(
        find.byType(TextFormField),
        'Please clarify your service scope.',
      );
      await tester.tap(find.text('Send request'));
      await tester.pumpAndSettle();
      expect(fixture.reason, 'Please clarify your service scope.');
      expect(fixture.value.status, 'changes_requested');
    },
  );
  testWidgets('Unknown review result requires reload and fresh checklist', (
    tester,
  ) async {
    final fixture = ReviewFixture()..fail = true;
    await mountReview(tester, fixture);
    await selectChecks(tester);
    await tester.tap(find.byKey(const Key('approve-provider')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Approve'),
      ),
    );
    await tester.pumpAndSettle();
    expect(fixture.decisions, 1);
    expect(
      tester
          .widget<FilledButton>(find.byKey(const Key('approve-provider')))
          .onPressed,
      isNull,
    );
    expect(
      find.text(
        'Decision not confirmed. Reload the application before trying again.',
      ),
      findsOneWidget,
    );
    await tester.tap(find.byTooltip('Reload application'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('0/4 reviewed'),
      -250,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('0/4 reviewed'), findsOneWidget);
  });
  testWidgets(
    'Returned Provider sees reason and explicitly resubmits for review',
    (tester) async {
      final fixture = ReviewFixture()
        ..value = application(status: 'changes_requested');
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: SingleChildScrollView(
              child: ProviderApplicationPanel(
                load: fixture.mine,
                resubmit: fixture.resubmit,
                showSetup: true,
                onEditProfile: () {},
                onServices: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Please clarify the package scope.'), findsOneWidget);
      await tester.tap(find.byKey(const Key('provider-resubmit-application')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(fixture.submissions, 0);
      await tester.tap(find.byKey(const Key('provider-resubmit-application')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Submit'));
      await tester.pumpAndSettle();
      expect(fixture.submissions, 1);
      expect(find.text('Your application is under review'), findsOneWidget);
      expect(
        find.byKey(const Key('provider-resubmit-application')),
        findsNothing,
      );
      await tester.pumpWidget(const SizedBox());
    },
  );
  for (final dark in [false, true]) {
    testWidgets(
      'Review actions and details fit 320px at large text, dark=$dark',
      (tester) async {
        tester.view.physicalSize = const Size(320, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          MaterialApp(
            theme: dark ? AppTheme.dark() : AppTheme.light(),
            builder: (ctx, child) => MediaQuery(
              data: MediaQuery.of(
                ctx,
              ).copyWith(textScaler: TextScaler.linear(2)),
              child: child!,
            ),
            home: AdminProviderReviewPage(
              providerId: 'provider-a',
              repository: ReviewFixture(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.byKey(const Key('review-check-hours')),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        expect(tester.takeException(), isNull);
        expect(
          find.byKey(const Key('approve-provider')).hitTestable(),
          findsOneWidget,
        );
      },
    );
  }
}
