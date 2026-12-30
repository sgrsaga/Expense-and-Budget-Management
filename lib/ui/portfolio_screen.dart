import 'package:material_ui/material_ui.dart';

import '../core/day.dart';
import '../core/models.dart';
import '../core/portfolio.dart';
import '../state/app_state.dart';
import 'common.dart';
import 'expense_form.dart';
import 'export_screen.dart';
import 'holding_form.dart';
import 'reminders_screen.dart';
import 'theme.dart';

/// Such as "Gain of Rs 500 (5%)".
String _gain(AppState state, int gain, int paid) => gain == 0
    ? 'No gain or loss'
    : '${gain < 0 ? 'Loss' : 'Gain'} of ${state.money(gain.abs())}'
        '${paid == 0 ? '' : ' (${percent(gain.abs(), paid)})'}';

/// What the investments of a profile cost and are worth, up to today.
class PortfolioScreen extends StatelessWidget {
  const PortfolioScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context), colors = context.colors;
    final portfolio = state.portfolio, holdings = portfolio.holdings;
    final muted = TextStyle(color: colors.muted);
    final unvalued = holdings.where((h) => h.valuedOn == null && h.worth > 0);

    return SafeArea(
      bottom: false,
      child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 96), children: [
        const Text('Portfolio',
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        _Worth(
            worth: portfolio.worth,
            gain: portfolio.gain,
            paid: portfolio.paid),
        const SizedBox(height: 12),
        _Figures(
            paid: portfolio.paid,
            sold: portfolio.sold,
            received: portfolio.received),
        if (holdings.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(
                'Nothing here yet. Add an investment, or tap Record and choose '
                'Already owned for what you had before.',
                style: muted),
          )
        else ...[
          SectionTitle('Investments',
              subtitle: unvalued.isEmpty
                  ? 'Worth the most first.'
                  : 'Tap one to enter what it is worth now. Until then it '
                      'counts as what you put in.'),
          for (final h in holdings)
            _HoldingRow(h, total: portfolio.worth),
        ],
        Divider(color: colors.line),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.notifications_outlined),
          title: const Text('Reminders'),
          subtitle: const Text('Such as the day a deposit matures'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => openScreen(context, const RemindersScreen()),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.ios_share),
          title: const Text('Reports and export'),
          subtitle: const Text('Totals, spreadsheet and PDF'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => openScreen(context,
              ExportScreen(first: state.viewFirst, last: state.viewLast)),
        ),
      ]),
    );
  }
}

class _Worth extends StatelessWidget {
  const _Worth({required this.worth, required this.gain, required this.paid});
  final int worth;
  final int gain;
  final int paid;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context), colors = context.colors;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Text(state.money(worth),
            style: const TextStyle(
                fontSize: 40,
                fontWeight: FontWeight.w800,
                fontFeatures: figures)),
      ),
      Text('worth now', style: TextStyle(color: colors.muted)),
      if (paid > 0 || gain != 0)
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Row(children: [
            if (gain != 0) ...[
              Icon(gain < 0 ? Icons.trending_down : Icons.trending_up,
                  color: gain < 0 ? colors.danger : colors.income),
              const SizedBox(width: 6),
            ],
            Flexible(
              child: Text(_gain(state, gain, paid),
                  style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      fontFeatures: figures,
                      color: gain < 0 ? colors.danger : colors.ink)),
            ),
          ]),
        ),
    ]);
  }
}

class _Figures extends StatelessWidget {
  const _Figures(
      {required this.paid, required this.sold, required this.received});
  final int paid;
  final int sold;
  final int received;

  @override
  Widget build(BuildContext context) {
    final money = AppScope.of(context).money;
    return Column(children: [
      for (final (label, amount) in [
        ('Put in', paid),
        if (sold > 0) ('Sold', sold),
        if (received > 0) ('Interest and dividends', received),
      ])
        MergeSemantics(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(children: [
              Expanded(child: Text(label, style: const TextStyle(fontSize: 16))),
              const SizedBox(width: 8),
              Text(money(amount),
                  style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      fontFeatures: figures)),
            ]),
          ),
        ),
    ]);
  }
}

class _HoldingRow extends StatelessWidget {
  const _HoldingRow(this.holding, {required this.total});
  final Holding holding;
  final int total;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context), colors = context.colors;
    final h = holding, c = h.category;
    return MergeSemantics(
      child: InkWell(
        onTap: () => openScreen(context, HoldingScreen(categoryId: c.id)),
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
                            style:
                                const TextStyle(fontWeight: FontWeight.w700)),
                      ),
                      const SizedBox(width: 8),
                      Text(state.compact(h.worth),
                          style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontFeatures: figures)),
                    ]),
                    Text(
                        h.valuedOn == null && h.gain == 0
                            ? 'Value not entered yet'
                            : _gain(state, h.gain, h.paid),
                        style: TextStyle(
                            color: h.gain < 0 ? colors.danger : colors.muted)),
                    const SizedBox(height: 5),
                    ExcludeSemantics(
                      child: LinearProgressIndicator(
                          value: total == 0 ? 0 : h.worth / total,
                          minHeight: 8,
                          color: colors.chart,
                          backgroundColor: colors.surface,
                          borderRadius: BorderRadius.circular(4)),
                    ),
                    const SizedBox(height: 3),
                    Text('${percent(h.worth, total)} of the portfolio',
                        style: TextStyle(fontSize: 13, color: colors.muted)),
                  ]),
            ),
            const Icon(Icons.chevron_right),
          ]),
        ),
      ),
    );
  }
}

/// One investment, with everything recorded about it.
class HoldingScreen extends StatelessWidget {
  const HoldingScreen({super.key, required this.categoryId});
  final String categoryId;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context), ledger = state.ledger;
    final c = ledger.category(categoryId);
    final h = state.portfolio.holdings
        .where((h) => h.category.id == categoryId)
        .firstOrNull;
    final muted = TextStyle(color: context.colors.muted);

    final history = <(int, String, int, String, Widget)>[
      for (final e in ledger.expenses)
        if (e.categoryId == categoryId)
          (e.day, Words.forInvesting.title, e.amount, e.note, ExpenseForm(expense: e)),
      for (final r in ledger.holdings)
        if (r.categoryId == categoryId)
          (r.day, r.kind.past, r.amount, r.note, HoldingForm(record: r)),
    ]..sort((a, b) => b.$1 - a.$1);

    return Scaffold(
      appBar: AppBar(title: Text(c.name)),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
        _Worth(worth: h?.worth ?? 0, gain: h?.gain ?? 0, paid: h?.paid ?? 0),
        const SizedBox(height: 12),
        _Figures(
            paid: h?.paid ?? 0,
            sold: h?.sold ?? 0,
            received: h?.received ?? 0),
        Text(
            h?.valuedOn == null
                ? 'No value entered yet, so this is what you put in.'
                : 'Value last entered on ${fullDay(h!.valuedOn!)}. What went in or out since is counted too.',
            style: muted),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: () =>
              openScreen(context, HoldingForm(categoryId: categoryId)),
          child: const Text('Update value'),
        ),
        const SizedBox(height: 10),
        OutlinedButton(
          style: outlinedStyle(context),
          onPressed: () => openScreen(
              context,
              HoldingForm(
                  categoryId: categoryId, kind: HoldingKind.received)),
          child: const Text('Record money received or sold'),
        ),
        const SectionTitle('History'),
        if (history.isEmpty) Text('Nothing recorded yet.', style: muted),
        for (final (day, what, amount, note, form) in history)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(what),
            subtitle: Text(note.isEmpty ? fullDay(day) : '${fullDay(day)}, $note',
                maxLines: 2, overflow: TextOverflow.ellipsis),
            trailing: Text(state.money(amount),
                style: const TextStyle(fontSize: 16, fontFeatures: figures)),
            onTap: () => openScreen(context, form),
          ),
      ]),
    );
  }
}
