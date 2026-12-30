import 'package:material_ui/material_ui.dart';

import '../core/day.dart';
import '../core/report.dart';
import 'common.dart';
import 'export_screen.dart';
import 'financial_year_screen.dart';
import 'income_form.dart';
import 'parties_screen.dart';
import 'theme.dart';

/// Profit, VAT and income for the month on screen.
class BusinessScreen extends StatelessWidget {
  const BusinessScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context), ledger = state.ledger;
    final report = Report(ledger, state.viewFirst, state.viewLast);
    final registered = state.profile.vatRegistered;
    final income = report.income.reversed.toList();

    return SafeArea(
      bottom: false,
      child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 96), children: [
        const MonthHeading('Business'),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(state.money(report.profit),
              style: TextStyle(
                  fontSize: 40,
                  fontWeight: FontWeight.w800,
                  fontFeatures: figures,
                  color: report.profit < 0 ? context.colors.danger : context.colors.ink)),
        ),
        Text(
            '${report.profit < 0 ? 'loss' : 'profit'}${state.viewingRange ? '' : ' this ${state.unit}'}'
            '${registered ? ', excluding VAT' : ''}',
            style: TextStyle(color: context.colors.muted)),
        const SizedBox(height: 12),
        AmountRow('Income', state.money(report.incomeTotal)),
        AmountRow('Expenses', state.money(report.expenseTotal)),
        if (registered) ...[
          Divider(color: context.colors.line),
          AmountRow('VAT on income', state.money(report.vatOnIncome)),
          AmountRow('VAT on expenses', state.money(report.vatOnExpenses)),
          AmountRow('Difference', state.money(report.vatDifference)),
        ],
        Divider(color: context.colors.line),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.account_balance_outlined),
          title: const Text('Financial year and tax'),
          subtitle: const Text('Profit before tax, and the tax due'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => openScreen(context, const FinancialYearScreen()),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.people_outline),
          title: const Text('Suppliers and customers'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => openScreen(context, const PartiesScreen()),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.ios_share),
          title: const Text('Reports and export'),
          subtitle: const Text('Totals, spreadsheet and PDF'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => openScreen(context, ExportScreen(first: state.viewFirst, last: state.viewLast)),
        ),
        SectionTitle(state.viewingRange ? 'Income' : 'Income this ${state.unit}'),
        if (income.isEmpty)
          Text('No income recorded here.',
              style: TextStyle(color: context.colors.muted)),
        for (final e in income)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(
                ledger.party(e.partyId)?.name ??
                    ledger.incomeCategories
                        .where((c) => c.id == e.categoryId)
                        .firstOrNull
                        ?.name ??
                    'Income',
                maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: Text(
                e.note.isEmpty ? longDay(e.day) : '${longDay(e.day)}, ${e.note}'),
            trailing: Text(state.money(e.amount),
                style: const TextStyle(fontSize: 16, fontFeatures: figures)),
            onTap: () => openScreen(context, IncomeForm(income: e)),
          ),
      ]),
    );
  }
}
