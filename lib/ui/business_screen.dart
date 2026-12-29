import 'package:material_ui/material_ui.dart';

import '../core/day.dart';
import '../core/report.dart';
import 'common.dart';
import 'export_screen.dart';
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
        _Figure('Income', state.money(report.incomeTotal)),
        _Figure('Expenses', state.money(report.expenseTotal)),
        if (registered) ...[
          Divider(color: context.colors.line),
          _Figure('VAT on income', state.money(report.vatOnIncome)),
          _Figure('VAT on expenses', state.money(report.vatOnExpenses)),
          _Figure('Difference', state.money(report.vatDifference)),
        ],
        Divider(color: context.colors.line),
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
            title: Text(ledger.party(e.partyId)?.name ?? 'Income',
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

class _Figure extends StatelessWidget {
  const _Figure(this.label, this.amount);
  final String label;
  final String amount;

  @override
  Widget build(BuildContext context) => MergeSemantics(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(children: [
            Expanded(child: Text(label, style: const TextStyle(fontSize: 16))),
            Text(amount,
                style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    fontFeatures: figures)),
          ]),
        ),
      );
}
