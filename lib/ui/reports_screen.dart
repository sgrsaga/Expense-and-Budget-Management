import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../core/cycle.dart';
import '../core/day.dart';
import '../core/models.dart';
import '../core/trend.dart';
import 'common.dart';
import 'expense_form.dart';
import 'export_screen.dart';
import 'period_chart.dart';
import 'theme.dart';

/// The dates a report covers: the last few months, everything, or chosen days.
class ReportDates {
  const ReportDates.months(int this.months) : custom = null;
  const ReportDates.all()
      : months = null,
        custom = null;
  const ReportDates.between(int first, int last)
      : months = null,
        custom = (first, last);

  final int? months;
  final (int, int)? custom;
}

/// Spending over time, in total and for each category.
class ReportsScreen extends StatelessWidget {
  const ReportsScreen(
      {super.key, required this.dates, required this.onDates});
  final ReportDates dates;
  final ValueChanged<ReportDates> onDates;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context), ledger = state.ledger.byMonth;
    final current = ledger.currentIndex;
    final from = dates.months == null ? 0 : (current - dates.months! + 1).clamp(0, current);
    final (first, last) =
        dates.custom ?? (ledger.firstDay(from), ledger.lastDay(current));
    final trend = Trend(ledger, first, last);
    final ranked = trend.ranked;
    final business = state.profile.isBusiness, words = state.profile.words;
    final n = trend.periods.length;

    Future<void> pick() async {
      final picked = await pickRange(context, first, last);
      if (picked != null) onDates(ReportDates.between(picked.$1, picked.$2));
    }

    Widget chip(String label, int? months) => ChoiceChip(
          label: Text(label),
          selected: dates.custom == null && dates.months == months,
          onSelected: (_) => onDates(
              months == null ? const ReportDates.all() : ReportDates.months(months)),
        );

    return SafeArea(
      bottom: false,
      child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 96), children: [
        Row(children: [
          const Expanded(
            child: Text('Reports',
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
          ),
          TextButton.icon(
            onPressed: () =>
                openScreen(context, ExportScreen(first: first, last: last)),
            icon: const Icon(Icons.ios_share),
            label: const Text('Export'),
          ),
        ]),
        Wrap(spacing: 8, children: [
          chip('6 months', 6),
          chip('12 months', 12),
          chip('All time', null),
          ChoiceChip(
            label: const Text('Choose dates'),
            selected: dates.custom != null,
            onSelected: (_) => pick(),
          ),
        ]),
        const SizedBox(height: 12),
        _Total(
          amount: trend.totalSpent,
          caption: '${words.spent}, ${fullDay(first)} to ${fullDay(last)}'
              '${state.profile.vatRegistered ? ', including VAT' : ''}',
        ),
        if (business)
          Text('${state.money(trend.totalIncome)} income',
              style: TextStyle(color: context.colors.muted)),
        SectionTitle(
            '${business ? 'Income and spending' : Words.capital(words.spending)} by ${trend.byYear ? 'year' : 'month'}'),
        PeriodChart(
            key: ValueKey((first, last)),
            trend: trend,
            spent: trend.spent,
            income: business ? trend.income : null),
        const SectionTitle('By category',
            subtitle: 'Largest first. Tap one to see it in detail.'),
        if (ranked.isEmpty)
          Text('Nothing ${words.spent} between these dates.',
              style: TextStyle(color: context.colors.muted)),
        for (final (c, total) in ranked)
          MergeSemantics(
            child: InkWell(
              onTap: () => openScreen(
                  context,
                  OpenDetails(
                    open: (category) {
                      Navigator.of(context).pop();
                      OpenDetails.of(context, category);
                    },
                    child: CategoryReport(categoryId: c.id, first: first, last: last),
                  )),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Row(children: [
                  CategoryBadge(icon: c.icon, color: c.color),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(children: [
                            Expanded(
                                child: Text(c.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w700))),
                            const SizedBox(width: 8),
                            Text(state.compact(total),
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontFeatures: figures)),
                          ]),
                          Text(
                              '${percent(total, trend.totalSpent)} of ${words.spending}'
                              '${n > 1 ? ', ${state.compact(total ~/ n)} a ${trend.byYear ? 'year' : 'month'}' : ''}',
                              style: TextStyle(color: context.colors.muted)),
                          if (n > 1) ...[
                            const SizedBox(height: 6),
                            Sparkline(trend.byCategory[c.id]!),
                          ],
                        ]),
                  ),
                  const Icon(Icons.chevron_right),
                ]),
              ),
            ),
          ),
      ]),
    );
  }
}

class _Total extends StatelessWidget {
  const _Total({required this.amount, required this.caption});
  final int amount;
  final String caption;

  @override
  Widget build(BuildContext context) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(AppScope.of(context).money(amount),
                  style: const TextStyle(
                      fontSize: 32,
                      fontWeight: FontWeight.w800,
                      fontFeatures: figures)),
            ),
            Text(caption, style: TextStyle(color: context.colors.muted)),
          ]);
}

/// One category over time against its budget, with its largest expenses.
class CategoryReport extends StatelessWidget {
  const CategoryReport(
      {super.key,
      required this.categoryId,
      required this.first,
      required this.last});
  final String categoryId;
  final int first;
  final int last;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context), ledger = state.ledger;
    final words = state.profile.words;
    final c = ledger.category(categoryId);
    final trend = Trend(ledger, first, last), n = trend.periods.length;
    final spent = trend.byCategory[categoryId] ?? List.filled(n, 0);
    // A longer budget has no line to compare one month with.
    final monthly = state.profile.period == BudgetPeriod.month;
    final budget = monthly ? trend.budgetOf(categoryId) : null;
    final total = Trend.sum(spent);
    final unit = trend.byYear ? 'year' : 'month';
    final expenses = [
      for (final e in ledger.expensesBetween(first, last))
        if (e.categoryId == categoryId) e
    ];
    final largest = [...expenses]..sort((a, b) => b.amount - a.amount);
    final notes = <String, (int, int)>{};
    for (final e in expenses) {
      if (e.note.isEmpty) continue;
      final (count, sum) = notes[e.note] ?? (0, 0);
      notes[e.note] = (count + 1, sum + e.amount);
    }
    final repeated = [
      for (final e in notes.entries) if (e.value.$1 > 1) e
    ]..sort((a, b) => b.value.$2 - a.value.$2);

    // Budget periods are counted one by one, whatever the chart shows. The
    // first and last can reach beyond the months there are.
    final months = ledger.byMonth;
    final from = months.firstDay(0), to = months.lastDay(months.currentIndex);
    var budgeted = 0, over = 0, reached = 0;
    for (var i = 0; i <= ledger.currentIndex; i++) {
      if (max(ledger.firstDay(i), from) < first ||
          min(ledger.lastDay(i), to) > last) {
        continue;
      }
      final m = ledger.month(categoryId, i);
      if (m.trackOnly) continue;
      budgeted++;
      if (m.isOver) over++;
      if (m.remaining <= 0) reached++;
    }
    var peak = 0;
    for (var i = 1; i < n; i++) {
      if (spent[i] > spent[peak]) peak = i;
    }

    return Scaffold(
      appBar: AppBar(title: Text(c.name)),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: _Total(
                amount: total,
                caption: '${words.spent}, ${fullDay(first)} to ${fullDay(last)}'),
          ),
          CategoryBadge(icon: c.icon, color: c.color, size: 48),
        ]),
        const SizedBox(height: 16),
        PeriodChart(
            trend: trend,
            spent: spent,
            budget: budget,
            categoryId: categoryId),
        const SizedBox(height: 12),
        if (n > 1) ...[
          _Fact('Average a $unit', state.compact(total ~/ n)),
          _Fact('Highest $unit',
              '${state.compact(spent[peak])}, ${dayRangeWithYear(trend.periods[peak].first, trend.periods[peak].last, state.today)}'),
        ],
        _Fact('Share of all ${words.spending}', percent(total, trend.totalSpent)),
        if (budgeted > 0)
          state.profile.isInvestment
              ? _Fact('${state.profile.period.title}s on target',
                  '$reached of $budgeted')
              : _Fact('${state.profile.period.title}s over budget',
                  '$over of $budgeted'),
        _Fact(Words.capital(words.expenses), '${expenses.length}'),
        if (repeated.isNotEmpty) ...[
          const SectionTitle('Notes used more than once'),
          for (final e in repeated.take(5))
            _Fact('${e.key} (${e.value.$1} times)', state.compact(e.value.$2)),
        ],
        if (largest.isNotEmpty) SectionTitle('Largest ${words.expenses}'),
        for (final Expense e in largest.take(5))
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(e.note.isEmpty ? c.name : e.note,
                maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: Text(fullDay(e.day)),
            trailing: Text(state.money(e.amount),
                style: const TextStyle(fontSize: 16, fontFeatures: figures)),
            onTap: () => openScreen(context, ExpenseForm(expense: e)),
          ),
      ]),
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => MergeSemantics(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
                child: Text(label, style: TextStyle(color: context.colors.muted))),
            const SizedBox(width: 12),
            Expanded(
              child: Text(value,
                  textAlign: TextAlign.right,
                  style: const TextStyle(
                      fontWeight: FontWeight.w700, fontFeatures: figures)),
            ),
          ]),
        ),
      );
}
