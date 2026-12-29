import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../core/cycle.dart';
import '../core/day.dart';
import 'common.dart';
import 'theme.dart';

/// Sets the start day of every month, and the end of the current month.
class MonthScreen extends StatefulWidget {
  const MonthScreen({super.key});

  @override
  State<MonthScreen> createState() => _MonthScreenState();
}

class _MonthScreenState extends State<MonthScreen> {
  late int _startDay;
  late int _nextStart;

  @override
  void initState() {
    super.initState();
    final p = AppScope.read(context).profile;
    _startDay = p.startDay;
    _nextStart = p.nextStart;
  }

  Future<void> _save() async {
    final state = AppScope.read(context);
    final navigator = Navigator.of(context), messenger = ScaffoldMessenger.of(context);
    final undo =
        await state.saveMonthDates(startDay: _startDay, nextStart: _nextStart);
    navigator.pop();
    showMessage(messenger,
        'Saved. This ${state.unit} runs ${dayRange(state.ledger.starts.last, state.ledger.nextStart - 1)}.', undo);
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final today = state.today, unit = state.unit;
    final profile = state.profile
        .copyWith(startDay: _startDay, nextStart: _nextStart);
    final dates = state.ledger.datesWith(profile), cycle = profile.cycle;
    final start = dates.starts.last, next = dates.nextStart;
    final monthly = cycle.period == BudgetPeriod.month;
    // In a longer period, only its last month decides where it ends.
    final endsNow = next == _nextStart;
    final usual = state.ledger.usualNextStart(_startDay, today);
    final shift = _nextStart - usual;
    int after(int start) =>
        cycle.nextStart(start, followingStart(start, _startDay));
    final second = after(next), third = after(second);
    final months = [
      ('Now', start, next),
      ('Next', next, second),
      ('Then', second, third),
    ];
    final longest = months.map((m) => m.$3 - m.$2).reduce(max);

    return Scaffold(
      appBar: AppBar(title: Text(monthly ? 'Budget month' : 'Budget dates')),
      bottomNavigationBar:
          BottomAction(label: 'Save month dates', onPressed: _save),
      body: ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 16), children: [
        const SectionTitle('Start every month on day',
            subtitle: 'Pick your payday, or whichever day your money resets.'),
        StartDayPicker(
          value: _startDay,
          onChanged: (d) => setState(() {
            _startDay = d;
            _nextStart = state.ledger.usualNextStart(d, today);
          }),
        ),
        if (endsNow) ...[
        SectionTitle('End date for this $unit only',
            subtitle:
                'Paid early or late? Move the end. The next $unit starts the day after.'),
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
              color: context.colors.hero, borderRadius: BorderRadius.circular(16)),
          child: Row(children: [
            IconButton.filled(
              tooltip: 'End one day earlier',
              style: _stepStyle(context),
              onPressed: _nextStart - 1 > today && (monthly || shift > -13)
                  ? () => setState(() => _nextStart--)
                  : null,
              icon: const Icon(Icons.remove),
            ),
            Expanded(
              child: Semantics(
                liveRegion: true,
                child: Column(children: [
                  Text(longDay(_nextStart - 1),
                      style: const TextStyle(
                          fontSize: 20, fontWeight: FontWeight.w800)),
                  Text(
                    shift == 0
                        ? 'Usual end date'
                        : '${shift.abs()} ${shift.abs() == 1 ? 'day' : 'days'} '
                            '${shift < 0 ? 'earlier' : 'later'} than usual',
                    style: const TextStyle(
                        fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                ]),
              ),
            ),
            IconButton.filled(
              tooltip: 'End one day later',
              style: _stepStyle(context),
              onPressed:
                  shift < 14 ? () => setState(() => _nextStart++) : null,
              icon: const Icon(Icons.add),
            ),
          ]),
        ),
        ],
        SectionTitle('How your ${unit}s will run'),
        for (final (label, first, next) in months)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(
                  child: Text('$label: ${dayRangeWithYear(first, next - 1, today)}',
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                ),
                Text('${next - first} days', style: TextStyle(color: context.colors.muted)),
              ]),
              const SizedBox(height: 4),
              FractionallySizedBox(
                widthFactor: (next - first) / longest,
                child: Container(
                  height: 8,
                  decoration: BoxDecoration(
                    color: label == 'Now' ? context.colors.hero : context.colors.strong(7),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
            ]),
          ),
      ]),
    );
  }
}

ButtonStyle _stepStyle(BuildContext context) => IconButton.styleFrom(
    backgroundColor: context.colors.background,
    foregroundColor: context.colors.ink,
    disabledBackgroundColor:
        context.colors.background.withValues(alpha: .5));
