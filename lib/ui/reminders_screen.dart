import 'package:material_ui/material_ui.dart';

import '../core/day.dart';
import '../core/reminder.dart';
import 'common.dart';
import 'theme.dart';

/// Such as "Wed 30 Dec, 3:30 PM".
String reminderTime(int day, int minute, int today) =>
    '${day == today ? 'Today' : day == today + 1 ? 'Tomorrow' : dateOfDay(day).year == dateOfDay(today).year ? longDay(day) : fullDay(day)}, '
    '${timeText(minute)}';

/// The open profile's reminders, soonest first.
class RemindersScreen extends StatefulWidget {
  const RemindersScreen({super.key});

  @override
  State<RemindersScreen> createState() => _RemindersScreenState();
}

class _RemindersScreenState extends State<RemindersScreen> {
  late final AppLifecycleListener _lifecycle;
  ({bool allowed, bool exact})? _status;

  @override
  void initState() {
    super.initState();
    // The user may come back from the phone's settings.
    _lifecycle = AppLifecycleListener(onResume: _look);
    _look();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _look() async {
    final status = await AppScope.read(context).notifications.status();
    if (mounted) setState(() => _status = status);
  }

  Future<void> _open([Reminder? reminder]) async {
    await openScreen<void>(context, ReminderForm(reminder: reminder));
    if (mounted) await _look();
  }

  Future<void> _allow() async {
    final phone = AppScope.read(context).notifications;
    // Android stops asking after a refusal, and then only its settings help.
    if (!await phone.allow()) await phone.openSettings(exact: false);
    if (mounted) await _look();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context), colors = context.colors;
    final reminders = state.reminders;
    final next = [for (final r in reminders) if (r.$2 != null) r];
    final past = [for (final r in reminders) if (r.$2 == null) r];

    Widget row(Reminder r, int? day) => ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(
              r.repeat == Repeat.once ? Icons.notifications_none : Icons.repeat,
              color: day == null ? colors.muted : colors.ink),
          title: Text(r.title,
              style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text([
            reminderTime(day ?? r.day, r.minute, state.today),
            if (r.repeat != Repeat.once) r.repeat.description,
            if (r.note.isNotEmpty) r.note,
          ].join('\n')),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => _open(r),
        );

    return Scaffold(
      appBar: AppBar(title: const Text('Reminders')),
      bottomNavigationBar:
          BottomAction(label: 'Add reminder', onPressed: () => _open()),
      body: ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 16), children: [
        if (next.isNotEmpty && _status != null) ...[
          if (!_status!.allowed)
            _Notice(
                text: 'Notifications are off for this app, so these reminders '
                    'will not show.',
                action: 'Turn on',
                onPressed: _allow)
          else if (!_status!.exact)
            _Notice(
                text: 'Your phone may show reminders some minutes late.',
                action: 'Allow exact times',
                onPressed: () => state.notifications.openSettings(exact: true)),
        ],
        if (reminders.isEmpty)
          Text(
              'Get a notification on a day and time you choose, such as when a '
              'credit card bill is due.',
              style: TextStyle(color: colors.muted)),
        for (final (r, day) in next) row(r, day),
        if (past.isNotEmpty) const SectionTitle('Past'),
        for (final (r, _) in past) row(r, null),
      ]),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice(
      {required this.text, required this.action, required this.onPressed});
  final String text;
  final String action;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
        decoration: BoxDecoration(
            color: context.colors.overTint,
            borderRadius: BorderRadius.circular(16)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(text),
          TextButton(
            style: TextButton.styleFrom(padding: EdgeInsets.zero),
            onPressed: onPressed,
            child: Text(action,
                style: const TextStyle(fontWeight: FontWeight.w800)),
          ),
        ]),
      );
}

class ReminderForm extends StatefulWidget {
  const ReminderForm({super.key, this.reminder});
  final Reminder? reminder;

  @override
  State<ReminderForm> createState() => _ReminderFormState();
}

class _ReminderFormState extends State<ReminderForm> {
  late final _title = TextEditingController(text: widget.reminder?.title);
  late final _note = TextEditingController(text: widget.reminder?.note);
  late int _day, _minute;
  late Repeat _repeat = widget.reminder?.repeat ?? Repeat.once;
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final r = widget.reminder;
    _day = r?.day ?? AppScope.read(context).today + 1;
    _minute = r?.minute ?? 9 * 60;
  }

  @override
  void dispose() {
    _title.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _pickDay() async {
    final picked = await pickFutureDay(context, _day);
    if (picked == null || !mounted) return;
    setState(() {
      _day = picked;
      _error = null;
    });
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
        context: context,
        initialTime: TimeOfDay(hour: _minute ~/ 60, minute: _minute % 60));
    if (picked == null || !mounted) return;
    setState(() {
      _minute = picked.hour * 60 + picked.minute;
      _error = null;
    });
  }

  Future<void> _save() async {
    final state = AppScope.read(context);
    final navigator = Navigator.of(context), messenger = ScaffoldMessenger.of(context);
    final title = _title.text.trim();
    if (title.isEmpty) {
      return setState(() => _error = 'Say what the reminder is for.');
    }
    final next = Reminder(
            id: '',
            profileId: '',
            title: title,
            day: _day,
            minute: _minute,
            repeat: _repeat)
        .nextDay(state.today, state.minuteNow);
    if (next == null) {
      return setState(
          () => _error = 'That time has passed. Choose a later one.');
    }
    setState(() => _saving = true);
    final undo = await state.saveReminder(
      existing: widget.reminder,
      title: title,
      day: _day,
      minute: _minute,
      repeat: _repeat,
      note: _note.text.trim(),
    );
    final allowed = await state.notifications.allow();
    navigator.pop();
    showMessage(
        messenger,
        allowed
            ? 'Saved. Next: ${reminderTime(next, _minute, state.today)}.'
            : 'Saved, but notifications are off for this app.',
        undo);
  }

  Future<void> _delete() async {
    final navigator = Navigator.of(context), messenger = ScaffoldMessenger.of(context);
    final undo = await AppScope.read(context).deleteReminder(widget.reminder!);
    navigator.pop();
    showMessage(messenger, 'Reminder deleted.', undo);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: Text(
              widget.reminder == null ? 'New reminder' : 'Edit reminder'),
          actions: [
            if (widget.reminder != null)
              TextButton(
                style: TextButton.styleFrom(
                    foregroundColor: context.colors.danger),
                onPressed: _delete,
                child: const Text('Delete'),
              ),
          ],
        ),
        bottomNavigationBar: Padding(
          padding:
              EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
          child: BottomAction(
              label: 'Save reminder',
              error: _error,
              onPressed: _saving ? null : _save),
        ),
        body: ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 16), children: [
          TextField(
            controller: _title,
            maxLength: 60,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
                labelText: 'Remind me about',
                hintText: 'Credit card bill',
                counterText: ''),
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            style: outlinedStyle(context),
            onPressed: _pickDay,
            icon: const Icon(Icons.event),
            label: Text('${longDay(_day)} ${dateOfDay(_day).year}'),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            style: outlinedStyle(context),
            onPressed: _pickTime,
            icon: const Icon(Icons.schedule),
            label: Text(timeText(_minute)),
          ),
          const SectionTitle('Repeat every'),
          Wrap(spacing: 8, children: [
            for (final r in Repeat.values)
              ChoiceChip(
                label: Text(r == Repeat.once ? 'Do not repeat' : r.label),
                selected: _repeat == r,
                onSelected: (_) => setState(() {
                  _repeat = r;
                  _error = null;
                }),
              ),
          ]),
          if (_repeat == Repeat.monthly && dateOfDay(_day).day > 28)
            Text('In shorter months, on the last day.',
                style: TextStyle(color: context.colors.muted)),
          const SizedBox(height: 16),
          TextField(
            controller: _note,
            maxLength: 120,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
                labelText: 'Note (optional)', counterText: ''),
          ),
        ]),
      );
}
