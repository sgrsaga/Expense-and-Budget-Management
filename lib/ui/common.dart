import 'package:material_ui/material_ui.dart';

import '../core/day.dart';
import '../state/app_state.dart';
import 'category_icon.dart';
import 'profile_screen.dart';
import 'month_sheet.dart';
import 'theme.dart';

class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child})
      : super(notifier: state);

  static AppState of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;

  /// For use in callbacks, without rebuilding on changes.
  static AppState read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<AppScope>()!.notifier!;
}

Future<T?> openScreen<T>(BuildContext context, Widget screen) {
  // A message left on screen would cover the buttons of the next form.
  ScaffoldMessenger.of(context).clearSnackBars();
  return Navigator.of(context)
      .push<T>(MaterialPageRoute(builder: (_) => screen));
}

void showMessage(ScaffoldMessengerState messenger, String text, [Undo? undo]) {
  messenger
    ..clearSnackBars()
    ..showSnackBar(SnackBar(
      content: Text(text),
      persist: false,
      duration: const Duration(seconds: 5),
      action: undo == null
          ? null
          : SnackBarAction(label: 'Undo', onPressed: () => undo()),
    ));
}

/// The previous budget period, the dates on screen and the next period. Tapping
/// the dates opens every period and a choice of other dates.
class MonthBar extends StatelessWidget {
  const MonthBar({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final i = state.viewIndex, custom = state.viewingRange;
    final range = dayRangeWithYear(state.viewFirst, state.viewLast, state.today);
    return Row(mainAxisSize: MainAxisSize.min, children: [
      if (!custom)
        IconButton(
          tooltip: 'Previous ${state.unit}',
          color: context.colors.ink,
          onPressed: i == 0 ? null : () => state.viewMonth(i - 1),
          icon: const Icon(Icons.chevron_left),
        ),
      Flexible(
        child: TextButton(
          onPressed: () => showModalBottomSheet<void>(
              context: context,
              showDragHandle: true,
              isScrollControlled: true,
              useSafeArea: true,
              builder: (_) => const MonthSheet()),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Flexible(
              child: Text(range,
                  semanticsLabel: '$range, choose a ${state.unit} or other dates',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w700)),
            ),
            const Icon(Icons.arrow_drop_down),
          ]),
        ),
      ),
      if (custom)
        IconButton(
          tooltip: 'Back to this ${state.unit}',
          color: context.colors.ink,
          onPressed: () => state.viewMonth(state.ledger.currentIndex),
          icon: const Icon(Icons.close),
        )
      else
        IconButton(
          tooltip: 'Next ${state.unit}',
          color: context.colors.ink,
          onPressed: state.viewingCurrent ? null : () => state.viewMonth(i + 1),
          icon: const Icon(Icons.chevron_right),
        ),
    ]);
  }
}

/// A screen title with the month beside it, or below it when space is short.
class MonthHeading extends StatelessWidget {
  const MonthHeading(this.title, {super.key});
  final String title;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: double.infinity,
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(title,
                style:
                    const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
            const MonthBar(),
          ],
        ),
      );
}

/// A label with an amount on the right, which shrinks rather than push the
/// label away.
class AmountRow extends StatelessWidget {
  const AmountRow(this.label, this.amount,
      {super.key, this.detail, this.strong = false, this.size = 16});
  final String label;
  final String amount;
  final String? detail;
  final bool strong;
  final double size;

  @override
  Widget build(BuildContext context) => MergeSemantics(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: LayoutBuilder(
            builder: (context, box) => Row(children: [
              Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(label,
                          style: TextStyle(
                              fontSize: size,
                              fontWeight: strong ? FontWeight.w800 : null)),
                      if (detail case final d?)
                        Text(d, style: TextStyle(color: context.colors.muted)),
                    ]),
              ),
              const SizedBox(width: 8),
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: box.maxWidth * 0.55),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(amount,
                      style: TextStyle(
                          fontSize: size,
                          fontWeight:
                              strong ? FontWeight.w800 : FontWeight.w700,
                          fontFeatures: figures)),
                ),
              ),
            ]),
          ),
        ),
      );
}

/// Switches a business between its spending and its income.
class IncomeSwitch extends StatelessWidget {
  const IncomeSwitch({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return SizedBox(
      width: double.infinity,
      child: SegmentedButton<bool>(
        showSelectedIcon: false,
        segments: const [
          ButtonSegment(value: false, label: Text('Expenses')),
          ButtonSegment(value: true, label: Text('Income')),
        ],
        selected: {state.showsIncome},
        onSelectionChanged: (s) => state.showIncome(s.first),
      ),
    );
  }
}

class ProfileButton extends StatelessWidget {
  const ProfileButton({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return TextButton.icon(
      style: TextButton.styleFrom(
          backgroundColor: context.colors.primary, foregroundColor: context.colors.onPrimary),
      onPressed: () => showModalBottomSheet<void>(
          context: context,
          showDragHandle: true,
          isScrollControlled: true,
          useSafeArea: true,
          builder: (_) => const ProfileSheet()),
      icon: CategoryIcon(profileIcon(state.profile.kind), size: 18, color: context.colors.onPrimary),
      label: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 90),
        child: Text(state.profile.name,
            maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
    );
  }
}

class CategoryBadge extends StatelessWidget {
  const CategoryBadge(
      {super.key, required this.icon, required this.color, this.size = 40});
  final String icon;
  final int color;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: context.colors.strong(color),
          borderRadius: BorderRadius.vertical(
              top: Radius.circular(size * .2),
              bottom: Radius.circular(size * .37)),
        ),
        child: CategoryIcon(icon, size: size * .57, color: context.colors.ink),
      );
}

/// A full-width button pinned to the bottom of a form.
class BottomAction extends StatelessWidget {
  const BottomAction(
      {super.key, required this.label, required this.onPressed, this.error});
  final String label;
  final VoidCallback? onPressed;
  final String? error;

  @override
  Widget build(BuildContext context) => SafeArea(
        minimum: const EdgeInsets.fromLTRB(20, 10, 20, 16),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Semantics(
                liveRegion: true,
                child: Text(error!,
                    style: TextStyle(
                        color: context.colors.danger, fontWeight: FontWeight.w600)),
              ),
            ),
          FilledButton(onPressed: onPressed, child: Text(label)),
        ]),
      );
}

/// Grid of start days, 1 to 28 plus the last day of the month.
class StartDayPicker extends StatelessWidget {
  const StartDayPicker(
      {super.key, required this.value, required this.onChanged});
  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    Widget button(int day, String label) => Semantics(
          button: true,
          selected: value == day,
          child: Material(
            color: value == day ? context.colors.primary : context.colors.surface,
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => onChanged(day),
              child: Center(
                child: Text(label,
                    style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: value == day ? context.colors.onPrimary : context.colors.ink)),
              ),
            ),
          ),
        );
    return Column(children: [
      GridView(
        shrinkWrap: true,
        padding: EdgeInsets.zero,
        physics: const NeverScrollableScrollPhysics(),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 7,
            mainAxisExtent: 44,
            crossAxisSpacing: 4,
            mainAxisSpacing: 4),
        children: [for (var d = 1; d <= 28; d++) button(d, '$d')],
      ),
      const SizedBox(height: 4),
      SizedBox(height: 44, child: button(lastDayOfMonth, 'Last day of the month')),
    ]);
  }
}

DateTime _localDate(int day) {
  final d = dateOfDay(day);
  return DateTime(d.year, d.month, d.day);
}

/// Asks for a past or present day within the profile's months.
Future<int?> pickDay(BuildContext context, int current) async {
  final state = AppScope.read(context);
  final picked = await showDatePicker(
    context: context,
    initialDate: _localDate(current),
    firstDate: _localDate(state.ledger.starts.first),
    lastDate: _localDate(state.today < current ? current : state.today),
  );
  return picked == null ? null : dayFromDate(picked);
}

/// Asks for today or any earlier day, also from long before the first month.
Future<int?> pickPastDay(BuildContext context, int current) async {
  final today = AppScope.read(context).today;
  final picked = await showDatePicker(
    context: context,
    initialDate: _localDate(current),
    firstDate: DateTime(1950),
    lastDate: _localDate(today < current ? current : today),
  );
  return picked == null ? null : dayFromDate(picked);
}

/// Asks for today or a later day.
Future<int?> pickFutureDay(BuildContext context, int current) async {
  final today = AppScope.read(context).today;
  final picked = await showDatePicker(
    context: context,
    initialDate: _localDate(current < today ? today : current),
    firstDate: _localDate(today),
    lastDate: _localDate(today + 3653),
  );
  return picked == null ? null : dayFromDate(picked);
}

/// Asks for a first and last day, within the profile's months unless [within]
/// gives other limits.
Future<(int, int)?> pickRange(BuildContext context, int first, int last,
    {(int, int)? within}) async {
  final state = AppScope.read(context);
  final (from, to) = within ??
      (
        state.ledger.starts.first,
        state.ledger.lastDay(state.ledger.currentIndex)
      );
  final picked = await showDateRangePicker(
    context: context,
    firstDate: _localDate(from),
    lastDate: _localDate(to),
    // A financial year can reach beyond the months there are.
    initialDateRange: DateTimeRange(
        start: _localDate(first.clamp(from, to)),
        end: _localDate(last.clamp(from, to))),
  );
  return picked == null
      ? null
      : (dayFromDate(picked.start), dayFromDate(picked.end));
}

/// A share of a whole, such as 12%.
String percent(int part, int whole) {
  if (whole == 0 || part == 0) return '0%';
  final p = part * 100 / whole;
  return p < 1 ? 'under 1%' : '${p.round()}%';
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.title, {super.key, this.subtitle});
  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 20, bottom: 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
          if (subtitle != null)
            Text(subtitle!, style: TextStyle(color: context.colors.muted)),
        ]),
      );
}

/// An outlined button of the same size as a filled one.
ButtonStyle outlinedStyle(BuildContext context) => OutlinedButton.styleFrom(
    foregroundColor: context.colors.ink,
    minimumSize: const Size.fromHeight(56),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    side: BorderSide(color: context.colors.line, width: 2));
