import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_driver/screens/admin/finance/admin_payouts_screen.dart';
import 'package:food_driver/providers/money/payout_provider.dart';
import '../helpers/admin_test_helpers.dart';

void main() {
  // _PayoutCardState.initState() queries Supabase.instance directly for
  // driver payouts (Stripe account status), so a client must exist.
  setUpAll(setupTestSupabase);

  List<Override> payoutsOverrides() => [
    allPayoutsProvider.overrideWith((ref) async => mockPayouts()),
  ];

  group('AdminPayoutsScreen', () {
    testWidgets('renders without crashing', (tester) async {
      await tester.pumpWidget(
        buildAdminTestApp(
          const AdminPayoutsScreen(),
          extraOverrides: payoutsOverrides(),
        ),
      );
      await tester.pump();
      expect(find.byType(AdminPayoutsScreen), findsOneWidget);
    });

    testWidgets('shows tab bar with status filters', (tester) async {
      await tester.pumpWidget(
        buildAdminTestApp(
          const AdminPayoutsScreen(),
          extraOverrides: payoutsOverrides(),
        ),
      );
      await tester.pump();
      expect(find.byType(TabBar), findsOneWidget);
    });

    testWidgets('shows payout rows after data loads', (tester) async {
      await tester.pumpWidget(
        buildAdminTestApp(
          const AdminPayoutsScreen(),
          extraOverrides: payoutsOverrides(),
        ),
      );
      await tester.pumpAndSettle();
      // mock payout has amount 200.0
      expect(find.textContaining('200'), findsAny);
    });

    testWidgets('shows bank name in payout card', (tester) async {
      await tester.pumpWidget(
        buildAdminTestApp(
          const AdminPayoutsScreen(),
          extraOverrides: payoutsOverrides(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('FirstCaribbean'), findsAny);
    });

    testWidgets('switching tabs does not crash', (tester) async {
      await tester.pumpWidget(
        buildAdminTestApp(
          const AdminPayoutsScreen(),
          extraOverrides: payoutsOverrides(),
        ),
      );
      await tester.pumpAndSettle();
      final tabs = find.byType(Tab);
      if (tabs.evaluate().length >= 2) {
        await tester.tap(tabs.at(1));
        await tester.pumpAndSettle();
      }
      expect(find.byType(AdminPayoutsScreen), findsOneWidget);
    });
  });
}
