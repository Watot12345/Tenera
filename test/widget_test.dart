import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tenera/main.dart';
import 'package:tenera/models/expense.dart';
import 'package:tenera/models/lease_contract.dart';
import 'package:tenera/models/payment.dart';
import 'package:tenera/models/property.dart';
import 'package:tenera/models/maintenance_ticket.dart';
import 'package:tenera/models/portfolio_analytics.dart';
import 'package:tenera/models/tenant.dart';
import 'package:tenera/screens/expenses_screen.dart';
import 'package:tenera/screens/home_screen.dart';
import 'package:tenera/screens/lease_contract_screen.dart';
import 'package:tenera/screens/maintenance_tracker_screen.dart';
import 'package:tenera/screens/portfolio_analytics_screen.dart';
import 'package:tenera/screens/privacy_policy_screen.dart';
import 'package:tenera/screens/reports_export_screen.dart';
import 'package:tenera/screens/subscription_plans_screen.dart';
import 'package:tenera/screens/trial_expired_screen.dart';
import 'package:tenera/services/ad_service.dart';
import 'package:tenera/services/database_helper.dart';
import 'package:tenera/services/landlord_profile_service.dart';
import 'package:tenera/services/plan_guard_service.dart';
import 'package:tenera/services/theme_service.dart';
import 'package:tenera/services/trial_service.dart';
import 'package:intl/intl.dart';
import 'package:tenera/theme/app_theme.dart';
import 'package:tenera/widgets/ad_banner_widget.dart';
import 'package:tenera/widgets/roof_ledger_logo.dart';
import 'helpers/test_db_seed.dart';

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
          await seedTestDatabase(db);
        },
      ),
    );
    DatabaseHelper.setMockDatabase(db);
    SharedPreferences.setMockInitialValues({});
  });

  Future<void> pumpAppAndLoadDatabase(WidgetTester tester) async {
    await tester.pumpWidget(const TeneraApp());
    await tester.pump(const Duration(milliseconds: 1600));
    await tester.pump(const Duration(milliseconds: 1000));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 300));
    });
    await tester.pumpAndSettle();
  }

  testWidgets('First time user: splash screen builds logo and navigates to Privacy Policy',
      (WidgetTester tester) async {
    // Initial state: not accepted
    SharedPreferences.setMockInitialValues({
      PrivacyPolicyScreen.prefKeyAccepted: false,
    });

    await tester.pumpWidget(const TeneraApp());

    // Verify initial splash screen renders
    expect(find.text('Tenera'), findsOneWidget);
    expect(find.text('Tenant management, online or offline.'), findsOneWidget);

    // Fast forward through animations and async checks
    await tester.pump(const Duration(milliseconds: 1600));
    await tester.pump(const Duration(milliseconds: 1000));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();

    // Must navigate to Privacy Policy
    expect(find.text('Privacy & Terms'), findsOneWidget);
    expect(find.text('Tenera Privacy Policy'), findsOneWidget);
    expect(find.text('Accept & Continue'), findsOneWidget);

    // Tap checkbox and proceed
    await tester.tap(find.text('I have read and agree to the Tenera Terms of Use & Privacy Policy.'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Accept & Continue'));
    await tester.pumpAndSettle();

    // Now on WelcomeScreen
    final proceedBtn = find.text('Get Started & Open Dashboard');
    expect(proceedBtn, findsOneWidget);
    await tester.ensureVisible(proceedBtn);
    await tester.pumpAndSettle();
    await tester.tap(proceedBtn);
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 300));
    });
    await tester.pumpAndSettle();

    // Verified: Now on HomeScreen
    expect(find.text('Vacant units'), findsOneWidget);
    expect(find.text('Due soon'), findsOneWidget);
    expect(find.byKey(const Key('quick_action_record_payment')), findsOneWidget);
  });

  testWidgets('Returning user: splash screen navigates directly to Home',
      (WidgetTester tester) async {
    // Set privacy already accepted
    SharedPreferences.setMockInitialValues({
      PrivacyPolicyScreen.prefKeyAccepted: true,
    });

    await pumpAppAndLoadDatabase(tester);

    // Directly on HomeScreen
    expect(find.text('Vacant units'), findsOneWidget);
    expect(find.text('Due soon'), findsOneWidget);
    expect(find.byKey(const Key('quick_action_record_payment')), findsOneWidget);
    expect(find.text('Privacy & Terms'), findsNothing);

    // Verify Home Screen AppBar contains logo, title, and current date
    expect(find.byType(RoofLedgerLogo), findsWidgets);
    expect(find.text('Tenera'), findsWidgets);
    final String currentDateStr = DateFormat('EEE, MMM d').format(DateTime.now());
    expect(find.text(currentDateStr), findsOneWidget);
  });

  testWidgets('Quick action: Record payment logs payment and updates dashboard',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({
      PrivacyPolicyScreen.prefKeyAccepted: true,
    });

    await pumpAppAndLoadDatabase(tester);

    // Initial collected amount
    expect(find.text('₱42,000'), findsOneWidget);

    // Tap icon logo quick action for Record payment
    await tester.tap(find.byKey(const Key('quick_action_record_payment')));
    await tester.pumpAndSettle();

    // Verify modal is open
    expect(find.text('Record Rent Payment'), findsOneWidget);
    expect(find.text('Confirm & Log Payment'), findsOneWidget);

    // Confirm payment for first overdue tenant (₱3,500)
    final confirmBtn = find.text('Confirm & Log Payment');
    await tester.ensureVisible(confirmBtn);
    await tester.pumpAndSettle();
    await tester.tap(confirmBtn);
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 300));
    });
    await tester.pumpAndSettle();

    // Collected should now be ₱45,500
    expect(find.text('₱45,500'), findsOneWidget);
  });

  testWidgets('Bottom navigation switches between all 5 tabs properly',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({
      PrivacyPolicyScreen.prefKeyAccepted: true,
    });

    await pumpAppAndLoadDatabase(tester);

    // 1. Properties Tab
    await tester.tap(find.byKey(const Key('nav_properties')));
    await tester.pumpAndSettle();
    expect(find.text('Properties'), findsWidgets);
    expect(find.text('Mabini Apts'), findsOneWidget);
    expect(find.text('Total Portfolio'), findsOneWidget);

    // 2. Tenants Tab
    await tester.tap(find.byKey(const Key('nav_tenants')));
    await tester.pumpAndSettle();
    expect(find.text('Maria S.'), findsOneWidget);
    expect(find.text('Ramon D.'), findsOneWidget);

    // 3. Payments Tab
    await tester.tap(find.byKey(const Key('nav_payments')));
    await tester.pumpAndSettle();
    final currentMonth = DateFormat('MMMM').format(DateTime.now());
    expect(find.text('Total Collections ($currentMonth)'), findsOneWidget);
    expect(find.text('+ Record New Payment'), findsOneWidget);

    // 4. More Tab
    await tester.tap(find.byKey(const Key('nav_more')));
    await tester.pumpAndSettle();
    expect(find.text('Tenera Property Manager'), findsOneWidget);
    expect(find.text('Backup Data to Device'), findsOneWidget);

    // Return to Home Tab
    await tester.tap(find.byKey(const Key('nav_home')));
    await tester.pumpAndSettle();
    expect(find.text('Vacant units'), findsOneWidget);
  });

  testWidgets('Properties tab: tapping View Rooms opens PropertyRoomsScreen grid and returns',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({
      PrivacyPolicyScreen.prefKeyAccepted: true,
      SubscriptionPlansScreen.prefKeyCurrentPlan: 'pro',
    });

    await pumpAppAndLoadDatabase(tester);

    // Navigate to Properties
    await tester.tap(find.byKey(const Key('nav_properties')));
    await tester.pumpAndSettle();

    // Verify portfolio card and property cards exist
    expect(find.text('Total Portfolio'), findsOneWidget);
    expect(find.text('Mabini Apts'), findsOneWidget);
    expect(find.text('View Rooms'), findsWidgets);

    // Tap the first "View Rooms" button
    await tester.tap(find.text('View Rooms').first);
    await tester.pumpAndSettle();

    // Verify we are now on PropertyRoomsScreen with the rooms grid
    expect(find.text('Search property or unit'), findsOneWidget);
    expect(find.text('Occupied'), findsOneWidget);
    expect(find.text('Overdue'), findsOneWidget);
    expect(find.text('Vacant'), findsOneWidget);
    expect(find.text('R1'), findsOneWidget);
    expect(find.text('Add Room'), findsOneWidget);

    // Tap room R1 to view tenant and status details
    await tester.tap(find.text('R1'));
    await tester.pumpAndSettle();

    // Verify room details modal displays tenant and status
    expect(find.text('Unit R1 · Mabini Apts'), findsOneWidget);
    expect(find.text('Elena Santos'), findsOneWidget);
    expect(find.text('STATUS: OCCUPIED (Paid)'), findsOneWidget);
    expect(find.text('Tenant Assigned'), findsOneWidget);

    // Test: Press and hold "Tenant Assigned" row to trigger removal confirmation
    await tester.longPress(find.byKey(const Key('tenant_assign_row')));
    await tester.pumpAndSettle();

    // Verify confirmation dialog appeared
    expect(find.text('Remove Tenant'), findsWidgets);
    expect(find.text('Are you sure you want to remove Elena Santos from Unit R1 in Mabini Apts?'), findsOneWidget);

    // Tap "Remove Tenant" button in dialog
    await tester.tap(find.widgetWithText(ElevatedButton, 'Remove Tenant'));
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 300));
    });
    await tester.pumpAndSettle();

    // Unit R1 should now be Vacant: open details again to verify
    await tester.tap(find.text('R1'));
    await tester.pumpAndSettle();
    expect(find.text('STATUS: VACANT (Available for Rent)'), findsOneWidget);
    expect(find.text('None (Vacant)'), findsOneWidget);

    // Close room details modal
    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.pumpAndSettle();

    // Test: Direct long press on another occupied room block (R2) in grid
    await tester.longPress(find.text('R2'));
    await tester.pumpAndSettle();
    expect(find.text('Are you sure you want to remove Juan Carlos from Unit R2 in Mabini Apts?'), findsOneWidget);

    // Tap "Cancel" to verify cancel works
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    // Tap "Add Room" FAB to verify Add Room modal
    await tester.tap(find.text('Add Room'));
    await tester.pumpAndSettle();
    expect(find.text('Add New Room / Unit'), findsOneWidget);
    expect(find.text('Add Room to Property'), findsOneWidget);

    // Close Add Room modal
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();

    // Test: Attempting to remove an overdue tenant (R3 · Maria S. is overdue)
    await tester.tap(find.text('R3'));
    await tester.pumpAndSettle();
    expect(find.text('STATUS: OVERDUE (5 days late)'), findsOneWidget);

    await tester.tap(find.byKey(const Key('remove_tenant_button')));
    await tester.pumpAndSettle();

    // Verify overdue notice dialog blocks removal
    expect(find.text('Tenant Still Overdue'), findsOneWidget);
    expect(find.textContaining('Cannot remove Maria S. from Unit R3'), findsOneWidget);
    expect(find.byKey(const Key('btn_overdue_notice_understood')), findsOneWidget);

    await tester.tap(find.byKey(const Key('btn_overdue_notice_understood')));
    await tester.pumpAndSettle();

    // Close room R3 modal
    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.pumpAndSettle();

    // Tap back button
    await tester.tap(find.byTooltip('Back to Properties'));
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 300));
    });
    await tester.pumpAndSettle();

    // Verify we are back on the Properties tab with Total Portfolio and NO "Add property" floating action button below
    expect(find.text('Total Portfolio'), findsOneWidget);
    expect(find.byKey(const Key('fab_add_property')), findsNothing);

    // Test: Long-press property card triggers delete confirmation
    await tester.longPress(find.byKey(const Key('property_card_p1')));
    await tester.pumpAndSettle();

    expect(find.text('Delete Property'), findsWidgets);
    expect(find.text('Are you sure you want to delete "Mabini Apts"?'), findsOneWidget);

    // Cancel first
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Mabini Apts'), findsOneWidget);

    // Long press again and confirm deletion
    await tester.longPress(find.byKey(const Key('property_card_p1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('btn_confirm_delete_property')));
    await tester.pump();
    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 300));
    });
    await tester.pumpAndSettle();

    expect(find.text('Mabini Apts'), findsNothing);
  });

  testWidgets('More tab: opens SubscriptionPlansScreen, toggles billing, and simulates activation',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({
      PrivacyPolicyScreen.prefKeyAccepted: true,
    });

    await pumpAppAndLoadDatabase(tester);

    // Navigate to More Tab
    await tester.tap(find.byKey(const Key('nav_more')));
    await tester.pumpAndSettle();

    // Verify subscription card is present
    expect(find.text('Tenera Pro & Plans'), findsOneWidget);
    expect(find.text('View Plans'), findsOneWidget);

    // Tap "View Plans"
    await tester.tap(find.text('View Plans'));
    await tester.pumpAndSettle();

    // Verify Plans screen is displayed with the 3 plans
    expect(find.text('Tenera Plans & Pricing'), findsOneWidget);
    expect(find.text('Starter'), findsOneWidget);
    expect(find.text('Tenera Pro'), findsOneWidget);
    expect(find.text('Business'), findsOneWidget);
    expect(find.text('MOST POPULAR · LANDLORD CHOICE'), findsOneWidget);

    // Toggle to Monthly billing
    await tester.tap(find.text('Monthly'));
    await tester.pumpAndSettle();
    expect(find.text('₱199'), findsOneWidget);

    // Scroll to and tap "Choose Tenera Pro"
    await tester.ensureVisible(find.text('Choose Tenera Pro'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choose Tenera Pro'));
    await tester.pumpAndSettle();

    // Verify checkout bottom sheet
    expect(find.text('Activate Tenera Pro'), findsOneWidget);
    expect(find.text('GCash / QR Ph (Instant)'), findsOneWidget);
    expect(find.text('Google Play Billing'), findsOneWidget);

    // Confirm activation
    await tester.tap(find.text('Confirm & Activate with GCash'));
    await tester.pumpAndSettle();

    // Verify activation snackbar
    expect(find.text('🎉 Congratulations! Tenera Pro is now ACTIVE on this device.'), findsOneWidget);

    // Now Pro is active
    expect(find.text('ACTIVE PLAN'), findsOneWidget);
  });

  testWidgets('Tenants tab: search bar filters tenants by query and shows empty state',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({
      PrivacyPolicyScreen.prefKeyAccepted: true,
    });

    await pumpAppAndLoadDatabase(tester);

    // Navigate to Tenants tab
    await tester.tap(find.byKey(const Key('nav_tenants')));
    await tester.pumpAndSettle();

    // Search bar is present
    final searchField = find.byKey(const Key('tenants_search_field'));
    expect(searchField, findsOneWidget);
    expect(find.text('Maria S.'), findsOneWidget);
    expect(find.text('Ramon D.'), findsOneWidget);

    // Enter query 'Maria'
    await tester.enterText(searchField, 'Maria');
    await tester.pumpAndSettle();

    // Maria S. should be shown, Ramon D. should be filtered out
    expect(find.text('Maria S.'), findsOneWidget);
    expect(find.text('Ramon D.'), findsNothing);

    // Clear search using the clear suffix button
    await tester.tap(find.byIcon(Icons.clear_rounded));
    await tester.pumpAndSettle();

    // Both tenants are back
    expect(find.text('Maria S.'), findsOneWidget);
    expect(find.text('Ramon D.'), findsOneWidget);

    // Enter non-matching query
    await tester.enterText(searchField, 'NonExistentTenant999');
    await tester.pumpAndSettle();

    // Verify empty state is displayed
    expect(find.text('No tenants found for "nonexistenttenant999"'), findsOneWidget);
    expect(find.text('Clear Search'), findsOneWidget);

    expect(find.byKey(const Key('btn_add_tenant_bar')), findsOneWidget);

    // Tap "Add Tenant" button in search bar row
    await tester.tap(find.byKey(const Key('btn_add_tenant_bar')));
    await tester.pumpAndSettle();

    // Verify modal elements: Name, Unit, Rent, Phone, FB Messenger, Auto Reminders Switch
    expect(find.text('Add New Tenant'), findsOneWidget);
    expect(find.byKey(const Key('input_tenant_phone')), findsOneWidget);
    expect(find.byKey(const Key('input_tenant_messenger')), findsOneWidget);
    expect(find.byKey(const Key('switch_auto_reminders')), findsOneWidget);

    // Enter details for new tenant
    await tester.enterText(find.byKey(const Key('input_tenant_name')), 'Eduardo Manalo');
    await tester.enterText(find.byKey(const Key('input_tenant_phone')), '0917 111 2222');
    await tester.enterText(find.byKey(const Key('input_tenant_messenger')), 'm.me/eduardo_manalo');
    await tester.pumpAndSettle();

    // Tap Save Tenant
    final saveBtn = find.byKey(const Key('btn_save_tenant'));
    await tester.ensureVisible(saveBtn);
    await tester.pumpAndSettle();
    await tester.tap(saveBtn);
    await tester.pump();
    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 300));
    });
    await tester.pumpAndSettle();

    // Tenant is added and appears with phone badge
    expect(find.textContaining('Eduardo Manalo added'), findsOneWidget);
  });

  testWidgets('App Guide: opens from More tab and filters by category',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({
      PrivacyPolicyScreen.prefKeyAccepted: true,
    });

    await pumpAppAndLoadDatabase(tester);

    // Navigate to More Tab
    await tester.tap(find.byKey(const Key('nav_more')));
    await tester.pumpAndSettle();

    // Scroll to and tap "Welcome & App Guide"
    await tester.ensureVisible(find.text('Welcome & App Guide'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Welcome & App Guide'));
    await tester.pumpAndSettle();

    // Verify App Guide screen is displayed
    expect(find.text('Tenera App Guide'), findsOneWidget);
    expect(find.text('HOW TO USE TENERA'), findsOneWidget);
    expect(find.text('Manage Properties & Room Grid'), findsOneWidget);
    expect(find.text('Assigning & Removing Tenants'), findsOneWidget);

    // Filter by 'Rooms & Grid'
    await tester.tap(find.text('Rooms & Grid'));
    await tester.pumpAndSettle();
    expect(find.text('Manage Properties & Room Grid'), findsOneWidget);

    // Tap Close Guide button to return
    await tester.tap(find.byTooltip('Close Guide'));
    await tester.pumpAndSettle();
    expect(find.text('Tenera Property Manager'), findsOneWidget);
  });

  testWidgets('Record payment: live tenant search, optional cash photo, and digital payment reference number',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({
      PrivacyPolicyScreen.prefKeyAccepted: true,
    });

    await pumpAppAndLoadDatabase(tester);

    // Open Record Payment dialog
    await tester.tap(find.byKey(const Key('quick_action_record_payment')));
    await tester.pumpAndSettle();

    // Verify Record Rent Payment sheet is open
    expect(find.text('Record Rent Payment'), findsOneWidget);

    // 1. Test live tenant search
    final searchField = find.byKey(const Key('record_tenant_search_field'));
    expect(searchField, findsOneWidget);

    // Type query "Juan"
    await tester.enterText(searchField, 'Juan');
    await tester.pumpAndSettle();

    // Matching candidate Juan Carlos should appear
    expect(find.text('Juan Carlos'), findsWidgets);

    // Tap Juan Carlos to select
    await tester.tap(find.text('Juan Carlos').last);
    await tester.pumpAndSettle();

    // 2. Test Optional Cash Photo when Cash is selected
    expect(find.text('Cash Photo Proof (Optional)'), findsOneWidget);
    final attachPhotoBtn = find.byKey(const Key('attach_cash_photo_button'));
    expect(attachPhotoBtn, findsOneWidget);

    // Tap to attach cash photo
    await tester.ensureVisible(attachPhotoBtn);
    await tester.pumpAndSettle();
    await tester.tap(attachPhotoBtn);
    await tester.pumpAndSettle();

    // Verify photo is attached
    expect(find.text('Attached'), findsOneWidget);
    expect(find.text('Proof of cash handed over'), findsOneWidget);

    // 3. Test Digital Payment (GCash / Bank Transfer) with Reference Number
    await tester.tap(find.text('GCash').last);
    await tester.pumpAndSettle();

    // Reference number field appears
    expect(find.text('GCash Reference Number'), findsOneWidget);
    final refField = find.byKey(const Key('payment_reference_field'));
    expect(refField, findsOneWidget);

    await tester.enterText(refField, 'GCASH-99887766');
    await tester.pumpAndSettle();

    // 4. Confirm and log payment
    final confirmBtn = find.text('Confirm & Log Payment');
    await tester.ensureVisible(confirmBtn);
    await tester.pumpAndSettle();
    await tester.tap(confirmBtn);
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 300));
    });
    await tester.pumpAndSettle();

    // Verify payment was logged
    expect(find.textContaining('GCASH-99887766'), findsOneWidget);

    // Navigate to Payments tab to check receipt
    await tester.tap(find.byKey(const Key('nav_payments')));
    await tester.pumpAndSettle();

    expect(find.text('Juan Carlos'), findsWidgets);

    // Tap the record to open receipt
    await tester.tap(find.text('Juan Carlos').first);
    await tester.pumpAndSettle();

    // Verify receipt contains Reference / Txn No.
    expect(find.text('Rent Payment Receipt'), findsOneWidget);
    expect(find.text('Reference / Txn No.'), findsOneWidget);
    expect(find.text('GCASH-99887766'), findsOneWidget);
  });

  testWidgets('Utility Sub-Meter Splitter: opens, calculates electric kWh splits, saves and shares',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({
      PrivacyPolicyScreen.prefKeyAccepted: true,
      SubscriptionPlansScreen.prefKeyCurrentPlan: 'pro',
    });

    await pumpAppAndLoadDatabase(tester);

    // Tap the bolt action icon in the home app bar
    final utilityBtn = find.byKey(const Key('home_action_utility_splitter'));
    expect(utilityBtn, findsOneWidget);
    await tester.tap(utilityBtn);
    await tester.pump();
    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 400));
    });
    await tester.pumpAndSettle();

    // Verify Utility Sub-Meter Splitter screen is opened
    expect(find.text('Utility Sub-Meter Splitter'), findsOneWidget);
    expect(find.text('Electricity (kWh)'), findsOneWidget);
    expect(find.text('Water (m³)'), findsOneWidget);
    expect(find.text('Actual Bill Split'), findsOneWidget);
    expect(find.text('Fixed Rate'), findsOneWidget);
    expect(find.text('Equal Split'), findsOneWidget);

    // Verify rooms are loaded from SQLite
    expect(find.text('Mabini Apts'), findsOneWidget);
    expect(find.text('R1'), findsOneWidget);
    expect(find.text('Elena Santos'), findsOneWidget);

    // Toggle to Water (m³)
    await tester.tap(find.text('Water (m³)'));
    await tester.pump();
    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 300));
    });
    await tester.pumpAndSettle();
    expect(find.text('Total Water Bill (₱)'), findsOneWidget);

    // Toggle back to Electricity (kWh)
    await tester.tap(find.text('Electricity (kWh)'));
    await tester.pump();
    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 300));
    });
    await tester.pumpAndSettle();
    expect(find.text('Total Meralco Bill (₱)'), findsOneWidget);

    // Tap "Share Breakdown"
    await tester.tap(find.text('Share Breakdown'));
    await tester.pumpAndSettle();
    expect(find.text('Breakdown Copied!'), findsOneWidget);

    // Close breakdown dialog
    await tester.tap(find.text('Got it'));
    await tester.pumpAndSettle();

    // Tap "Save Readings"
    await tester.tap(find.text('Save Readings'));
    await tester.pump();
    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 300));
    });
    await tester.pumpAndSettle();
    expect(find.textContaining('Saved readings for Mabini Apts'), findsOneWidget);

    // Return to Home
    await tester.tap(find.byTooltip('Back'));
    await tester.pump();
    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 300));
    });
    await tester.pumpAndSettle();
    expect(find.text('Vacant units'), findsOneWidget);
  });

  testWidgets('Quick action: Remind Tenants opens simple reminder dialog and copies reminder',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({
      PrivacyPolicyScreen.prefKeyAccepted: true,
    });

    await pumpAppAndLoadDatabase(tester);

    // Tap quick action: Remind Tenants
    final remindAction = find.byKey(const Key('quick_action_remind'));
    expect(remindAction, findsOneWidget);
    await tester.tap(remindAction);
    await tester.pump();
    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 300));
    });
    await tester.pumpAndSettle();

    // Verify reminder dialog opens
    expect(find.textContaining('Remind Maria'), findsOneWidget);
    expect(find.text('Pre-composed reminder message:'), findsOneWidget);

    // Tap "Share Reminder"
    final shareReminderBtn = find.byKey(const Key('btn_share_reminder'));
    expect(shareReminderBtn, findsOneWidget);
    await tester.tap(shareReminderBtn);
    await tester.pump();
    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 300));
    });
    await tester.pumpAndSettle();

    // Verify confirmation feedback
    expect(find.textContaining('Reminder copied for'), findsOneWidget);
  });

  testWidgets('Revenue & BIR Tax Report: computes tax regimes, displays metrics, and exports CSV',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({
      PrivacyPolicyScreen.prefKeyAccepted: true,
    });

    late List<PaymentRecord> payments;
    late List<PropertyItem> props;
    late List<TenantBill> tenants;
    await tester.runAsync(() async {
      payments = await DatabaseHelper.instance.getPayments();
      props = await DatabaseHelper.instance.getProperties();
      tenants = await DatabaseHelper.instance.getTenants();
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: ReportsExportScreen(
          initialPayments: payments,
          initialProperties: props,
          initialTenants: tenants,
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Verify Reports Screen UI loaded
    expect(find.text('BIR Tax & Revenue Reports'), findsOneWidget);
    expect(find.text('Report Filters & BIR Profile'), findsOneWidget);
    expect(find.text('Gross Collections'), findsOneWidget);
    expect(find.text('Estimated Tax Due'), findsOneWidget);
    expect(find.text('Net Revenue'), findsOneWidget);
    expect(find.text('Active Arrears'), findsOneWidget);

    // Verify Collections Ledger contains seeded payment entries
    expect(find.textContaining('Collections Ledger'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Juan Carlos'), 100);
    expect(find.text('Juan Carlos'), findsOneWidget);

    // Test CSV Preview Modal
    final previewBtn = find.byKey(const Key('btn_preview_csv'));
    expect(previewBtn, findsOneWidget);
    await tester.tap(previewBtn);
    await tester.pumpAndSettle();

    expect(find.text('CSV Export Preview'), findsOneWidget);
    expect(find.textContaining('TENERA PROPERTY MANAGER - REVENUE & BIR TAX REPORT'), findsOneWidget);
    expect(find.textContaining('Gross Amount (PHP)'), findsOneWidget);

    // Close preview modal
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();

    // Test Copy CSV action
    final copyBtn = find.byKey(const Key('btn_copy_csv_appbar'));
    expect(copyBtn, findsOneWidget);
    await tester.tap(copyBtn);
    await tester.pump();
    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 300));
    });
    await tester.pumpAndSettle();

    // Verify SnackBar confirmation
    expect(find.textContaining('copied to clipboard'), findsOneWidget);
  });

  testWidgets('PlanGuardService: enforces 15-unit Starter limit and presents upgrade paywall',
      (WidgetTester tester) async {
    // Simulate Starter plan with expired trial (>14 days)
    final pastDate = DateTime.now().subtract(const Duration(days: 30)).toIso8601String();
    SharedPreferences.setMockInitialValues({
      SubscriptionPlansScreen.prefKeyCurrentPlan: 'starter',
      SubscriptionPlansScreen.prefKeyTrialStartDate: pastDate,
    });

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Center(child: Text('Plan Test Scaffold')),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final context = tester.element(find.text('Plan Test Scaffold'));

    // Under limit (10 units + 1 = 11 <= 15): allowed
    final canAddUnder = await PlanGuardService.canAddUnits(
      context: context,
      currentTotalUnits: 10,
      incomingUnits: 1,
    );
    expect(canAddUnder, isTrue);

    // At limit (15 units + 1 = 16 > 15): triggers paywall dialog and returns false
    final canAddOver = await PlanGuardService.canAddUnits(
      context: context,
      currentTotalUnits: 15,
      incomingUnits: 1,
    );
    expect(canAddOver, isFalse);

    await tester.pumpAndSettle();

    // Verify upgrade paywall modal contents
    expect(find.text('Starter Plan Limit Reached'), findsOneWidget);
    expect(find.text('Current Units: 15 / 15 Max'), findsOneWidget);
    expect(find.textContaining('The Starter Plan supports up to 15 rental units'), findsOneWidget);
    expect(find.byKey(const Key('btn_upgrade_to_pro_modal')), findsOneWidget);

    // Dismiss modal
    await tester.tap(find.text('Maybe Later'));
    await tester.pumpAndSettle();
    expect(find.text('Starter Plan Limit Reached'), findsNothing);

    // Verify that Pro subscribers are never blocked
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(SubscriptionPlansScreen.prefKeyCurrentPlan, 'pro');

    final canAddPro = await PlanGuardService.canAddUnits(
      context: context,
      currentTotalUnits: 50,
      incomingUnits: 10,
    );
    expect(canAddPro, isTrue);

    // Test Pro tool guarding:
    // Reset to starter plan
    await prefs.setString(SubscriptionPlansScreen.prefKeyCurrentPlan, 'starter');
    final canAccessStarter = await PlanGuardService.requirePro(
      context: context,
      featureName: 'Utility Sub-Meter Splitter',
      featureBenefit: 'Split electric & water bills accurately per room.',
    );
    expect(canAccessStarter, isFalse);
    await tester.pumpAndSettle();

    // Verify Pro Upgrade modal
    expect(find.text('Utility Sub-Meter Splitter'), findsOneWidget);
    expect(find.byKey(const Key('btn_upgrade_pro_feature_modal')), findsOneWidget);

    // Dismiss modal
    await tester.tap(find.text('Maybe Later'));
    await tester.pumpAndSettle();

    // Switch to Pro: access granted immediately
    await prefs.setString(SubscriptionPlansScreen.prefKeyCurrentPlan, 'pro');
    final canAccessPro = await PlanGuardService.requirePro(
      context: context,
      featureName: 'Utility Sub-Meter Splitter',
      featureBenefit: 'Split electric & water bills accurately per room.',
    );
    expect(canAccessPro, isTrue);

    // Test Property Limits per Tier:
    // 1. Starter tier: 1 property max
    await prefs.setString(SubscriptionPlansScreen.prefKeyCurrentPlan, 'starter');
    final canAddPropStarterUnder = await PlanGuardService.canAddProperty(
      context: context,
      currentPropertyCount: 0,
    );
    expect(canAddPropStarterUnder, isTrue);

    final canAddPropStarterOver = await PlanGuardService.canAddProperty(
      context: context,
      currentPropertyCount: 1,
    );
    expect(canAddPropStarterOver, isFalse);
    await tester.pumpAndSettle();
    expect(find.text('Current Properties: 1 / 1 Max'), findsOneWidget);
    expect(find.byKey(const Key('btn_upgrade_to_pro_property_modal')), findsOneWidget);
    await tester.tap(find.text('Maybe Later'));
    await tester.pumpAndSettle();

    // 2. Pro tier: up to 3 properties max
    await prefs.setString(SubscriptionPlansScreen.prefKeyCurrentPlan, 'pro');
    final canAddPropProUnder = await PlanGuardService.canAddProperty(
      context: context,
      currentPropertyCount: 2,
    );
    expect(canAddPropProUnder, isTrue);

    final canAddPropProOver = await PlanGuardService.canAddProperty(
      context: context,
      currentPropertyCount: 3,
    );
    expect(canAddPropProOver, isFalse);
    await tester.pumpAndSettle();
    expect(find.text('Multi-Property Commercial Portfolio'), findsOneWidget);
    await tester.tap(find.text('Maybe Later'));
    await tester.pumpAndSettle();

    // 3. Business tier: unlimited properties
    await prefs.setString(SubscriptionPlansScreen.prefKeyCurrentPlan, 'business');
    final canAddPropBusiness = await PlanGuardService.canAddProperty(
      context: context,
      currentPropertyCount: 10,
    );
    expect(canAddPropBusiness, isTrue);
  });

  testWidgets('PlanGuardService: enforces Business tier requirement and presents Business upgrade paywall',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({
      PrivacyPolicyScreen.prefKeyAccepted: true,
      SubscriptionPlansScreen.prefKeyCurrentPlan: 'pro',
    });

    await pumpAppAndLoadDatabase(tester);
    final context = tester.element(find.byType(HomeScreen));

    // Pro subscriber attempting to access Business feature
    final canAccessPro = await PlanGuardService.requireBusiness(
      context: context,
      featureName: 'Portfolio Analytics',
      featureBenefit: 'Unlock cross-property yield comparisons.',
    );
    expect(canAccessPro, isFalse);
    await tester.pumpAndSettle();

    // Verify Business Upgrade modal is displayed with BUSINESS badge
    expect(find.text('Portfolio Analytics'), findsOneWidget);
    expect(find.text('BUSINESS'), findsWidgets);
    expect(find.byKey(const Key('btn_upgrade_business_feature_modal')), findsOneWidget);

    // Dismiss modal
    await tester.tap(find.text('Maybe Later'));
    await tester.pumpAndSettle();

    // Switch to Business: access granted
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(SubscriptionPlansScreen.prefKeyCurrentPlan, 'business');

    final canAccessBusiness = await PlanGuardService.requireBusiness(
      context: context,
      featureName: 'Portfolio Analytics',
      featureBenefit: 'Unlock cross-property yield comparisons.',
    );
    expect(canAccessBusiness, isTrue);
  });

  testWidgets('Multi-Property Portfolio Analytics: loads metrics, renders cross-property comparison, previews and exports CSV',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({
      PrivacyPolicyScreen.prefKeyAccepted: true,
      SubscriptionPlansScreen.prefKeyCurrentPlan: 'business',
    });

    await pumpAppAndLoadDatabase(tester);

    // Navigate to Properties tab
    await tester.tap(find.byKey(const Key('nav_properties')));
    await tester.pumpAndSettle();

    // Verify Multi-Property Analytics button is rendered on the Total Portfolio card
    expect(find.byKey(const Key('btn_open_portfolio_analytics')), findsOneWidget);

    // Retrieve summary via test database
    late PortfolioAnalyticsSummary summary;
    await tester.runAsync(() async {
      summary = await DatabaseHelper.instance.getPortfolioAnalytics();
    });

    // Pump PortfolioAnalyticsScreen directly with loaded summary
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: PortfolioAnalyticsScreen(
          initialSummary: summary,
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Verify PortfolioAnalyticsScreen is displayed
    expect(find.text('Portfolio Analytics'), findsOneWidget);
    expect(find.text('PORTFOLIO CASHFLOW & OCCUPANCY'), findsOneWidget);
    expect(find.text('Occupancy Rate'), findsOneWidget);
    expect(find.text('Collection Efficiency'), findsOneWidget);
    expect(find.text('Cross-Property Comparison (3)'), findsOneWidget);

    // Verify first property card (Mabini)
    expect(find.text('Mabini Apts'), findsOneWidget);

    // Scroll down to view remaining properties
    await tester.drag(find.byType(ListView), const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(find.text('Rizal House'), findsOneWidget);

    await tester.drag(find.byType(ListView), const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(find.text('Sampaguita Place'), findsOneWidget);

    // Test CSV preview dialog
    await tester.tap(find.byKey(const Key('btn_preview_portfolio_csv')));
    await tester.pumpAndSettle();
    expect(find.text('CSV Report Preview'), findsOneWidget);
    expect(find.textContaining('TENERA BUSINESS - MULTI-PROPERTY PORTFOLIO ANALYTICS REPORT'), findsOneWidget);

    // Tap "Copy CSV" inside modal
    await tester.tap(find.widgetWithText(ElevatedButton, 'Copy CSV'));
    await tester.pumpAndSettle();
    expect(find.text('CSV Report Preview'), findsNothing);

    // Test direct Copy CSV AppBar action
    await tester.tap(find.byKey(const Key('btn_copy_portfolio_csv_appbar')));
    await tester.pump();
    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 300));
    });
    await tester.pumpAndSettle();
    expect(find.textContaining('Portfolio Analytics CSV copied to clipboard'), findsOneWidget);
  });

  testWidgets('Caretaker / Staff Mode: PIN creation, financial masking, and unlock flow',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({
      PrivacyPolicyScreen.prefKeyAccepted: true,
      SubscriptionPlansScreen.prefKeyCurrentPlan: 'business',
    });

    await pumpAppAndLoadDatabase(tester);

    // Navigate to More tab
    await tester.tap(find.byKey(const Key('nav_more')));
    await tester.pumpAndSettle();

    // Scroll to Business Tier Tools
    await tester.drag(find.byType(SingleChildScrollView), const Offset(0, -300));
    await tester.pumpAndSettle();

    // Verify Caretaker / Staff Mode tile exists
    expect(find.byKey(const Key('more_caretaker_mode')), findsOneWidget);

    // Tap to enable Caretaker Mode (prompts to set Master PIN)
    await tester.tap(find.byKey(const Key('more_caretaker_mode')));
    await tester.pumpAndSettle();

    expect(find.text('Create Master PIN'), findsOneWidget);

    // Enter mismatching PIN
    await tester.enterText(find.byKey(const Key('input_create_pin')), '1234');
    await tester.enterText(find.byKey(const Key('input_confirm_pin')), '9999');
    await tester.tap(find.byKey(const Key('btn_save_pin_and_enable')));
    await tester.pumpAndSettle();
    expect(find.text('PINs do not match'), findsOneWidget);

    // Enter matching PIN
    await tester.enterText(find.byKey(const Key('input_confirm_pin')), '1234');
    await tester.tap(find.byKey(const Key('btn_save_pin_and_enable')));
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 300));
    });
    await tester.pumpAndSettle();

    // Now in Caretaker Mode!
    // Verify top banner is active
    expect(find.byKey(const Key('banner_staff_mode_active')), findsOneWidget);
    expect(find.text('Caretaker Mode Active · Financials Hidden'), findsOneWidget);

    // Check Home tab financial masking
    await tester.tap(find.byKey(const Key('nav_home')));
    await tester.pumpAndSettle();
    expect(find.text('••••••'), findsWidgets);
    expect(find.text('Caretaker Rent Tracking'), findsOneWidget);

    // Check Properties tab masking
    await tester.tap(find.byKey(const Key('nav_properties')));
    await tester.pumpAndSettle();
    expect(find.text('••••••'), findsWidgets);
    expect(find.byKey(const Key('btn_open_portfolio_analytics')), findsNothing);

    // Check Payments tab masking
    await tester.tap(find.byKey(const Key('nav_payments')));
    await tester.pumpAndSettle();
    expect(find.text('••••••'), findsWidgets);

    // Exit Caretaker Mode via top banner
    await tester.tap(find.byKey(const Key('btn_exit_staff_mode_banner')));
    await tester.pumpAndSettle();

    expect(find.text('Exit Caretaker Mode'), findsOneWidget);

    // Test invalid PIN
    await tester.enterText(find.byKey(const Key('input_enter_staff_pin')), '0000');
    await tester.tap(find.byKey(const Key('btn_verify_staff_pin')));
    await tester.pumpAndSettle();
    expect(find.text('Incorrect PIN. Try again.'), findsOneWidget);

    // Enter valid PIN
    await tester.enterText(find.byKey(const Key('input_enter_staff_pin')), '1234');
    await tester.tap(find.byKey(const Key('btn_verify_staff_pin')));
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 300));
    });
    await tester.pumpAndSettle();

    // Banner removed, financials unmasked!
    expect(find.byKey(const Key('banner_staff_mode_active')), findsNothing);
  });

  test('LeaseContract model: converts currency to words and generates valid contract text', () {
    expect(LeaseContract.numberToPesoWords(6500), 'SIX THOUSAND FIVE HUNDRED PESOS ONLY');
    expect(LeaseContract.numberToPesoWords(13000), 'THIRTEEN THOUSAND PESOS ONLY');
    expect(LeaseContract.numberToPesoWords(1000000), 'ONE MILLION PESOS ONLY');
    expect(LeaseContract.ordinal(1), '1st');
    expect(LeaseContract.ordinal(2), '2nd');
    expect(LeaseContract.ordinal(3), '3rd');
    expect(LeaseContract.ordinal(5), '5th');
    expect(LeaseContract.ordinal(11), '11th');
    expect(LeaseContract.ordinal(22), '22nd');

    final contract = LeaseContract(
      landlordName: 'Juan Dela Cruz',
      landlordAddress: 'Quezon City',
      landlordContact: '09171234567',
      tenantName: 'Elena Santos',
      tenantAddress: 'Manila',
      tenantContact: '09189876543',
      tenantIdInfo: 'National ID: 1234',
      propertyName: 'Sampaguita Place',
      unitCode: 'Room 2B',
      propertyAddress: '123 Katipunan Ave',
      monthlyRent: 6500,
      securityDeposit: 13000,
      advanceRent: 6500,
      startDate: DateTime(2026, 11, 1),
      endDate: DateTime(2027, 11, 1),
      dueDayOfMonth: 5,
    );

    final text = contract.toFormattedContractText();
    expect(text.contains('CONTRACT OF LEASE'), isTrue);
    expect(text.contains('Juan Dela Cruz'), isTrue);
    expect(text.contains('Elena Santos'), isTrue);
    expect(text.contains('Sampaguita Place'), isTrue);
    expect(text.contains('Room 2B'), isTrue);
    expect(text.contains('SIX THOUSAND FIVE HUNDRED PESOS ONLY'), isTrue);
    expect(text.contains('SECTION 4: ADVANCE RENTAL & SECURITY DEPOSIT'), isTrue);
    expect(text.contains('SECTION 5: UTILITIES & SUB-METERING'), isTrue);
    expect(text.contains('SECTION 9: DEFAULT & TERMINATION'), isTrue);
  });

  testWidgets('Printable Philippine Lease Agreement: opens from More tab, edits clauses, switches to preview and prints/copies',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({
      PrivacyPolicyScreen.prefKeyAccepted: true,
      SubscriptionPlansScreen.prefKeyCurrentPlan: 'business',
    });

    await pumpAppAndLoadDatabase(tester);

    // Navigate to More tab
    await tester.tap(find.byKey(const Key('nav_more')));
    await tester.pumpAndSettle();

    // Scroll to Business Tier Tools
    await tester.drag(find.byType(SingleChildScrollView), const Offset(0, -350));
    await tester.pumpAndSettle();

    // Verify Lease Contracts tile exists
    expect(find.byKey(const Key('more_lease_contracts')), findsOneWidget);

    // Tap to open LeaseContractScreen
    await tester.tap(find.byKey(const Key('more_lease_contracts')));
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 300));
    });
    await tester.pumpAndSettle();

    // Verify screen title and type
    expect(find.byType(LeaseContractScreen), findsOneWidget);
    expect(find.text('Lease Agreement Generator'), findsOneWidget);
    expect(find.text('Edit Agreement'), findsOneWidget);
    expect(find.text('Contract Preview'), findsOneWidget);

    // Test form fields
    expect(find.byKey(const Key('input_contract_landlord_name')), findsOneWidget);
    expect(find.byKey(const Key('input_contract_tenant_name')), findsOneWidget);
    // Scroll to rent field
    await tester.drag(find.byType(ListView), const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('input_contract_rent')), findsOneWidget);

    // Change rent to 7500
    await tester.enterText(find.byKey(const Key('input_contract_rent')), '7500');
    await tester.pumpAndSettle();

    // Switch to Preview Tab
    await tester.tap(find.text('Contract Preview'));
    await tester.pumpAndSettle();

    // Verify rendered contract contains updated rent
    expect(find.byKey(const Key('text_rendered_contract')), findsOneWidget);
    expect(find.textContaining('7,500.00'), findsWidgets);

    // Tap "Copy All Text" button
    await tester.tap(find.byKey(const Key('btn_copy_contract')));
    await tester.pumpAndSettle();
    expect(find.text('✅ Full lease contract copied to clipboard! Ready to paste into Google Docs or Word.'), findsOneWidget);

    // Tap "Print View" button to open modal
    await tester.tap(find.byKey(const Key('btn_print_contract')));
    await tester.pumpAndSettle();
    expect(find.text('Print-Ready Contract'), findsOneWidget);
    expect(find.byKey(const Key('btn_modal_copy_contract')), findsOneWidget);

    // Tap modal copy button and close
    await tester.tap(find.byKey(const Key('btn_modal_copy_contract')));
    await tester.pumpAndSettle();
    expect(find.text('Contract copied! Paste and print from any text editor or browser.'), findsOneWidget);
  });

  testWidgets('VIP Priority Support: opens dedicated concierge modal for Business landlords',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({
      PrivacyPolicyScreen.prefKeyAccepted: true,
      SubscriptionPlansScreen.prefKeyCurrentPlan: 'business',
    });

    await pumpAppAndLoadDatabase(tester);

    // Navigate to More tab
    await tester.tap(find.byKey(const Key('nav_more')));
    await tester.pumpAndSettle();

    // Scroll to Business Tier Tools
    await tester.drag(find.byType(SingleChildScrollView), const Offset(0, -380));
    await tester.pumpAndSettle();

    // Verify VIP Support tile exists
    expect(find.byKey(const Key('more_vip_support')), findsOneWidget);

    // Tap to open VIP Support Concierge
    await tester.tap(find.byKey(const Key('more_vip_support')));
    await tester.pumpAndSettle();

    // Verify modal options
    expect(find.text('Dedicated Philippine Concierge for Business Landlords'), findsOneWidget);
    expect(find.byKey(const Key('btn_vip_whatsapp')), findsOneWidget);
    expect(find.byKey(const Key('btn_vip_phone')), findsOneWidget);
    expect(find.byKey(const Key('btn_vip_email')), findsOneWidget);
    expect(find.text('WhatsApp Concierge'), findsOneWidget);
  });

  testWidgets('Plan-based dynamic tool visibility: Starter hides gated tools, Pro and Business reveal them',
      (WidgetTester tester) async {
    // 1. Initial State: Starter Plan
    SharedPreferences.setMockInitialValues({
      PrivacyPolicyScreen.prefKeyAccepted: true,
      SubscriptionPlansScreen.prefKeyCurrentPlan: 'starter',
    });

    await pumpAppAndLoadDatabase(tester);

    // Verify bills action in HomeScreen AppBar is HIDDEN for Starter
    expect(find.byKey(const Key('home_action_utility_splitter')), findsNothing);

    // Navigate to Properties tab: Portfolio Analytics button is HIDDEN
    await tester.tap(find.byKey(const Key('nav_properties')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('btn_open_portfolio_analytics')), findsNothing);

    // Navigate to More tab: Pro & Business tools sections are HIDDEN
    await tester.tap(find.byKey(const Key('nav_more')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('more_utility_calculator')), findsNothing);
    expect(find.byKey(const Key('more_reports_export')), findsNothing);
    expect(find.byKey(const Key('more_portfolio_analytics')), findsNothing);
    expect(find.byKey(const Key('more_caretaker_mode')), findsNothing);
    expect(find.byKey(const Key('more_lease_contracts')), findsNothing);
    expect(find.byKey(const Key('more_vip_support')), findsNothing);

    // Verify upgrade banner is visible
    expect(find.text('Tenera Pro & Plans'), findsOneWidget);
  });

  testWidgets('Dark mode support: Appearance settings defaults to Light and toggles Dark mode',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({
      PrivacyPolicyScreen.prefKeyAccepted: true,
      SubscriptionPlansScreen.prefKeyCurrentPlan: 'pro',
    });

    await pumpAppAndLoadDatabase(tester);

    // Verify default is Light mode
    expect(ThemeService.themeModeNotifier.value, ThemeMode.light);

    // Navigate to More tab
    await tester.tap(find.byKey(const Key('nav_more')));
    await tester.pumpAndSettle();

    // Ensure Appearance section is scrolled into view and visible
    await tester.ensureVisible(find.byKey(const Key('tile_theme_mode')));
    await tester.pumpAndSettle();

    // Verify Appearance section exists, has Light & Dark, and System button is removed
    expect(find.text('Appearance & Display'), findsOneWidget);
    expect(find.byKey(const Key('tile_theme_mode')), findsOneWidget);
    expect(find.byKey(const Key('btn_theme_dark')), findsOneWidget);
    expect(find.byKey(const Key('btn_theme_light')), findsOneWidget);
    expect(find.byKey(const Key('btn_theme_system')), findsNothing);

    // Tap icon to switch to Dark
    await tester.tap(find.byKey(const Key('btn_theme_dark')));
    await tester.pumpAndSettle();
    expect(ThemeService.themeModeNotifier.value, ThemeMode.dark);

    // Tap icon to switch back to Light
    await tester.tap(find.byKey(const Key('btn_theme_light')));
    await tester.pumpAndSettle();
    expect(ThemeService.themeModeNotifier.value, ThemeMode.light);
  });

  testWidgets(
      'PRD BR-2 & FR-E6: Void payment mistake with audit reason reverses collections and maintains ledger entry',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({
      PrivacyPolicyScreen.prefKeyAccepted: true,
      SubscriptionPlansScreen.prefKeyCurrentPlan: 'pro',
    });

    await pumpAppAndLoadDatabase(tester);

    // Initial collections: ₱42,000
    expect(find.text('₱42,000'), findsOneWidget);

    // Switch to Payments tab
    await tester.tap(find.byKey(const Key('nav_payments')));
    await tester.pumpAndSettle();

    // Verify payment records exist
    expect(find.text('Juan Carlos'), findsOneWidget);

    // Tap first payment record to open receipt
    await tester.tap(find.text('Juan Carlos'));
    await tester.pumpAndSettle();

    // Verify receipt modal opened
    expect(find.text('Rent Payment Receipt'), findsOneWidget);
    expect(find.byKey(const Key('btn_void_payment')), findsOneWidget);

    // Tap Void Payment button
    await tester.tap(find.byKey(const Key('btn_void_payment')));
    await tester.pumpAndSettle();

    // Verify prompt dialog opened
    expect(find.byKey(const Key('input_void_reason')), findsOneWidget);
    expect(find.byKey(const Key('btn_confirm_void_payment')), findsOneWidget);

    // Confirm void
    await tester.tap(find.byKey(const Key('btn_confirm_void_payment')));
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 1000));
    });
    await tester.pumpAndSettle();

    // Verify payment is now tagged VOID in list
    expect(find.text('VOID'), findsOneWidget);

    // Navigate back to Home tab
    await tester.tap(find.byKey(const Key('nav_home')));
    await tester.pumpAndSettle();

    // Collected amount reduced from ₱42,000 by ₱4,000 to ₱38,000
    expect(find.text('₱38,000'), findsOneWidget);
  });

  testWidgets('AdMob Ad-Free subscription tier: Starter enables ads, Pro and Business disable all ads',
      (WidgetTester tester) async {
    // 1. Starter tier: ads are enabled, isAdFree is false
    SharedPreferences.setMockInitialValues({
      SubscriptionPlansScreen.prefKeyCurrentPlan: 'starter',
    });
    await AdService.refreshAdStatus();

    expect(await PlanGuardService.isAdFree(), isFalse);
    expect(AdService.isAdFreeNotifier.value, isFalse);

    // 2. Pro tier: Ad-Free, ads are disabled
    SharedPreferences.setMockInitialValues({
      SubscriptionPlansScreen.prefKeyCurrentPlan: 'pro',
    });
    await AdService.refreshAdStatus();

    expect(await PlanGuardService.isAdFree(), isTrue);
    expect(AdService.isAdFreeNotifier.value, isTrue);

    // Verify AdBannerWidget renders empty SizedBox when ad-free
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: AdBannerWidget(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('ad_banner_container')), findsNothing);

    // 3. Business tier: Ad-Free, ads are disabled
    SharedPreferences.setMockInitialValues({
      SubscriptionPlansScreen.prefKeyCurrentPlan: 'business',
    });
    await AdService.refreshAdStatus();

    expect(await PlanGuardService.isAdFree(), isTrue);
    expect(AdService.isAdFreeNotifier.value, isTrue);
  });

  testWidgets('14-Day Free Trial anti-bypass: Day 0-13 active, Day 14+ locked, unlock on paid activation',
      (WidgetTester tester) async {
    final now = DateTime.now().toUtc();

    // 1. Fresh user: Day 0 -> 14 days remaining, not expired
    TrialService.resetForTest();
    SharedPreferences.setMockInitialValues({
      TrialService.prefKeyTrialStartDate: now.toIso8601String(),
    });
    await TrialService.initialize();

    expect(await TrialService.isTrialExpired(), isFalse);
    expect(await TrialService.getDaysRemaining(), 14);

    // 2. Day 15 (expired) -> locks out
    TrialService.resetForTest();
    final expiredStart = now.subtract(const Duration(days: 15));
    SharedPreferences.setMockInitialValues({
      TrialService.prefKeyTrialStartDate: expiredStart.toIso8601String(),
      TrialService.prefKeyHighestTimestamp: now.toIso8601String(),
    });
    await TrialService.initialize();

    expect(await TrialService.isTrialExpired(), isTrue);
    expect(await TrialService.getDaysRemaining(), 0);

    // 3. Pump TrialExpiredScreen
    await tester.pumpWidget(
      const MaterialApp(
        home: TrialExpiredScreen(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('14-Day Free Trial Ended'), findsOneWidget);
    expect(find.byKey(const Key('btn_unlock_pro')), findsOneWidget);

    // 4. Activate plan from TrialExpiredScreen
    await tester.tap(find.byKey(const Key('btn_unlock_pro')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('btn_confirm_trial_unlock')), findsOneWidget);
    await tester.tap(find.byKey(const Key('btn_confirm_trial_unlock')));
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 300));
    });
    await tester.pumpAndSettle();

    // Verify subscription is now paid and trial is no longer expired
    expect(await TrialService.isPaidSubscriber(), isTrue);
    expect(await TrialService.isTrialExpired(), isFalse);
  });

  testWidgets('Properties & Rooms: Edit property, edit room, and delete vacant room',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({
      PrivacyPolicyScreen.prefKeyAccepted: true,
    });
    await pumpAppAndLoadDatabase(tester);

    // 1. Navigate to Properties Tab
    await tester.tap(find.byKey(const Key('nav_properties')));
    await tester.pumpAndSettle();

    // 2. Open property options via options button
    expect(find.byKey(const Key('btn_property_options_p1')), findsOneWidget);
    await tester.tap(find.byKey(const Key('btn_property_options_p1')));
    await tester.pumpAndSettle();

    // Verify action sheet
    expect(find.byKey(const Key('btn_edit_property_p1')), findsOneWidget);
    await tester.tap(find.byKey(const Key('btn_edit_property_p1')));
    await tester.pumpAndSettle();

    // Edit Property Name
    expect(find.byKey(const Key('input_edit_property_name')), findsOneWidget);
    await tester.enterText(find.byKey(const Key('input_edit_property_name')), 'Mabini Premier');
    await tester.tap(find.byKey(const Key('btn_save_edit_property')));
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 300));
    });
    await tester.pumpAndSettle();

    expect(find.text('Mabini Premier'), findsWidgets);

    // 3. View Rooms of Mabini Premier
    final viewRoomsBtn = find.text('View Rooms').first;
    await tester.tap(viewRoomsBtn);
    await tester.pumpAndSettle();
    expect(find.text('Mabini Premier'), findsWidgets);

    // 4. Tap vacant room 2E to open details
    final room2E = find.text('2E');
    expect(room2E, findsOneWidget);
    await tester.tap(room2E);
    await tester.pumpAndSettle();

    // Verify room details modal and tap edit button
    expect(find.byKey(const Key('btn_edit_room_modal')), findsOneWidget);
    await tester.tap(find.byKey(const Key('btn_edit_room_modal')));
    await tester.pumpAndSettle();

    // Edit Room Code and Rent
    await tester.enterText(find.byKey(const Key('input_edit_room_code')), '2E-VIP');
    await tester.enterText(find.byKey(const Key('input_edit_room_rent')), '6000');
    await tester.tap(find.byKey(const Key('btn_save_edit_room')));
    await tester.pumpAndSettle();

    // Verify updated room code is in the grid
    expect(find.text('2E-VIP'), findsOneWidget);

    // 5. Open details of 2E-VIP and delete it
    await tester.tap(find.text('2E-VIP'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('btn_delete_room_modal')), findsOneWidget);
    await tester.tap(find.byKey(const Key('btn_delete_room_modal')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('btn_confirm_delete_room')), findsOneWidget);
    await tester.tap(find.byKey(const Key('btn_confirm_delete_room')));
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 300));
    });
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();

    // Verify room 2E-VIP is deleted from grid
    expect(find.text('2E-VIP'), findsNothing);
  });

  testWidgets('Tenants Tab: Edit tenant details and delete tenant',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({
      PrivacyPolicyScreen.prefKeyAccepted: true,
    });
    await pumpAppAndLoadDatabase(tester);

    // Navigate to Tenants Tab
    await tester.tap(find.byKey(const Key('nav_tenants')));
    await tester.pumpAndSettle();

    // Open options for tenant t1
    final optionsBtn = find.byKey(const Key('btn_tenant_options_t1'));
    expect(optionsBtn, findsOneWidget);
    await tester.tap(optionsBtn);
    await tester.pumpAndSettle();

    // Tap Edit Tenant in action sheet
    expect(find.byKey(const Key('action_edit_tenant_t1')), findsOneWidget);
    await tester.tap(find.byKey(const Key('action_edit_tenant_t1')));
    await tester.pumpAndSettle();

    // Edit Tenant
    expect(find.byKey(const Key('input_edit_tenant_name')), findsOneWidget);
    await tester.enterText(find.byKey(const Key('input_edit_tenant_name')), 'Maria S. Renamed');
    await tester.tap(find.byKey(const Key('btn_save_edit_tenant')));
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 300));
    });
    await tester.pumpAndSettle();

    expect(find.text('Maria S. Renamed'), findsOneWidget);

    // Dismiss snackbar
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();

    // Delete Tenant via options action sheet
    await tester.tap(find.byKey(const Key('btn_tenant_options_t1')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('action_delete_tenant_t1')), findsOneWidget);
    await tester.tap(find.byKey(const Key('action_delete_tenant_t1')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('btn_confirm_delete_tenant')), findsOneWidget);
    await tester.tap(find.byKey(const Key('btn_confirm_delete_tenant')));
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 300));
    });
    await tester.pumpAndSettle();

    expect(find.text('Maria S. Renamed'), findsNothing);
  });

  testWidgets('Payments Tab & Receipt Sharing: Share receipt copies formatted digital receipt',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({
      PrivacyPolicyScreen.prefKeyAccepted: true,
    });
    await pumpAppAndLoadDatabase(tester);

    // Navigate to Payments Tab
    await tester.tap(find.byKey(const Key('nav_payments')));
    await tester.pumpAndSettle();

    // Tap receipt button
    final receiptBtn = find.byKey(const Key('btn_receipt_pay1'));
    expect(receiptBtn, findsOneWidget);
    await tester.tap(receiptBtn);
    await tester.pumpAndSettle();

    // Verify receipt modal
    expect(find.text('Rent Payment Receipt'), findsOneWidget);
    expect(find.byKey(const Key('btn_share_receipt_action')), findsOneWidget);

    // Tap Share Receipt
    await tester.tap(find.byKey(const Key('btn_share_receipt_action')));
    await tester.pumpAndSettle();

    // Verify copy confirmation
    expect(find.textContaining('copied to clipboard'), findsOneWidget);
  });

  testWidgets('More Tab: Backup and Restore Data modals open and function',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({
      PrivacyPolicyScreen.prefKeyAccepted: true,
    });
    await pumpAppAndLoadDatabase(tester);

    // Navigate to More Tab
    await tester.tap(find.byKey(const Key('nav_more')));
    await tester.pumpAndSettle();

    // Tap Backup Data
    final backupTile = find.byKey(const Key('tile_backup_data'));
    expect(backupTile, findsOneWidget);
    await tester.ensureVisible(backupTile);
    await tester.pumpAndSettle();
    await tester.tap(backupTile);
    await tester.pump();
    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 300));
    });
    await tester.pumpAndSettle();

    expect(find.text('Offline JSON Backup'), findsOneWidget);
    expect(find.byKey(const Key('btn_copy_backup_json')), findsOneWidget);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();

    // Tap Restore Data
    final restoreTile = find.byKey(const Key('tile_restore_data'));
    expect(restoreTile, findsOneWidget);
    await tester.ensureVisible(restoreTile);
    await tester.pumpAndSettle();
    await tester.tap(restoreTile);
    await tester.pumpAndSettle();

    expect(find.text('Restore from Backup'), findsWidgets);
    expect(find.byKey(const Key('input_restore_json')), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
  });

  testWidgets('Utility Sub-Meter Splitter: Post charges directly to tenant bills in SQLite and updates ledger',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({
      PrivacyPolicyScreen.prefKeyAccepted: true,
      SubscriptionPlansScreen.prefKeyCurrentPlan: 'pro',
    });
    await pumpAppAndLoadDatabase(tester);

    // Tap bolt icon in Home header
    final utilityBtn = find.byKey(const Key('home_action_utility_splitter'));
    expect(utilityBtn, findsOneWidget);
    await tester.tap(utilityBtn);
    await tester.pump();
    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 400));
    });
    await tester.pumpAndSettle();

    expect(find.text('Utility Sub-Meter Splitter'), findsOneWidget);
    expect(find.byKey(const Key('btn_post_utility_to_bills')), findsOneWidget);

    // Switch to Equal Split so total bill is allocated across all rooms
    await tester.tap(find.text('Equal Split'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('btn_post_utility_to_bills')));
    await tester.pumpAndSettle();

    expect(find.text('Post Utility Charges'), findsOneWidget);
    expect(find.byKey(const Key('btn_confirm_post_utility_charges')), findsOneWidget);

    await tester.tap(find.byKey(const Key('btn_confirm_post_utility_charges')));
    await tester.pump();
    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 300));
    });
    await tester.pumpAndSettle();

    expect(find.textContaining('Posted Electricity charges to'), findsOneWidget);
  });

  testWidgets('More Tab: Landlord Profile & Receipt settings modal saves custom branding and updates digital receipts',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({
      PrivacyPolicyScreen.prefKeyAccepted: true,
    });
    await pumpAppAndLoadDatabase(tester);

    await tester.tap(find.byKey(const Key('nav_more')));
    await tester.pumpAndSettle();

    final profileTile = find.byKey(const Key('tile_landlord_profile'));
    expect(profileTile, findsOneWidget);
    await tester.ensureVisible(profileTile);
    await tester.pumpAndSettle();
    await tester.tap(profileTile);
    await tester.pumpAndSettle();

    expect(find.text('Landlord Profile'), findsOneWidget);
    expect(find.byKey(const Key('input_profile_business_name')), findsOneWidget);

    await tester.enterText(find.byKey(const Key('input_profile_business_name')), 'Emerald Heights');
    await tester.enterText(find.byKey(const Key('input_profile_phone')), '0917 999 1234');
    await tester.enterText(find.byKey(const Key('input_profile_receipt_footer')), 'Official Digital Receipt');
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('btn_save_landlord_profile')));
    await tester.pump();
    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 300));
    });
    await tester.pumpAndSettle();

    expect(find.text('✓ Landlord profile and receipt settings saved!'), findsOneWidget);
    ScaffoldMessenger.of(tester.element(find.byType(HomeScreen))).clearSnackBars();
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('nav_payments')));
    await tester.pumpAndSettle();

    final receiptBtn = find.byKey(const Key('btn_receipt_pay1'));
    await tester.tap(receiptBtn);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('btn_share_receipt_action')));
    await tester.pumpAndSettle();
    expect(find.textContaining('copied to clipboard'), findsOneWidget);
    expect(LandlordProfileService.currentProfile.businessName, 'Emerald Heights');
    expect(LandlordProfileService.currentProfile.receiptFooter, 'Official Digital Receipt');
  });

  testWidgets('Move-out settlement persistence: Settle tenant move-out deposit and vacate room',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({
      PrivacyPolicyScreen.prefKeyAccepted: true,
    });
    await pumpAppAndLoadDatabase(tester);

    await tester.tap(find.byKey(const Key('nav_properties')));
    await tester.pumpAndSettle();

    await tester.tap(find.text('View Rooms').first);
    await tester.pumpAndSettle();

    await tester.tap(find.text('R1'));
    await tester.pumpAndSettle();

    await tester.longPress(find.byKey(const Key('tenant_assign_row')));
    await tester.pumpAndSettle();

    expect(find.textContaining('Move-Out & Deposit Settlement'), findsWidgets);
    await tester.tap(find.widgetWithText(ElevatedButton, 'Remove Tenant'));
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 300));
    });
    await tester.pumpAndSettle();

    expect(find.textContaining('Move-out settled for Elena Santos'), findsOneWidget);
  });

  testWidgets('Partial payments & running balance: Logs partial payment and maintains remaining balance in unpaid ledger',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({
      PrivacyPolicyScreen.prefKeyAccepted: true,
    });
    await pumpAppAndLoadDatabase(tester);

    // Initial collected amount
    expect(find.text('₱42,000'), findsOneWidget);

    // Tap quick action for Record payment
    await tester.tap(find.byKey(const Key('quick_action_record_payment')));
    await tester.pumpAndSettle();

    // Verify modal is open
    expect(find.text('Record Rent Payment'), findsOneWidget);
    expect(find.text('Confirm & Log Payment'), findsOneWidget);

    final amountInput = find.byKey(const Key('input_payment_amount'));
    expect(amountInput, findsOneWidget);
    await tester.enterText(amountInput, '1500');
    await tester.pumpAndSettle();

    final confirmBtn = find.text('Confirm & Log Payment');
    await tester.ensureVisible(confirmBtn);
    await tester.pumpAndSettle();
    await tester.tap(confirmBtn);
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 300));
    });
    await tester.pumpAndSettle();

    expect(find.textContaining('Partial payment of ₱1,500 from Maria S. logged. Remaining balance: ₱2,000.'), findsOneWidget);

    // Navigate to Home tab to view updated overdue card with remaining balance
    await tester.tap(find.byKey(const Key('nav_home')));
    await tester.pumpAndSettle();

    expect(find.text('₱2,000'), findsWidgets);
  });

  testWidgets('Tenant Statement of Account (SOA): Opens ledger transactions and shares statement',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({
      PrivacyPolicyScreen.prefKeyAccepted: true,
    });
    await pumpAppAndLoadDatabase(tester);

    await tester.tap(find.byKey(const Key('nav_tenants')));
    await tester.pumpAndSettle();

    // Tap on tenant card for Maria S. (id: t1)
    final tenantCard = find.byKey(const Key('tenant_card_t1'));
    expect(tenantCard, findsOneWidget);
    await tester.tap(tenantCard);
    await tester.pump();
    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 300));
    });
    await tester.pumpAndSettle();

    expect(find.text('Statement of Account'), findsOneWidget);
    expect(find.text('CURRENT BALANCE DUE'), findsOneWidget);
    expect(find.text('PAYMENT & BILLING HISTORY'), findsOneWidget);

    final shareBtn = find.byKey(const Key('btn_share_soa'));
    expect(shareBtn, findsOneWidget);
    await tester.tap(shareBtn);
    await tester.pumpAndSettle();

    expect(find.textContaining('Statement of Account for Maria S. copied to clipboard'), findsOneWidget);
  });

  testWidgets('Property Expense Tracker & Net Profit: Logs operational expense and calculates net rental profit',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({
      PrivacyPolicyScreen.prefKeyAccepted: true,
      SubscriptionPlansScreen.prefKeyCurrentPlan: 'pro',
    });

    late List<PropertyItem> props;
    late List<ExpenseRecord> expenses;
    late List<PaymentRecord> payments;
    await tester.runAsync(() async {
      props = await DatabaseHelper.instance.getProperties();
      expenses = await DatabaseHelper.instance.getExpenses();
      payments = await DatabaseHelper.instance.getPayments();
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: ExpensesScreen(
          initialProperties: props,
          initialExpenses: expenses,
          initialPayments: payments,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Expenses & Net Profit'), findsOneWidget);
    expect(find.text('NET RENTAL PROFIT'), findsOneWidget);
    expect(find.text('Gross Collections'), findsOneWidget);
    expect(find.text('Operating Expenses'), findsOneWidget);

    final logExpenseBtn = find.byKey(const Key('fab_log_expense'));
    expect(logExpenseBtn, findsOneWidget);
    await tester.tap(logExpenseBtn);
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('input_expense_description')), 'Emergency plumbing pipe fix');
    await tester.enterText(find.byKey(const Key('input_expense_amount')), '1200');
    await tester.tap(find.byKey(const Key('btn_confirm_log_expense')));
    await tester.pump();
    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 300));
    });
    await tester.pumpAndSettle();

    expect(find.text('Emergency plumbing pipe fix'), findsOneWidget);
    expect(find.text('-₱1,200'), findsOneWidget);
  });

  testWidgets('Security Deposit Liability Escrow Report: Displays total held liabilities and room-by-room deposit breakdown',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({
      PrivacyPolicyScreen.prefKeyAccepted: true,
      SubscriptionPlansScreen.prefKeyCurrentPlan: 'pro',
    });

    late List<PaymentRecord> payments;
    late List<PropertyItem> props;
    late List<TenantBill> tenants;
    await tester.runAsync(() async {
      payments = await DatabaseHelper.instance.getPayments();
      props = await DatabaseHelper.instance.getProperties();
      tenants = await DatabaseHelper.instance.getTenants();
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: ReportsExportScreen(
          initialPayments: payments,
          initialProperties: props,
          initialTenants: tenants,
        ),
      ),
    );
    await tester.pumpAndSettle();

    final depositBtn = find.byKey(const Key('btn_deposit_liability_report'));
    expect(depositBtn, findsOneWidget);
    await tester.tap(depositBtn);
    await tester.pump();
    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 300));
    });
    await tester.pumpAndSettle();

    expect(find.text('Deposit Liability & Escrow'), findsOneWidget);
    expect(find.text('TOTAL SECURITY DEPOSIT LIABILITIES HELD'), findsOneWidget);
    expect(find.textContaining('BR-4 Rule:'), findsOneWidget);
    expect(find.text('ROOM-BY-ROOM DEPOSIT HELD'), findsOneWidget);

    await tester.tap(find.byKey(const Key('btn_share_deposit_report')));
    await tester.pumpAndSettle();

    expect(find.textContaining('Deposit Liability & Escrow Report copied to clipboard'), findsOneWidget);
  });

  testWidgets('Unit Maintenance & Repair Tracker (PRD Module 7): logs new repair ticket, updates status, and auto-logs expense',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({
      PrivacyPolicyScreen.prefKeyAccepted: true,
      SubscriptionPlansScreen.prefKeyCurrentPlan: 'pro',
    });
    await pumpAppAndLoadDatabase(tester);

    late List<PropertyItem> props;
    late List<MaintenanceTicket> tickets;
    await tester.runAsync(() async {
      props = await DatabaseHelper.instance.getProperties();
      tickets = await DatabaseHelper.instance.getMaintenanceTickets();
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: MaintenanceTrackerScreen(
          initialProperties: props,
          initialTickets: tickets,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Unit Maintenance & Repairs'), findsOneWidget);
    expect(find.text('Bathroom shower valve leaking'), findsOneWidget);
    expect(find.text('Ceiling fan capacitor replacement'), findsOneWidget);

    expect(find.byKey(const Key('fab_log_ticket')), findsOneWidget);
    await tester.tap(find.byKey(const Key('fab_log_ticket')));
    await tester.pumpAndSettle();

    expect(find.text('Log Repair Request'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('input_ticket_title')), 'Kitchen faucet dripping');
    await tester.enterText(find.byKey(const Key('input_ticket_desc')), 'Slow drip under sink');
    await tester.enterText(find.byKey(const Key('input_ticket_cost')), '500');

    await tester.tap(find.byKey(const Key('btn_confirm_log_ticket')));
    await tester.pumpAndSettle();

    expect(find.text('Kitchen faucet dripping'), findsOneWidget);

    // Dismiss snackbar
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();

    // Tap first pending ticket's status updater
    final updateBtn = find.byIcon(Icons.pending_actions_rounded).first;
    expect(updateBtn, findsOneWidget);
    await tester.tap(updateBtn);
    await tester.pumpAndSettle();

    expect(find.text('Update Status'), findsOneWidget);
    await tester.tap(find.byKey(const Key('dropdown_ticket_status')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Resolved').last);
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('input_update_ticket_cost')), '850');
    expect(find.byKey(const Key('checkbox_sync_expense')), findsOneWidget);

    await tester.tap(find.byKey(const Key('btn_confirm_update_ticket')));
    await tester.pump();
    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 300));
    });
    await tester.pumpAndSettle();

    expect(find.text('Status updated to Resolved!'), findsOneWidget);

    late List<ExpenseRecord> expenses;
    await tester.runAsync(() async {
      expenses = await DatabaseHelper.instance.getExpenses();
    });
    expect(expenses.any((e) => e.category == 'Repairs & Maintenance'), isTrue);

    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('btn_share_maintenance_summary')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Maintenance & Repair list copied to clipboard!'), findsOneWidget);
  });

  testWidgets('Database Health Check & VACUUM (PRD FR-I4): audits SQLite tables and performs defragmentation',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({
      PrivacyPolicyScreen.prefKeyAccepted: true,
      SubscriptionPlansScreen.prefKeyCurrentPlan: 'pro',
    });
    await pumpAppAndLoadDatabase(tester);

    await tester.tap(find.byKey(const Key('nav_more')));
    await tester.pumpAndSettle();

    final healthTile = find.byKey(const Key('tile_db_health'));
    await tester.ensureVisible(healthTile);
    await tester.tap(healthTile);
    await tester.pump();
    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 300));
    });
    await tester.pumpAndSettle();

    expect(find.text('Database Health Check'), findsOneWidget);
    expect(find.textContaining('PRAGMA integrity_check: ok'), findsOneWidget);
    expect(find.text('Properties Registered'), findsOneWidget);
    expect(find.text('Rooms / Units Tracked'), findsOneWidget);
    expect(find.text('Tenants on Ledger'), findsOneWidget);
    expect(find.text('Maintenance Tickets'), findsOneWidget);

    expect(find.byKey(const Key('btn_vacuum_db')), findsOneWidget);
    await tester.tap(find.byKey(const Key('btn_vacuum_db')));
    await tester.pump();
    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 300));
    });
    await tester.pumpAndSettle();

    expect(find.textContaining('SQLite database vacuumed and defragmented!'), findsOneWidget);
  });

  testWidgets('Arrears (Aging) & Delinquency Report (PRD FR-H3): breaks down debt into 4 aging buckets and navigates from Overdue card',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({
      PrivacyPolicyScreen.prefKeyAccepted: true,
      SubscriptionPlansScreen.prefKeyCurrentPlan: 'pro',
    });
    await pumpAppAndLoadDatabase(tester);

    final overdueCard = find.byKey(const Key('card_home_overdue'));
    expect(overdueCard, findsOneWidget);
    await tester.tap(overdueCard);
    await tester.pump();
    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 300));
    });
    await tester.pumpAndSettle();

    expect(find.text('BIR Tax & Revenue Reports'), findsOneWidget);

    final agingBtn = find.byKey(const Key('btn_arrears_aging_report'));
    expect(agingBtn, findsOneWidget);
    await tester.tap(agingBtn);
    await tester.pumpAndSettle();

    expect(find.text('Arrears & Debt Aging'), findsOneWidget);
    expect(find.text('TOTAL OVERDUE ARREARS'), findsOneWidget);
    expect(find.text('DELINQUENCY AGING BREAKDOWN'), findsOneWidget);
    expect(find.text('1–7 Days Late'), findsOneWidget);
    expect(find.text('8–15 Days Late'), findsOneWidget);
    expect(find.text('16–30 Days Late'), findsOneWidget);
    expect(find.text('30+ Days Late'), findsOneWidget);

    final shareArrearsBtn = find.byKey(const Key('btn_share_arrears_report'));
    expect(shareArrearsBtn, findsOneWidget);
    await tester.tap(shareArrearsBtn);
    await tester.pumpAndSettle();

    expect(find.textContaining('Arrears Aging Statement copied to clipboard!'), findsOneWidget);
  });

  testWidgets('Tenant Government ID Attachment & Verification (PRD FR-C2): opens ID modal, saves ID document reference, and displays ID badge',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({
      PrivacyPolicyScreen.prefKeyAccepted: true,
      SubscriptionPlansScreen.prefKeyCurrentPlan: 'pro',
    });
    await pumpAppAndLoadDatabase(tester);

    // Navigate to Tenants Tab
    await tester.tap(find.byKey(const Key('nav_tenants')));
    await tester.pumpAndSettle();

    // Open options for Maria S. (t1)
    final optionsBtn = find.byKey(const Key('btn_tenant_options_t1'));
    expect(optionsBtn, findsOneWidget);
    await tester.tap(optionsBtn);
    await tester.pumpAndSettle();

    // Verify Government ID action is present and tap it
    final idAction = find.byKey(const Key('action_id_doc_t1'));
    expect(idAction, findsOneWidget);
    await tester.tap(idAction);
    await tester.pumpAndSettle();

    // Verify modal is open
    expect(find.byKey(const Key('dialog_tenant_id_t1')), findsOneWidget);
    expect(find.text('Government ID'), findsOneWidget);

    // Enter a new ID reference
    final idInput = find.byKey(const Key('input_tenant_id_doc'));
    expect(idInput, findsOneWidget);
    await tester.enterText(idInput, 'PhilSys-ID-4421-9988');
    await tester.pumpAndSettle();

    // Save ID
    await tester.tap(find.byKey(const Key('btn_save_tenant_id')));
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 300));
    });
    await tester.pumpAndSettle();

    // Verify confirmation and ID on File badge
    expect(find.textContaining('Government ID saved for Maria S.!'), findsOneWidget);
    expect(find.byKey(const Key('badge_id_t1')), findsOneWidget);
  });

  testWidgets('Automated Late-Fee Rules & Landlord Waiver (PRD FR-D5): configures penalty rules, displays breakdown in SOA, and toggles waiver',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({
      PrivacyPolicyScreen.prefKeyAccepted: true,
      SubscriptionPlansScreen.prefKeyCurrentPlan: 'pro',
    });
    await pumpAppAndLoadDatabase(tester);

    // Navigate to Tenants Tab
    await tester.tap(find.byKey(const Key('nav_tenants')));
    await tester.pumpAndSettle();

    // Open options for Maria S. (t1)
    final optionsBtn = find.byKey(const Key('btn_tenant_options_t1'));
    expect(optionsBtn, findsOneWidget);
    await tester.tap(optionsBtn);
    await tester.pumpAndSettle();

    // Open Late-Fee Rule modal
    final lateFeeAction = find.byKey(const Key('action_late_fee_t1'));
    expect(lateFeeAction, findsOneWidget);
    await tester.tap(lateFeeAction);
    await tester.pumpAndSettle();

    // Verify Late-Fee dialog
    expect(find.byKey(const Key('dialog_late_fee_t1')), findsOneWidget);
    expect(find.text('Late-Fee / Penalty Rules'), findsOneWidget);

    // Configure late fee: 1 grace day, ₱100 daily, ₱250 flat
    final graceInput = find.byKey(const Key('input_late_fee_grace'));
    final dailyInput = find.byKey(const Key('input_late_fee_daily'));
    final flatInput = find.byKey(const Key('input_late_fee_flat'));

    await tester.enterText(graceInput, '1');
    await tester.enterText(dailyInput, '100');
    await tester.enterText(flatInput, '250');
    await tester.pumpAndSettle();

    // Save rule
    await tester.tap(find.byKey(const Key('btn_save_late_fee')));
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 300));
    });
    await tester.pumpAndSettle();

    // Dismiss any snackbar
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();

    // Tap tenant card to open Statement of Account (SOA)
    final tenantCard = find.byKey(const Key('tenant_card_t1'));
    expect(tenantCard, findsOneWidget);
    await tester.tap(tenantCard);
    await tester.pump();
    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 300));
    });
    await tester.pumpAndSettle();

    // Verify late fee breakdown appears in SOA
    expect(find.byKey(const Key('text_soa_late_fee_breakdown')), findsOneWidget);
    expect(find.byKey(const Key('btn_toggle_waive_late_fee')), findsOneWidget);

    // Tap Waive Late Fee button
    await tester.tap(find.byKey(const Key('btn_toggle_waive_late_fee')));
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 300));
    });
    await tester.pumpAndSettle();

    // Verify waiver is active
    expect(find.textContaining('(Waived)'), findsOneWidget);

    // Share SOA with waiver reflected
    final shareSoaBtn = find.byKey(const Key('btn_share_soa'));
    expect(shareSoaBtn, findsOneWidget);
    await tester.tap(shareSoaBtn);
    await tester.pumpAndSettle();

    expect(find.textContaining('Statement of Account for Maria S. copied to clipboard!'), findsOneWidget);
  });
}





