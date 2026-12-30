import 'dart:io';

import 'package:budget_app/core/app_version.dart';
import 'package:budget_app/core/day.dart';
import 'package:budget_app/core/models.dart';
import 'package:budget_app/data/database.dart';
import 'package:budget_app/main.dart';
import 'package:budget_app/state/app_lock.dart';
import 'package:budget_app/state/app_state.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'fake_device_auth.dart';

/// Walks through the app as a new user. Any layout overflow fails the test.
void main() {
  WidgetController.hitTestWarningShouldBeFatal = true;
  for (final (size, scale) in [
    (const Size(360, 640), 1.0),
    (const Size(412, 892), 1.0),
    (const Size(360, 740), 1.5),
  ]) {
    testWidgets('new business user at $size, text x$scale', (tester) async {
      tester.view
        ..physicalSize = size
        ..devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);

      sqfliteFfiInit();
      final db = (await tester.runAsync(() => AppDatabase.open(
          factory: databaseFactoryFfiNoIsolate, path: inMemoryDatabasePath)))!;
      final state = AppState(db, clock: () => DateTime(2027, 1, 12, 9));
      addTearDown(() => tester.runAsync(db.close));
      await tester.runAsync(state.load);
      var now = DateTime(2027, 1, 12, 9);
      final device = FakeDeviceAuth();
      AppLock newLock() => AppLock(db, device, clock: () => now);
      await tester.pumpWidget(BudgetApp(state: state, lock: newLock()));

      Future<void> settle() async {
        for (var i = 0; i < 3; i++) {
          await tester
              .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
          await tester.pumpAndSettle();
        }
      }

      Future<void> show(Finder finder) async {
        if (finder.evaluate().isEmpty) {
          await tester.scrollUntilVisible(finder, 60,
              scrollable: find.byType(Scrollable).hitTestable().first);
        }
        await tester.ensureVisible(finder.first);
        await tester.pumpAndSettle();
      }

      Future<void> tap(Finder finder) async {
        await show(finder);
        await tester.tap(finder.first);
        await settle();
      }

      Future<void> type(Finder finder, String value) async {
        await show(finder);
        await tester.enterText(finder, value);
        await settle();
      }

      Finder text(String s) => find.text(s);
      Finder field(String label) => find.widgetWithText(TextField, label);

      // First run: a VAT-registered business.
      await tap(text('Business'));
      await tap(text('VAT registered'));
      await tap(text('Create profile'));
      expect(state.profile.currency, 'LKR');

      // Give Stock a budget.
      await tap(text('Categories'));
      await tap(text('Stock'));
      await type(field('Monthly budget'), '10000');
      await tap(text('Save category'));

      // Add an expense with a supplier and VAT.
      await tap(find.widgetWithText(FloatingActionButton, 'Expense'));
      for (final key in ['5', '9', '0', '0']) {
        await tap(find.widgetWithText(TextButton, key));
      }
      await tap(text('Stock'));
      expect(text('Rs 4,100.00 left in Stock'), findsOneWidget);
      await type(field('Supplier'), 'Nimal Stores');
      await settle();
      await tap(text('18%'));
      expect(text('Includes Rs 900.00 VAT'), findsOneWidget);
      await tap(text('Save expense'));
      // Once for the total and once on the jar.
      expect(text('Rs 5,900'), findsNWidgets(2));
      expect(text('Rs 4,100 left of Rs 10,000'), findsOneWidget);
      expect(text('Rs 4,100 left'), findsOneWidget);
      expect(text('of Rs 10,000'), findsOneWidget);

      // Details, by day and by category, once the message has gone.
      await tester.pump(const Duration(seconds: 6));
      await settle();
      await tap(text('Details'));
      expect(text('Rs 5,900.00'), findsWidgets);
      await tap(text('By category'));

      // Income and profit.
      await tap(find.byIcon(Icons.storefront_outlined));
      await tap(find.widgetWithText(FloatingActionButton, 'Income'));
      await type(field('Amount received'), '11800');
      await tap(find.widgetWithText(ChoiceChip, 'Sales'));
      await type(field('Received from'), 'Shop sales');
      await settle();
      await tap(text('Save income'));
      expect(text('Rs 5,000.00'), findsWidgets);
      await tap(text('Suppliers and customers'));
      expect(text('Nimal Stores'), findsOneWidget);
      await tap(find.byType(BackButton));
      await tap(text('Reports and export'));
      expect(find.textContaining('2 entries'), findsOneWidget);
      await show(text('Expenses by category, excluding VAT'));
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -600));
      await settle();
      await tap(find.byType(BackButton));

      // Move the end of this month by one day, then undo.
      await tap(text('Budget'));
      await tap(text('1 Jan – 31 Jan'));
      await tap(text('Change month dates'));
      await tap(find.byTooltip('End one day earlier'));
      await tap(text('Save month dates'));
      expect(text('1 Jan – 30 Jan'), findsOneWidget);
      await tap(text('Undo'));
      expect(text('1 Jan – 31 Jan'), findsOneWidget);

      // Bring in older entries from a file.
      final sample = await tester.runAsync(
          () => File('test/fixtures/entries.xlsx').readAsBytes());
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          const MethodChannel('budget_app/files'),
          (call) async => {'name': 'entries.xlsx', 'bytes': sample});
      Future<void> menu(String item) async {
        await tap(find.widgetWithText(TextButton, 'Business'));
        await tap(text(item));
      }

      await tester.pump(const Duration(seconds: 6));
      await settle();
      await menu('Import a spreadsheet');
      await tap(text('Choose a file'));
      await tester
          .runAsync(() => Future<void>.delayed(const Duration(seconds: 1)));
      await settle();
      expect(text('5 expenses, Rs 67,830.50'), findsOneWidget);
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -1200));
      await settle();
      await tap(text('Import 5 entries'));
      expect(text('5 entries imported'), findsOneWidget);
      await tap(text('Done'));

      // Look back at an older month, then at the reports.
      await tap(text('1 Jan – 31 Jan'));
      await tap(text('1 Nov – 30 Nov'));
      expect(text('1 Nov – 30 Nov 2026'), findsOneWidget);
      await tap(find.byIcon(Icons.receipt_long_outlined));
      expect(text('Rs 600.00'), findsWidgets);
      await tap(find.byIcon(Icons.bar_chart));
      expect(text('Rs 73,730.50'), findsOneWidget);
      await tap(find.bySemanticsLabel(RegExp('^1 Dec 2026 to 31 Dec 2026')));
      expect(text('Rs 65,000 spent'), findsOneWidget);
      await tap(text('Clothes'));
      await show(text('Share of all spending'));
      await tap(find.byType(BackButton));
      await tap(text('Stock'));
      await show(text('Months over budget'));
      await tester.drag(find.byType(Scrollable).first, const Offset(0, 1200));
      await settle();
      await tap(text('Open'));
      expect(text('spent on Stock, whole month'), findsOneWidget);
      state.viewDates(dayOf(2026, 11, 3), dayOf(2027, 1, 12));
      await settle();
      expect(text('Open'), findsOneWidget);
      await tap(text('All'));
      await tap(text('Budget'));
      expect(text('71 days'), findsOneWidget);
      await tap(find.byTooltip('Back to this month'));
      expect(text('1 Jan – 31 Jan'), findsOneWidget);

      // Every theme lays out, and applies at once.
      await menu('Theme');
      await tap(find.bySemanticsLabel('Night'));
      expect(state.profile.theme, 'night');
      await tap(find.byType(BackButton));
      await menu('Backup and restore');
      expect(text('No backup made yet.'), findsOneWidget);
      await tap(find.byType(BackButton));

      // Every view of the categories lays out and opens a category.
      await tester.pump(const Duration(seconds: 6));
      await settle();
      for (final (from, to) in [
        ('Jars', 'Horizontal bars'),
        ('Horizontal bars', 'Vertical bars'),
        ('Vertical bars', 'Heat map'),
        ('Heat map', 'Pie chart'),
      ]) {
        await tap(text(from));
        await tap(find.widgetWithText(CheckedPopupMenuItem<BudgetView>, to));
        await show(find.bySemanticsLabel(RegExp('^Stock, .* spent')));
        await show(text('Add category'));
        await tester.drag(find.byType(Scrollable).first, const Offset(0, 2000));
        await settle();
      }
      await tap(find.bySemanticsLabel(RegExp('^Stock, .* spent')));
      expect(find.textContaining('spent on Stock'), findsOneWidget);
      await tap(text('All'));
      await tap(text('Budget'));
      await tap(text('Pie chart'));
      await tap(find.widgetWithText(CheckedPopupMenuItem<BudgetView>, 'Jars'));

      // Custom dates begin as the month on screen.
      await menu('Edit Business');
      await tap(text('Custom dates'));
      expect(text('1 Jan – 31 Jan, 31 days'), findsOneWidget);
      await tap(text('Save profile'));
      await tap(text('1 Jan – 31 Jan'));
      await tap(text('Change budget dates'));
      await tap(text('Month'));
      await tap(text('Save profile'));

      // Budget by the year, look around, and go back to months.
      await tester.pump(const Duration(seconds: 6));
      await settle();
      await menu('Edit Business');
      await tap(text('Year'));
      expect(find.textContaining('100 a month becomes 1200 a year'), findsOneWidget);
      await tap(text('Save profile'));
      expect(text('1 Jan – 31 Dec'), findsOneWidget);
      expect(text('of Rs 120,000'), findsOneWidget);
      await tap(text('1 Jan – 31 Dec'));
      await tap(text('Change month dates'));
      await show(text('How your years will run'));
      await tap(find.byType(BackButton));
      await tap(text('Details'));
      expect(find.textContaining('whole year'), findsOneWidget);
      await tap(text('Categories'));
      await tap(text('Stock'));
      expect(field('Yearly budget'), findsOneWidget);
      await tap(find.byType(BackButton));
      await tap(text('Budget'));
      await menu('Edit Business');
      await tap(text('Month'));
      await tap(text('Save profile'));
      expect(text('1 Jan – 31 Jan'), findsOneWidget);

      // Set a reminder, then change and delete it.
      await menu('Reminders');
      await tap(text('Add reminder'));
      await tap(text('Save reminder'));
      expect(text('Say what the reminder is for.'), findsOneWidget);
      await type(field('Remind me about'), 'Credit card bill');
      await tap(text('9:00 AM'));
      await tap(text('OK'));
      await tap(text('Month'));
      await tap(text('Save reminder'));
      expect(find.textContaining('Tomorrow, 9:00 AM'), findsOneWidget);
      await tap(text('Credit card bill'));
      await tap(text('Do not repeat'));
      await tap(text('Save reminder'));
      expect(state.reminders.single.$1.repeat.name, 'once');
      await tap(text('Credit card bill'));
      await tap(text('Delete'));
      expect(state.reminders, isEmpty);
      await tester.pump(const Duration(seconds: 6));
      await settle();
      await tap(find.byType(BackButton));

      // Lay out every icon and colour.
      await tester.pump(const Duration(seconds: 6));
      await settle();
      await tap(text('Categories'));
      await tap(text('Stock'));
      await tap(find.bySemanticsLabel('Violet'));
      await tap(find.bySemanticsLabel('Handshake'));
      await tap(text('Save category'));
      expect(state.ledger.categories.first.icon, 'handshake');
      expect(state.ledger.categories.first.color, 19);

      // Turn on the lock.
      Future<void> pin(String digits) async {
        for (final d in digits.split('')) {
          await tap(text(d));
        }
        // The PIN is hashed on another isolate.
        await tester
            .runAsync(() => Future<void>.delayed(const Duration(seconds: 1)));
        await settle();
      }

      Future<void> leaveFor(Duration time) async {
        tester.binding
          ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
          ..handleAppLifecycleStateChanged(AppLifecycleState.hidden)
          ..handleAppLifecycleStateChanged(AppLifecycleState.paused);
        now = now.add(time);
        tester.binding
          ..handleAppLifecycleStateChanged(AppLifecycleState.hidden)
          ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
          ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await settle();
      }

      await tap(text('Budget'));
      await tap(find.widgetWithText(TextButton, 'Business'));
      await show(text('Version $appVersion'));
      await tap(text('App lock'));
      await tap(text('Lock with a PIN'));
      await pin('1234');
      await pin('1243');
      expect(find.textContaining('were different'), findsOneWidget);
      await pin('1234');
      await pin('1234');
      await tap(text('Unlock with fingerprint'));

      // A short trip away does not lock, a long one does.
      await leaveFor(const Duration(seconds: 20));
      expect(text('Enter your PIN'), findsNothing);
      device.accepts = false;
      await leaveFor(const Duration(minutes: 2));
      expect(text('Enter your PIN'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await settle();
      expect(text('Enter your PIN'), findsOneWidget);
      await pin('9999');
      expect(find.textContaining('not right'), findsOneWidget);
      await pin('1234');
      expect(text('Unlock with fingerprint'), findsOneWidget);

      // A fingerprint opens it without a PIN.
      device.accepts = true;
      await leaveFor(const Duration(minutes: 2));
      expect(text('Enter your PIN'), findsNothing);

      // Starting again asks first. The phone's own lock resets the PIN.
      device.accepts = false;
      final restarted = newLock();
      await tester.runAsync(restarted.load);
      await tester.pumpWidget(
          BudgetApp(key: UniqueKey(), state: state, lock: restarted));
      await settle();
      expect(text('Enter your PIN'), findsOneWidget);
      expect(text('1 Jan – 31 Jan'), findsNothing);
      device.accepts = true;
      await tap(text('Forgot your PIN?'));
      await pin('5678');
      await pin('5678');
      expect(text('1 Jan – 31 Jan'), findsOneWidget);
      expect(await tester.runAsync(() => restarted.checkPin('5678')), isTrue);
    });
  }
}
