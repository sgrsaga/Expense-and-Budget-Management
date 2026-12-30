import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../core/app_version.dart';
import '../core/cycle.dart';
import '../core/day.dart';
import '../core/ledger.dart';
import '../core/models.dart';
import '../core/money.dart';
import '../core/vat.dart';
import 'backup_screen.dart';
import 'category_icon.dart';
import 'common.dart';
import 'export_screen.dart';
import 'import_screen.dart';
import 'lock_screens.dart';
import 'reminders_screen.dart';
import 'theme.dart';
import 'theme_screen.dart';

String profileIcon(ProfileKind kind) => switch (kind) {
      ProfileKind.personal => 'home',
      ProfileKind.business => 'shop',
      ProfileKind.investment => 'invest',
    };

String profileLabel(ProfileKind kind) => switch (kind) {
      ProfileKind.personal => 'Personal',
      ProfileKind.business => 'Business',
      ProfileKind.investment => 'Investment',
    };

/// Switch between profiles, edit the open one or add another.
class ProfileSheet extends StatelessWidget {
  const ProfileSheet({super.key});

  Future<void> _delete(BuildContext context) async {
    final state = AppScope.read(context), ledger = state.ledger;
    final navigator = Navigator.of(context), messenger = ScaffoldMessenger.of(context);
    final sheet = ModalRoute.of(context)!;
    final name = state.profile.name;
    final entries =
        ledger.expenses.length + ledger.income.length + ledger.holdings.length;
    final agreed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Delete $name?'),
        content: Text(
            'This deletes ${entries == 0 ? '' : 'its $entries ${entries == 1 ? 'entry' : 'entries'}, '}'
            'its categories, budgets and reminders. '
            '${state.profiles.length > 1 ? 'Your other profiles stay as they are.' : 'It is your only profile, so you will then set up a new one.'}\n\n'
            'You can undo this for a few seconds. After that, only a backup '
            'brings it back.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel')),
          TextButton(
              style: TextButton.styleFrom(
                  foregroundColor: Theme.of(context).colorScheme.error),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Delete')),
        ],
      ),
    );
    if (agreed != true || !sheet.isActive) return;
    navigator.pop();
    // The sheet shows the profile until it has slid away.
    await sheet.completed;
    final undo = await state.deleteProfile();
    showMessage(messenger, '$name deleted.', undo);
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    void open(Widget screen) {
      final navigator = Navigator.of(context)..pop();
      navigator.push(MaterialPageRoute<void>(builder: (_) => screen));
    }

    return SafeArea(
      child: ListView(shrinkWrap: true, children: [
        for (final p in state.profiles)
          ListTile(
            leading: CategoryIcon(profileIcon(p.kind)),
            title: Text(p.name),
            subtitle: Text('${profileLabel(p.kind)}, ${p.currency}'),
            selected: p.id == state.profile.id,
            trailing: p.id == state.profile.id ? const Icon(Icons.check) : null,
            onTap: () {
              Navigator.of(context).pop();
              state.switchProfile(p.id);
            },
          ),
        const Divider(),
        ListTile(
          leading: const Icon(Icons.edit_outlined),
          title: Text('Edit ${state.profile.name}'),
          onTap: () => open(const ProfileForm(editing: true)),
        ),
        ListTile(
          leading: const Icon(Icons.palette_outlined),
          title: const Text('Theme'),
          subtitle: Text(appThemes[state.profile.theme]?.$1 ?? ''),
          onTap: () => open(const ThemeScreen()),
        ),
        ListTile(
          leading: const Icon(Icons.add),
          title: const Text('Add a profile'),
          onTap: () => open(const ProfileForm()),
        ),
        ListTile(
          leading: Icon(Icons.delete_outline, color: context.colors.danger),
          title: Text('Delete ${state.profile.name}',
              style: TextStyle(color: context.colors.danger)),
          onTap: () => _delete(context),
        ),
        const Divider(),
        ListTile(
          leading: const Icon(Icons.notifications_none),
          title: const Text('Reminders'),
          subtitle: Text(switch (state.reminders.firstOrNull) {
            (final r, final int day) =>
              '${r.title}, ${reminderTime(day, r.minute, state.today)}',
            _ => 'A notification when a bill is due',
          }),
          onTap: () => open(const RemindersScreen()),
        ),
        ListTile(
          leading: const Icon(Icons.ios_share),
          title: const Text('Reports and export'),
          subtitle: const Text('Every entry, as a spreadsheet or PDF'),
          onTap: () => open(const ExportScreen()),
        ),
        ListTile(
          leading: const Icon(Icons.upload_file_outlined),
          title: const Text('Import a spreadsheet'),
          subtitle: const Text('CSV, Excel or ODS from another app'),
          onTap: () => open(const ImportScreen()),
        ),
        ListTile(
          leading: const Icon(Icons.settings_backup_restore),
          title: const Text('Backup and restore'),
          subtitle: const Text('Every profile, in one file'),
          onTap: () => open(const BackupScreen()),
        ),
        ListTile(
          leading: const Icon(Icons.lock_outline),
          title: const Text('App lock'),
          subtitle: Text(LockScope.of(context).enabled ? 'On' : 'Off'),
          onTap: () => open(const AppLockScreen()),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: Text('Version $appVersion',
              textAlign: TextAlign.center,
              style: TextStyle(color: context.colors.muted)),
        ),
      ]),
    );
  }
}

/// Sets up a new profile, or edits the open one. Also the first screen of a
/// new installation.
class ProfileForm extends StatefulWidget {
  const ProfileForm({super.key, this.editing = false, this.firstRun = false});
  final bool editing;
  final bool firstRun;

  @override
  State<ProfileForm> createState() => _ProfileFormState();
}

class _ProfileFormState extends State<ProfileForm> {
  final _name = TextEditingController();
  ProfileKind _kind = ProfileKind.personal;
  String _currency = defaultCurrency;
  bool _vatRegistered = false;
  final _vatRate = TextEditingController(text: rateText(defaultVatRate));
  int _startDay = 1;
  BudgetPeriod _period = BudgetPeriod.month;
  int _firstMonth = 1;

  /// The custom dates, set once that period has been chosen.
  int _customStart = 0, _customDays = 0;
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    if (widget.editing) {
      final p = AppScope.read(context).profile;
      _name.text = p.name;
      _kind = p.kind;
      _currency = p.currency;
      _vatRegistered = p.vatRegistered;
      _vatRate.text = rateText(p.vatRate);
      _period = p.period;
      _firstMonth = p.firstMonth;
      _customStart = p.customStart;
      if (p.period == BudgetPeriod.custom) _customDays = p.customDays;
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _vatRate.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final state = AppScope.read(context), navigator = Navigator.of(context);
    final rate = parseRate(_vatRate.text);
    if (rate == null) {
      setState(() => _error = 'Enter the VAT rate as a percentage, such as 18.');
      return;
    }
    final typed = _name.text.trim();
    final name = typed.isEmpty ? profileLabel(_kind) : typed;
    final custom = _period == BudgetPeriod.custom;
    setState(() => _saving = true);
    if (widget.editing) {
      await state.updateProfile(
          name: name,
          currency: _currency,
          vatRegistered: _vatRegistered,
          vatRate: rate,
          period: _period,
          firstMonth: _firstMonth,
          customStart: custom ? _customStart : 0,
          customDays: custom ? _customDays : 30);
    } else {
      await state.createProfile(
          name: name,
          kind: _kind,
          currency: _currency,
          startDay: _startDay,
          vatRegistered: _kind == ProfileKind.business && _vatRegistered,
          vatRate: rate,
          period: _period,
          firstMonth: _firstMonth,
          customStart: custom ? _customStart : 0,
          customDays: custom ? _customDays : 30);
    }
    if (!widget.firstRun) navigator.pop();
  }

  /// First and last day of the current period with the settings on screen.
  (int, int) _dates() {
    final state = AppScope.read(context);
    final Ledger dates;
    if (widget.editing) {
      dates = state.ledger.datesWith(state.profile.copyWith(
          period: _period,
          firstMonth: _firstMonth,
          customStart: _customStart,
          customDays: _customDays));
    } else {
      final start = startOnOrBefore(state.today, _startDay);
      dates = Ledger(
        profile: Profile(
          id: '',
          name: '',
          kind: _kind,
          currency: _currency,
          startDay: _startDay,
          nextStart: nextOccurrence(start, _startDay),
          period: _period,
          firstMonth: _firstMonth,
          customStart: _customStart,
          customDays: _customDays,
        ),
        starts: [start],
        categories: const [],
        expenses: const [],
        today: state.today,
      );
    }
    return (dates.starts.last, dates.nextStart - 1);
  }

  void _choosePeriod(BudgetPeriod p) {
    // Custom dates begin as the period that was on screen.
    final (first, last) = _dates();
    setState(() {
      _error = null;
      if (p == BudgetPeriod.custom && _customDays == 0) {
        _customStart = first;
        _customDays = last - first + 1;
      }
      _period = p;
      if (p != BudgetPeriod.custom) {
        _firstMonth = (_firstMonth - 1) % p.months + 1;
      }
    });
  }

  Future<void> _pickDates() async {
    final today = AppScope.read(context).today;
    final (first, last) = _dates();
    final picked = await pickRange(context, first, last,
        within: (min(first, today - 731), max(last, today + 1096)));
    if (picked == null || !mounted) return;
    setState(() {
      if (picked.$1 > today || picked.$2 < today) {
        _error = 'Choose dates that include today.';
        return;
      }
      _error = null;
      _customStart = picked.$1;
      _customDays = picked.$2 - picked.$1 + 1;
    });
  }

  List<Widget> _periodFields() {
    final state = AppScope.read(context);
    final custom = _period == BudgetPeriod.custom;
    final (first, last) = _dates();
    final range = dayRangeWithYear(first, last, state.today);
    final days = '$_customDays ${_customDays == 1 ? 'day' : 'days'}';
    return [
      SectionTitle('Set budgets for each',
          subtitle: custom
              ? 'After the last day, the next period starts, also with $days.'
              : 'This ${_period.unit} runs $range.'),
      Wrap(spacing: 8, children: [
        for (final p in BudgetPeriod.values)
          ChoiceChip(
            label: Text(p == BudgetPeriod.custom ? 'Custom dates' : p.title),
            selected: _period == p,
            onSelected: (_) => _choosePeriod(p),
          ),
      ]),
      if (custom) ...[
        const SizedBox(height: 12),
        OutlinedButton.icon(
          style: outlinedStyle(context),
          onPressed: _pickDates,
          icon: const Icon(Icons.date_range),
          label: Text('$range, $days'),
        ),
      ] else if (_period != BudgetPeriod.month) ...[
        const SizedBox(height: 12),
        DropdownButtonFormField<int>(
          key: ValueKey(_period),
          initialValue: _firstMonth,
          isExpanded: true,
          decoration:
              InputDecoration(labelText: 'A ${_period.unit} starts in'),
          items: [
            for (var m = 1; m <= _period.months; m++)
              DropdownMenuItem(
                  value: m,
                  child: Text([
                    for (var n = m; n <= 12; n += _period.months) monthName(n)
                  ].join(', '))),
          ],
          onChanged: (m) => setState(() => _firstMonth = m!),
        ),
      ],
      if (widget.editing) ?_conversion(state.profile),
    ];
  }

  /// Says how budgets change with the length of the period, if it changed.
  Widget? _conversion(Profile saved) {
    final from = saved.period.span(saved.customDays);
    final to = _period.span(_customDays);
    if (from == to) return null;
    final base = 100 * max(1, saved.period.months);
    final about = saved.period == BudgetPeriod.custom ||
            _period == BudgetPeriod.custom
        ? 'about '
        : '';
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Text(
          'Your budgets are converted: $base a ${saved.period.unit} becomes '
          '$about${(base * to / from).round()} a '
          '${saved.period == _period ? 'new ' : ''}${_period.unit}. '
          'You can change each one in Categories.',
          style: TextStyle(color: context.colors.muted)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final locked = widget.editing && AppScope.of(context).currencyLocked;
    return Scaffold(
      appBar: AppBar(
          title: Text(widget.editing
              ? 'Edit profile'
              : widget.firstRun
                  ? 'Set up your budget'
                  : 'New profile')),
      bottomNavigationBar: BottomAction(
        label: widget.editing ? 'Save profile' : 'Create profile',
        error: _error,
        onPressed: _saving ? null : _save,
      ),
      body: ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 16), children: [
        if (!widget.editing) ...[
          const SectionTitle('What is this budget for?'),
          SegmentedButton<ProfileKind>(
            // Three names only fit on a small phone without the tick.
            showSelectedIcon: false,
            segments: [
              for (final k in ProfileKind.values)
                ButtonSegment(
                    value: k,
                    label: FittedBox(
                        fit: BoxFit.scaleDown, child: Text(profileLabel(k))))
            ],
            selected: {_kind},
            onSelectionChanged: (s) => setState(() => _kind = s.first),
          ),
          if (_kind == ProfileKind.investment)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(
                  'Plan how much to put into deposits, gold, stocks and more, '
                  'and see what they are worth.',
                  style: TextStyle(color: context.colors.muted)),
            ),
        ],
        const SectionTitle('Name'),
        TextField(
          controller: _name,
          maxLength: 24,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(hintText: profileLabel(_kind), counterText: ''),
        ),
        SectionTitle('Currency',
            subtitle: locked
                ? 'Fixed, because this profile already has amounts in it.'
                : 'You can change it until you enter the first amount.'),
        DropdownButtonFormField<String>(
          initialValue: _currency,
          isExpanded: true,
          items: [
            for (final c in currencies)
              DropdownMenuItem(value: c.code, child: Text('${c.name} (${c.code})'))
          ],
          onChanged: locked
              ? null
              : (v) => setState(() {
                    _currency = v!;
                    _error = null;
                  }),
        ),
        ..._periodFields(),
        if (_kind == ProfileKind.business) ...[
          const SizedBox(height: 12),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('VAT registered'),
            subtitle: const Text(
                'Adds VAT to entries, and leaves it out of your profit.'),
            value: _vatRegistered,
            onChanged: (v) => setState(() => _vatRegistered = v),
          ),
          if (_vatRegistered)
            TextField(
              controller: _vatRate,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                  labelText: 'Usual VAT rate', suffixText: '%'),
            ),
        ],
        if (!widget.editing) ...[
          const SectionTitle('Start every month on day',
              subtitle: 'Pick your payday, or whichever day your money resets.'),
          StartDayPicker(
              value: _startDay, onChanged: (d) => setState(() => _startDay = d)),
        ],
        if (widget.firstRun)
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: OutlinedButton(
              style: outlinedStyle(context),
              onPressed: () => openScreen(context, const BackupScreen()),
              child: const Text('Restore a backup instead'),
            ),
          ),
      ]),
    );
  }
}
