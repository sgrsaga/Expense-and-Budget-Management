import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../core/day.dart';
import '../core/models.dart';
import '../core/trend.dart';
import 'common.dart';
import 'expense_form.dart';
import 'period_chart.dart';
import 'theme.dart';

/// Totals by day and by category for the month on screen, for one day or all
/// days, and for one category or all of them.
class DetailsScreen extends StatefulWidget {
  const DetailsScreen(
      {super.key, required this.categoryId, required this.onCategory});
  final String? categoryId;
  final ValueChanged<String?> onCategory;

  @override
  State<DetailsScreen> createState() => _DetailsScreenState();
}

class _DetailsScreenState extends State<DetailsScreen> {
  int? _day;
  bool _byDay = true;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context), ledger = state.ledger;
    final first = state.viewFirst, last = state.viewLast;
    final all = ledger.expensesBetween(first, last);
    final used = {for (final e in all) e.categoryId};
    final inPeriod = ledger.categoriesIn(state.viewIndex);
    final categories = [
      for (final c in ledger.categories)
        if (used.contains(c.id) ||
            !state.viewingRange && inPeriod.contains(c))
          c
    ];
    final filter =
        categories.where((c) => c.id == widget.categoryId).firstOrNull;
    final day = _day != null && _day! >= first && _day! <= last ? _day : null;
    final inCategory = [
      for (final e in all) if (filter == null || e.categoryId == filter.id) e
    ];
    final shown = [for (final e in inCategory) if (day == null || e.day == day) e];
    final length = last - first + 1;
    final perDay = List.filled(length, 0);
    for (final e in inCategory) {
      perDay[e.day - first] += e.amount;
    }
    // Too many days for a bar each, so these are drawn by month or year.
    final trend = length > 62 ? Trend(ledger, first, last) : null;

    return SafeArea(
      bottom: false,
      child: CustomScrollView(slivers: [
        SliverList.list(children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 8, 4, 0),
            child: MonthHeading('Details'),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(spacing: 8, children: [
              ChoiceChip(
                  label: const Text('All'),
                  selected: filter == null,
                  onSelected: (_) => widget.onCategory(null)),
              for (final c in categories)
                ChoiceChip(
                    label: Text(c.name),
                    selected: c.id == filter?.id,
                    onSelected: (_) => widget.onCategory(c.id)),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(children: [
              Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(state.money(_sum(shown)),
                          style: const TextStyle(
                              fontSize: 32,
                              fontWeight: FontWeight.w800,
                              fontFeatures: figures)),
                      Text(
                          '${state.profile.words.spent}${filter == null ? '' : ' ${state.profile.words.on} ${filter.name}'}, '
                          '${day == null ? state.viewingRange ? 'all $length days' : 'whole ${state.unit}' : longDay(day)}',
                          style: TextStyle(color: context.colors.muted)),
                    ]),
              ),
              if (day != null)
                TextButton(
                  style: TextButton.styleFrom(
                      backgroundColor: context.colors.hero, foregroundColor: context.colors.ink),
                  onPressed: () => setState(() => _day = null),
                  child: const Text('Show all days'),
                ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: trend != null
                ? PeriodChart(
                    trend: trend,
                    categoryId: filter?.id,
                    spent: filter == null
                        ? trend.spent
                        : trend.byCategory[filter.id] ??
                            List.filled(trend.periods.length, 0))
                : _DayChart(
              totals: perDay,
              firstDay: first,
              today: state.today,
              selected: day,
              money: state.money,
              onSelected: (d) => setState(() => _day = d == day ? null : d),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: SegmentedButton<bool>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: true, label: Text('By day')),
                ButtonSegment(value: false, label: Text('By category')),
              ],
              selected: {_byDay},
              onSelectionChanged: (s) => setState(() => _byDay = s.first),
            ),
          ),
          if (shown.isEmpty)
            Padding(
              padding: EdgeInsets.all(16),
              child: Text('Nothing ${state.profile.words.spent} here.',
                  style: TextStyle(fontSize: 16, color: context.colors.muted)),
            ),
        ]),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          sliver: SliverList.list(
              children: _byDay
                  ? _dayRows(shown)
                  : _categoryRows(shown, categories)),
        ),
      ]),
    );
  }

  List<Widget> _dayRows(List<Expense> expenses) {
    final state = AppScope.of(context);
    final byDay = <int, List<Expense>>{};
    for (final e in expenses.reversed) {
      (byDay[e.day] ??= []).add(e);
    }
    return [
      for (final MapEntry(key: d, value: list) in byDay.entries) ...[
        Padding(
          padding: const EdgeInsets.only(top: 12, bottom: 6),
          child: DefaultTextStyle.merge(
            style: const TextStyle(fontWeight: FontWeight.w800),
            child: Row(children: [
              Expanded(
                  child: Text('${longDay(d)}${d == state.today ? ', today' : ''}')),
              Text(state.money(_sum(list)),
                  style: const TextStyle(fontFeatures: figures)),
            ]),
          ),
        ),
        Divider(height: 1, color: context.colors.line),
        for (final e in list)
          _expenseRow(e, state.ledger.category(e.categoryId)),
      ],
    ];
  }

  Widget _expenseRow(Expense e, Category c) => ListTile(
        contentPadding: EdgeInsets.zero,
        leading: CategoryBadge(icon: c.icon, color: c.color),
        title: Text(e.note.isEmpty ? c.name : e.note,
            maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: e.note.isEmpty ? null : Text(c.name),
        trailing: Text(AppScope.of(context).money(e.amount),
            style: const TextStyle(fontSize: 16, fontFeatures: figures)),
        onTap: () => openScreen(context, ExpenseForm(expense: e)),
      );

  List<Widget> _categoryRows(List<Expense> expenses, List<Category> categories) {
    final state = AppScope.of(context);
    final rows = [
      for (final c in categories)
        (c, expenses.where((e) => e.categoryId == c.id).toList())
    ]..removeWhere((r) => r.$2.isEmpty);
    rows.sort((a, b) => _sum(b.$2) - _sum(a.$2));
    final largest = rows.isEmpty ? 1 : _sum(rows.first.$2);
    return [
      for (final (c, list) in rows)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: CategoryBadge(icon: c.icon, color: c.color),
          title: Row(children: [
            Expanded(child: Text(c.name)),
            Text(state.money(_sum(list)),
                style: const TextStyle(
                    fontWeight: FontWeight.w700, fontFeatures: figures)),
          ]),
          subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: ExcludeSemantics(
                child: LinearProgressIndicator(
                    value: _sum(list) / largest,
                    minHeight: 8,
                    color: context.colors.chart,
                    backgroundColor: context.colors.surface,
                    borderRadius: BorderRadius.circular(4)),
              ),
            ),
            _balance(c, list.length),
          ]),
          onTap: () {
            widget.onCategory(c.id);
            setState(() => _byDay = true);
          },
        ),
    ];
  }

  Widget _balance(Category c, int count) {
    final state = AppScope.of(context);
    final words = state.profile.words;
    final n = '$count ${count == 1 ? words.expense : words.expenses}';
    if (state.viewingRange) {
      return Text(n, style: TextStyle(color: context.colors.muted));
    }
    final m = state.ledger.month(c.id, state.viewIndex);
    return Text(
      m.trackOnly
          ? '$n, no ${words.budget}'
          : m.isOver
              ? state.profile.isInvestment
                  ? '$n, ${state.money(-m.remaining)} above target'
                  : '$n, ${state.money(-m.remaining)} over budget'
              : '$n, ${state.money(m.remaining)} ${words.left} this ${state.unit}',
      style: TextStyle(color: m.isOver && !state.profile.isInvestment ? context.colors.danger : context.colors.muted),
    );
  }
}

int _sum(Iterable<Expense> expenses) => expenses.fold(0, (t, e) => t + e.amount);

class _DayChart extends StatelessWidget {
  const _DayChart({
    required this.totals,
    required this.firstDay,
    required this.today,
    required this.selected,
    required this.money,
    required this.onSelected,
  });

  final List<int> totals;
  final int firstDay;
  final int today;
  final int? selected;
  final String Function(int) money;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    // One large payment, such as rent, would flatten every other day. When the
    // largest day is over three times the next, its bar is cut and labelled.
    final sorted = [...totals]..sort((a, b) => b - a);
    final cut = sorted.length > 1 && sorted[1] > 0 && sorted[0] > sorted[1] * 3;
    final top = max(1.0, cut ? sorted[1] * 1.6 : sorted[0].toDouble());
    final caption = cut
        ? '${shortDay(firstDay + totals.indexOf(sorted[0]))} shortened from ${money(sorted[0])}'
        : 'Tap a bar to pick a day';
    final small = TextStyle(fontSize: 13, color: context.colors.muted);

    return Column(children: [
      Container(
        height: 104,
        decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: context.colors.axis))),
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final (i, total) in totals.indexed)
            Expanded(
              child: Semantics(
                button: true,
                selected: selected == firstDay + i,
                label: '${longDay(firstDay + i)}, ${money(total)}',
                child: InkWell(
                  onTap: firstDay + i > today && total == 0
                      ? null
                      : () => onSelected(firstDay + i),
                  child: Container(
                    color: selected == firstDay + i
                        ? context.colors.hero.withValues(alpha: .35)
                        : null,
                    padding: const EdgeInsets.symmetric(horizontal: 1),
                    alignment: Alignment.bottomCenter,
                    child: Container(
                      height: total == 0 ? 0 : max(4, min(1, total / top) * 96),
                      decoration: BoxDecoration(
                        color: selected == null || selected == firstDay + i
                            ? context.colors.chart
                            : context.colors.chart.withValues(alpha: .4),
                        borderRadius:
                            const BorderRadius.vertical(top: Radius.circular(3)),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ]),
      ),
      const SizedBox(height: 4),
      Row(children: [
        Text(shortDay(firstDay), style: small),
        Expanded(
            child: Text(caption, style: small, textAlign: TextAlign.center)),
        Text(shortDay(firstDay + totals.length - 1), style: small),
      ]),
    ]);
  }
}
