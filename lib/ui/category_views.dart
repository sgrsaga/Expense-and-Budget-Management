import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../core/ledger.dart';
import '../core/models.dart';
import 'category_icon.dart';
import 'common.dart';
import 'theme.dart';

/// The name and icon of each view, in the order they are offered.
const viewLabels = <BudgetView, (String, IconData)>{
  BudgetView.jars: ('Jars', Icons.grid_view),
  BudgetView.bars: ('Horizontal bars', Icons.align_horizontal_left),
  BudgetView.columns: ('Vertical bars', Icons.bar_chart),
  BudgetView.heatMap: ('Heat map', Icons.apps),
  BudgetView.pie: ('Pie chart', Icons.pie_chart_outline),
};

/// Shows the view in use, and a menu of the others.
class ViewPicker extends StatelessWidget {
  const ViewPicker({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context), colors = context.colors;
    final (label, icon) = viewLabels[state.profile.view]!;
    return PopupMenuButton<BudgetView>(
      tooltip: 'Change view',
      initialValue: state.profile.view,
      onSelected: state.setView,
      itemBuilder: (_) => [
        for (final MapEntry(key: view, value: (label, icon))
            in viewLabels.entries)
          CheckedPopupMenuItem(
            value: view,
            checked: view == state.profile.view,
            child: Row(children: [
              Icon(icon, color: colors.ink),
              const SizedBox(width: 12),
              Flexible(child: Text(label)),
            ]),
          ),
      ],
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 20, color: colors.ink),
          const SizedBox(width: 8),
          Flexible(
            child: Text(label,
                style: const TextStyle(fontWeight: FontWeight.w700)),
          ),
          const Icon(Icons.arrow_drop_down),
        ]),
      ),
    );
  }
}

typedef CategoryFigures = (Category, CategoryMonth);

/// The categories of one budget period, in any view but the jars.
class CategoryView extends StatelessWidget {
  const CategoryView(
      {super.key,
      required this.view,
      required this.items,
      required this.onOpen});
  final BudgetView view;
  final List<CategoryFigures> items;
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) => switch (view) {
        BudgetView.columns => _Columns(mostSpent(items), onOpen),
        BudgetView.heatMap => _HeatMap(_mostUsed(items), onOpen),
        BudgetView.pie => _Pie(mostSpent(items), onOpen),
        BudgetView.bars || BudgetView.jars => _Bars(mostSpent(items), onOpen),
      };
}

/// Highest [value] first. Equal ones keep the user's own order.
List<CategoryFigures> _ranked(
    List<CategoryFigures> items, num Function(CategoryMonth) value) {
  final order = [for (final (i, item) in items.indexed) (i, item)];
  order.sort((a, b) {
    final by = value(b.$2.$2).compareTo(value(a.$2.$2));
    return by != 0 ? by : a.$1 - b.$1;
  });
  return [for (final (_, item) in order) item];
}

/// Highest spending first.
List<CategoryFigures> mostSpent(List<CategoryFigures> items) =>
    _ranked(items, (m) => m.spent);

/// By share of the budget used, then those without a budget by amount.
List<CategoryFigures> _mostUsed(List<CategoryFigures> items) => [
      ..._ranked([for (final i in items) if (!i.$2.trackOnly) i], _used),
      ...mostSpent([for (final i in items) if (i.$2.trackOnly) i]),
    ];

/// Such as "Rs 400 left of Rs 1,000".
String _balance(BuildContext context, CategoryMonth m) {
  final state = AppScope.of(context), money = state.compact;
  final words = state.profile.words;
  return m.trackOnly
      ? 'no ${words.budget}'
      : '${money(m.remaining.abs())} ${m.isOver ? words.overOf : words.leftOf} ${money(m.available)}';
}

/// Whether to warn about a category. Putting more than planned into an
/// investment is no reason to.
bool _bad(BuildContext context, CategoryMonth m) =>
    m.isOver && !AppScope.of(context).profile.isInvestment;

/// One tap target that is read out as a single sentence.
class _Target extends StatelessWidget {
  const _Target(this.item, {required this.onOpen, required this.child});
  final CategoryFigures item;
  final ValueChanged<String> onOpen;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final (c, m) = item;
    final words = AppScope.of(context).profile.words;
    return Semantics(
      button: true,
      excludeSemantics: true,
      label: '${c.name}, ${AppScope.of(context).compact(m.spent)} ${words.spent}, '
          '${_balance(context, m)}. See ${words.expenses}',
      onTap: () => onOpen(c.id),
      child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () => onOpen(c.id),
          child: child),
    );
  }
}

/// How much of its own budget each category has used.
class _Bars extends StatelessWidget {
  const _Bars(this.items, this.onOpen);
  final List<CategoryFigures> items;
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors, money = AppScope.of(context).compact;
    return Column(children: [
      for (final item in items)
        _Target(
          item,
          onOpen: onOpen,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(children: [
              CategoryBadge(icon: item.$1.icon, color: item.$1.color),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        Expanded(
                          child: Text(item.$1.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style:
                                  const TextStyle(fontWeight: FontWeight.w700)),
                        ),
                        const SizedBox(width: 8),
                        Text(money(item.$2.spent),
                            style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontFeatures: figures)),
                      ]),
                      if (!item.$2.trackOnly) ...[
                        const SizedBox(height: 6),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: Container(
                            height: 10,
                            color: colors.line,
                            alignment: Alignment.centerLeft,
                            child: FractionallySizedBox(
                              widthFactor: min(1, _used(item.$2)),
                              child: Container(
                                  color: _bad(context, item.$2)
                                      ? colors.overBorder
                                      : colors.chart),
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                      ],
                      Text(_balance(context, item.$2),
                          style: TextStyle(
                              fontSize: 13,
                              color: _bad(context, item.$2)
                                  ? colors.danger
                                  : colors.muted,
                              fontFeatures: figures)),
                    ]),
              ),
            ]),
          ),
        ),
    ]);
  }
}

/// Share of the budget that is spent. Anything spent against nothing left to
/// spend, such as after carrying over a debt, counts as more than all of it.
double _used(CategoryMonth m) => m.available > 0
    ? m.spent / m.available
    : m.isOver
        ? 2
        : 0;

/// What was spent on each category, side by side on one scale.
class _Columns extends StatelessWidget {
  const _Columns(this.items, this.onOpen);
  final List<CategoryFigures> items;
  final ValueChanged<String> onOpen;
  static const _height = 180.0;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors, money = AppScope.of(context).compact;
    final top = items.fold(1, (t, i) => max(t, max(i.$2.spent, i.$2.available)));
    double size(int amount) =>
        amount <= 0 ? 0 : max(3, amount / top * _height);
    final small = TextStyle(fontSize: 12, color: colors.ink, fontFeatures: figures);
    final over = items.any((i) => _bad(context, i.$2));
    final words = AppScope.of(context).profile.words;
    Widget key(Color color, String text, {double height = 12}) =>
        Row(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 14, height: height, color: color),
          const SizedBox(width: 6),
          Text(text, style: TextStyle(fontSize: 13, color: colors.muted)),
        ]);

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Wrap(spacing: 16, runSpacing: 4, children: [
        key(colors.chart, Words.capital(words.spent)),
        if (over) key(colors.overBorder, 'Spent, over budget'),
        key(colors.ink, Words.capital(words.budget), height: 3),
      ]),
      const SizedBox(height: 12),
      LayoutBuilder(builder: (context, box) {
        final width = max(72.0, box.maxWidth / max(1, items.length));
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (final item in items)
              SizedBox(
                width: width,
                child: _Target(
                  item,
                  onOpen: onOpen,
                  child: Column(children: [
                    Container(
                      height: _height + 26,
                      width: double.infinity,
                      decoration: BoxDecoration(
                          border:
                              Border(bottom: BorderSide(color: colors.axis))),
                      child: Stack(
                          alignment: Alignment.bottomCenter,
                          children: [
                            Column(
                                mainAxisAlignment: MainAxisAlignment.end,
                                children: [
                                  // Clear of the budget line when that is
                                  // just above the bar.
                                  Padding(
                                    padding: EdgeInsets.fromLTRB(
                                        4, 0, 4, _labelGap(item.$2, size)),
                                    child: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Text(money(item.$2.spent),
                                            style: small.copyWith(
                                                fontWeight: FontWeight.w700))),
                                  ),
                                  Container(
                                    width: 24,
                                    height: size(item.$2.spent),
                                    decoration: BoxDecoration(
                                      color: _bad(context, item.$2)
                                          ? colors.overBorder
                                          : colors.chart,
                                      borderRadius: const BorderRadius.vertical(
                                          top: Radius.circular(4)),
                                    ),
                                  ),
                                ]),
                            if (item.$2.available > 0)
                              Positioned(
                                bottom: size(item.$2.available) - 1.5,
                                child: Container(
                                    width: 40, height: 3, color: colors.ink),
                              ),
                          ]),
                    ),
                    const SizedBox(height: 8),
                    CategoryBadge(
                        icon: item.$1.icon, color: item.$1.color, size: 32),
                    const SizedBox(height: 4),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      child: Text(item.$1.name,
                          maxLines: 2,
                          textAlign: TextAlign.center,
                          overflow: TextOverflow.ellipsis,
                          style: small),
                    ),
                  ]),
                ),
              ),
          ]),
        );
      }),
    ]);
  }

  static double _labelGap(CategoryMonth m, double Function(int) size) {
    final above = size(m.available) - size(m.spent);
    return m.available > 0 && above > -3 && above < 22 ? above + 5 : 3;
  }
}

/// A tile for each category, darker the more of its budget is used.
class _HeatMap extends StatelessWidget {
  const _HeatMap(this.items, this.onOpen);
  final List<CategoryFigures> items;
  final ValueChanged<String> onOpen;

  static Color _shade(AppColors c, double used) =>
      Color.lerp(Color.alphaBlend(c.chart.withValues(alpha: .1), c.background),
          c.chart, used.clamp(0, 1))!;

  /// Whichever of the theme's two extremes reads better on [fill].
  static Color textOn(AppColors c, Color fill) {
    double contrast(Color a) {
      final x = a.computeLuminance(), y = fill.computeLuminance();
      return (max(x, y) + .05) / (min(x, y) + .05);
    }

    return contrast(c.ink) >= contrast(c.background) ? c.ink : c.background;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors, money = AppScope.of(context).compact;
    final small = TextStyle(fontSize: 13, color: colors.muted);
    final profile = AppScope.of(context).profile;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Text('0%', style: small),
        const SizedBox(width: 8),
        Expanded(
          child: Container(
            height: 10,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(4),
              gradient: LinearGradient(
                  colors: [_shade(colors, 0), _shade(colors, 1)]),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Flexible(child: Text(
                profile.isInvestment
                    ? '100% of target reached'
                    : '100% of budget used',
                style: small)),
      ]),
      const SizedBox(height: 12),
      GridView(
        shrinkWrap: true,
        padding: EdgeInsets.zero,
        physics: const NeverScrollableScrollPhysics(),
        gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 130,
          mainAxisExtent: 24 + MediaQuery.textScalerOf(context).scale(100),
          crossAxisSpacing: 3,
          mainAxisSpacing: 3,
        ),
        children: [
          for (final item in items)
            _tile(colors, money, item, profile.words, _bad(context, item.$2))
        ],
      ),
    ]);
  }

  Widget _tile(AppColors colors, String Function(int) money,
      CategoryFigures item, Words words, bool bad) {
    final (c, m) = item;
    final fill = m.trackOnly ? colors.surface : _shade(colors, _used(m));
    final text = textOn(colors, fill);
    return Material(
      color: fill,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: bad
            ? BorderSide(color: colors.overBorder, width: 4)
            : BorderSide.none,
      ),
      child: _Target(
        item,
        onOpen: onOpen,
        child: Padding(
          padding: const EdgeInsets.all(9),
          child: DefaultTextStyle.merge(
            style: TextStyle(color: text, fontSize: 13, height: 1.25),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(c.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                        m.trackOnly
                            ? 'no ${words.budget}'
                            : m.available <= 0
                                ? m.isOver
                                    ? 'over'
                                    : 'all used'
                                : percent(m.spent, m.available),
                        style: TextStyle(
                            fontSize: m.trackOnly ? 15 : 20,
                            fontWeight: FontWeight.w800,
                            fontFeatures: figures)),
                  ),
                  Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _line('${money(m.spent)} ${words.spent}'),
                        if (!m.trackOnly) ...[
                          _line(
                              '${money(m.remaining.abs())} ${m.isOver ? words.over : words.left}',
                              weight: FontWeight.w800),
                          _line('of ${money(m.available)}'),
                        ],
                      ]),
                ]),
          ),
        ),
      ),
    );
  }
}

Widget _line(String text, {FontWeight? weight}) => FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(text,
          style: TextStyle(fontWeight: weight, fontFeatures: figures)),
    );

/// Each category's share of everything spent, with the amounts listed below,
/// both from highest to lowest.
class _Pie extends StatelessWidget {
  const _Pie(this.items, this.onOpen);
  final List<CategoryFigures> items;
  final ValueChanged<String> onOpen;

  /// The most that the smallest categories take together as "Other".
  static const _otherShare = .05;

  /// The ring, and the space around it for the icons of thin slices.
  static const _size = 236.0, _ring = 54.0, _margin = 40.0;
  static const _box = _size + 2 * _margin;

  /// The smallest share whose slice has room for an icon and a percentage.
  static const _insideShare = .065;

  /// How many of the smallest of [spent] go together as "Other". One alone
  /// keeps its own slice.
  static int _others(List<CategoryFigures> spent, int total) {
    var count = 0, sum = 0;
    for (final (_, m) in spent.reversed) {
      sum += m.spent;
      if (sum > total * _otherShare) break;
      count++;
    }
    return count > 1 ? count : 0;
  }

  /// Moves [angles], in order, apart until none are closer than [least].
  static List<double> _spread(List<double> angles, double least) {
    final result = [...angles];
    for (var pass = 0; pass < 200; pass++) {
      for (var i = 1; i < result.length; i++) {
        final short = least - (result[i] - result[i - 1]);
        if (short <= 0) continue;
        result[i - 1] -= short / 2;
        result[i] += short / 2;
      }
    }
    return result;
  }

  Widget _mark(CategoryFigures item, double angle, double radius, int total,
      AppColors colors,
      {required bool withPercent, double icon = 24}) {
    const extent = 44.0;
    return Positioned(
      left: _box / 2 + radius * cos(angle) - extent / 2,
      top: _box / 2 + radius * sin(angle) - extent / 2,
      width: extent,
      height: extent,
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        CategoryIcon(item.$1.icon, size: icon, color: colors.ink),
        if (withPercent)
          Text(percent(item.$2.spent, total),
              softWrap: false,
              overflow: TextOverflow.visible,
              textScaler: TextScaler.noScaling,
              style: TextStyle(
                  fontSize: 12,
                  height: 1.2,
                  color: colors.ink,
                  fontWeight: FontWeight.w700,
                  fontFeatures: figures)),
      ]),
    );
  }

  /// An icon for each slice: inside it, or just outside when it is too thin.
  /// The lines join the ones outside to their slices.
  (List<Widget>, List<(double, double)>) _marks(
      List<CategoryFigures> shown, int total, AppColors colors) {
    final marks = <Widget>[];
    final thin = <(CategoryFigures, double)>[];
    var before = 0;
    for (final item in shown) {
      final share = item.$2.spent / total;
      final angle = (before / total + share / 2) * 2 * pi - pi / 2;
      before += item.$2.spent;
      if (share < _insideShare) {
        thin.add((item, angle));
      } else {
        marks.add(_mark(item, angle, (_size - _ring) / 2, total, colors,
            withPercent: true));
      }
    }
    if (thin.isEmpty) return (marks, const []);
    const radius = _size / 2 + 22;
    final roomy = thin.length <= 6;
    final places = _spread([for (final t in thin) t.$2],
        min((roomy ? 38 : 24) / radius, 2 * pi / thin.length));
    for (final (i, (item, _)) in thin.indexed) {
      marks.add(_mark(item, places[i], radius, total, colors,
          withPercent: roomy, icon: 20));
    }
    return (marks, [for (final (i, t) in thin.indexed) (t.$2, places[i])]);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors, money = AppScope.of(context).compact;
    final total = items.fold(0, (t, i) => t + i.$2.spent);
    final words = AppScope.of(context).profile.words;
    final spent = [for (final i in items) if (i.$2.spent > 0) i];
    final others = _others(spent, total);
    final shown = spent.take(spent.length - others).toList();
    final (marks, lines) = _marks(shown, total, colors);
    final rest = total - shown.fold<int>(0, (t, i) => t + i.$2.spent);

    return Column(children: [
      if (total == 0)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 24),
          child: Text('Nothing ${words.spent} yet, so there is no chart to show.',
              style: TextStyle(color: colors.muted)),
        )
      else
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: ExcludeSemantics(
            child: SizedBox.square(
              dimension: _box,
              child: CustomPaint(
                painter: _Slices([
                  for (final (c, m) in shown)
                    (m.spent / total, colors.strong(c.color)),
                  if (rest > 0) (rest / total, colors.axis),
                ], lines, colors.axis),
                child: Stack(alignment: Alignment.center, children: [
                  ...marks,
                  SizedBox(
                    width: 120,
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(money(total),
                            style: const TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w800,
                                fontFeatures: figures)),
                      ),
                      Text(words.spent, style: TextStyle(color: colors.muted)),
                    ]),
                  ),
                ]),
              ),
            ),
          ),
        ),
      if (rest > 0)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Container(width: 12, height: 12, color: colors.axis),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                  'Other: the $others smallest, '
                  '${percent(rest, total)}',
                  style: TextStyle(fontSize: 13, color: colors.muted)),
            ),
          ]),
        ),
      for (final item in items)
        _Target(
          item,
          onOpen: onOpen,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 7),
            child: Row(children: [
              CategoryBadge(
                  icon: item.$1.icon, color: item.$1.color, size: 36),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(item.$1.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w700)),
                      Text(_balance(context, item.$2),
                          style: TextStyle(
                              fontSize: 13,
                              color: _bad(context, item.$2)
                                  ? colors.danger
                                  : colors.muted,
                              fontFeatures: figures)),
                    ]),
              ),
              const SizedBox(width: 8),
              Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text(money(item.$2.spent),
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, fontFeatures: figures)),
                Text(percent(item.$2.spent, total),
                    style: TextStyle(fontSize: 13, color: colors.muted)),
              ]),
            ]),
          ),
        ),
    ]);
  }
}

/// A ring of slices, clockwise from the top, with a gap between them, and
/// short lines from thin slices to the icons outside.
class _Slices extends CustomPainter {
  const _Slices(this.slices, this.lines, this.lineColor);
  final List<(double, Color)> slices;

  /// The angle of a slice, and of its icon.
  final List<(double, double)> lines;
  final Color lineColor;

  @override
  void paint(Canvas canvas, Size size) {
    const width = _Pie._ring;
    const radius = (_Pie._size - width) / 2;
    final gap = slices.length > 1 ? 2.5 / radius : 0.0;
    final box = Rect.fromCircle(center: size.center(Offset.zero), radius: radius);
    var start = -pi / 2;
    for (final (share, color) in slices) {
      final sweep = share * 2 * pi;
      canvas.drawArc(
          box,
          start + gap / 2,
          max(sweep - gap, .01),
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = width
            ..color = color);
      start += sweep;
    }
    final centre = size.center(Offset.zero);
    for (final (from, to) in lines) {
      canvas.drawLine(
          centre + Offset.fromDirection(from, _Pie._size / 2 - 3),
          centre + Offset.fromDirection(to, _Pie._size / 2 + 6),
          Paint()
            ..color = lineColor
            ..strokeWidth = 1.5);
    }
  }

  @override
  bool shouldRepaint(_Slices old) => old.slices != slices;
}
