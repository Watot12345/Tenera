import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tenera/models/tenant.dart';
import 'package:tenera/screens/home_screen.dart';
import 'package:tenera/services/database_helper.dart';
import 'package:tenera/services/trial_service.dart';
import 'package:tenera/theme/app_theme.dart';

void main() {
  setUp(() async {
    TrialService.resetForTest();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    await DatabaseHelper.reset();
    final db = await databaseFactory.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, version) async {
          await DatabaseHelper.instance.createDbForTest(db);
        },
      ),
    );
    DatabaseHelper.setMockDatabase(db);
    SharedPreferences.setMockInitialValues({});
  });

  test('Fresh production database starts completely empty with zero hardcoded seed data', () async {
    final properties = await DatabaseHelper.instance.getProperties();
    final tenants = await DatabaseHelper.instance.getTenants();
    final payments = await DatabaseHelper.instance.getPayments();
    final expenses = await DatabaseHelper.instance.getExpenses();
    final tickets = await DatabaseHelper.instance.getMaintenanceTickets();

    expect(properties, isEmpty, reason: 'Production DB must not seed fake properties');
    expect(tenants, isEmpty, reason: 'Production DB must not seed fake tenants');
    expect(payments, isEmpty, reason: 'Production DB must not seed fake payments');
    expect(expenses, isEmpty, reason: 'Production DB must not seed fake expenses');
    expect(tickets, isEmpty, reason: 'Production DB must not seed fake maintenance tickets');
  });

  testWidgets('HomeScreen renders cleanly on an empty database with ₱0 totals and no demo data',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: const HomeScreen(),
      ),
    );
    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 300));
    });
    await tester.pumpAndSettle();

    expect(find.text('₱0'), findsWidgets);
    expect(find.text('of ₱0 expected this month'), findsOneWidget);
    expect(find.text('Mabini Apts'), findsNothing);
    expect(find.text('Maria S.'), findsNothing);
  });

  testWidgets('Viewing receipt for a tenant with no payment record never fabricates a hardcoded Oct 2026 receipt',
      (WidgetTester tester) async {
    await tester.runAsync(() async {
      await DatabaseHelper.instance.insertTenant(
        TenantBill(
          id: 't_real_1',
          name: 'Real Tenant',
          initials: 'RT',
          location: 'Unit 1 · Real Bldg',
          amount: 5000,
          statusText: 'Paid',
          isOverdue: false,
          isPaid: true,
        ),
      );
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: const HomeScreen(),
      ),
    );
    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 300));
    });
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('nav_tenants')));
    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 200));
    });
    await tester.pumpAndSettle();

    // Tap the Paid filter if present, then tap Receipt button
    final paidFilter = find.textContaining('Paid');
    if (paidFilter.evaluate().isNotEmpty) {
      await tester.tap(paidFilter.first);
      await tester.pumpAndSettle();
    }

    final receiptBtn = find.text('Receipt');
    if (receiptBtn.evaluate().isNotEmpty) {
      await tester.tap(receiptBtn.first);
      await tester.pumpAndSettle();
    }

    expect(find.textContaining('Oct 2026'), findsNothing);
    expect(find.textContaining('pay_auto'), findsNothing);
  });
}
