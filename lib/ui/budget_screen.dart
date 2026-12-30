import 'package:material_ui/material_ui.dart';

import '../core/ledger.dart';
import '../core/models.dart';
import 'category_form.dart';
import 'category_icon.dart';
import 'category_views.dart';
import 'common.dart';
import 'theme.dart';

/// What was spent and is left this month, in total and for each category.
class BudgetScreen extends StatelessWidget {
  const BudgetScreen({super.key, required this.onOpenCategory});
  final ValueChanged<String> onOpenCategory;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    if (state.viewingRange) return _SpentBetween(onOpenCategory);
    final ledger = state.book, i = state.viewIndex;
    final categories = ledger.categoriesIn(i);
    final anyBudget = categories.any((c) => !ledger.month(c.id, i).trackOnly);
    final total = ledger.totalSpent(i), available = ledger.totalAvailable(i);
    final left = available - total;
    final last = ledger.lastDay(i), length = last - ledger.firstDay(i) + 1;
    final daysLeft = (last - state.today + 1).clamp(1, length);
    final current = state.viewingCurrent;
    final words = state.words, investing = state.hasTargets;

    final pace = !current
        ? '${state.profile.period.title} finished'
        : '$daysLeft ${daysLeft == 1 ? 'day' : 'days'} to go'
            '${!anyBudget ? '' : investing ? left > 0 ? '' : '\ntarget reached' : left > 0 ? '\nabout ${state.compact(left ~/ daysLeft)} a day' : '\nnothing left to spend'}';

    final items = [for (final c in categories) (c, ledger.month(c.id, i))];
    final view = state.profile.view, jars = view == BudgetView.jars;
    final note = current
        ? anyBudget
            ? null
            : investing
                ? 'Open Categories and give each one a target to '
                    'see how close you are here.'
                : 'Open Categories and give each one a budget to '
                    'see what is left here.'
        : anyBudget
            ? 'This ${state.unit} has ended.${!jars ? '' : investing ? ' Jars fill up to the target.' : ' Jars show what you spent, and are filled to what was left.'}'
            : 'This ${state.unit} has ended. It had no ${words.budget}s, so this is what was ${words.spent}.';

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _Hero(
        amount: state.compact(total),
        caption: words.spent,
        balance: anyBudget
            ? '${state.compact(left.abs())} '
                '${left < 0 ? words.overOf : words.leftOf} ${state.compact(available)}'
            : null,
        side: pace,
        passed: current ? 1 - daysLeft / length : null,
      ),
      Expanded(
        child: CustomScrollView(slivers: [
          if (state.profile.isBusiness)
            const SliverPadding(
              padding: EdgeInsets.fromLTRB(16, 14, 16, 0),
              sliver: SliverToBoxAdapter(child: IncomeSwitch()),
            ),
          if (note != null)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
              sliver: SliverToBoxAdapter(
                child: Text(note, style: TextStyle(color: context.colors.muted)),
              ),
            ),
          const SliverPadding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            sliver: SliverToBoxAdapter(
                child: Align(
                    alignment: Alignment.centerLeft, child: ViewPicker())),
          ),
          if (!jars)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
              sliver: SliverList.list(children: [
                CategoryView(
                  view: view,
                  items: items,
                  onOpen: onOpenCategory,
                ),
                if (current)
                  Padding(
                    padding: const EdgeInsets.only(top: 16),
                    child: OutlinedButton.icon(
                      style: outlinedStyle(context),
                      onPressed: () =>
                          openScreen(context, CategoryForm(isIncome: state.showsIncome)),
                      icon: const Icon(Icons.add),
                      label: const Text('Add category'),
                    ),
                  ),
              ]),
            )
          else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            sliver: SliverGrid(
              gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 150,
                mainAxisExtent:
                    42 + MediaQuery.textScalerOf(context).scale(72),
                crossAxisSpacing: 10,
                mainAxisSpacing: 10,
              ),
              delegate: SliverChildListDelegate([
                for (final (c, m) in mostSpent(items))
                  _Jar(
                    category: c,
                    month: m,
                    money: state.compact,
                    words: words,
                    fills: investing,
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
                    onPressed: () => openScreen(context, CategoryForm(isIncome: state.showsIncome)),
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

/// What was spent between dates the user chose. Budgets are for whole periods,
/// so none apply here.
class _SpentBetween extends StatelessWidget {
  const _SpentBetween(this.onOpenCategory);
  final ValueChanged<String> onOpenCategory;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context), ledger = state.book;
    final first = state.viewFirst, last = state.viewLast;
    final words = state.words;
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
        caption: words.spent,
        side: days == 1 ? '1 day' : '$days days',
      ),
      Expanded(
        child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 96),
            children: [
              if (state.profile.isBusiness) ...[
                const IncomeSwitch(),
                const SizedBox(height: 14),
              ],
              Text(
                  categories.isEmpty
                      ? 'Nothing was ${words.spent} between these dates.'
                      : '${Words.capital(words.spending)} between the dates you chose. ${Words.capital(words.budget)}s are for a whole ${state.unit}, so they are not shown here.',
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
      this.balance,
      this.passed});
  final String amount;
  final String caption;
  final String side;

  /// What is left or over out of the total budget, if there is one.
  final String? balance;

  /// Share of the period that has passed, or null outside the current one.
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
            if (balance case final balance?)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 8, 10),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(balance,
                        style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            fontFeatures: figures)),
                  ),
                ),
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
    required this.words,
    required this.fills,
    required this.onTap,
  });

  final Words words;

  /// Whether the jar fills up to a target, instead of emptying.
  final bool fills;
  final Category category;
  final CategoryMonth month;
  final String Function(int) money;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final over = month.isOver && !fills, track = month.trackOnly;
    final colors = context.colors;
    final spent = money(month.spent);
    final balance = track
        ? 'no ${words.budget}'
        : '${money(month.remaining.abs())} ${month.isOver ? words.over : words.left}';
    final budget = track ? '' : 'of ${money(month.available)}';
    final level = track || month.available <= 0
        ? 0.0
        : ((fills ? month.spent : month.remaining) / month.available)
            .clamp(0.0, 1.0);

    return Semantics(
      button: true,
      label: '${category.name}, $spent ${words.spent}, ${'$balance $budget'.trim()}. See ${words.expenses}',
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
