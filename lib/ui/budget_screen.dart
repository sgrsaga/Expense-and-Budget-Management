import 'package:material_ui/material_ui.dart';

import '../core/ledger.dart';
import '../core/models.dart';
import 'category_form.dart';
import 'category_icon.dart';
import 'common.dart';
import 'theme.dart';

/// What is left this month, in total and for each category.
class BudgetScreen extends StatelessWidget {
  const BudgetScreen({super.key, required this.onOpenCategory});
  final ValueChanged<String> onOpenCategory;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    if (state.viewingRange) return _SpentBetween(onOpenCategory);
    final ledger = state.ledger, i = state.viewIndex;
    final categories = ledger.categoriesIn(i);
    final anyBudget = categories.any((c) => !ledger.month(c.id, i).trackOnly);
    final total = ledger.totalRemaining(i);
    final last = ledger.lastDay(i), length = last - ledger.firstDay(i) + 1;
    final daysLeft = (last - state.today + 1).clamp(1, length);
    final current = state.viewingCurrent;

    final spent = state.compact(
        ledger.expensesBetween(ledger.firstDay(i), last).fold(0, (t, e) => t + e.amount));
    final pace = !current
        ? anyBudget
            ? 'Month finished\n$spent spent'
            : 'Month finished'
        : '$daysLeft ${daysLeft == 1 ? 'day' : 'days'} to go'
            '${!anyBudget ? '' : total > 0 ? '\nabout ${state.compact(total ~/ daysLeft)} a day' : '\nnothing left to spend'}';

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _Hero(
        amount: anyBudget ? state.compact(total.abs()) : spent,
        caption: anyBudget
            ? '${total < 0 ? 'over the budget of' : 'left of'} ${state.compact(ledger.totalAvailable(i))}'
            : 'spent',
        side: pace,
        passed: current ? 1 - daysLeft / length : null,
      ),
      Expanded(
        child: CustomScrollView(slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
            sliver: SliverToBoxAdapter(
              child: Text(
                !current && !anyBudget
                    ? 'This month has ended. It had no budgets, so this is what was spent.'
                    : !current
                    ? 'This month has ended. Jars show what you spent, and are filled to what was left.'
                    : anyBudget
                        ? 'Jars show what you spent, and are filled to what is left. '
                            'Below the mark on its edge, you are spending faster than the month is passing.'
                        : 'Open Categories and give each one a monthly budget to '
                            'see what is left here.',
                style: TextStyle(color: context.colors.muted),
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            sliver: SliverGrid(
              gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 150,
                mainAxisExtent:
                    38 + MediaQuery.textScalerOf(context).scale(66),
                crossAxisSpacing: 10,
                mainAxisSpacing: 10,
              ),
              delegate: SliverChildListDelegate([
                for (final c in categories)
                  _Jar(
                    category: c,
                    month: ledger.month(c.id, i),
                    money: state.compact,
                    paceMark: current ? (daysLeft - 1) / length : null,
                    onTap: () => onOpenCategory(c.id),
                  ),
                if (current)
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: context.colors.ink,
                      padding: const EdgeInsets.all(8),
                      side: BorderSide(color: context.colors.line, width: 2),
                      shape: const RoundedRectangleBorder(borderRadius: _jarShape),
                    ),
                    onPressed: () => openScreen(context, const CategoryForm()),
                    child: const Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.add),
                        SizedBox(height: 8),
                        Text('Add category', textAlign: TextAlign.center),
                      ],
                    ),
                  ),
              ]),
            ),
          ),
        ]),
      ),
    ]);
  }
}

/// What was spent between dates the user chose. Budgets are for whole months,
/// so none apply here.
class _SpentBetween extends StatelessWidget {
  const _SpentBetween(this.onOpenCategory);
  final ValueChanged<String> onOpenCategory;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context), ledger = state.ledger;
    final first = state.viewFirst, last = state.viewLast;
    final spent = <String, int>{};
    for (final e in ledger.expensesBetween(first, last)) {
      spent.update(e.categoryId, (t) => t + e.amount, ifAbsent: () => e.amount);
    }
    final categories = [
      for (final c in ledger.categories) if (spent.containsKey(c.id)) c
    ]..sort((a, b) => spent[b.id]! - spent[a.id]!);
    final days = last - first + 1;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _Hero(
        amount: state.compact(spent.values.fold(0, (t, a) => t + a)),
        caption: 'spent',
        side: days == 1 ? '1 day' : '$days days',
      ),
      Expanded(
        child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 96),
            children: [
              Text(
                  categories.isEmpty
                      ? 'Nothing was spent between these dates.'
                      : 'Spending between the dates you chose. Budgets are for whole months, so they are not shown here.',
                  style: TextStyle(color: context.colors.muted)),
              const SizedBox(height: 8),
              for (final c in categories)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: CategoryBadge(icon: c.icon, color: c.color),
                  title: Text(c.name),
                  trailing: Text(state.compact(spent[c.id]!),
                      style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          fontFeatures: figures)),
                  onTap: () => onOpenCategory(c.id),
                ),
            ]),
      ),
    ]);
  }
}

/// The coloured top of the screen, with the main amount.
class _Hero extends StatelessWidget {
  const _Hero(
      {required this.amount,
      required this.caption,
      required this.side,
      this.passed});
  final String amount;
  final String caption;
  final String side;

  /// Share of the month that has passed, or null outside the current month.
  final double? passed;

  @override
  Widget build(BuildContext context) => Container(
        color: context.colors.hero,
        child: SafeArea(
          bottom: false,
          minimum: const EdgeInsets.fromLTRB(8, 8, 12, 0),
          child: Column(children: [
            const Row(children: [
              Expanded(
                  child: Align(
                      alignment: Alignment.centerLeft, child: MonthBar())),
              ProfileButton(),
            ]),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
              child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(amount,
                              style: const TextStyle(
                                  fontSize: 44,
                                  height: 1.1,
                                  fontWeight: FontWeight.w800,
                                  fontFeatures: figures)),
                        ),
                        Text(caption,
                            style: const TextStyle(fontWeight: FontWeight.w600)),
                      ]),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(side,
                      textAlign: TextAlign.right,
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                ),
              ]),
            ),
            if (passed case final passed?)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 8, 14),
                child: ExcludeSemantics(
                  child: LinearProgressIndicator(
                    value: passed,
                    minHeight: 8,
                    color: context.colors.ink,
                    backgroundColor: context.colors.background,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              )
            else
              const SizedBox(height: 8),
          ]),
        ),
      );
}

const _jarShape = BorderRadius.vertical(
    top: Radius.circular(10), bottom: Radius.circular(22));

class _Jar extends StatelessWidget {
  const _Jar({
    required this.category,
    required this.month,
    required this.money,
    required this.paceMark,
    required this.onTap,
  });

  final Category category;
  final CategoryMonth month;
  final String Function(int) money;

  /// Share of the month still to come, or null for a finished month.
  final double? paceMark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final over = month.isOver, track = month.trackOnly;
    final colors = context.colors;
    final spent = money(month.spent);
    final balance = track
        ? 'no budget'
        : '${money(month.remaining.abs())} ${over ? 'over' : 'left'}';
    final budget = track ? '' : 'of ${money(month.available)}';
    final level = track || month.available <= 0
        ? 0.0
        : (month.remaining / month.available).clamp(0.0, 1.0);

    return Semantics(
      button: true,
      label: '${category.name}, $spent spent, ${'$balance $budget'.trim()}. See expenses',
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: colors.tint(category.color),
        shape: RoundedRectangleBorder(
          borderRadius: _jarShape,
          side: over
              ? BorderSide(color: colors.overBorder, width: 4)
              : BorderSide.none,
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: LayoutBuilder(
            builder: (context, box) => Stack(children: [
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: AnimatedContainer(
                  duration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 600),
                  curve: Curves.easeOutCubic,
                  height: box.maxHeight * level,
                  color: context.colors.strong(category.color),
                ),
              ),
              if (paceMark != null && level > 0)
                Positioned(
                  right: 0,
                  bottom: box.maxHeight * paceMark!,
                  child: Container(width: 16, height: 4, color: context.colors.ink),
                ),
              Positioned.fill(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 10, vertical: 8),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(children: [
                          CategoryIcon(category.icon,
                              size: 20, color: colors.ink),
                          const SizedBox(width: 4),
                          Expanded(
                            child: _Name(category.name,
                                width: box.maxWidth - 44),
                          ),
                        ]),
                        Expanded(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(spent,
                                style: const TextStyle(
                                    fontSize: 22,
                                    height: 1.15,
                                    fontWeight: FontWeight.w800,
                                    fontFeatures: figures)),
                          ),
                        ),
                        _line(balance,
                            color: over ? colors.danger : null,
                            weight: track ? FontWeight.w400 : FontWeight.w700),
                        if (!track) _line(budget),
                      ]),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _line(String text,
          {Color? color, FontWeight weight = FontWeight.w400}) =>
      FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(text,
            style: TextStyle(
                fontSize: 12,
                height: 1.2,
                color: color,
                fontWeight: weight,
                fontFeatures: figures)),
      );
}

/// A category's name on one line. A long name shrinks a little before it is
/// cut off.
class _Name extends StatelessWidget {
  const _Name(this.name, {required this.width});
  final String name;
  final double width;

  @override
  Widget build(BuildContext context) => FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: width * 1.2),
          child: Text(name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style:
                  const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
        ),
      );
}
