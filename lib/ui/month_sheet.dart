import 'package:material_ui/material_ui.dart';

import '../core/cycle.dart';
import '../core/day.dart';
import 'common.dart';
import 'month_screen.dart';
import 'profile_screen.dart';

/// Every budget period with what was spent, and a way to pick other dates.
class MonthSheet extends StatelessWidget {
  const MonthSheet({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context), ledger = state.ledger;
    final spent = List.filled(ledger.starts.length, 0);
    for (final e in ledger.expenses) {
      spent[ledger.monthIndexOf(e.day)] += e.amount;
    }
    final last = ledger.currentIndex;
    final custom = state.profile.period == BudgetPeriod.custom;
    int year(int i) => dateOfDay(ledger.firstDay(i)).year;

    return ConstrainedBox(
      constraints:
          BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .8),
      child: ListView.builder(
        shrinkWrap: true,
        itemCount: last + 2,
        itemBuilder: (context, row) {
          if (row == 0) {
            return Column(children: [
              ListTile(
                leading: const Icon(Icons.date_range),
                title: const Text('Choose other dates'),
                subtitle: const Text('Any first and last day'),
                selected: state.viewingRange,
                onTap: () async {
                  final navigator = Navigator.of(context);
                  final picked = await pickRange(
                      context, state.viewFirst, state.viewLast);
                  if (picked == null) return;
                  state.viewDates(picked.$1, picked.$2);
                  navigator.pop();
                },
              ),
              ListTile(
                leading: const Icon(Icons.edit_calendar_outlined),
                title: Text(custom ? 'Change budget dates' : 'Change month dates'),
                subtitle: Text(custom
                    ? 'The first and last day of each budget'
                    : 'Start day, and the end of this ${state.unit}'),
                onTap: () => Navigator.of(context)
                  ..pop()
                  ..push(MaterialPageRoute<void>(
                      builder: (_) => custom
                          ? const ProfileForm(editing: true)
                          : const MonthScreen())),
              ),
              const Divider(),
            ]);
          }
          final i = last - row + 1;
          final selected = !state.viewingRange && i == state.viewIndex;
          return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (i == last || year(i) != year(i + 1))
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                    child: Text('${year(i)}',
                        style: const TextStyle(fontWeight: FontWeight.w800)),
                  ),
                ListTile(
                  selected: selected,
                  leading: Icon(selected
                      ? Icons.radio_button_checked
                      : Icons.radio_button_off),
                  title: Text(dayRange(ledger.firstDay(i), ledger.lastDay(i))),
                  subtitle: Text(
                      '${state.compact(spent[i])} ${state.profile.words.spent}${i == last ? ', this ${state.unit}' : ''}'),
                  onTap: () {
                    state.viewMonth(i);
                    Navigator.of(context).pop();
                  },
                ),
              ]);
        },
      ),
    );
  }
}
