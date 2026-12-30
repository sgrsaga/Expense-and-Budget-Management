import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../core/day.dart';
import '../core/models.dart';
import '../core/trend.dart';
import 'common.dart';
import 'theme.dart';

/// Columns for each month or year. Tapping one shows its exact amounts below.
class PeriodChart extends StatefulWidget {
  const PeriodChart({
    super.key,
    required this.trend,
    required this.spent,
    this.income,
    this.budget,
    this.categoryId,
  });

  final Trend trend;
  final List<int> spent;

  /// Drawn beside the spending, for a business.
  final List<int>? income;

  /// Drawn as a line across each column. Null where no budget applied.
  final List<int?>? budget;

  /// The category that the amounts are for, if only one.
  final String? categoryId;

  @override
  State<PeriodChart> createState() => _PeriodChartState();
}

class _PeriodChartState extends State<PeriodChart> {
  static const _height = 160.0;
  int? _picked;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context), colors = context.colors;
    final periods = widget.trend.periods, n = periods.length;
    final income = widget.income, budget = widget.budget;
    final picked = min(_picked ?? n - 1, n - 1);
    final largest = [
      ...widget.spent,
      ...?income,
      if (budget != null) ...budget.nonNulls,
    ].fold(0, max);
    final scale = pow(10, state.currency.decimals).toInt();
    final top = _roundUp(largest / scale) * scale;
    final small = TextStyle(fontSize: 12, color: colors.muted, fontFeatures: figures);
    final barColor = income == null ? colors.chart : colors.expense;

    Widget bar(int amount, Color color, bool strong) => Flexible(
          child: Container(
            constraints: const BoxConstraints(maxWidth: 24),
            height: amount <= 0 ? 0 : max(2, amount / top * _height),
            decoration: BoxDecoration(
              color: strong ? color : color.withValues(alpha: .55),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
            ),
          ),
        );

    final p = periods[picked], b = budget?[picked];
    final spent = widget.spent[picked];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (income != null || (budget?.nonNulls.isNotEmpty ?? false))
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Wrap(spacing: 16, children: [
            if (income != null) _Key(colors.income, 'Income'),
            _Key(barColor, Words.capital(state.profile.words.spent)),
            if (budget != null) _Key(colors.ink, Words.capital(state.profile.words.budget),
                  line: true),
          ]),
        ),
      LayoutBuilder(builder: (context, box) {
        final axis = [for (final f in [1.0, .5, 0.0]) _short(top * f / scale)];
        const axisWidth = 44.0;
        final slot = (box.maxWidth - axisWidth) / n;
        final step = max(1, (MediaQuery.textScalerOf(context).scale(38) / slot).ceil());
        return Column(children: [
          SizedBox(
            height: _height + 14,
            child: Stack(children: [
              for (final (i, label) in axis.indexed) ...[
                Positioned(
                  left: axisWidth,
                  right: 0,
                  top: 7 + i * _height / 2,
                  child: Container(
                      height: 1, color: i == 2 ? colors.axis : colors.line),
                ),
                Positioned(
                  left: 0,
                  width: axisWidth - 6,
                  top: i * _height / 2,
                  height: 14,
                  child: ExcludeSemantics(
                    child: FittedBox(
                        alignment: Alignment.centerRight,
                        fit: BoxFit.scaleDown,
                        child: Text(label, style: small)),
                  ),
                ),
              ],
              Positioned(
                left: axisWidth,
                right: 0,
                top: 7,
                height: _height,
                child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var i = 0; i < n; i++)
                        Expanded(
                          child: Semantics(
                            button: true,
                            selected: i == picked,
                            label: _describe(i),
                            excludeSemantics: true,
                            onTap: () => setState(() => _picked = i),
                            child: InkWell(
                              onTap: () => setState(() => _picked = i),
                              child: Container(
                                color: i == picked && n > 1
                                    ? colors.hero.withValues(alpha: .3)
                                    : null,
                                child: Stack(
                                    alignment: Alignment.bottomCenter,
                                    children: [
                                      Padding(
                                        padding: EdgeInsets.symmetric(
                                            horizontal: slot > 12 ? 2 : 1),
                                        child: Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment.center,
                                            crossAxisAlignment:
                                                CrossAxisAlignment.end,
                                            spacing: slot > 12 ? 2 : 1,
                                            children: [
                                              if (income != null)
                                                bar(income[i], colors.income,
                                                    i == picked),
                                              bar(widget.spent[i], barColor,
                                                  i == picked),
                                            ]),
                                      ),
                                      if (budget?[i] case final limit?)
                                        Positioned(
                                          left: slot > 40 ? (slot - 36) / 2 : 1,
                                          right: slot > 40 ? (slot - 36) / 2 : 1,
                                          bottom: max(0, limit) / top *
                                              (_height - 2),
                                          child: Container(
                                              height: 2, color: colors.ink),
                                        ),
                                    ]),
                              ),
                            ),
                          ),
                        ),
                    ]),
              ),
            ]),
          ),
          const SizedBox(height: 4),
          ExcludeSemantics(
            child: Row(children: [
              const SizedBox(width: axisWidth),
              // Counted from the newest, so that its label always shows.
              for (var i = (n - 1) % step; i < n; i += step)
                Expanded(
                  child: Text(periods[i].label,
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.visible,
                      textAlign: step == 1 ? TextAlign.center : TextAlign.right,
                      style: small),
                ),
            ]),
          ),
        ]);
      }),
      const SizedBox(height: 10),
      Semantics(
        liveRegion: _picked != null,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
          decoration: BoxDecoration(
              color: colors.surface, borderRadius: BorderRadius.circular(12)),
          child: Row(children: [
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${fullDay(p.first)} – ${fullDay(p.last)}',
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                    if (income != null)
                      Text('${state.compact(income[picked])} income'),
                    Text('${state.compact(spent)} ${state.profile.words.spent}'
                        '${b == null ? '' : ' of ${state.compact(b)}'}'),
                    if (b != null && spent > b && !state.profile.isInvestment)
                      Text('${state.compact(spent - b)} over budget',
                          style: TextStyle(
                              color: colors.danger,
                              fontWeight: FontWeight.w600)),
                  ]),
            ),
            TextButton(
              onPressed: () {
                state.viewDates(p.first, p.last);
                OpenDetails.of(context, widget.categoryId);
              },
              child: const Text('Open'),
            ),
          ]),
        ),
      ),
    ]);
  }

  String _describe(int i) {
    final state = AppScope.read(context), p = widget.trend.periods[i];
    final b = widget.budget?[i];
    return [
      '${fullDay(p.first)} to ${fullDay(p.last)}',
      if (widget.income case final income?) '${state.compact(income[i])} income',
      '${state.compact(widget.spent[i])} ${state.profile.words.spent}',
      if (b != null) '${state.profile.words.budget} ${state.compact(b)}',
    ].join(', ');
  }
}

/// Lets a chart anywhere in the app show its dates on the Details tab.
class OpenDetails extends InheritedWidget {
  const OpenDetails({super.key, required this.open, required super.child});
  final ValueChanged<String?> open;

  static void of(BuildContext context, String? categoryId) {
    context.getInheritedWidgetOfExactType<OpenDetails>()?.open(categoryId);
  }

  @override
  bool updateShouldNotify(OpenDetails oldWidget) => false;
}

class _Key extends StatelessWidget {
  const _Key(this.color, this.label, {this.line = false});
  final Color color;
  final String label;
  final bool line;

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: 14,
          height: line ? 2 : 12,
          decoration: BoxDecoration(
              color: color, borderRadius: BorderRadius.circular(line ? 0 : 3)),
        ),
        const SizedBox(width: 6),
        Text(label, style: const TextStyle(fontSize: 13)),
      ]);
}

/// Small columns without an axis, to compare the shape of many categories.
class Sparkline extends StatelessWidget {
  const Sparkline(this.amounts, {super.key});
  final List<int> amounts;

  @override
  Widget build(BuildContext context) {
    final top = amounts.fold(1, max);
    return ExcludeSemantics(
      child: SizedBox(
        height: 32,
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, spacing: 2, children: [
          for (final a in amounts)
            Flexible(
              child: Container(
                constraints: const BoxConstraints(maxWidth: 24),
                height: a <= 0 ? 1 : max(2, a / top * 32),
                decoration: BoxDecoration(
                  color: a <= 0 ? context.colors.axis : context.colors.chart,
                  borderRadius:
                      const BorderRadius.vertical(top: Radius.circular(3)),
                ),
              ),
            ),
        ]),
      ),
    );
  }
}

/// The next clean number for the top of an axis, whose half is clean too.
double _roundUp(double value) {
  if (value <= 0) return 1;
  final unit = pow(10, (log(value) / ln10).floor()).toDouble();
  for (final step in const [1, 1.2, 1.6, 2, 3, 4, 5, 6, 8, 10]) {
    if (step * unit >= value) return step * unit;
  }
  return 10 * unit;
}

/// An axis number, such as 850, 12K or 1.5M.
String _short(double v) {
  final (n, suffix) = v >= 1e9
      ? (v / 1e9, 'B')
      : v >= 1e6
          ? (v / 1e6, 'M')
          : v >= 1e4
              ? (v / 1e3, 'K')
              : (v, '');
  final text = n.toStringAsFixed(n >= 100 ? 0 : 2);
  return '${text.contains('.') ? text.replaceFirst(RegExp(r'\.?0+$'), '') : text}$suffix';
}
