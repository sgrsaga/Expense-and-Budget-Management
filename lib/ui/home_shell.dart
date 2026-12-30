import 'package:material_ui/material_ui.dart';

import 'budget_screen.dart';
import 'business_screen.dart';
import 'categories_screen.dart';
import 'common.dart';
import 'details_screen.dart';
import 'expense_form.dart';
import 'holding_form.dart';
import 'income_category_screen.dart';
import 'income_form.dart';
import 'period_chart.dart';
import 'portfolio_screen.dart';
import 'reports_screen.dart';
import 'theme.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tab = 0;
  String? _detailsCategory;
  ReportDates _reportDates = const ReportDates.months(6);

  Future<void> _addExpense() async {
    final ledger = AppScope.read(context).ledger;
    final fromDetails = _tab == 1 &&
        ledger
            .categoriesIn(ledger.currentIndex)
            .any((c) => c.id == _detailsCategory);
    final saved = await openScreen<bool>(context,
        ExpenseForm(categoryId: fromDetails ? _detailsCategory : null));
    if (saved == true && mounted) setState(() => _tab = 0);
  }

  @override
  Widget build(BuildContext context) {
    final profile = AppScope.of(context).profile;
    final business = profile.isBusiness, investing = profile.isInvestment;
    final state = AppScope.of(context);
    final tab = _tab == 4 && !business && !investing ? 0 : _tab;
    final income = tab == 4 && business ||
        (tab == 0 || tab == 3) && state.showsIncome;
    return OpenDetails(
      open: (category) => setState(() {
        _detailsCategory = category;
        _tab = 1;
      }),
      child: Scaffold(
      body: switch (tab) {
        0 => BudgetScreen(
            onOpenCategory: (id) => state.showsIncome
                ? openScreen(context, IncomeCategoryScreen(categoryId: id))
                : setState(() {
                    _detailsCategory = id;
                    _tab = 1;
                  })),
        1 => DetailsScreen(
            categoryId: _detailsCategory,
            onCategory: (id) => setState(() => _detailsCategory = id)),
        2 => ReportsScreen(
            dates: _reportDates,
            onDates: (d) => setState(() => _reportDates = d)),
        3 => const CategoriesScreen(),
        _ => investing ? const PortfolioScreen() : const BusinessScreen(),
      },
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: context.colors.primary,
        foregroundColor: context.colors.onPrimary,
        onPressed: income
            ? () => openScreen(context, const IncomeForm())
            : tab == 4
                ? () => openScreen(context, const HoldingForm())
                : _addExpense,
        icon: const Icon(Icons.add),
        label: Text(income
            ? 'Income'
            : tab == 4
                ? 'Record'
                : profile.words.title),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: [
          const NavigationDestination(
              icon: Icon(Icons.dashboard_outlined), label: 'Budget'),
          const NavigationDestination(
              icon: Icon(Icons.receipt_long_outlined), label: 'Details'),
          const NavigationDestination(icon: Icon(Icons.bar_chart), label: 'Reports'),
          const NavigationDestination(icon: Icon(Icons.list), label: 'Categories'),
          if (business)
            const NavigationDestination(
                icon: Icon(Icons.storefront_outlined), label: 'Business'),
          if (investing)
            const NavigationDestination(
                icon: Icon(Icons.trending_up), label: 'Portfolio'),
        ],
      ),
      ),
    );
  }
}
